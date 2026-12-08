// hardware_config.h - Configuración FÍSICA del dispositivo CardioAlert ESP32.
//
// Configuración hardware para front-end analógico AD8232 y microcontrolador ESP32.
// AD8232 conectado a ADC1 (obligatorio en ESP32 con Bluetooth activo, ya que ADC2
// queda reservado por la radio Wi-Fi/BLE).
#pragma once

#define ECG_HW_CONFIG_CONFIRMED 1

// --- Placa -----------------------------------------------------------------
// ESP32-D0WD-V3 rev. v3.1, Flash 4 MB, sin PSRAM (confirmado en docs/integration.md §6.4).
#define ECG_HW_MODEL "ESP32-AD8232"

// --- Adquisición ------------------------------------------------------------
// Frecuencia de muestreo nominal de 360 Hz (período de 2778 µs gobernado por esp_timer).
#define ECG_HW_SAMPLE_RATE_HZ 360.0f

// Resolución efectiva del ADC de 12 bits en ESP32 (rango 0 a 4095 cuentas).
#define ECG_HW_ADC_BITS 12

// Factor de conversión cuentas -> mV:
// El front-end AD8232 entrega señal analógica con ganancia ~100 centrada en VDD/2 (~1.65V).
// Sin calibrador instrumental de precisión, 0.0f indica señal no calibrada (DEVICE_INFO enviará null).
// Procedimiento de calibración futura: inyectar pulso patrón conocido (ej. 1.0 mVpp a 1 Hz)
// mediante simulador ECG o fuente aislada galvánicamente, medir cuentas pico-a-pico en ADC1
// y asignar ECG_HW_MV_PER_COUNT = V_ref_mV / delta_cuentas_medido (nunca inventar sin medida).
#define ECG_HW_MV_PER_COUNT 0.0f

// Número de derivaciones (Lead I / Lead II bipolar con electrodo de pierna derecha RL).
#define ECG_HW_LEADS 1

// Front-end AD8232 dispone de comparadores y pines de detección de electrodo suelto (LO+, LO-).
#define ECG_HW_HAS_LEAD_OFF_DETECTION 1

// --- Pines AD8232 en ESP32 --------------------------------------------------
// IMPORTANTE: En ESP32, el ADC2 NO puede utilizarse con Bluetooth activo.
// La salida analógica del sensor DEBE conectarse exclusivamente a un pin de ADC1:
// Pines válidos de ADC1: GPIO 32, 33, 34, 35, 36 (VP), 39 (VN).
//
// Configuración de pines unificada con la referencia probada en banco (sketch_oct27a.ino):
// - ECG OUTPUT (OUT analógico): GPIO 34 (ADC1_CHANNEL_6, exclusivo de entrada analógica).
// - LEAD-OFF POSITIVO (LO+): GPIO 22 (entrada digital sin conflicto de strapping).
// - LEAD-OFF NEGATIVO (LO-): GPIO 4 (entrada digital RTC_GPIO10).
// - SHUTDOWN (SDN): CONDICIONAL. No se asigna GPIO por defecto porque en la mayoría
//   de los módulos de desarrollo opera activo mediante pull-up en PCB o puente a 3.3V.
//   Si el responsable de hardware confirma conexión a un GPIO específico, definirlo aquí.
#ifndef ECG_HW_PIN_ECG_ADC
#define ECG_HW_PIN_ECG_ADC 34
#endif

#ifndef ECG_HW_PIN_LEAD_OFF_P
#define ECG_HW_PIN_LEAD_OFF_P 22
#endif

#ifndef ECG_HW_PIN_LEAD_OFF_N
#define ECG_HW_PIN_LEAD_OFF_N 4
#endif

// SDN: Por defecto NO definido (operación autónoma o pull-up en PCB).
// Descomentar y asignar número de GPIO solo si se confirma cable físico a un pin digital:
// #define ECG_HW_PIN_SDN 23

#if ECG_HW_CONFIG_CONFIRMED
#if ECG_HW_ADC_BITS == 0
#error "ECG_HW_ADC_BITS debe definirse al confirmar el hardware"
#endif
#endif
