// ad8232_ecg_source.h - Controlador real del sensor biomédico AD8232 en ESP32.
//
// Implementa la interfaz IEcgSource utilizando el periférico ADC1 del ESP32
// y un temporizador de alta resolución por hardware (esp_timer) a 360 Hz.
// NO genera datos sintéticos ni sustituye la señal real.
#pragma once

#if defined(ARDUINO)

#include <Arduino.h>
#include <atomic>
#include <esp_timer.h>
#include "ecg_source.h"
#include "hardware_config.h"

namespace ecg {

class Ad8232EcgSource : public IEcgSource {
 public:
  Ad8232EcgSource();
  ~Ad8232EcgSource() override;

  bool begin() override;
  bool read(EcgSample* out) override;
  float sampleRateHz() const override { return ECG_HW_SAMPLE_RATE_HZ; }
  bool isSimulated() const override { return false; }

  // Diagnóstico del estado del front-end
  bool isLeadOff() const { return lastLeadOff_.load(std::memory_order_relaxed); }
  bool isSaturated() const { return lastSaturated_.load(std::memory_order_relaxed); }
  uint32_t overflowCount() const override { return overflowCount_.load(std::memory_order_relaxed); }
  bool isSensorAvailable() const { return isAvailable_; }

 private:
  static void IRAM_ATTR timerCallback(void* arg);
  void sampleIsr();

  static constexpr size_t kQueueCapacity = 512;  // Potencia de 2 para SPSC ring buffer
  static constexpr size_t kQueueMask = kQueueCapacity - 1;

  EcgSample queue_[kQueueCapacity];
  std::atomic<size_t> writeHead_{0};
  std::atomic<size_t> readHead_{0};

  esp_timer_handle_t timerHandle_ = nullptr;
  bool isAvailable_ = false;
  std::atomic<bool> lastLeadOff_{false};
  std::atomic<bool> lastSaturated_{false};
  std::atomic<uint32_t> overflowCount_{0};
};

}  // namespace ecg

#endif  // ARDUINO
