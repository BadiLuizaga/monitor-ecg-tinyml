// main_esp32.cpp - Punto de entrada del ESP32: adquisición AD8232 real y transmisión BLE.
//
// PRODUCCIÓN REAL:
// - Fuente de adquisición física AD8232 vía ADC1 (360 Hz por esp_timer).
// - Sin fuentes simuladas, sin TestPatternSource, sin PacedSource.
// - Pila BLE NimBLE con transporte QueuedBleTransport.
// - En ausencia de sensor o error ADC, informa de inmediato ECG_SENSOR_UNAVAILABLE.
#if defined(ARDUINO)

#include <Arduino.h>
#include <esp_system.h>

#include "ad8232_ecg_source.h"
#include "ble_transport.h"
#include "ecg_pipeline.h"
#include "esp32_ble_transport.h"
#include "hardware_config.h"
#include "inference.h"

namespace {

// Instancias estáticas en BSS (fuera de la pila de loopTask)
ecg::Ad8232EcgSource g_source;
ecg::Esp32BleTransport g_ble;
ecg::TflmInferenceEngine g_model;  // Motor TinyML real (TensorFlow Lite Micro INT8)
ecg::EcgPipeline g_pipeline(g_source, g_ble, g_model);
char g_deviceId[ECG_DEVICE_ID_MAX_LEN + 1];

}  // namespace

void setup() {
  Serial.begin(115200);
  delay(200);
  Serial.println();
  Serial.println("[CardioAlert] INICIALIZANDO SISTEMA REAL: ESP32 + AD8232 + BLE");

  // MAC base de fábrica (eFuse) en orden de visualización: ej. 80:F3:DA:60:3C:FC -> id "3CFC"
  uint8_t mac[6] = {};
  esp_efuse_mac_get_default(mac);
  if (!ecg::deviceIdFromMac(mac, g_deviceId, sizeof g_deviceId)) {
    Serial.println("[CardioAlert] ERROR FATAL: no se pudo derivar el id del dispositivo");
    return;
  }
  Serial.printf("[CardioAlert] MAC base %02X:%02X:%02X:%02X:%02X:%02X | ID Dispositivo: %s\n",
                mac[0], mac[1], mac[2], mac[3], mac[4], mac[5], g_deviceId);

  // Inicializa el pipeline con la fuente AD8232 real
  const bool ok = g_pipeline.begin(g_deviceId);
  Serial.printf("[CardioAlert] pipeline.begin=%s | Estado=%s | Error=%s\n",
                ok ? "OK" : "FALLO",
                ecg::stateName(g_pipeline.state()),
                ecg::errorName(g_pipeline.error()));

  if (g_pipeline.error() == ecg::ErrorCode::SENSOR_UNAVAILABLE) {
    Serial.println(
        "[CardioAlert] ATENCIÓN: Sensor AD8232 no disponible en los pines configurados. "
        "Anunciando BLE con error_code=13 (sin transmitir ECG).");
  }
}

void loop() {
  g_ble.loopService();            // Procesamiento de comandos BLE de CONTROL
  g_pipeline.poll(millis());      // Procesamiento de muestras AD8232 -> BLE
  delay(1);                       // Cede CPU a las tareas de radio BLE y al watchdog del sistema
}

#endif  // ARDUINO
