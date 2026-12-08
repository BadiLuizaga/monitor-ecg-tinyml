// ecg_pipeline.h - Orquestación de la lógica del dispositivo.
//
//   IEcgSource -> [stream crudo] -> EcgPacketizer -> BLE ECG_DATA
//              -> BiquadCascade -> RPeakDetector
//              -> [v1: ventana inmediata | v2: RrFeatureTracker (+1 latido)]
//              -> z-score -> IInferenceEngine -> AlertManager -> BLE ALERT
//
// No contiene nada específico del hardware: recibe la fuente, el transporte
// BLE y el motor de inferencia por inyección de dependencias.
#pragma once

#include <cstddef>
#include <cstdint>

#include "alert_manager.h"
#include "ble_protocol.h"
#include "ecg_source.h"
#include "inference.h"
#include "integration_config.h"
#include "signal_processing.h"

namespace ecg {

struct PipelineStats {
  uint32_t samples = 0;
  uint32_t beatsDetected = 0;
  uint32_t beatsClassified = 0;
  uint32_t beatsByTimeout = 0;  // clasificados con RR siguiente = ECG_RR_MAX_S (pausa)
  uint32_t alertsSent = 0;
  uint32_t packetsDropped = 0;
};

class EcgPipeline {
 public:
  EcgPipeline(IEcgSource& source, IBleTransport& ble, IInferenceEngine& model)
      : src_(source), ble_(ble), model_(model) {}

  // `deviceId` debe vivir mientras viva el pipeline. En el ESP32: los 4 dígitos
  // hexadecimales de la MAC (deviceIdFromMac); sin hardware, un id externo de
  // 1..ECG_DEVICE_ID_MAX_LEN caracteres. Con un id inválido begin() falla.
  bool begin(const char* deviceId);
  // Procesa todas las muestras disponibles. Llamar desde loop()/tarea.
  void poll(uint32_t nowMs);
  // Comando de CONTROL. Debe llamarse desde el mismo contexto que poll()
  // (QueuedBleTransport::service()), nunca desde el callback de la pila BLE.
  // Sin conexión se ignora, igual que en el simulador Python.
  void onControlWrite(const uint8_t* data, size_t len);

  DeviceState state() const { return state_; }
  ErrorCode error() const { return error_; }
  const PipelineStats& stats() const { return stats_; }
  int currentBpm() const { return currentBpm_; }
  int currentRrMs() const { return currentRrMs_; }
  int currentRhythmClass() const { return currentRhythmClass_; }
  char lastBeatClass() const { return lastBeatClass_; }
  float lastBeatConfidence() const { return lastBeatConfidence_; }
  bool hasLastBeat() const { return hasLastBeat_; }

 private:
  bool usesRrInput() const;
  void processSample(const EcgSample& s);
  // Latido a la espera de su ventana y/o de su RR siguiente.
  struct PendingBeat {
    uint32_t r = 0;
    bool hasWindow = false;
    bool hasRr = false;
    bool timeout = false;
    RrBeat rr;
    float window[ECG_MAX_BEAT_WINDOW] = {};
  };
  void handleBeat(PendingBeat& e);
  void enqueue(uint32_t r);
  void attachRr(const RrBeat& b, bool timeout);
  void removeAt(size_t k);
  void syncConnection();
  void resetBeatTelemetry();
  void setState(DeviceState s);
  // Error notificado en STATUS, por prioridad: LEAD_OFF > BLE_TX_QUEUE_FULL >
  // INFERENCE_FAILED > error persistente (MODEL_NOT_LOADED, CONFIG_MISMATCH).
  ErrorCode currentError() const;
  void refreshError();  // si el error cambió, lo notifica por STATUS
  void setTxFull(bool full);
  void setInferenceFailed(bool failed);
  void sendStatus();
  void updateStatusReadValue();
  void sendAlert(const char* event, char beatClass, float conf, uint32_t index);
  void sendAck(int32_t cmdId, bool ok, ErrorCode err);

  IEcgSource& src_;
  IBleTransport& ble_;
  IInferenceEngine& model_;
  BiquadCascade filter_;
  RPeakDetector detector_;
  RrFeatureTracker rr_;
  AlertManager alerts_;
  EcgPacketizer packetizer_;
  float ring_[ECG_BEAT_RING_SIZE] = {};
  PendingBeat pending_[ECG_MAX_PENDING_BEATS] = {};
  size_t pendingCount_ = 0;
  size_t before_ = 0, after_ = 0;
  uint32_t sampleIndex_ = 0;
  uint32_t validSinceSample_ = 0;  // muestras previas a este índice (lead-off) no entran en ventanas v1
  uint32_t eventId_ = 0;
  uint32_t nowMs_ = 0;
  uint32_t lastStatusReadMs_ = 0;
  uint32_t lastStatusNotifyMs_ = 0;
  uint32_t lastEcgFlushMs_ = 0;
  uint32_t lastSourceOverflowCount_ = 0;
  uint32_t lastBeatTimeMs_ = 0;
  uint32_t lastInferenceTimeMs_ = 0;
  uint32_t lastSaturatedSample_ = 0;
  bool hasSaturatedSample_ = false;
  uint16_t packetizerMtu_ = ECG_DEFAULT_MTU;
  int currentBpm_ = 0;
  int currentRrMs_ = 0;
  int currentRhythmClass_ = 0;
  char lastBeatClass_ = '\0';
  float lastBeatConfidence_ = -1.0f;
  bool hasLastBeat_ = false;
  uint32_t lastRPeakSample_ = 0;
  float rrIntervalsMs_[5] = {};
  int rrCount_ = 0;
  int rrHead_ = 0;
  bool wasConnected_ = false;
  bool sensorAvailable_ = true;
  bool leadOff_ = false;
  bool txFull_ = false;           // falló una notificación ECG_DATA/ALERT (cola BLE llena)
  bool inferenceFailed_ = false;  // falló la última inferencia
  bool statusPending_ = false;    // un STATUS no pudo notificarse: se reintenta en poll()
  const char* deviceId_ = "";
  DeviceState state_ = DeviceState::BOOTING;
  ErrorCode error_ = ErrorCode::OK;
  ErrorCode baseError_ = ErrorCode::OK;  // error persistente (p. ej. MODEL_NOT_LOADED)
  PipelineStats stats_;
};

}  // namespace ecg
