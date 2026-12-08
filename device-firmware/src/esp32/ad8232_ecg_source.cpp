// ad8232_ecg_source.cpp - Adquisición analógica real del front-end AD8232 en ESP32.
#if defined(ARDUINO)

#include "ad8232_ecg_source.h"

namespace ecg {

Ad8232EcgSource::Ad8232EcgSource() = default;

Ad8232EcgSource::~Ad8232EcgSource() {
  if (timerHandle_ != nullptr) {
    esp_timer_stop(timerHandle_);
    esp_timer_delete(timerHandle_);
    timerHandle_ = nullptr;
  }
}

bool Ad8232EcgSource::begin() {
  // Validación de que el pin ADC pertenezca a ADC1 (pines 32 a 39 en ESP32)
  // ADC2 colisiona con el controlador BLE y produce fallos de lectura o desbordamiento.
  const int adcPin = ECG_HW_PIN_ECG_ADC;
  if (adcPin < 32 || adcPin > 39) {
    Serial.printf("[AD8232] ERROR: El pin ADC %d no pertenece a ADC1 (requerido con BLE)\n", adcPin);
    isAvailable_ = false;
    return false;
  }

  // 1. Configuración de pines analógicos y digitales
  analogReadResolution(ECG_HW_ADC_BITS);
  analogSetPinAttenuation(adcPin, ADC_11db);  // Rango dinámico 0 a ~3.3V

  pinMode(ECG_HW_PIN_LEAD_OFF_P, INPUT);
  pinMode(ECG_HW_PIN_LEAD_OFF_N, INPUT);

#ifdef ECG_HW_PIN_SDN
  pinMode(ECG_HW_PIN_SDN, OUTPUT);
  digitalWrite(ECG_HW_PIN_SDN, HIGH);  // Habilita el chip AD8232 (activo en ALTO)
#endif

  // 2. Sondeo múltiple de hardware (LO+/LO- y estabilidad/rango de ADC1)
  // Un único analogRead() en pin al aire siempre devuelve 0..4095 y nunca detecta desconexión.
  constexpr int kProbeSamples = 16;
  int minVal = 4096;
  int maxVal = -1;
  int32_t sumVal = 0;
  for (int i = 0; i < kProbeSamples; ++i) {
    const int v = analogRead(adcPin);
    if (v < 0 || v > 4095) {
      Serial.printf("[AD8232] ERROR: Lectura ADC fuera de rango (%d)\n", v);
      isAvailable_ = false;
      return false;
    }
    if (v < minVal) minVal = v;
    if (v > maxVal) maxVal = v;
    sumVal += v;
    delayMicroseconds(200);
  }
  const int avgVal = static_cast<int>(sumVal / kProbeSamples);
  const int spanVal = maxVal - minVal;
  const bool loP = digitalRead(ECG_HW_PIN_LEAD_OFF_P) == HIGH;
  const bool loN = digitalRead(ECG_HW_PIN_LEAD_OFF_N) == HIGH;
  Serial.printf("[AD8232] Sondeo ADC (%d muestras): min=%d max=%d avg=%d span=%d LO+=%d LO-=%d\n",
                kProbeSamples, minVal, maxVal, avgVal, spanVal, loP ? 1 : 0, loN ? 1 : 0);

  // Si LO+/LO- están activos, el AD8232 está presente pero sin electrodos adheridos (LEAD_OFF válido).
  // Si ambos comparadores indican electrodos presentes (!loP && !loN) pero el ADC está clavado en
  // riel extremo (0 o 4095) sin variación, indica corto o frente analógico ausente/desconectado.
  if (!loP && !loN && spanVal == 0 && (maxVal <= 2 || minVal >= 4093)) {
    Serial.printf("[AD8232] ERROR: Pin ADC%d clavado en riel extremo (%d) sin señal AD8232\n", adcPin, avgVal);
    isAvailable_ = false;
    return false;
  }

  // 3. Creación del temporizador de hardware periódico para 360 Hz
  // Período nominal: 1.000.000 µs / 360 = 2777,77 µs -> redondeo a 2778 µs
  const uint64_t intervalUs = 2778;

  esp_timer_create_args_t timerArgs = {};
  timerArgs.callback = &Ad8232EcgSource::timerCallback;
  timerArgs.arg = this;
  timerArgs.name = "ad8232_sample_timer";
  timerArgs.dispatch_method = ESP_TIMER_TASK;

  esp_err_t err = esp_timer_create(&timerArgs, &timerHandle_);
  if (err != ESP_OK) {
    Serial.printf("[AD8232] ERROR: No se pudo crear el temporizador de muestreo (err=%d)\n", err);
    isAvailable_ = false;
    return false;
  }

  err = esp_timer_start_periodic(timerHandle_, intervalUs);
  if (err != ESP_OK) {
    Serial.printf("[AD8232] ERROR: No se pudo arrancar el temporizador periódico (err=%d)\n", err);
    esp_timer_delete(timerHandle_);
    timerHandle_ = nullptr;
    isAvailable_ = false;
    return false;
  }

  writeHead_.store(0, std::memory_order_relaxed);
  readHead_.store(0, std::memory_order_relaxed);
  overflowCount_.store(0, std::memory_order_relaxed);
  lastLeadOff_.store(loP || loN, std::memory_order_relaxed);
  lastSaturated_.store(false, std::memory_order_relaxed);
  isAvailable_ = true;

#ifdef ECG_HW_PIN_SDN
  Serial.printf("[AD8232] Sensor inicializado correctamente: Pin ADC=%d, LO+ =%d, LO- =%d, SDN=%d, fs=%.1f Hz\n",
                adcPin, ECG_HW_PIN_LEAD_OFF_P, ECG_HW_PIN_LEAD_OFF_N, ECG_HW_PIN_SDN, ECG_HW_SAMPLE_RATE_HZ);
#else
  Serial.printf("[AD8232] Sensor inicializado correctamente: Pin ADC=%d, LO+ =%d, LO- =%d, SDN=Autónomo (sin GPIO), fs=%.1f Hz\n",
                adcPin, ECG_HW_PIN_LEAD_OFF_P, ECG_HW_PIN_LEAD_OFF_N, ECG_HW_SAMPLE_RATE_HZ);
#endif
  return true;
}

void IRAM_ATTR Ad8232EcgSource::timerCallback(void* arg) {
  static_cast<Ad8232EcgSource*>(arg)->sampleIsr();
}

void Ad8232EcgSource::sampleIsr() {
  EcgSample s;

  // 1. Detección de electrodo suelto (Lead-Off Detection)
  const bool loP = digitalRead(ECG_HW_PIN_LEAD_OFF_P) == HIGH;
  const bool loN = digitalRead(ECG_HW_PIN_LEAD_OFF_N) == HIGH;
  s.leadOff = (loP || loN);
  lastLeadOff_.store(s.leadOff, std::memory_order_relaxed);

  // 2. Lectura analógica real del ADC
  const int raw = analogRead(ECG_HW_PIN_ECG_ADC);

  // 3. Detección de saturación en los extremos del rango 12-bit (0 - 4095)
  s.saturated = (raw <= 20 || raw >= 4075);
  lastSaturated_.store(s.saturated, std::memory_order_relaxed);

  // 4. Centrado a formato int16 con signo: punto medio en 2048 (1.65V)
  // Rango resultante: ~ -2048 a +2047 cuentas centradas
  s.value = static_cast<int16_t>(raw - 2048);

  // 5. Encolado no bloqueante en el buffer circular SPSC (consumidor único en loopTask)
  const size_t w = writeHead_.load(std::memory_order_relaxed);
  const size_t r = readHead_.load(std::memory_order_acquire);
  const size_t nextWrite = (w + 1) & kQueueMask;
  if (nextWrite == r) {
    // Buffer lleno: se descarta la muestra NUEVA (entrante) para preservar la continuidad
    // cronológica FIFO de las muestras ya almacenadas y evitar saltos dentro de la ventana;
    // el desbordamiento se reporta en ECG_FLAG_SOURCE_OVERFLOW vía overflowCount().
    overflowCount_.fetch_add(1, std::memory_order_relaxed);
    return;
  }

  queue_[w] = s;
  writeHead_.store(nextWrite, std::memory_order_release);
}

bool Ad8232EcgSource::read(EcgSample* out) {
  if (out == nullptr) return false;
  const size_t r = readHead_.load(std::memory_order_relaxed);
  const size_t w = writeHead_.load(std::memory_order_acquire);
  if (r == w) return false;

  *out = queue_[r];
  readHead_.store((r + 1) & kQueueMask, std::memory_order_release);
  return true;
}

}  // namespace ecg

#endif  // ARDUINO
