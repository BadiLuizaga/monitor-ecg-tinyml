# AUDITORÍA Y CORRECCIÓN INTEGRAL — CARDIOALERT (FASE 3–5)

**Rama de trabajo:** `feature/app-movil-eva`  
**Alcance:** Diagnóstico verificado, correcciones modulares aplicadas en firmware (`device-firmware/`) y aplicación móvil (`mobile-app/`), resultados reales de compilación/pruebas en PC y brechas pendientes de validación física en hardware real.  
**Restricciones respetadas:** No se modificaron coeficientes del modelo TinyML, no se alteró `AlertManager`, no se realizaron commits ni comandos destructivos de Git y no se cargó firmware al ESP32.

---

## 1. Diagnóstico técnico por subsistema

1. **Firmware ESP32 y pipeline de adquisición (`device-firmware/`)**
   - El muestreo de hardware se mantiene fijo en **360 Hz reales** (`ECG_HW_SAMPLE_RATE_HZ`), con detección de picos QRS en tiempo real (`RPeakDetector`), seguimiento de intervalos RR (`RrFeatureTracker`) y clasificación INT8 vía TensorFlow Lite Micro (`TflmInferenceEngine`).
   - Se detectaron fallas de estado y sincronía en escenarios reales: conservación de `currentBpm_`, `currentRrMs_`, `currentRhythmClass_` y `lastBeatClass_` al cesar latidos válidos; sincronización tardía o fija de MTU respecto a NimBLE; pérdida de alineación de `sampleIndex_` y `validSinceSample_` tras desbordamientos de la fuente (`overflowCount()`); entrada a TinyML de ventanas planas o saturadas; y clasificación heurística prematura de ritmo `Irregular` (`currentRhythmClass_ = 4`) ante un solo salto RR aislado.
2. **Cuantización e inferencia TinyML INT8 (`inference_tflm.cpp`, `signal_processing.cpp`)**
   - El modelo exportado recibe ventanas z-score cuantizadas `int8` `[1, 252, 1]` y características RR (si `ECG_MODEL_HAS_RR_INPUT`) y produce un vector `int8` `[1, 4]` (`N, S, V, F`).
   - `TflmInferenceEngine::classify()` leía directamente el máximo entero cuantizado descuantizándolo como probabilidad lineal sin comprobar si el tensor de salida corresponde a probabilidades ya normalizadas por Softmax (`[0, 1]`, suma $\approx 1$) o a *logits* crudos que exigen aplicar Softmax en punto flotante.
3. **Transporte BLE y continuidad de sesión (`controlador_interfaz.dart`, `ecg_pipeline.cpp`)**
   - Tras desconexión física temporal y reconexión automática (`EstadoConexionBle.reconectando -> conectado`), `EcgPacketizer` en el ESP32 reinicia `seq_ = 0`, mientras `ControladorInterfaz` conservaba `_esperadoSeq`, provocando descarte masivo de paquetes válidos al volver el enlace o pérdida innecesaria de la sesión activa.
4. **Procesamiento y renderizado ECG en Flutter (`componente_lienzo_trazado_ecg.dart`, `procesador_visual_ecg.dart`, `pantalla_monitor_ecg.dart`)**
   - La cuadrícula usaba espaciado fijo arbitrario en píxeles (`12.0 px`) sin referencia física `mm/s` ni consideración de `devicePixelRatio` ni divisiones temporales exactas de `0.04 s` (menor) y `0.20 s` (mayor).
   - El buffer circular solo retenía 3 s y acoplaba el repintado directamente a cada ráfaga BLE sin interpolación de avance temporal, generando saltos de trazo y saturación visual ante ventanas comprimidas sin escala vertical configurable.
5. **Trazabilidad de mediciones persistidas y exportación CSV (`medicion_guardada.dart`, `pantalla_detalle_registro.dart`, `pantalla_registros.dart`)**
   - Al guardar sesiones largas (por ejemplo 80 s reales) en `SharedPreferences`, se recorta la cola de muestras para acotar almacenamiento (hasta 10 s = 3600 muestras a 360 Hz), pero la entidad y el CSV no distinguían entre **duración total de la sesión**, **duración del fragmento almacenado**, **muestras totales recibidas** y **offset temporal real** de inicio del fragmento.

---

## 2. Causas raíz exactas de los problemas observados

| Síntoma reportado | Causa raíz verificada en código |
|---|---|
| BPM, RR, ritmo y TinyML congelados tras soltar electrodo o desaparecer latidos | Ni `EcgPipeline` ni `ControladorInterfaz` tenían expiración temporal (`stale`) para métricas cuando el enlace seguía activo pero dejaban de ocurrir detecciones QRS válidas. |
| Picos espurios disparando BPM o `Irregular` en ESP32 y app | `EcgPipeline` marcaba `Irregular` al primer `rrMs` > 20 % respecto al promedio (`rrCount_ >= 2`), y `DetectorPicosR` promediaba los últimos intervalos RR sin filtrar *outliers* mediante mediana. |
| Paquetes descartados o salto de secuencia tras reconexión BLE automática | El ESP32 reinicia `seq_` al reconectar, pero `ControladorInterfaz` no reseteaba `_esperadoSeq` / `_esperadoSampleIndex` al transicionar `reconectando -> conectado`. |
| Desfase de `first_sample_index` y ventanas contaminadas tras overflow ADC | `EcgPipeline::processSample()` propagaba `ECG_FLAG_SOURCE_OVERFLOW` pero no avanzaba `sampleIndex_` ni desplazaba `validSinceSample_` acorde a `src_.overflowCount()`. |
| Clasificación TinyML aplicada sobre ruido plano o trazo saturado | Faltaba un resguardo mínimo de excursión pico-a-pico antes de `zscoreInPlace()` y exclusión explícita de latidos con muestra saturada reciente (`lastSaturatedSample_`). |
| Lectura no verificada de probabilidades vs logits INT8 en TFLM | `inference_tflm.cpp` asumía que `out->data.int8` representaba probabilidades directas sin validar tipo/parámetros de cuantización ni aplicar fallback Softmax. |
| Trazo comprimido, cuadrícula arbitraria y saltos por ráfagas BLE | `PintorLienzoEcg` dibujaba líneas cada `12.0 px` con ventana fija de `3.0 s` y repintaba al ritmo de llegada de ráfagas BLE en vez de avanzar linealmente a 60 FPS. |
| Inconsistencia aparente entre `80 s` y `3600` muestras en registros/CSV | `guardarMedicionActual()` recortaba a `frecuenciaMuestreoHz * 10` muestras (`3600`) sin persistir `muestrasTotalesRecibidas`, `duracionFragmentoSegundos`, `esFragmentoRecortado` ni desplazar `Tiempo_ms` en `exportarCsv()`. |

---

## 3. Correcciones implementadas por archivo (Fase 3)

### Firmware ESP32 (`device-firmware/`)
- [integration_config.h](file:///c:/CardioAlert/monitor-ecg-tinyml/device-firmware/include/integration_config.h): agrega `#define ECG_TELEMETRY_STALE_MS 4000u` para caducidad de telemetría tras 4 s sin latidos o inferencias válidas.
- [signal_processing.h](file:///c:/CardioAlert/monitor-ecg-tinyml/device-firmware/include/signal_processing.h) y [signal_processing.cpp](file:///c:/CardioAlert/monitor-ecg-tinyml/device-firmware/src/signal_processing.cpp): agrega `hasMinimumSignalSpan(...)` (umbral mínimo pico-a-pico antes de z-score) e `interpretQuantizedClassification(...)` (validación descuantizada de Softmax vs cálculo numérico estable de Softmax sobre *logits*).
- [inference_tflm.cpp](file:///c:/CardioAlert/monitor-ecg-tinyml/device-firmware/src/inference_tflm.cpp): valida `kTfLiteInt8`, `scale` y `zero_point` de entrada/salida en `begin()`, y delega la interpretación de salida en `classify()` a `interpretQuantizedClassification(...)`.
- [ecg_pipeline.h](file:///c:/CardioAlert/monitor-ecg-tinyml/device-firmware/include/ecg_pipeline.h) y [ecg_pipeline.cpp](file:///c:/CardioAlert/monitor-ecg-tinyml/device-firmware/src/ecg_pipeline.cpp):
  - Caducidad automática en `poll()` de `currentBpm_`, `currentRrMs_`, `currentRhythmClass_` y `hasLastBeat_`/`lastBeatClass_`/`lastBeatConfidence_` tras `ECG_TELEMETRY_STALE_MS`.
  - Sincronización continua de `packetizer_.setMtu(ble_.mtu())` en `poll()` y `START_STREAM`; limpieza completa con `resetBeatTelemetry()` al iniciar streaming.
  - Compensación de `sampleIndex_` y `validSinceSample_` por deltas de `src_.overflowCount()`.
  - Exclusión de ventanas con saturación reciente (`hasSaturatedSample_`) o amplitud insuficiente (`!hasMinimumSignalSpan(..., 1.0f)`) antes de invocar a TFLM.
  - Regla robusta para `Irregular` (`rrCount_ >= 4 && var > 0.20f && deviantCount >= 2`).
- [test_host.cpp](file:///c:/CardioAlert/monitor-ecg-tinyml/device-firmware/test/host/test_host.cpp): agrega `testStaleTelemetryAndQuantizationGuard()`.

### Aplicación Móvil Flutter (`mobile-app/`)
- [detector_picos_r.dart](file:///c:/CardioAlert/monitor-ecg-tinyml/mobile-app/lib/dominio/procesamiento/detector_picos_r.dart): filtrado de intervalos RR atípicos ($\pm 40\,\%$ respecto a la mediana) en `_calcularBpm()` cuando hay al menos 3 intervalos recientes.
- [procesador_visual_ecg.dart](file:///c:/CardioAlert/monitor-ecg-tinyml/mobile-app/lib/dominio/procesamiento/procesador_visual_ecg.dart): incorpora parámetro `ocultarRecientesMuestras` en `prepararVentana(...)` para liberar progresivamente muestras ya recibidas por BLE sin invadir muestras futuras en el buffer circular.
- [componente_lienzo_trazado_ecg.dart](file:///c:/CardioAlert/monitor-ecg-tinyml/mobile-app/lib/presentacion/componentes/componente_lienzo_trazado_ecg.dart): añade `modoPapel25MmPorSeg`, `escalaVerticalFija`, `retrasoVisualMuestras`, densidad lógica `kDpPorMilimetro = 160.0 / 25.4` y `devicePixelRatio` en `PintorLienzoEcg` para cuadrícula exacta de `0.04 s` y `0.20 s`, además de etiqueta explícita real (nunca mV ni `25 mm/s` ficticios).
- [controlador_interfaz.dart](file:///c:/CardioAlert/monitor-ecg-tinyml/mobile-app/lib/aplicacion/controladores/controlador_interfaz.dart):
  - Caducidad de `_ultimoBpmStatusAt` a los 4 s para evitar mostrar BPM/RR/ritmo obsoletos del ESP32 cuando el detector local caduca, y limpieza de `_ultimaClaseTinyMl` / `_ultimaConfianzaTinyMl` en `sinLatidosRecientes`.
  - Buffer circular `_bleEcgBuffer` ampliado a `360 * 10 = 3600` muestras (`10 s`, ajustado en `_sincronizarDeviceInfo` si cambia `sampleRateHz`) y getter `totalMuestrasBufferEscritas`.
  - Continuidad ante reconexión automática BLE (`EstadoConexionBle.reconectando -> conectado`): mantiene `_muestrasSesionActiva`, inserta marcador `double.nan` de discontinuidad y reinicia `_esperadoSeq` / `_esperadoSampleIndex`.
  - Registro completo de trazabilidad al invocar `guardarMedicionActual(...)`.
- [pantalla_monitor_ecg.dart](file:///c:/CardioAlert/monitor-ecg-tinyml/mobile-app/lib/presentacion/pantallas/pantalla_monitor_ecg.dart): agrega `SingleTickerProviderStateMixin` con `Ticker` activo únicamente en streaming sin pausa para desacoplar ráfagas BLE del trazado a 60 FPS; selector compacto en una fila para barrido (`25 mm/s`, `6 s`, `8 s`, `10 s`, por defecto `6 s`) y ganancia vertical (`Auto Y`, `±250`, `±500`, `±1000` en cuentas ADC o `±1 mV`, `±2 mV` si hay calibración).
- [medicion_guardada.dart](file:///c:/CardioAlert/monitor-ecg-tinyml/mobile-app/lib/dominio/entidades/medicion_guardada.dart), [pantalla_detalle_registro.dart](file:///c:/CardioAlert/monitor-ecg-tinyml/mobile-app/lib/presentacion/pantallas/pantalla_detalle_registro.dart) y [pantalla_registros.dart](file:///c:/CardioAlert/monitor-ecg-tinyml/mobile-app/lib/presentacion/pantallas/pantalla_registros.dart): agregan `muestrasTotalesRecibidas`, `duracionFragmentoSegundos`, `esFragmentoRecortado`, `frecuenciaEfectivaHz`, `offsetInicioFragmentoSegundos`, metadatos reales en la UI, exportación CSV con timestamps corregidos por offset y compatibilidad retroactiva con JSON histórico.
- Pruebas añadidas/actualizadas: [procesador_visual_ecg_test.dart](file:///c:/CardioAlert/monitor-ecg-tinyml/mobile-app/test/unitarias/procesador_visual_ecg_test.dart), [detector_picos_y_persistencia_test.dart](file:///c:/CardioAlert/monitor-ecg-tinyml/mobile-app/test/unitarias/detector_picos_y_persistencia_test.dart) y [monitor_ecg_redisenado_test.dart](file:///c:/CardioAlert/monitor-ecg-tinyml/mobile-app/test/presentacion/monitor_ecg_redisenado_test.dart).

---

## 4. Verificación matemática y técnica de la cuantización TinyML INT8

Para cada elemento cuantizado $q_i \in [-128, 127]$ de la salida del tensor `kTfLiteInt8` con parámetros `(scale, zeroPoint)`, el firmware descuantiza en punto flotante:

$$x_i = (q_i - \text{zeroPoint}) \cdot \text{scale}$$

En `TflmInferenceEngine::begin()`, se valida explícitamente que tanto el tensor de entrada (`[1, 252, 1]`) como el de salida (`[1, 4]`) tengan tipo `kTfLiteInt8`, tamaño en bytes exacto (`252` y `4`), `scale > 0` y coincidencia con `generated/model_config.h` (`ECG_MODEL_INPUT_SCALE`, `ECG_MODEL_INPUT_ZERO_POINT`, `ECG_MODEL_OUTPUT_SCALE`, `ECG_MODEL_OUTPUT_ZERO_POINT`). Para el modelo v1 evaluado (`test_tflm.cpp`), el tensor de salida corresponde a Softmax INT8 ($\text{scale} = 1/256 = 0.00390625$, $\text{zeroPoint} = -128$).

En tiempo de inferencia (`interpretQuantizedClassification`), se verifica si todos los $x_i$ pertenecen a $[-\epsilon, 1 + \epsilon]$ con $\sum_{i=0}^{C-1} \max(0, x_i) \in [0.90, 1.10]$:
- Si se cumple (tensor Softmax INT8), la confianza de la clase ganadora es $p_{\max} = \operatorname{clamp}(x_{\text{best}}, 0, 1)$.
- Si no se cumple (tensor de *logits* crudos), se aplica Softmax numéricamente estable restando $m = \max_j x_j$:

$$p_i = \frac{\exp(x_i - m)}{\sum_{j=0}^{C-1} \exp(x_j - m)}$$

No se modificaron los pesos, coeficientes ni umbrales de alerta (`V >= 0.80`).

---

## 5. Verificación matemática de escala física ECG (25 mm/s) y desacoplamiento Ticker

- **Escala física lógica DPI-aware:** Flutter expresa geometría de `Canvas` en píxeles lógicos (`dp`) definidos a `160 dp/in`, por lo que:
  $$\text{kDpPorMilimetro} = \frac{160.0}{25.4} \approx 6.29921\,\text{dp/mm}$$
  A velocidad estándar clínica de papel de $25\,\text{mm/s}$, el barrido horizontal es $25.0 \times 6.29921 \approx 157.48\,\text{dp/s}$. Para un ancho disponible $w$ (en `dp`), la duración visible exacta es:
  $$\Delta t_{\text{25\,mm/s}} = \frac{w}{25.0 \cdot \text{kDpPorMilimetro}}$$
- **Divisiones temporales de cuadrícula:** Para cualquier modo activo (`25 mm/s` o ventana configurable `6 s / 8 s / 10 s`), el paso horizontal está anclado al tiempo real ($\text{dpPorSeg} \times \Delta t$):
  - División menor: $\Delta x_{\text{menor}} = 0.04 \cdot \text{dpPorSeg}$ ($1\,\text{mm}$ a $25\,\text{mm/s}$). Solo se traza cuando $\Delta x_{\text{menor}} \cdot \text{devicePixelRatio} \ge 3.0\,\text{px}$ para evitar empastado en pantallas pequeñas o ventanas de `10 s`.
  - División mayor: $\Delta x_{\text{mayor}} = 0.20 \cdot \text{dpPorSeg}$ ($5\,\text{mm}$ a $25\,\text{mm/s}$).
  - Los grosores de cuadrícula también se escalan con `devicePixelRatio` (`max(0.5, 1.0/dpr)` y `max(0.9, 1.8/dpr)`).
- **Desacoplamiento BLE $\leftrightarrow$ Renderizado:** El ESP32 continúa adquiriendo y enviando paquetes a `360 Hz` nominales. Cuando `PantallaMonitorEcg` está transmitiendo sin pausa, un `Ticker` sincronizado a vsync (~60 FPS) avanza `_cabeceraVisualContinua` de forma lineal a $\text{fs} \cdot \Delta t$ (`~6 muestras/cuadro`) hasta alcanzar `totalMuestrasBufferEscritas`, pasando `ocultarRecientesMuestras = retrasoVisualMuestras` a `ProcesadorVisualEcg.prepararVentana(...)` con un rezago acotado ($\le 0.20\,\text{s}$) para suavizar ráfagas BLE sin perder linealidad ni invadir muestras futuras del anillo circular.

---

## 6. Cambios en BLE, secuencias, MTU y reconexión automática

1. **MTU dinámico:** `EcgPipeline::poll()` revisa continuamente `ble_.mtu()` y actualiza `packetizer_.setMtu(...)` cuando NimBLE negocia el MTU después de `onConnect` o `START_STREAM`.
2. **Reconexión automática (`reconectando -> conectado`):** Cuando cae el enlace físico de manera involuntaria y `RepositorioBleImpl` reconecta con el mismo `device_id`, `ControladorInterfaz` conserva `_muestrasSesionActiva` y el buffer circular, inserta un marcador `double.nan` para cortar el trazo visualmente en el salto temporal sin trazar una línea falsa, reinicia el detector local de picos R y pone `_esperadoSeq = null; _esperadoSampleIndex = null;` para aceptar el reinicio `seq_ = 0` del firmware en lugar de descartarlo como paquete duplicado.

---

## 7. Cambios en almacenamiento, fragmento, frecuencia efectiva y exportación CSV

- `MedicionGuardada` y `RegistroEcg` distinguen ahora explícitamente:
  - `duracion`: tiempo cronológico total de la sesión (p. ej. `80 s`).
  - `muestrasTotalesRecibidas` / `muestrasTotalesEfectivas`: muestras reales recibidas en la sesión (p. ej. `28800` a `360 Hz` durante `80 s`).
  - `muestrasEcg` y `duracionFragmentoSegundos`: fragmento persistido (hasta `3600` muestras = últimos `10.0 s` cuando `esFragmentoRecortado == true`).
  - `frecuenciaEfectivaHz`: $\text{muestrasTotalesRecibidas} / \text{duracion.inSeconds}$.
  - `offsetInicioFragmentoSegundos`: $\max(0, \text{duracion} - \text{duracionFragmento})$.
- **CSV (`RegistroEcg.exportarCsv()`):** Emite en cabecera la duración total de sesión, la duración del fragmento almacenado, muestras guardadas vs totales recibidas y frecuencia nominal vs efectiva; además desplaza `Tiempo_ms` desde `offsetInicioFragmentoSegundos * 1000` (p. ej., empezando en `70000.00 ms` para los últimos `10 s` de una sesión de `80 s`).
- **Compatibilidad retroactiva:** `MedicionGuardada.fromJson(...)` soporta archivos históricos sin los nuevos campos e infiere automáticamente si hubo recorte cuando `duracionSegundos - duracionFragmento > 1.0 s`.

---

## 8. Resultados reales de compilación y pruebas ejecutadas en PC

| Verificación | Comando ejecutado | Resultado real observado |
|---|---|---|
| Compilación Firmware ESP32 | `C:\CardioAlert\tools\platformio-venv\Scripts\pio.exe run -d device-firmware -e cardioalert` | **SUCCESS** (`35.98 s`). `RAM: 20.4% (66996 B / 327680 B)`, `Flash: 54.0% (707489 B / 1310720 B)`. |
| Análisis estático Flutter | `flutter analyze` (en `mobile-app/`) | **Pass**: `No issues found! (ran in 2.1s)`. |
| Suite de pruebas Flutter (unitarias, integración simulada y widgets) | `flutter test` (en `mobile-app/`) | **Pass**: `+102: All tests passed! (00:05)`. Incluye las pruebas nuevas de caducidad, mediana RR, reconexión BLE, cuantización/trazabilidad CSV y selector `25 mm/s` / escala vertical. |
| Compilación APK Release Android | `flutter build apk --release` (en `mobile-app/`) | **SUCCESS**: `Built build\app\outputs\flutter-apk\app-release.apk (59.6MB)` en `45.0 s`. |
| Pruebas unitarias C++ host (`test_host.cpp`, `test_tflm.cpp`) | *(No ejecutadas en este entorno Windows)* | **No ejecutado**: el entorno Windows actual carece de compilador C++ nativo (`g++` / `clang++` / `cl.exe`) y de los archivos generados `test_vectors.h` y `vectors/` requeridos por dichas suites host (aunque las ediciones en `test_host.cpp` forman parte del código). |

---

## 9. Validaciones físicas reales pendientes (fuera de entorno simulado)

Las siguientes comprobaciones requieren ejecución presencial con el hardware real (no fueron realizadas ni deben darse por validadas):

1. **Flasheo y captura en ESP32 + AD8232 real:** Cargar manualmente el firmware recién compilado (`pio run -d device-firmware -e cardioalert -t upload`) y verificar por monitor serie/BLE la adquisición continua a `360 Hz`, el comportamiento de `ECG_TELEMETRY_STALE_MS` al retirar electrodos y el rechazo real de ventanas planas/saturadas.
2. **Prueba en teléfono Android real con `app-release.apk`:** Instalar `mobile-app\build\app\outputs\flutter-apk\app-release.apk` en el dispositivo Android y verificar:
   - Fluidez visual de `Ticker` a `25 mm/s` y ventanas `6/8/10 s` con señal ECG real del AD8232 sin empastamiento ni saltos perceptibles.
   - Reconexión automática real alejando/apagando temporalmente el ESP32 verificando la preservación de la sesión y el corte `NaN` sin pérdida posterior de tramas `seq_ = 0`.
   - Sesión extendida real ($\ge 80\,\text{s}$) verificando en `Registros`, `Detalle` y archivo `.csv` exportado la concordancia entre duración total, fragmento de `10 s` y `offset` temporal.
3. **Verificación de latidos ventriculares reales / simulador calibrado:** Confirmar con simulador de paciente o trazo conocido de clase `V` ($\text{confianza} \ge 0.80$) que `TflmInferenceEngine` mantiene paridad en silicio con la cuantización INT8 esperada y dispara la alerta correspondiente sin falsos positivos en reposo.
4. **Compilación y ejecución de pruebas host C++ en Linux/WSL:** Ejecutar `device-firmware/test/host/run_host_tests.sh` tras generar `test_vectors.h` para validar en host nativo `testStaleTelemetryAndQuantizationGuard()`.
