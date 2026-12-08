# INFORME DE CORRECCIÓN FINAL — CARDIOALERT ESP32 + FLUTTER + TINYML

**Repositorio:** `C:/CardioAlert/monitor-ecg-tinyml`  
**Rama:** `feature/app-movil-eva`  
**Fecha:** 2026-12-07  
**Alcance:** Correcciones integrales en adquisición/empaquetamiento BLE (ESP32), procesamiento visual causal incremental, sincronización temporal (*Jitter Buffer*), renderizado 60 FPS a `25 mm/s` nominales, estabilidad vertical, expiración de telemetría clínica y validación automatizada en PC.

> **Advertencia de seguridad y alcance:** CardioAlert es un prototipo académico experimental. No constituye dispositivo médico ni herramienta diagnóstica. No se debe conectar ningún electrodo a una persona mientras el ESP32 esté conectado por USB a una computadora o a una fuente sin aislamiento galvánico médico certificado.

---

## 1. Diagnóstico inicial

Al comparar el monitor ECG implementado con la referencia clínica deseada (`25 mm/s`, cuadrícula proporcional, trazo verde continuo, línea base estable y complejos P-QRS-T definidos), la auditoría técnica previa sobre el código fuente real reveló:

1. **Empaquetamiento BLE en ráfagas grandes:** Aunque el ADC del ESP32 (`Ad8232EcgSource`) adquiere a `~359.97 Hz` (`2778 µs`), con MTU negociado de `247 bytes` (`Esp32BleTransport`), `EcgPacketizer` acumulaba `117` muestras por paquete (`325 ms` de latencia entre notificaciones, solo `~3 paquetes/s`).
2. **Desacople visual roto (`maxLag < tamaño de paquete`):** `PantallaMonitorEcg` fijaba `maxLag = 72` muestras (`200 ms`). Al llegar ráfagas reales de `117` muestras (`117 > 72`), el *Ticker* resincronizaba de golpe cada `325 ms`, produciendo tirones horizontales visibles seguidos de pausas.
3. **Filtrado visual sin memoria recalculado en `paint()`:** `ProcesadorVisualEcg.prepararVentana()` ejecutaba 4 biquads IIR bidireccionales sobre toda la ventana móvil en cada frame dentro de `CustomPainter.paint()`, provocando "bombeo" vertical de línea base al entrar/salir picos QRS por los bordes y consumo elevado de CPU/GC.
4. **Refresco acoplado a `setState()` a 60 FPS:** `_onTickSuave()` reconstruía todo el árbol de widgets de `PantallaMonitorEcg` a 60 Hz.
5. **Autoescalado vertical instantáneo y ventana inicial comprimida:** La gráfica iniciaba en `6 s` con cajas no cuadradas y autoescalado basado en `absMax` instantáneo de la ventana (causando efecto acordeón y amplificando ruido basal cuando no había latidos).
6. **Ausencia de calibración física en mV:** `ECG_HW_MV_PER_COUNT = 0.0f` (`DEVICE_INFO.mv_per_count = null`); por honestidad técnica no debe mostrarse `1 mV` ficticio.

---

## 2. Causas raíz

| Problema observado | Capa responsable | Causa raíz en implementación |
|---|---|---|
| Trazo avanza mediante saltos cada ~0.3 s | BLE + Renderizado | `maxSamplesPerPacket(247) = 117` (`325 ms`/paquete) en `ble_protocol.cpp` + `maxLag = 72 < 117` en `pantalla_monitor_ecg.dart`. |
| Un paquete perdido borra un latido entero | BLE | Cada notificación transportaba `0.325 s` de ECG; perder 1 paquete insertaba `117 NaN` consecutivos. |
| Bombeo vertical de la línea base | Procesamiento visual | `_centrarMedia` + `_aplicarBiquadFaseCero` recalculados *stateless* en cada desplazamiento de ventana dentro de `paint()`. |
| Efecto acordeón y ruido basal amplificado | Renderizado (`Y`) | `factorEscalaY` usaba `absMax` instantáneo sin envolvente suavizada ni piso mínimo anti-ruido suficiente. |
| Trazo sobrecargado en `6–10 s` | Renderizado (`X/Y`) | 2160–3600 muestras apiladas punto a punto dentro de las mismas columnas lógicas sin decimación Min-Max. |
| Reconstrucción completa de UI a 60 FPS | Flutter UI | `_onTickSuave` llamaba `setState()` global en lugar de notificar aisladamente a `CustomPainter(repaint:)`. |
| Encuadre comprimido vs referencia | UI / Escala | Monitor arrancaba en `6 s` en vez de `25 mm/s` (`~2.3–2.5 s` en pantalla móvil). |

---

## 3. Archivos modificados en la solución integral

### Firmware ESP32 (`device-firmware/`)
- [integration_config.h](file:///c:/CardioAlert/monitor-ecg-tinyml/device-firmware/include/integration_config.h): límites `ECG_MAX_NOTIFY_SAMPLES = 18u`, `ECG_NOTIFY_MAX_INTERVAL_MS = 50u` y `ECG_TELEMETRY_STALE_MS = 4000u`.
- [hardware_config.h](file:///c:/CardioAlert/monitor-ecg-tinyml/device-firmware/include/hardware_config.h): conserva `ECG_HW_MV_PER_COUNT 0.0f` y documenta el procedimiento seguro de calibración instrumental aislada.
- [ble_protocol.h](file:///c:/CardioAlert/monitor-ecg-tinyml/device-firmware/include/ble_protocol.h) y [ble_protocol.cpp](file:///c:/CardioAlert/monitor-ecg-tinyml/device-firmware/src/ble_protocol.cpp): tope de `18` muestras en `EcgPacketizer::setMtu()` manteniendo `maxSamplesPerPacket(247) == 117`, y getters `pendingCount()` / `capacity()`.
- [ecg_pipeline.h](file:///c:/CardioAlert/monitor-ecg-tinyml/device-firmware/include/ecg_pipeline.h) y [ecg_pipeline.cpp](file:///c:/CardioAlert/monitor-ecg-tinyml/device-firmware/src/ecg_pipeline.cpp): vaciado periódico acotado a `ECG_NOTIFY_MAX_INTERVAL_MS` (`50 ms`), vaciado al detener stream (`stop_stream`), compensación de `sampleIndex_` ante overflows, caducidad de telemetría tras `4000 ms`, exclusión de ventanas planas/saturadas para TinyML y evaluación INT8 verificada.
- [signal_processing.h](file:///c:/CardioAlert/monitor-ecg-tinyml/device-firmware/include/signal_processing.h), [signal_processing.cpp](file:///c:/CardioAlert/monitor-ecg-tinyml/device-firmware/src/signal_processing.cpp) e [inference_tflm.cpp](file:///c:/CardioAlert/monitor-ecg-tinyml/device-firmware/src/inference_tflm.cpp): `hasMinimumSignalSpan(...)` e `interpretQuantizedClassification(...)` (validación Softmax vs logits INT8 sin alterar coeficientes).
- [test_host.cpp](file:///c:/CardioAlert/monitor-ecg-tinyml/device-firmware/test/host/test_host.cpp): añadidas `testStaleTelemetryAndQuantizationGuard()` y `testBoundedBlePacketBurstAndPeriodicFlush()`.

### Aplicación Móvil Flutter (`mobile-app/`)
- [procesador_visual_ecg.dart](file:///c:/CardioAlert/monitor-ecg-tinyml/mobile-app/lib/dominio/procesamiento/procesador_visual_ecg.dart): clase `ProcesadorVisualIncrementalEcg` (filtrado IIR causal con estado persistente ejecutado una vez por muestra nueva, `FrecuenciaNotchRed` selectivo, inicialización DC exacta sin escalón y reinicio limpio ante `NaN`) y `desenrollarVentanaPreasignada(...)` de cero asignaciones.
- [controlador_interfaz.dart](file:///c:/CardioAlert/monitor-ecg-tinyml/mobile-app/lib/aplicacion/controladores/controlador_interfaz.dart): doble buffer circular (`_bleEcgBuffer` crudo + `_bleEcgVisualBuffer` visual), métricas `paquetesDescartados` y `muestrasDescartadas`, `repintadoLienzoNotifier`, continuidad ante reconexión BLE sin descartar `seq = 0`, expiración BPM/RR/TinyML y trazabilidad de mediciones guardadas.
- [componente_lienzo_trazado_ecg.dart](file:///c:/CardioAlert/monitor-ecg-tinyml/mobile-app/lib/presentacion/componentes/componente_lienzo_trazado_ecg.dart): `EstadoEscalaVerticalEcg` (ataque rápido / decaimiento lento + piso anti-ruido basal), `PintorLienzoEcg` con `repaintListenable` aislado, decimación visual Min-Max por columna (`construirPathEcg`), cuadrícula proporcional (`0.04 s` / `0.20 s`) y etiqueta honesta de velocidad nominal y cuentas ADC sin calibrar mV.
- [pantalla_monitor_ecg.dart](file:///c:/CardioAlert/monitor-ecg-tinyml/mobile-app/lib/presentacion/pantallas/pantalla_monitor_ecg.dart): arranque por defecto a `25 mm/s` nominal (`~2.3–2.5 s` en pantalla móvil) con selector compacto (`25 mm/s`, `6 s`, `8 s`, `10 s`, ganancia `Auto Y` / fija) y **Jitter Buffer temporal** (`150 ms` colchón objetivo, `600 ms` máx., control proporcional de velocidad $\pm 8\text{--}12\,\%$ sin `setState()` global a 60 FPS).
- [detector_picos_r.dart](file:///c:/CardioAlert/monitor-ecg-tinyml/mobile-app/lib/dominio/procesamiento/detector_picos_r.dart), [medicion_guardada.dart](file:///c:/CardioAlert/monitor-ecg-tinyml/mobile-app/lib/dominio/entidades/medicion_guardada.dart), [pantalla_detalle_registro.dart](file:///c:/CardioAlert/monitor-ecg-tinyml/mobile-app/lib/presentacion/pantallas/pantalla_detalle_registro.dart) y [pantalla_registros.dart](file:///c:/CardioAlert/monitor-ecg-tinyml/mobile-app/lib/presentacion/pantallas/pantalla_registros.dart): mediana RR robusta, fragmento vs duración total, `offset` temporal en CSV y compatibilidad JSON histórico.
- Pruebas: [procesador_visual_ecg_test.dart](file:///c:/CardioAlert/monitor-ecg-tinyml/mobile-app/test/unitarias/procesador_visual_ecg_test.dart), [detector_picos_y_persistencia_test.dart](file:///c:/CardioAlert/monitor-ecg-tinyml/mobile-app/test/unitarias/detector_picos_y_persistencia_test.dart) y [monitor_ecg_redisenado_test.dart](file:///c:/CardioAlert/monitor-ecg-tinyml/mobile-app/test/presentacion/monitor_ecg_redisenado_test.dart).

---

## 4. Correcciones implementadas y análisis de filtros

### Empaquetamiento y adquisición (360 Hz reales preservados)
- `Ad8232EcgSource` conserva su temporizador hardware periódico cada `2778 µs` (`~360 Hz`), sin submuestreo ni relleno artificial.
- Al negociar `MTU = 247`, `EcgPacketizer::setMtu()` fija `capacity_ = ECG_MAX_NOTIFY_SAMPLES (18)`, reduciendo el intervalo nominal entre notificaciones de `325 ms` a `50 ms` (`~20 paquetes/s`, `46 bytes` por paquete: `10` de cabecera + `36` de carga). Si llegan muestras intermedias a ritmo menor o se detiene la captura, `EcgPipeline::poll()` vacía paquetes parciales a los `>= 50 ms` y `STOP_STREAM` vacía el remanente al instante.

### Respuesta de la cadena de filtros visuales (`ProcesadorVisualIncrementalEcg`)
A `fs = 360 Hz`, cada muestra entrante pasa **una sola vez** por biquads Forma Directa I:
1. **Pasa-altos Butterworth 0.5 Hz ($Q = 0.7071$):** Elimina offset DC (~2048 cuentas) y deriva respiratoria ($< 0.5\,\text{Hz}$). En banda QRS ($5\text{--}25\,\text{Hz}$) introduce retardo de grupo $< 15\,\text{ms}$ y atenuación de amplitud $< 1\,\%$. Inicialización estacionaria en DC ($x_1 = x_2 = x_0$, $y_1 = y_2 = 0$) suprime el escalón de arranque y tras `NaN`.
2. **Notch IIR selectivo ($Q = 8.0$, ancho de banda $\approx f_0/Q \approx 7.5\,\text{Hz}$):** Aplicado selectivamente según `FrecuenciaNotchRed` (`solo60Hz` por defecto en red de 60 Hz; configurable a `solo50Hz`, `ambas50Y60Hz` o `ninguno`). El $Q$ alto evita recortar inútilmente componentes adyacentes del QRS y onda T cuando solo existe red de 60 Hz.
3. **Pasa-bajos Butterworth 40 Hz ($Q = 0.7071$):** Atenúa ruido muscular (EMG) y cuantización HF $> 40\,\text{Hz}$ (a 50 Hz cae a $\approx 0.539\times$, a 90 Hz a $< 0.20\times$), manteniendo $> 85\,\%$ de la amplitud del QRS con retardo casi lineal de $\approx 5\text{--}7\,\text{ms}$.
- **Separación estricta:** El buffer crudo (`_bleEcgBuffer`), el detector Pan-Tompkins (`DetectorPicosR`), TinyML y la exportación CSV continúan consumiendo exclusivamente muestras crudas sin filtrar.

### Calibración física vs nominal
- Mientras `ECG_HW_MV_PER_COUNT == 0.0f`, la etiqueta de amplitud permanece como `Cuentas ADC (sin calibrar mV)` (nunca `1 mV`).
- En modo `25 mm/s`, las divisiones temporales (`0.04 s` menor, `0.20 s` mayor) usan la densidad lógica estándar de Flutter (`kDpPorMilimetro = 160 / 25.4 dp/mm`). Dado que Android puede reportar `devicePixelRatio` sin garantizar calibración física submilimétrica idéntica en todos los paneles LCD/OLED de terceros, la interfaz identifica explícitamente la velocidad como **`25 mm/s (nominal 0.04 s / 0.20 s)`**.

---

## 5. Arquitectura final de adquisición, BLE y renderizado

```
[AD8232 + ADC1 GPIO34] --(360 Hz / 2778 us)--> [SPSC Ring 512]
        |
        +--> [EcgPipeline::processSample()]
               |--(cada 18 muestras / <=50 ms)--> [NimBLE ECG_DATA notify, 46 B @ ~20 Hz]
               |--(Biquad + RPeakDetector + TFLM INT8)--> [STATUS >=1 Hz / ALERT V>=0.80]
                                                               |
                                                               v BLE GATT
[FlutterBluePlus] --> [RepositorioBleImpl (Watchdog 3s + Reconexión backoff)]
        |
        v
[ControladorInterfaz]
   |-- valida seq / firstSampleIndex, contabiliza recibidas / perdidas / descartadas
   |-- en reconexión: inserta NaN + reinicia expectativa seq sin perder sesión
   |-- Buffer Crudo (3600) ----------> [DetectorPicosR] + [Persistencia / CSV]
   |-- ProcesadorVisualIncremental --> Buffer Visual (3600)
                                              |
[PantallaMonitorEcg]                          v
   |-- Ticker 60 FPS -> Jitter Buffer (150 ms colchón, ±8-12% control proporcional)
   |-- ValueNotifier -> repaint directo sobre [PintorLienzoEcg] (sin setState global)
   |-- [EstadoEscalaVerticalEcg] (ataque rápido / decaimiento lento) + Decimación Min-Max
```

---

## 6. Resultados de compilación

1. **Firmware ESP32 (PlatformIO):**
   - Comando: `C:\CardioAlert\tools\platformio-venv\Scripts\pio.exe run -d device-firmware -e cardioalert`
   - Resultado: **`SUCCESS` en `29.44 s`**
   - Uso de memoria real:
     - **RAM:** `20.4%` (`66996 bytes` de `327680 bytes`)
     - **Flash:** `54.0%` (`707645 bytes` de `1310720 bytes`)
2. **Aplicación Android Release (Flutter):**
   - Comando: `flutter build apk --release` (en `mobile-app/`)
   - Resultado: **`SUCCESS` en `45.8 s`**
   - Artefacto generado: `mobile-app\build\app\outputs\flutter-apk\app-release.apk` (`59.7 MB`)

---

## 7. Resultados de pruebas automatizadas

| Suite | Comando ejecutado | Resultado | Cobertura / Alcance |
|---|---|---|---|
| **Análisis estático Dart** | `flutter analyze` (en `mobile-app/`) | **Aprobado (`No issues found!` en `1.7 s`)** | Reglas estrictas `analysis_options.yaml` sobre todo `lib/` y `test/`. |
| **Pruebas unitarias, integración y widget Flutter** | `flutter test` (en `mobile-app/`) | **Aprobado (`+106: All tests passed!` en `00:05`)** | Decodificación binaria, filtro de dispositivos, reconexión BLE (10 escenarios), caducidad BPM/TinyML, mediana RR, estrés de ráfagas de `18` muestras + descartados, `ProcesadorVisualIncrementalEcg`, `EstadoEscalaVerticalEcg`, decimación Min-Max, flujo UI completo `Monitor ECG` (`25 mm/s`, `6 s`, `±500`, `LEAD_OFF`, `Pausa/Reanudar/Detener`), trazabilidad CSV `80 s / 3600 muestras` y compatibilidad JSON histórico. |
| **Pruebas host C++** | *(Pendiente en Windows)* | **No ejecutado en esta máquina** | `test_host.cpp` y `test_tflm.cpp` requieren compilador `g++`/`clang++` y generación de `test_vectors.h` / `vectors/` (ausentes en este entorno Windows). |
| **Pruebas de contrato Python** | `python -m pytest communication/tests/test_protocol.py` | **No ejecutado** | `platformio-venv` no tiene instalado el módulo `pytest`. |

---

## 8. Métricas de rendimiento y operación medidas / derivadas

- **Latencia de paquete BLE (MTU 247):** reducida de `325 ms` (`117 muestras @ 3 pkt/s`) a **`50 ms` (`18 muestras @ ~20 pkt/s`, `46 B/paquete`)** — mejora de **6.5x** en granularidad de llegada.
- **Colchón temporal (*Jitter Buffer*):** `150 ms` objetivo (`54` muestras = `3` paquetes BLE), tolerancia hasta `600 ms` (`216` muestras) antes de resincronización por desborde.
- **Carga de filtrado en `paint()`:** de 8 pasadas IIR bidireccionales + ~10 listas por frame a **0 filtrados IIR y reutilización de `Float64List` + `Path.reset()`** durante streaming causal.
- **Reconstrucción de widgets por Ticker 60 FPS:** reducida de reconstrucción completa del árbol por `setState()` a **0 `setState()` por cuadro de trazado** (repintado directo vía `ValueNotifier` dentro de `RepaintBoundary`).

---

## 9. Evidencias de validación en PC

- **Captura de pantalla generada en ejecución real de widget test (`Monitor ECG` activo a `25 mm/s` con señal sintética de prueba a 360 Hz):**  
  `monitor_ecg_redisenado_activo.png` (muestra cuadrícula uniforme `0.04 s / 0.20 s`, 3 complejos P-QRS-T definidos, línea base estable, etiqueta honesta `25 mm/s (nominal 0.04 s / 0.20 s) • 360 Hz • Cuentas ADC (sin calibrar mV)`, tarjetas BPM/RR/Ritmo, Electrodos y TinyML operativas).
- **Salidas verificadas en sesión:** compilación `pio run` exitosa (`29.44 s`), `flutter analyze` limpio (`1.7 s`), `flutter test` (`+106 All tests passed!`) y `flutter build apk --release` (`59.7 MB`).

---

## 10. Limitaciones pendientes

1. **Sin calibración física en milivoltios (`ECG_HW_MV_PER_COUNT = 0.0f`):** El sistema reporta honestamente cuentas ADC relativas. No debe mostrarse `1 mV` hasta calibrar físicamente el front-end AD8232.
2. **Pruebas host C++ y Python `pytest` no ejecutadas en Windows:** Requieren ejecutarse en Linux/WSL o entorno con `g++` + `pytest` + vectores generados.
3. **Validación física en hardware real pendiente:** Ni el firmware compilado en esta fase ni el APK Release recién generado han sido cargados todavía al ESP32 y teléfono Android físicos.

---

## 11. Instrucciones para instalar firmware y APK (y calibración mV futura)

### Instalar firmware en el ESP32
Con el ESP32 conectado por USB (verificando puerto COM disponible):
```powershell
C:\CardioAlert\tools\platformio-venv\Scripts\pio.exe run -d device-firmware -e cardioalert -t upload
```
Para inspeccionar el arranque por monitor serie (`115200 baud`):
```powershell
C:\CardioAlert\tools\platformio-venv\Scripts\pio.exe device monitor -d device-firmware -b 115200
```

### Instalar APK Release en teléfono Android
Con depuración USB habilitada (`adb devices`):
```powershell
adb install -r mobile-app\build\app\outputs\flutter-apk\app-release.apk
```

### Procedimiento seguro para futura calibración en mV
1. Desconectar el ESP32 de cualquier PC conectado a la red eléctrica; alimentar ESP32 + AD8232 exclusivamente mediante **batería aislada** (sin cable USB a corriente de red).
2. Conectar las entradas del AD8232 únicamente a un **simulador de paciente ECG o generador de señal biomédica de precisión aislado** (ej. pulso patrón `1.00 mVpp` a `1 Hz`).
3. Medir la excursión promedio pico-a-pico en cuentas ADC crudas ($\Delta \text{cuentas}$) y calcular $\text{mv\_per\_count} = V_{\text{ref,mV}} / \Delta \text{cuentas}$.
4. Asignar dicho valor en `device-firmware/include/hardware_config.h` (`ECG_HW_MV_PER_COUNT`), recompilar y verificar que `DEVICE_INFO` y la app reflejen `mV calibrado` coincidente con el simulador.

---

## 12. Lista de pruebas físicas pendientes (integración en banco real)

Marcar cada una únicamente tras ejecutarla en hardware real (usando **exclusivamente** fuente/batería aislada o simulador de banco, nunca persona conectada a USB de red):

- [ ] **Alimentación independiente aislada:** ESP32 + AD8232 operando con batería dedicada; confirmar lectura estable ADC1 (GPIO 34) sin ruido de fuente USB.
- [ ] **Conexión BLE:** Emparejamiento Android $\leftrightarrow$ `ECG-TINYML-XXXX`, MTU negociado `247 B` y lectura correcta de `DEVICE_INFO` (`360 Hz`, `mv_per_count: null`).
- [ ] **Recepción de muestras reales:** Verificar ~20 notificaciones BLE/s (~18 muestras/paquete, sin `BLE_TX_QUEUE_FULL` ni pérdida sostenida).
- [ ] **Visualización continua a `25 mm/s` y `6/8/10 s`:** Confirmar desplazamiento horizontal uniforme sin saltos, línea base estable sin bombeo y ausencia de efecto acordeón vertical.
- [ ] **Reconexión automática BLE:** Apagar/alejar brevemente el ESP32 durante streaming y comprobar recuperación automática de la sesión con marcador de discontinuidad sin descarte de tramas `seq = 0`.
- [ ] **Ausencia de señal y `LEAD_OFF`:** Desconectar electrodos (`LO+`/`LO-` en alto) o dejar señal plana y verificar transición limpia a `--` / `Electrodo suelto` sin falsos BPM ni clasificaciones TinyML.
- [ ] **Expiración de BPM y TinyML:** Detener entrada de pulsos por $> 4\text{--}5\,\text{s}$ en reposo con electrodos conectados y confirmar expiración a `--` y `Sin latidos recientes`.
- [ ] **Almacenamiento y exportación CSV:** Grabar sesión $\ge 80\,\text{s}$, guardar en `Registros`, validar trazabilidad (`80 s totales / 10.0 s trazado / 3600 muestras`) y verificar encabezado + `Tiempo_ms` del `.csv` exportado.
