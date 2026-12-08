# FASE 2 — Validación de Integración CardioAlert (ESP32 + AD8232 + BLE + Flutter + TinyML)

**Rama:** `feature/app-movil-eva`  
**Fecha:** 2026-12-06  
**Alcance:** Inspección cruzada de contrato BLE, adquisición AD8232, procesamiento ECG/BPM, inferencia TinyML v1, permisos Android y persistencia local; corrección de inconsistencias detectadas en código; verificación compilada y pruebas automatizadas en PC (sin carga ni pruebas sobre hardware físico en esta sesión).

> [!IMPORTANT]
> **Alcance de validación física:** En esta sesión **no** se flasheó el ESP32, **no** se ejecutaron pruebas físicas sobre el puerto `COM3` ni el sensor AD8232 real, y **no** se probó en un teléfono Android real. Toda la evidencia reportada aquí corresponde a inspección directa de código fuente, compilación PlatformIO para ESP32, análisis estático (`flutter analyze`) y suite de pruebas Flutter con transporte/preferencias simuladas.

---

## 1. Qué se verificó en código

### 1.1 Configuración de hardware ESP32 y AD8232
- Verificado en [`device-firmware/include/hardware_config.h`](../../device-firmware/include/hardware_config.h), [`device-firmware/src/esp32/ad8232_ecg_source.cpp`](../../device-firmware/src/esp32/ad8232_ecg_source.cpp) y [`device-firmware/src/esp32/main_esp32.cpp`](../../device-firmware/src/esp32/main_esp32.cpp):
  - **Placa y puerto:** `board = esp32dev` (`ESP32-D0WD-V3 rev. v3.1`, Flash 4 MB) y `monitor_port = COM3` en [`device-firmware/platformio.ini`](../../device-firmware/platformio.ini).
  - **Pines AD8232 confirmados:**
    - Salida analógica ECG: **`GPIO 34`** (`ECG_HW_PIN_ECG_ADC = 34`, canal `ADC1_CHANNEL_6`, compatible con radio BLE activa; ADC2 se rechaza explícitamente en `Ad8232EcgSource::begin()`).
    - Lead-Off positivo (`LO+`): **`GPIO 22`** (`ECG_HW_PIN_LEAD_OFF_P = 22`).
    - Lead-Off negativo (`LO-`): **`GPIO 4`** (`ECG_HW_PIN_LEAD_OFF_N = 4`).
    - `SDN`: no asignado por defecto (`ECG_HW_PIN_SDN` comentado).
  - **Muestreo y resolución:** `ECG_HW_SAMPLE_RATE_HZ = 360.0f` gobernado por `esp_timer` periódico cada `2778 µs`, ADC de `12` bits (`0..4095`), atenuación `ADC_11db`.
  - **Escala:** `ECG_HW_MV_PER_COUNT = 0.0f` (sin calibración instrumental en mV; `DEVICE_INFO` reporta `"mv_per_count":null`).
  - **Sin datos simulados en firmware ESP32:** [`main_esp32.cpp`](../../device-firmware/src/esp32/main_esp32.cpp) instancia únicamente `Ad8232EcgSource`, `Esp32BleTransport` y `TflmInferenceEngine`. Si el sondeo inicial falla (ej. pin fuera de ADC1 o clavado en riel extremo con `LO+`/`LO-` bajos), reporta `ECG_SENSOR_UNAVAILABLE` (`error_code: 13`) anunciando por BLE sin emitir muestras ECG.

### 1.2 Coincidencia exacta de protocolo BLE v1 (Firmware ↔ Contrato JSON ↔ Flutter)
- **UUIDs GATT** coincidentes entre [`integration_config.h`](../../device-firmware/include/integration_config.h), [`protocol_config.json`](../../communication/protocol/protocol_config.json) y [`constantes_protocolo_ble.dart`](../../mobile-app/lib/nucleo/constantes/constantes_protocolo_ble.dart):
  - Servicio: `61860001-2b45-4f52-a512-0ba5fd3bf0a4`
  - `ECG_DATA` (Notify binario): `61860002-2b45-4f52-a512-0ba5fd3bf0a4`
  - `ALERT` (Notify/Indicate JSON): `61860003-2b45-4f52-a512-0ba5fd3bf0a4`
  - `STATUS` (Read/Notify JSON): `61860004-2b45-4f52-a512-0ba5fd3bf0a4`
  - `DEVICE_INFO` (Read JSON): `61860005-2b45-4f52-a512-0ba5fd3bf0a4`
  - `CONTROL` (Write JSON): `61860006-2b45-4f52-a512-0ba5fd3bf0a4`
- **Paquete binario `ECG_DATA`:** Cabecera de 10 bytes little-endian (`v=1`, `type=1`, `seq:u16`, `first_sample_index:u32`, `sample_count:u8`, `flags:u8`) seguida de `sample_count` muestras `int16` little-endian (`encodeEcgPacket` en `ble_protocol.cpp` ↔ `EcgPacketDto.fromBytes` en [`paquete_ecg_dto.dart`](../../mobile-app/lib/datos/modelos/paquete_ecg_dto.dart)).
- **Banderas (`flags`) en byte 9:** `LEAD_OFF=1`, `SOURCE_OVERFLOW=2`, `SIMULATED=4`, `SATURATED=8`.
- **MTU y límites JSON:** MTU por defecto `23`, mínimo requerido para JSON `185` bytes (`ECG_MIN_MTU_FOR_JSON`), solicitud Android `247` bytes (`requestMtu(247)` en `RepositorioBleImpl`), límite de notificación `180` bytes (`DEVICE_INFO` lectura larga hasta `512` bytes).
- **Comandos, estados y desconexión:**
  - Comandos `start_stream`, `stop_stream`, `ping`, `get_status`, `ack_alert` interpretados por `parseCommand` en `ble_protocol.cpp`.
  - Tras conectar y validar MTU >= 185, las 5 características GATT, `DEVICE_INFO` y `STATUS` inicial, `RepositorioBleImpl` se suscribe a `ECG_DATA`, `ALERT` y `STATUS` y envía `start_stream`.
  - En desconexión física inesperada, `Esp32BleTransport` re-anuncia automáticamente (`advertiseOnDisconnect(true)`) y `RepositorioBleImpl` activa watchdog ECG de `3 s` y reconexión exponencial (`1s, 2s, 4s, 8s, 16s, 30s`, máximo `10` intentos).

### 1.3 Flujo ECG real, cálculo BPM, estado de electrodos, TinyML, permisos y Registros
- **Trazado fiel sin señales simuladas en medición real:** En [`controlador_interfaz.dart`](../../mobile-app/lib/aplicacion/controladores/controlador_interfaz.dart), cada paquete `ECG_DATA` decodifica muestras `int16` reales (convertidas a `mV` solo si `deviceInfo.mvPerCount > 0`, o conservadas como cuentas ADC crudas en caso contrario). Huecos por pérdida (`seq`/`first_sample_index`) se insertan como `double.nan` sin interpolar ni inventar muestras.
- **Cálculo de BPM desde picos R válidos:** `DetectorPicosR` (`pan-tompkins` 5–15 Hz, periodo refractario `250 ms`, expiración `3 s`) procesa únicamente muestras cuando `!_isLeadOff`, validando RR fisiológicos (`30..240 BPM`) y promediando últimos intervalos válidos. En firmware, `EcgPipeline` también calcula BPM y clase heurística de ritmo sobre picos R detectados en el rango `30..200 BPM`.
- **Modelo TinyML v1:** [`model_config.h`](../../device-firmware/include/generated/model_config.h) confirma modelo INT8 de `252` muestras a `360.0 Hz`, 4 clases (`N`, `S`, `V`, `F`), sin entrada RR adicional. La inferencia se notifica en `STATUS` (`beat_class`, `confidence` a `>= 1 Hz` cuando hay latido clasificado) y `ALERT` (`arrhythmia_suspected` para clase `V` con confianza `>= 0.80`).
- **Distinción de estados reales vs error/no disponibilidad:** `clasificacionTinyMlTexto` diferencia `Esperando muestras`, `Analizando señal...`, `Sin latidos recientes` (`> 5 s`), `Sin clasificación emitida`, `Sin clasificación (electrodo suelto)`, `Sin señal (sensor AD8232 no disponible)` (`error_code 13`), `MODEL_NOT_LOADED` (`30`) e `INFERENCE_FAILED` (`31`).
- **Permisos Android BLE:** [`AndroidManifest.xml`](../../mobile-app/android/app/src/main/AndroidManifest.xml) declara `BLUETOOTH_SCAN` (`neverForLocation`) + `BLUETOOTH_CONNECT` para Android 12+ (API 31+) y `BLUETOOTH`, `BLUETOOTH_ADMIN`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION` acotados con `android:maxSdkVersion="30"` para Android <= 11.
- **Persistencia y recuperación en Registros:** `RepositorioMedicionesImpl` guarda/lee historial JSON en `SharedPreferences` (`cardioalert_mediciones_guardadas_v1`) y `PantallaRegistros` filtra por categoría/búsqueda abriendo `PantallaDetalleRegistro` con exportación `.csv` en almacenamiento de documentos de la app.

---

## 2. Qué se corrigió (Fase 1 + Fase 2)

1. **`cmd_ack` enviado por `STATUS` no se interpretaba en Flutter** — [`controlador_interfaz.dart`](../../mobile-app/lib/aplicacion/controladores/controlador_interfaz.dart):
   - El ESP32 envía acuses `{"type":"cmd_ack",...}` por la característica `STATUS`, pero `_subEstadoJson` llamaba directamente a `StatusDto.fromJson()`, lanzando `MalformedPacketException` en cada comando (`start_stream`, `stop_stream`, `ack_alert`, etc.).
   - Se enrutó `map['type'] == 'cmd_ack'` hacia `CommandAckDto.fromJson(map)`, procesando fallos (`error_code: 13` `SENSOR_UNAVAILABLE` y `42` `MTU_TOO_SMALL`) sin corromper `_deviceStatus` ni generar errores falsos de JSON.
2. **Métricas y clasificador ante `LEAD_OFF` y `SENSOR_UNAVAILABLE`** — [`controlador_interfaz.dart`](../../mobile-app/lib/aplicacion/controladores/controlador_interfaz.dart):
   - Al activarse `LEAD_OFF` o `SENSOR_UNAVAILABLE`, `claseRitmo` podía conservar el último `rhythmClass` de `STATUS`, y `ritmoCardiacoBpm` / `intervaloRrMs` no bloqueaban el `bpm` previo ante `SENSOR_UNAVAILABLE`. Además, el detector R-peak mantenía estado IIR previo al desprender electrodos.
   - Se protegió `ritmoCardiacoBpm`, `intervaloRrMs` y `claseRitmo` frente a `_isLeadOff` y `_sensorNoDisponible`; y en transición a electrodo suelto / sensor no disponible se reinicia `_detectorPicos.reiniciar()` y se limpian `_ultimaClaseTinyMl` / `_ultimaConfianzaTinyMl`.
3. **Detección de API Android para permisos BLE en tiempo de ejecución** — [`servicio_permisos_ble.dart`](../../mobile-app/lib/datos/servicios/servicio_permisos_ble.dart):
   - `Platform.operatingSystemVersion` en Android real devuelve la cadena del kernel Linux (sin `"API 33"` ni `"Android 12"`), lo que hacía asumir siempre API 33 e impedía solicitar ubicación en teléfonos Android <= 11 si el kernel no incluía la etiqueta.
   - Se añadió `ServicioPermisosBle.detectarApiAndroid(...)` reconociendo etiquetas `android12`/`android-13` y kernels `3.x`/`4.x` (`<= 30`), manteniendo API `33` para cadenas desconocidas modernas.
4. **Alineación del código `SENSOR_UNAVAILABLE = 13` en el contrato** — [`protocol_config.json`](../../communication/protocol/protocol_config.json) y [`message_schema.json`](../../communication/protocol/message_schema.json):
   - Se agregó `"SENSOR_UNAVAILABLE": 13` a `error_codes` y al enum de `message_schema.json`, alineándolos con `ble_protocol.h` y `constantes_protocolo_ble.dart`.
5. **Correcciones de Fase 1 consolidadas en esta rama:**
   - Limpieza de telemetría de sesión (`resetBeatTelemetry()`) al desconectarse por BLE y al recibir `stop_stream`, más ampliación de buffer en `formatUnit` / `buildStatusJson` ([`ble_protocol.cpp`](../../device-firmware/src/ble_protocol.cpp), [`ecg_pipeline.cpp`](../../device-firmware/src/ecg_pipeline.cpp), [`ecg_pipeline.h`](../../device-firmware/include/ecg_pipeline.h)).
   - Guardas contra escaneo/conexión BLE concurrente duplicada ([`repositorio_ble_impl.dart`](../../mobile-app/lib/datos/repositorios/repositorio_ble_impl.dart)).
   - Retorno real `false` si falla `SharedPreferences` en [`repositorio_mediciones_impl.dart`](../../mobile-app/lib/datos/repositorios/repositorio_mediciones_impl.dart).
   - Congelado de trazado y BPM en Pausa ([`pantalla_monitor_ecg.dart`](../../mobile-app/lib/presentacion/pantallas/pantalla_monitor_ecg.dart)), búsqueda/menú funcional en [`pantalla_registros.dart`](../../mobile-app/lib/presentacion/pantallas/pantalla_registros.dart), escritura real de `.csv` en [`pantalla_detalle_registro.dart`](../../mobile-app/lib/presentacion/pantallas/pantalla_detalle_registro.dart) y navegación hacia [`pantalla_alertas.dart`](../../mobile-app/lib/presentacion/pantallas/pantalla_alertas.dart) desde [`pantalla_ajustes.dart`](../../mobile-app/lib/presentacion/pantallas/pantalla_ajustes.dart).

---

## 3. Pruebas ejecutadas

| Verificación | Alcance / Entorno | Resultado observado |
|---|---|---|
| `flutter analyze` (en `mobile-app/`) | Análisis estático completo de código y tests Dart/Flutter | **`No issues found! (ran in 1.8s)`** (0 errores/warnings) |
| `flutter test` (en `mobile-app/`) | 90 pruebas unitarias y de widgets con `ClienteBleSimulado`, `SharedPreferences` simulado y `MockWebViewPlatform` (incluye nuevas pruebas de `cmd_ack`, `FLAG_LEAD_OFF`, `SENSOR_UNAVAILABLE`, `detectarApiAndroid`, concurrencia BLE, fallo de disco y navegación/buscador) | **`00:03 +90: All tests passed!`** |
| `C:\CardioAlert\tools\platformio-venv\Scripts\pio.exe run -d device-firmware -e cardioalert` | Compilación completa del firmware ESP32 + NimBLE 2.1.0 + ESP_TF 2.1.2 | **`[SUCCESS]`** — RAM **`20.4%` (`66 980 / 327 680 bytes`)**, Flash **`53.8%` (`705 341 / 1 310 720 bytes`)** |

---

## 4. Pruebas que siguen pendientes

1. **Validación en hardware físico ESP32 + AD8232 (`COM3`):**
   - Arranque real por Serial (`115200`), verificación del sondeo inicial AD8232 (GPIO 34 / LO+ GPIO 22 / LO- GPIO 4) sin falso `error_code=13` ni desbordamientos del `esp_timer` a `360 Hz`.
2. **Validación física BLE extremo a extremo ESP32 ↔ Teléfono Android:**
   - Escaneo y descubrimiento de `ECG-TINYML-<MAC4>` en Android real (tanto Android 12+ como Android <= 11 si aplica).
   - Negociación real de MTU (`>= 185`, ideal `247`), latencia y tasa de pérdida en `ECG_DATA`, reconexión automática tras alejar/apagar el ESP32 y verificación de `cmd_ack` en aire.
   - Comprobación en persona/simulador analógico físico de transición limpia entre electrodos conectados, `LEAD_OFF` físico (retiro de electrodo) y reconexión.
   - Verificación en dispositivo físico de generación/escritura de archivos `.csv` desde `PantallaDetalleRegistro` y compilación de APK (`flutter build apk --release`).
3. **Pruebas host C++ y Python en PC:**
   - `device-firmware/test/host/test_host.cpp` y `test_tflm.cpp`: requieren compilador C++ nativo de host (`g++`/`clang++`/`cl.exe`) y generación de `test_vectors.h` (no disponibles en esta máquina).
   - `pytest` en `ai-model/tests`, `communication/tests` y `desktop-app/tests`: requieren instalar `pytest`, `scipy`, `wfdb` y `tensorflow` en Python.

---

## 5. Comandos exactos para cargar firmware y ejecutar la aplicación

> Ejecutar desde la raíz del repositorio `c:\CardioAlert\monitor-ecg-tinyml`:

### A. Compilar y cargar firmware al ESP32 (`COM3`)
1. **Compilar sin cargar:**
   ```powershell
   C:\CardioAlert\tools\platformio-venv\Scripts\pio.exe run -d device-firmware -e cardioalert
   ```
2. **Cargar firmware al ESP32 conectado en `COM3`:**
   ```powershell
   C:\CardioAlert\tools\platformio-venv\Scripts\pio.exe run -d device-firmware -e cardioalert -t upload --upload-port COM3
   ```
3. **Abrir monitor serie a 115200 baudios:**
   ```powershell
   C:\CardioAlert\tools\platformio-venv\Scripts\pio.exe device monitor -d device-firmware -p COM3 -b 115200
   ```

### B. Ejecutar aplicación Flutter en teléfono Android conectado por USB (ADB)
1. **Verificar teléfono Android detectado:**
   ```powershell
   flutter devices
   ```
2. **Ejecutar en modo depuración sobre dispositivo Android real:**
   ```powershell
   cd mobile-app
   flutter run
   ```
3. **O compilar APK release para instalación manual:**
   ```powershell
   cd mobile-app
   flutter build apk --release
   ```
   *(El APK generado queda en `mobile-app/build/app/outputs/flutter-apk/app-release.apk`).*

---

## 6. Procedimiento seguro para verificar comunicación BLE y adquisición ECG física

1. **Verificación previa de cableado (sin alimentación USB):**
   - Confirmar alimentación de **AD8232 a 3.3 V** (no usar 5 V hacia pines ADC del ESP32) y **GND común**.
   - Confirmar pines contra `hardware_config.h`: `OUT -> GPIO 34`, `LO+ -> GPIO 22`, `LO- -> GPIO 4`.
   - Usar únicamente electrodos pasivos homologados y dispositivo alimentado de forma segura (puerto USB aislado o powerbank; **nunca** conectar electrodos humanos a fuentes de red no aisladas).
2. **Validación de arranque Serial (`115200` baud):**
   - Conectar ESP32 y abrir el monitor serie (`COM3`).
   - Confirmar mensajes esperados:
     - `[CardioAlert] INICIALIZANDO SISTEMA REAL: ESP32 + AD8232 + BLE`
     - `[AD8232] Sondeo ADC (16 muestras): ... LO+=... LO-=...`
     - `[CardioAlert] pipeline.begin=OK | Estado=advertising | Error=OK` (o `LEAD_OFF` si aún no hay electrodos adheridos).
   - Verificar que **no** aparezca `ERROR: Pin ADC34 clavado en riel extremo` ni `error_code=13`.
3. **Validación de escaneo, conexión y MTU en Android:**
   - Activar Bluetooth en el teléfono y abrir CardioAlert -> `Conexión Bluetooth (BLE)`.
   - Conceder permisos de *"Dispositivos cercanos"* (Android 12+) o *"Ubicación"* (Android <= 11).
   - Seleccionar el dispositivo `ECG-TINYML-<MAC4>` y comprobar transición a `Conectado`.
   - Verificar en `Ajustes -> Acerca de` los metadatos reales leídos desde `DEVICE_INFO`: modelo `ESP32-AD8232`, `360.0 Hz`, `12 bits`.
4. **Validación de `LEAD_OFF` y adquisición ECG:**
   - **Paso A (sin electrodos conectados):** Iniciar monitoreo en `Monitor ECG`. Confirmar que la app muestra aviso de electrodo desconectado, **`BPM = --`**, **`Ritmo (reglas): No clasificado`** y **`Clasificación (TinyML): Sin clasificación (electrodo suelto)`**.
   - **Paso B (con señal ECG real o simulador eléctrico de paciente):** Confirmar desaparición de la alerta `LEAD_OFF`, trazado estable en pantalla, estabilización de `BPM` tras ~2 s iniciales y actualización de `Clasificación (TinyML)` (`Normal (N)` / `Posible latido ventricular (V)` / `Latido atípico (S/F)`) junto con porcentaje de confianza.
   - **Paso C (pérdida de sensor simulada en banco):** Desconectar alimentación/pin ADC en ausencia de LO activo si se desea validar recuperación ante `error_code=13`, comprobando que BLE continúe anunciando y la app muestre el aviso AD8232 sin trazar ruido como latido.
5. **Validación de Pausa, Persistencia y Exportación CSV:**
   - Probar el botón **Pausa** verificando que el trazado y BPM queden congelados visualmente sin errores al reanudar.
   - Presionar **Guardar**, verificar aparición en la pestaña **Registros**, probar el buscador superior y los filtros (`Todos`, `Normales`, `Arritmias`), abrir el detalle y pulsar **Exportar archivo CSV** comprobando la creación de `cardioalert_<id>.csv`.
6. **Validación de desconexión y reconexión:**
   - Apagar o alejar el ESP32 durante streaming activo, observar estado de reconexión automática en la app y confirmar restablecimiento al encenderlo nuevamente sin valores de BPM/clase obsoletos de la sesión anterior.
