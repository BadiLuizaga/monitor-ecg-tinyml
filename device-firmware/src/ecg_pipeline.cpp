#include "ecg_pipeline.h"

#include <cmath>
#include <cstdio>
#include <cstring>

#include "generated/preprocessing_coeffs.h"
#include "hardware_config.h"

#if defined(__has_include)
#if __has_include("generated/model_config.h")
#include "generated/model_config.h"
#endif
#endif

namespace ecg {

namespace {
// Ventana del latido: la del modelo exportado o, si no existe, la de
// ai-model/src/preprocessing/segmentation.py (0.25 s antes, 0.45 s después).
size_t windowBefore(float fs) {
#ifdef ECG_MODEL_WINDOW_BEFORE
  (void)fs;
  return ECG_MODEL_WINDOW_BEFORE;
#else
  return static_cast<size_t>(std::lround(0.25f * fs));
#endif
}
size_t windowAfter(float fs) {
#ifdef ECG_MODEL_WINDOW_AFTER
  (void)fs;
  return ECG_MODEL_WINDOW_AFTER;
#else
  return static_cast<size_t>(std::lround(0.45f * fs));
#endif
}
}  // namespace

static_assert((ECG_BEAT_RING_SIZE & (ECG_BEAT_RING_SIZE - 1)) == 0, "ECG_BEAT_RING_SIZE debe ser potencia de 2");

#ifdef ECG_MODEL_HAS_RR_INPUT
// El modelo se entrenó con unos parámetros RR concretos: deben coincidir.
static_assert(ECG_MODEL_RR_FEATURES == ECG_RR_NUM_FEATURES, "RR: número de características");
static_assert(ECG_MODEL_RR_LOCAL_BEATS == ECG_RR_LOCAL_BEATS, "RR: local_beats");
static_assert(ECG_MODEL_RR_LONG_TAU_S == ECG_RR_LONG_TAU_S, "RR: long_tau_s");
static_assert(ECG_MODEL_RR_MAX_S == ECG_RR_MAX_S, "RR: max_s");
static_assert(ECG_MODEL_RR_REF_S == ECG_RR_REF_S, "RR: ref_s");
static_assert(ECG_MODEL_RR_CLIP == ECG_RR_CLIP, "RR: clip");
static_assert(ECG_MODEL_RR_WARMUP_MIN_RR == ECG_RR_WARMUP_MIN_RR, "RR: warmup_min_rr");
static_assert(ECG_MODEL_RR_WARMUP_S == ECG_RR_WARMUP_S, "RR: warmup_s");
#endif

bool EcgPipeline::usesRrInput() const {
#ifdef ECG_MODEL_HAS_RR_INPUT
  return model_.rrFeatures() > 0;
#else
  // El modelo v1 exportado tiene rrFeatures() == 0; solo se activa la ruta RR si un modelo
  // futuro o un motor de prueba declara explícitamente entradas RR.
  return model_.rrFeatures() != 0;
#endif
}

bool EcgPipeline::begin(const char* deviceId) {
  deviceId_ = deviceId ? deviceId : "";
  sampleIndex_ = 0;
  validSinceSample_ = 0;
  pendingCount_ = 0;
  lastStatusReadMs_ = 0;
  lastStatusNotifyMs_ = 0;
  lastEcgFlushMs_ = 0;
  lastSourceOverflowCount_ = src_.overflowCount();
  lastBeatTimeMs_ = 0;
  lastInferenceTimeMs_ = 0;
  lastSaturatedSample_ = 0;
  hasSaturatedSample_ = false;
  packetizerMtu_ = ECG_DEFAULT_MTU;
  currentBpm_ = 0;
  currentRrMs_ = 0;
  currentRhythmClass_ = 0;
  lastBeatClass_ = '\0';
  lastBeatConfidence_ = -1.0f;
  hasLastBeat_ = false;
  lastRPeakSample_ = 0;
  rrCount_ = 0;
  rrHead_ = 0;
  const float fs = src_.sampleRateHz();
  before_ = windowBefore(fs);
  after_ = windowAfter(fs);
  sensorAvailable_ = src_.begin();
  bool ok = filter_.init(ECG_FILTER_SOS, ECG_FILTER_NUM_SECTIONS) && detector_.init(fs);
  if (!sensorAvailable_) {
    error_ = baseError_ = ErrorCode::SENSOR_UNAVAILABLE;
  }
  rr_.init(fs);
  alerts_.init(fs);
  packetizer_.reset();
  packetizer_.setMtu(ECG_DEFAULT_MTU);

  // Los filtros y el modelo se diseñaron para una fs concreta: si el sensor
  // usa otra, hay que regenerarlos (y reentrenar). No se corrige en silencio.
  if (std::fabs(fs - ECG_FILTER_FS_HZ) > 0.01f || before_ + after_ > ECG_BEAT_RING_SIZE / 2 ||
      before_ + after_ > ECG_MAX_BEAT_WINDOW) {
    error_ = baseError_ = ErrorCode::CONFIG_MISMATCH;
    ok = false;
  }
#ifdef ECG_MODEL_FS_HZ
  if (std::fabs(fs - ECG_MODEL_FS_HZ) > 0.01f) {
    error_ = baseError_ = ErrorCode::CONFIG_MISMATCH;
    ok = false;
  }
#endif
  if (ok && (!model_.begin() || model_.inputLength() != before_ + after_ ||
             (model_.rrFeatures() != 0 && model_.rrFeatures() != ECG_RR_NUM_FEATURES))) {
    // El dispositivo sigue transmitiendo ECG, pero sin clasificación (sin ocultar SENSOR_UNAVAILABLE).
    if (sensorAvailable_) {
      error_ = ErrorCode::MODEL_NOT_LOADED;
      baseError_ = error_;
    }
  }

  // Nombre "ECG-TINYML-<id>" (ble_spec.md §2). Un id inválido no se trunca en
  // silencio: no se anuncia y begin() falla.
  char name[ECG_DEVICE_NAME_MAX_LEN + 1];
  const bool nameOk = buildDeviceName(name, sizeof name, deviceId_) > 0;
  ok = nameOk && ble_.begin(name) && ok;
  ble_.setControlHandler(
      [](const uint8_t* d, size_t n, void* ctx) { static_cast<EcgPipeline*>(ctx)->onControlWrite(d, n); }, this);

  char info[ECG_JSON_MAX_READ_BYTES + 1];
  DeviceInfo di{deviceId_, ECG_FW_VERSION, src_.isSimulated() ? "SIMULATOR" : ECG_HW_MODEL, fs,
                ECG_HW_ADC_BITS, ECG_HW_MV_PER_COUNT, ECG_HW_LEADS, src_.isSimulated()};
  const size_t n = buildDeviceInfoJson(info, sizeof info, di);
  ble_.setReadValue(Characteristic::DEVICE_INFO, reinterpret_cast<const uint8_t*>(info), n);
  setState(ok ? DeviceState::ADVERTISING : DeviceState::ERROR);
  return ok;
}

void EcgPipeline::syncConnection() {
  const bool connected = ble_.isConnected();
  if (connected == wasConnected_) return;
  wasConnected_ = connected;
  if (connected) {
    packetizerMtu_ = ble_.mtu();
    packetizer_.setMtu(packetizerMtu_);
    if (state_ != DeviceState::ERROR) setState(DeviceState::CONNECTED);
  } else {
    // Pérdida de conexión: se deja de transmitir y se vuelve a anunciar. La
    // app reconecta con backoff y reinicia su receptor. La congestión de la
    // cola de transmisión era de la conexión anterior.
    packetizer_.reset();
    lastEcgFlushMs_ = nowMs_;
    resetBeatTelemetry();
    statusPending_ = false;
    txFull_ = false;
    error_ = currentError();
    if (state_ != DeviceState::ERROR) setState(DeviceState::ADVERTISING);
    else updateStatusReadValue();
  }
}

void EcgPipeline::resetBeatTelemetry() {
  pendingCount_ = 0;
  rr_.reset();
  currentBpm_ = 0;
  currentRrMs_ = 0;
  currentRhythmClass_ = 0;
  lastBeatClass_ = '\0';
  lastBeatConfidence_ = -1.0f;
  hasLastBeat_ = false;
  lastRPeakSample_ = 0;
  lastBeatTimeMs_ = 0;
  lastInferenceTimeMs_ = 0;
  rrCount_ = 0;
  rrHead_ = 0;
}

void EcgPipeline::poll(uint32_t nowMs) {
  nowMs_ = nowMs;
  syncConnection();
  // Mantener MTU sincronizado con NimBLE aunque la negociación llegue tras onConnect/START_STREAM
  if (wasConnected_ && ble_.mtu() != packetizerMtu_ && ble_.mtu() >= ECG_DEFAULT_MTU) {
    packetizerMtu_ = ble_.mtu();
    packetizer_.setMtu(packetizerMtu_);
  }
  // Caducidad de métricas cuando dejan de detectarse latidos recientes o clasificaciones válidas
  if (wasConnected_ && (currentBpm_ > 0 || currentRrMs_ > 0 || currentRhythmClass_ != 0) &&
      (nowMs_ - lastBeatTimeMs_ > ECG_TELEMETRY_STALE_MS)) {
    currentBpm_ = 0;
    currentRrMs_ = 0;
    currentRhythmClass_ = 0;
    rrCount_ = 0;
    rrHead_ = 0;
    lastRPeakSample_ = 0;
  }
  if (hasLastBeat_ && (nowMs_ - lastInferenceTimeMs_ > ECG_TELEMETRY_STALE_MS)) {
    hasLastBeat_ = false;
    lastBeatClass_ = '\0';
    lastBeatConfidence_ = -1.0f;
  }
  if (statusPending_ && wasConnected_) sendStatus();  // reintento tras una notificación fallida
  if (nowMs_ - lastStatusReadMs_ >= ECG_STATUS_READ_REFRESH_MS) updateStatusReadValue();
  // En streaming (o si falta el sensor), emite telemetría STATUS periódica (>= 1 Hz)
  if (wasConnected_ && (state_ == DeviceState::STREAMING || !sensorAvailable_) &&
      (nowMs_ - lastStatusNotifyMs_ >= ECG_STATUS_NOTIFY_INTERVAL_MS)) {
    sendStatus();
  }
  if (state_ == DeviceState::ERROR || !sensorAvailable_) return;

  // Acota el trabajo por llamada para no bloquear la pila BLE.
  EcgSample s;
  for (int i = 0; i < 64 && src_.read(&s); ++i) processSample(s);

  // Vaciado periódico acotado (<= ECG_NOTIFY_MAX_INTERVAL_MS) para evitar retener
  // muestras en cola cuando un bloque parcial aún no completa ECG_MAX_NOTIFY_SAMPLES.
  if (wasConnected_ && state_ == DeviceState::STREAMING && packetizer_.pendingCount() > 0 &&
      (nowMs_ - lastEcgFlushMs_ >= ECG_NOTIFY_MAX_INTERVAL_MS)) {
    const uint32_t sentBefore = packetizer_.sentPackets();
    const uint32_t droppedBefore = packetizer_.droppedPackets();
    packetizer_.flush(ble_);
    stats_.packetsDropped = packetizer_.droppedPackets();
    if (packetizer_.droppedPackets() != droppedBefore) setTxFull(true);
    else if (packetizer_.sentPackets() != sentBefore) setTxFull(false);
    lastEcgFlushMs_ = nowMs_;
  }
}

void EcgPipeline::processSample(const EcgSample& s) {
  const uint32_t srcOvf = src_.overflowCount();
  const bool hadOverflow = (srcOvf > lastSourceOverflowCount_);
  if (hadOverflow) {
    sampleIndex_ += (srcOvf - lastSourceOverflowCount_);
    lastSourceOverflowCount_ = srcOvf;
  }

  const uint32_t idx = sampleIndex_++;
  ++stats_.samples;

  if (s.saturated) {
    lastSaturatedSample_ = idx;
    hasSaturatedSample_ = true;
  }

  if (s.leadOff != leadOff_) {
    leadOff_ = s.leadOff;
    // Descarta lo pendiente y reinicia métricas RR/BPM e inferencia al cambiar lead-off
    // antes de notificar el nuevo STATUS para no emitir valores obsoletos.
    resetBeatTelemetry();
    refreshError();  // LEAD_OFF tiene la máxima prioridad: siempre cambia y se notifica
    if (leadOff_) sendAlert("lead_off", '-', 0.0f, idx);
  }
  if (s.leadOff || hadOverflow) {
    validSinceSample_ = idx + 1;
  }

  if (state_ == DeviceState::STREAMING) {
    uint8_t flags = 0;
    if (s.leadOff) flags |= ECG_FLAG_LEAD_OFF;
    if (s.saturated) flags |= ECG_FLAG_SATURATED;
    if (src_.isSimulated()) flags |= ECG_FLAG_SIMULATED;
    if (hadOverflow) {
      flags |= ECG_FLAG_SOURCE_OVERFLOW;
    }
    const uint32_t sentBefore = packetizer_.sentPackets();
    const uint32_t droppedBefore = packetizer_.droppedPackets();
    packetizer_.push(ble_, idx, s.value, flags);
    stats_.packetsDropped = packetizer_.droppedPackets();
    if (packetizer_.sentPackets() != sentBefore || packetizer_.droppedPackets() != droppedBefore) {
      lastEcgFlushMs_ = nowMs_;
    }
    // D3: un paquete no encolado activa BLE_TX_QUEUE_FULL; el primero que sí
    // se encola lo desactiva. Solo se notifica en las transiciones.
    if (packetizer_.droppedPackets() != droppedBefore) setTxFull(true);
    else if (packetizer_.sentPackets() != sentBefore) setTxFull(false);
  }

  // Cadena de clasificación (en cuentas de ADC: el z-score elimina la ganancia).
  const float y = filter_.process(static_cast<float>(s.value));
  ring_[idx & (ECG_BEAT_RING_SIZE - 1)] = y;

  const bool useRr = usesRrInput();
  uint32_t r = 0;
  RrBeat b;
  if (detector_.process(y, &r) && !leadOff_) {  // 2. detección
    ++stats_.beatsDetected;

    // Cálculo biomédico independiente de intervalo RR, BPM y ritmo heurístico
    if (lastRPeakSample_ != 0 && r > lastRPeakSample_) {
      const float diffSamples = static_cast<float>(r - lastRPeakSample_);
      const float rrMs = (diffSamples / src_.sampleRateHz()) * 1000.0f;
      if (rrMs >= 300.0f && rrMs <= 2000.0f) {  // Rango fisiológico 30 a 200 BPM
        currentRrMs_ = static_cast<int>(rrMs + 0.5f);
        rrIntervalsMs_[rrHead_] = rrMs;
        rrHead_ = (rrHead_ + 1) % 5;
        if (rrCount_ < 5) ++rrCount_;

        float sum = 0.0f;
        float mn = rrIntervalsMs_[0];
        float mx = rrIntervalsMs_[0];
        for (int i = 0; i < rrCount_; ++i) {
          sum += rrIntervalsMs_[i];
          if (rrIntervalsMs_[i] < mn) mn = rrIntervalsMs_[i];
          if (rrIntervalsMs_[i] > mx) mx = rrIntervalsMs_[i];
        }
        const float avg = sum / static_cast<float>(rrCount_);
        if (avg > 0.0f) {
          lastBeatTimeMs_ = nowMs_;
          currentBpm_ = static_cast<int>((60000.0f / avg) + 0.5f);
          // Requiere al menos 4 intervalos y >= 2 saltos > 20% respecto al promedio para evitar
          // que un único artefacto aislado fije "Irregular" sobre un ritmo regular.
          int deviantCount = 0;
          for (int i = 0; i < rrCount_; ++i) {
            if (std::fabs(rrIntervalsMs_[i] - avg) / avg > 0.20f) ++deviantCount;
          }
          const float var = (mx - mn) / avg;
          // Clasificación heurística de ritmo (código 0-4 de referencia)
          if (rrCount_ >= 4 && var > 0.20f && deviantCount >= 2) {
            currentRhythmClass_ = 4;  // Arritmia (irregularidad sostenida > 20%)
          } else if (currentBpm_ > 100) {
            currentRhythmClass_ = 2;  // Taquicardia
          } else if (currentBpm_ < 60) {
            currentRhythmClass_ = 3;  // Bradicardia
          } else {
            currentRhythmClass_ = 1;  // Normal
          }
        }
      }
    }
    lastRPeakSample_ = r;

    if (useRr) {
      // Flujo v2 (morfología + RR): espera al siguiente latido o timeout de 3 s
      if (rr_.onBeat(r, &b)) attachRr(b, false);
      uint32_t pr = 0;
      if (rr_.pendingIndex(&pr) && pr == r) enqueue(r);
    } else if (r >= before_ && (r - before_) >= validSinceSample_) {
      // Flujo v1 (solo morfología, 252 muestras): encola de inmediato sin esperar RR ni 30 s
      enqueue(r);
      PendingBeat& entry = pending_[pendingCount_ - 1];
      entry.hasRr = true;
      entry.rr.rIndex = r;
      entry.rr.warm = true;
      entry.timeout = false;
    }
  }
  if (useRr && !leadOff_ && rr_.onTimeout(idx, &b)) attachRr(b, true);  // 3. timeout (solo v2)
  const size_t len = before_ + after_;
  for (size_t k = 0; k < pendingCount_;) {  // 4. copiar ventanas completas
    PendingBeat& e = pending_[k];
    if (!e.hasWindow && idx + 1 >= e.r + after_) {
      if (e.r < before_ || idx + 1 - (e.r - before_) > ECG_BEAT_RING_SIZE ||
          (!useRr && (e.r - before_) < validSinceSample_)) {
        removeAt(k);  // ventana incompleta, expirada o con muestras de lead-off
        continue;
      }
      for (size_t i = 0; i < len; ++i) e.window[i] = ring_[(e.r - before_ + i) & (ECG_BEAT_RING_SIZE - 1)];
      e.hasWindow = true;
    }
    ++k;
  }
  while (pendingCount_ > 0 && pending_[0].hasWindow && (!useRr || pending_[0].hasRr)) {  // 5. clasificar
    handleBeat(pending_[0]);
    removeAt(0);
  }
}

void EcgPipeline::enqueue(uint32_t r) {
  if (pendingCount_ == ECG_MAX_PENDING_BEATS) removeAt(0);  // no debería ocurrir: descarta el más antiguo
  PendingBeat& e = pending_[pendingCount_++];
  e.r = r;
  e.hasWindow = false;
  e.hasRr = false;
  e.timeout = false;
}

void EcgPipeline::attachRr(const RrBeat& b, bool timeout) {
  for (size_t k = 0; k < pendingCount_; ++k) {
    if (pending_[k].r != b.rIndex) continue;
    pending_[k].rr = b;
    pending_[k].hasRr = true;
    pending_[k].timeout = timeout;
    return;
  }
}

void EcgPipeline::removeAt(size_t k) {
  if (k >= pendingCount_) return;
  std::memmove(pending_ + k, pending_ + k + 1, (pendingCount_ - k - 1) * sizeof pending_[0]);
  --pendingCount_;
}

void EcgPipeline::handleBeat(PendingBeat& e) {
  const RrBeat& b = e.rr;
  const uint32_t rIndex = e.r;
  const size_t len = before_ + after_;
  if (len == 0) return;
  for (size_t i = 0; i < len; ++i) {
    if (!std::isfinite(e.window[i])) return;
  }
  const uint32_t winStart = rIndex >= before_ ? (rIndex - static_cast<uint32_t>(before_)) : 0;
  const uint32_t winEnd = rIndex + static_cast<uint32_t>(after_);
  if (hasSaturatedSample_ && lastSaturatedSample_ >= winStart && lastSaturatedSample_ <= winEnd) {
    return;  // Rechaza ventanas contaminadas por saturación del ADC
  }
  // Evita que z-score amplifique ruido plano o de amplitud despreciable como latido válido
  if (!hasMinimumSignalSpan(e.window, len, 1.0f)) {
    return;
  }
  zscoreInPlace(e.window, len);
  if (!model_.ready()) return;
  const bool useRr = usesRrInput();
  InferenceResult res;
  if (!model_.classify(e.window, len, useRr ? b.features : nullptr,
                       useRr ? model_.rrFeatures() : 0, &res)) {
    setInferenceFailed(true);  // D5: se refleja en STATUS
    return;
  }
  setInferenceFailed(false);  // error transitorio: se borra con la siguiente inferencia correcta
  lastBeatClass_ = res.beatClass;
  lastBeatConfidence_ = res.confidence;
  hasLastBeat_ = true;
  lastInferenceTimeMs_ = nowMs_;
  ++stats_.beatsClassified;
  if (useRr) {
    if (e.timeout) ++stats_.beatsByTimeout;
    if (!b.warm) return;  // calentamiento RR: solo aplica cuando el modelo usa entrada RR (v2)
  }
  const AlertDecision d = alerts_.onBeat(res.beatClass, res.confidence, rIndex);
  if (d.raise) sendAlert("arrhythmia_suspected", d.beatClass, d.confidence, d.sampleIndex);
}

void EcgPipeline::onControlWrite(const uint8_t* data, size_t len) {
  // Un comando puede llegar (vía service()) antes de que poll() vea la
  // conexión: se sincroniza primero para no perder la transición.
  syncConnection();
  if (!wasConnected_) return;  // sin conexión no hay escrituras (igual que el simulador)
  ParsedCommand c;
  const bool valid = parseCommand(reinterpret_cast<const char*>(data), len, &c);
  if (!valid) {
    // Versión presente y distinta de la soportada -> UNSUPPORTED_PROTOCOL_VERSION
    // (ble_spec.md §8). Cualquier otro mensaje no interpretable (sin "v",
    // vacío, demasiado largo, comando desconocido) -> INVALID_COMMAND.
    const bool badVersion = c.hasVersion && !c.versionOk;
    sendAck(c.cmdId, false, badVersion ? ErrorCode::UNSUPPORTED_PROTOCOL_VERSION : ErrorCode::INVALID_COMMAND);
    return;
  }
  switch (c.cmd) {
    case Command::START_STREAM:
      if (!sensorAvailable_) {
        sendAck(c.cmdId, false, ErrorCode::SENSOR_UNAVAILABLE);
        sendStatus();
        return;
      }
      if (ble_.mtu() < ECG_MIN_MTU_FOR_JSON) {
        sendAck(c.cmdId, false, ErrorCode::MTU_TOO_SMALL);
        return;
      }
      packetizerMtu_ = ble_.mtu();
      packetizer_.setMtu(packetizerMtu_);
      lastEcgFlushMs_ = nowMs_;
      resetBeatTelemetry();
      setState(DeviceState::STREAMING);
      break;
    case Command::STOP_STREAM:
      packetizer_.flush(ble_);
      resetBeatTelemetry();
      txFull_ = false;  // sin stream no hay paquetes que puedan despejarlo
      error_ = currentError();
      setState(DeviceState::CONNECTED);
      break;
    case Command::GET_STATUS:
      sendStatus();
      break;
    case Command::PING:
    case Command::ACK_ALERT:  // la app confirma que mostró la alerta c.eventId
    case Command::UNKNOWN:
      break;
  }
  sendAck(c.cmdId, true, ErrorCode::OK);
}

void EcgPipeline::setState(DeviceState s) {
  state_ = s;
  sendStatus();
}

ErrorCode EcgPipeline::currentError() const {
  if (leadOff_) return ErrorCode::LEAD_OFF;
  if (txFull_) return ErrorCode::BLE_TX_QUEUE_FULL;
  if (inferenceFailed_) return ErrorCode::INFERENCE_FAILED;
  return baseError_;
}

void EcgPipeline::refreshError() {
  const ErrorCode e = currentError();
  if (e == error_) return;
  error_ = e;
  sendStatus();
}

void EcgPipeline::setTxFull(bool full) {
  if (txFull_ == full) return;
  txFull_ = full;
  refreshError();
}

void EcgPipeline::setInferenceFailed(bool failed) {
  if (inferenceFailed_ == failed) return;
  inferenceFailed_ = failed;
  refreshError();
}

void EcgPipeline::updateStatusReadValue() {
  // D6: el valor de lectura de STATUS se refresca cada ECG_STATUS_READ_REFRESH_MS
  // para que uptime_ms no quede congelado en la última notificación.
  const bool emitBeat = hasLastBeat_ && model_.ready() && !leadOff_;
  char buf[ECG_JSON_MAX_BYTES + 1];
  const size_t n = buildStatusJson(buf, sizeof buf, state_, error_, nowMs_,
                                   currentBpm_, currentRrMs_, currentRhythmClass_,
                                   emitBeat ? lastBeatClass_ : '\0',
                                   emitBeat ? lastBeatConfidence_ : -1.0f);
  if (n) ble_.setReadValue(Characteristic::STATUS, reinterpret_cast<const uint8_t*>(buf), n);
  lastStatusReadMs_ = nowMs_;
}

void EcgPipeline::sendStatus() {
  const bool emitBeat = hasLastBeat_ && model_.ready() && !leadOff_;
  char buf[ECG_JSON_MAX_BYTES + 1];
  const size_t n = buildStatusJson(buf, sizeof buf, state_, error_, nowMs_,
                                   currentBpm_, currentRrMs_, currentRhythmClass_,
                                   emitBeat ? lastBeatClass_ : '\0',
                                   emitBeat ? lastBeatConfidence_ : -1.0f);
  if (n == 0) return;
  ble_.setReadValue(Characteristic::STATUS, reinterpret_cast<const uint8_t*>(buf), n);
  lastStatusReadMs_ = nowMs_;
  lastStatusNotifyMs_ = nowMs_;
  if (!ble_.isConnected()) return;
  // Si la cola está llena (justo cuando se informa BLE_TX_QUEUE_FULL), el
  // STATUS se reintenta en el siguiente poll() con el estado de ese momento.
  statusPending_ = !ble_.notify(Characteristic::STATUS, reinterpret_cast<const uint8_t*>(buf), n);
}

void EcgPipeline::sendAlert(const char* event, char beatClass, float conf, uint32_t index) {
  if (!ble_.isConnected()) return;
  char buf[ECG_JSON_MAX_BYTES + 1];
  const size_t n = buildAlertJson(buf, sizeof buf, ++eventId_, event, beatClass, conf, index, src_.isSimulated());
  if (n == 0) return;
  if (ble_.notify(Characteristic::ALERT, reinterpret_cast<const uint8_t*>(buf), n)) {
    ++stats_.alertsSent;
    setTxFull(false);
  } else {
    setTxFull(true);  // D3: la alerta no pudo encolarse
  }
}

void EcgPipeline::sendAck(int32_t cmdId, bool ok, ErrorCode err) {
  char buf[ECG_JSON_MAX_BYTES + 1];
  const size_t n = buildCmdAckJson(buf, sizeof buf, cmdId, ok, err);
  if (n) ble_.notify(Characteristic::STATUS, reinterpret_cast<const uint8_t*>(buf), n);
}

}  // namespace ecg
