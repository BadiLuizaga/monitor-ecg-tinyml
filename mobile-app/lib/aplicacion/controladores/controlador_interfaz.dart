import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../nucleo/constantes/constantes_protocolo_ble.dart';
import '../../nucleo/errores/excepciones_protocolo.dart';
import '../../dominio/entidades/evento_alerta.dart';
import '../../dominio/entidades/informacion_dispositivo.dart';
import '../../dominio/entidades/estado_dispositivo.dart';
import '../../dominio/entidades/dispositivo_cardio_alert.dart';
import '../../dominio/entidades/estado_conexion_ble.dart';
import '../../dominio/entidades/medicion_guardada.dart';
import '../../dominio/procesamiento/detector_picos_r.dart';
import '../../dominio/procesamiento/procesador_visual_ecg.dart';
import '../../dominio/repositorios/repositorio_ble.dart';
import '../../datos/modelos/mensajes_ble_dto.dart';
import '../../datos/modelos/paquete_ecg_dto.dart';
import '../../datos/repositorios/repositorio_ble_impl.dart';
import '../../datos/repositorios/repositorio_mediciones_impl.dart';

/// Alias en español para compatibilidad con la arquitectura
typedef DispositivoDemo = DispositivoCardioAlert;
typedef ControladorInterfaz = AppUiController;

/// Estados normativos del pipeline de inferencia TinyML en la aplicación
enum EstadoInferenciaTinyMl {
  esperandoMuestras,
  analizando,
  clasificacionRecibida,
  sinLatidosRecientes,
  sinClasificacion,
  errorInferencia;

  String get etiqueta {
    switch (this) {
      case EstadoInferenciaTinyMl.esperandoMuestras:
        return 'Esperando muestras';
      case EstadoInferenciaTinyMl.analizando:
        return 'Analizando señal...';
      case EstadoInferenciaTinyMl.clasificacionRecibida:
        return 'Clasificación recibida';
      case EstadoInferenciaTinyMl.sinLatidosRecientes:
        return 'Sin latidos recientes';
      case EstadoInferenciaTinyMl.sinClasificacion:
        return 'Sin clasificación recibida';
      case EstadoInferenciaTinyMl.errorInferencia:
        return 'Error de inferencia';
    }
  }
}

class AppUiController extends ChangeNotifier {
  final RepositorioBle _repositorioBle;
  RepositorioBle get repositorioBle => _repositorioBle;

  final IRepositorioMediciones _repositorioMediciones;

  DetectorPicosR _detectorPicos = DetectorPicosR(fs: 360.0);

  StreamSubscription<EstadoConexionBle>? _subEstadoBle;
  StreamSubscription<List<DispositivoCardioAlert>>? _subDispositivosBle;
  StreamSubscription<bool>? _subRecepcionEcg;
  StreamSubscription<int>? _subIntentoReconexion;
  StreamSubscription<List<int>>? _subEcgBytes;
  StreamSubscription<String>? _subAlertasJson;
  StreamSubscription<String>? _subEstadoJson;

  EstadoConexionBle _estadoBle = EstadoConexionBle.desconectado;
  EstadoConexionBle get estadoBle => _estadoBle;
  String? get ultimoErrorBle => _repositorioBle.ultimoError;

  bool get recepcionEcgActiva => _dispositivoBleConectado != null
      ? _repositorioBle.recepcionEcgActiva
      : true;
  int get intentoReconexionActual => _repositorioBle.intentoReconexionActual;

  void cancelarReconexion() {
    _repositorioBle.cancelarReconexion();
    notifyListeners();
  }

  Future<bool> reintentarReconexionManual() async {
    final ok = await _repositorioBle.reintentarReconexionManual();
    notifyListeners();
    return ok;
  }

  Future<bool> solicitarActivarBluetooth() async {
    return await _repositorioBle.solicitarPermisos();
  }

  List<DispositivoCardioAlert> _dispositivosReales = [];
  List<DispositivoCardioAlert> get dispositivosReales =>
      List.unmodifiable(_dispositivosReales);

  DispositivoCardioAlert? _dispositivoBleConectado;
  DispositivoCardioAlert? get dispositivoBleConectado =>
      _dispositivoBleConectado;

  // Navegación
  int _currentNavigationIndex = 0;
  int get currentNavigationIndex => _currentNavigationIndex;

  void setNavigationIndex(int index) {
    if (_currentNavigationIndex == index) return;
    _currentNavigationIndex = index;
    notifyListeners();
  }

  // Estado de conexión y flags de hardware
  bool _isConnected = false;
  bool _isScanning = false;
  bool _isStreaming = false;
  bool _isLeadOff = false;
  bool _isSimulatedData = false;
  bool _isSourceOverflow = false;
  bool _isSaturated = false;
  bool _hasReceivedBleSamples = false;

  bool get isConnected => _isConnected;
  bool get isScanning => _isScanning;
  bool get isStreaming => _isStreaming;
  bool get isLeadOff => _isLeadOff;
  bool get isSimulatedData => _isSimulatedData;

  // Getters en español para la arquitectura
  int get indicePestana => _currentNavigationIndex;
  void seleccionarPestana(int i) => setNavigationIndex(i);
  bool get conectado => _isConnected;
  bool get escaneando => _isScanning;
  bool get streamingActivo => _isStreaming;
  bool get electrodoDesconectado => _isLeadOff;
  bool get desbordamientoFuente => _isSourceOverflow;
  bool get senalSaturada => _isSaturated;
  bool get esSimulado => _isSimulatedData;
  bool get haySenal => _dispositivoBleConectado != null
      ? (_hasReceivedBleSamples && _repositorioBle.recepcionEcgActiva)
      : _isStreaming;
  bool get tieneCalibracionMv =>
      _deviceInfo?.mvPerCount != null && _deviceInfo!.mvPerCount! > 0;
  double? get mvPerCount => _deviceInfo?.mvPerCount;
  double get frecuenciaMuestreoHz => _deviceInfo?.sampleRateHz ?? 360.0;

  // Telemetría de integridad BLE de la sesión actual
  int _paquetesRecibidos = 0;
  int _paquetesPerdidos = 0;
  int _paquetesDescartados = 0;
  int _muestrasPerdidas = 0;
  int _muestrasRecibidasSesion = 0;
  int _muestrasDescartadas = 0;
  int _paquetesConLeadOff = 0;
  int _versionVisualEcg = 0;
  bool _tuvoSaturacionSesion = false;
  bool _tuvoOverflowSesion = false;
  int? _esperadoSeq;
  int? _esperadoSampleIndex;

  int get paquetesRecibidos => _paquetesRecibidos;
  int get paquetesPerdidos => _paquetesPerdidos;
  int get paquetesDescartados => _paquetesDescartados;
  int get muestrasPerdidas => _muestrasPerdidas;
  int get muestrasRecibidasSesion => _muestrasRecibidasSesion;
  int get muestrasDescartadas => _muestrasDescartadas;
  int get versionVisualEcg => _versionVisualEcg;

  // Cálculo de ritmo cardíaco en tiempo real (Pan-Tompkins sobre muestras BLE o STATUS vigente de ESP32)
  int get ritmoCardiacoBpm {
    if (!_isConnected || !_hasReceivedBleSamples || _isLeadOff || _sensorNoDisponible) {
      return 0;
    }
    if (_detectorPicos.bpmEstimado > 0) return _detectorPicos.bpmEstimado;
    if (_bpmStatusVigente) return _deviceStatus?.bpm ?? 0;
    return 0;
  }

  int get intervaloRrMs {
    if (!_isConnected || !_hasReceivedBleSamples || _isLeadOff || _sensorNoDisponible) {
      return 0;
    }
    if (_detectorPicos.ultimoIntervaloRrMs > 0) return _detectorPicos.ultimoIntervaloRrMs;
    if (_bpmStatusVigente) return _deviceStatus?.rrMs ?? 0;
    return 0;
  }

  int get claseRitmo {
    if (!_isConnected || _isLeadOff || _sensorNoDisponible) return 0;
    if (!_bpmStatusVigente && _detectorPicos.bpmEstimado == 0) return 0;
    return (_hasReceivedBleSamples || (_deviceStatus?.rhythmClass ?? 0) > 0)
        ? (_deviceStatus?.rhythmClass ?? 0)
        : 0;
  }

  String get ritmoReglasTexto => _claseRitmoNombre(claseRitmo);

  // Estado y resultados reales de inferencia TinyML (sin defaults falsos)
  EstadoInferenciaTinyMl _estadoTinyMl = EstadoInferenciaTinyMl.esperandoMuestras;
  EstadoInferenciaTinyMl get estadoTinyMl => _estadoTinyMl;

  String _ultimaClaseTinyMl = '';
  String get ultimaClaseTinyMl => _ultimaClaseTinyMl;

  double? _ultimaConfianzaTinyMl;
  double? get ultimaConfianzaTinyMl {
    if (_isLeadOff ||
        _sensorNoDisponible ||
        _errorModeloTinyMl ||
        (_isStreaming &&
            (_estadoTinyMl == EstadoInferenciaTinyMl.sinLatidosRecientes ||
                _expiroVentanaSinLatidos))) {
      return null;
    }
    return _ultimaConfianzaTinyMl;
  }

  bool _errorModeloTinyMl = false;
  String? _mensajeErrorTinyMl;

  bool _sensorNoDisponible = false;
  bool get sensorNoDisponible => _sensorNoDisponible;

  String? _mensajeSensorNoDisponible;
  String? get mensajeSensorNoDisponible => _mensajeSensorNoDisponible;

  DateTime? _inicioAnalisisAt;
  DateTime? _ultimaClasificacionAt;
  DateTime? _ultimoBpmStatusAt;
  String? _idDispositivoSesionActiva;
  bool _esperandoReconexion = false;
  Timer? _timerSinLatidos;
  final DateTime Function() _reloj;

  bool get _bpmStatusVigente {
    if (_ultimoBpmStatusAt == null) return false;
    return _reloj().difference(_ultimoBpmStatusAt!) <= const Duration(seconds: 4);
  }

  bool get _expiroVentanaSinLatidos {
    if (!_isStreaming || !_hasReceivedBleSamples || _isLeadOff) return false;
    final ref = _ultimaClasificacionAt ?? _inicioAnalisisAt;
    if (ref == null) return false;
    return _reloj().difference(ref) > const Duration(seconds: 5);
  }

  String get clasificacionTinyMlTexto {
    if (_sensorNoDisponible) {
      return 'Sin señal (sensor AD8232 no disponible)';
    }
    if (_errorModeloTinyMl) {
      return _mensajeErrorTinyMl ?? EstadoInferenciaTinyMl.errorInferencia.etiqueta;
    }
    if (!_isConnected || !_hasReceivedBleSamples) {
      return EstadoInferenciaTinyMl.esperandoMuestras.etiqueta;
    }
    if (_isLeadOff) {
      return 'Sin clasificación (electrodo suelto)';
    }
    if (_isStreaming &&
        (_estadoTinyMl == EstadoInferenciaTinyMl.sinLatidosRecientes ||
            _expiroVentanaSinLatidos)) {
      return EstadoInferenciaTinyMl.sinLatidosRecientes.etiqueta;
    }
    if (_estadoTinyMl == EstadoInferenciaTinyMl.clasificacionRecibida &&
        _ultimaClaseTinyMl.isNotEmpty) {
      return _ultimaClaseTinyMl;
    }
    if (_isStreaming) {
      return EstadoInferenciaTinyMl.analizando.etiqueta;
    }
    if (_ultimaClaseTinyMl.isNotEmpty) {
      return _ultimaClaseTinyMl;
    }
    // Sesión detenida sin clasificaciones recibidas
    return EstadoInferenciaTinyMl.sinClasificacion.etiqueta;
  }

  /// Buffer circular de muestras crudas (almacenamiento / detector / TinyML)
  List<double> _bleEcgBuffer = List.filled(360 * 10, double.nan);
  /// Buffer circular paralelo acondicionado incrementalmente para visualización estable
  List<double> _bleEcgVisualBuffer = List.filled(360 * 10, double.nan);
  final ProcesadorVisualIncrementalEcg _procesadorVisualIncremental =
      ProcesadorVisualIncrementalEcg(
    frecuenciaHz: 360.0,
    notchRed: FrecuenciaNotchRed.solo60Hz,
  );
  int _bleWriteHead = 0;
  int _totalMuestrasBufferEscritas = 0;
  final ValueNotifier<int> _repintadoLienzoNotifier = ValueNotifier<int>(0);

  List<double> get muestrasEcgMv => _bleEcgBuffer;
  List<double> get muestrasVisualesEcg => _bleEcgVisualBuffer;
  int get cabeceraEscrituraBuffer => _bleWriteHead;
  int get bufferWriteHead => _bleWriteHead;
  int get totalMuestrasBufferEscritas => _totalMuestrasBufferEscritas;
  ValueListenable<int> get repintadoLienzoNotifier => _repintadoLienzoNotifier;
  FrecuenciaNotchRed get frecuenciaNotchRed => _procesadorVisualIncremental.notchRed;

  void configurarNotchRed(FrecuenciaNotchRed notchRed) {
    _procesadorVisualIncremental.actualizarConfiguracion(notchRed: notchRed);
    notifyListeners();
  }

  DeviceInfo? _deviceInfo;
  DeviceInfo? get deviceInfo => _deviceInfo;

  DeviceStatus? _deviceStatus;
  DeviceStatus? get statusDispositivo => _deviceStatus;
  DeviceStatus? get deviceStatus => _deviceStatus;
  DeviceInfo? get infoDispositivo => _deviceInfo;

  final List<AlertEvent> _alerts = [];
  List<AlertEvent> get alerts => List.unmodifiable(_alerts);
  List<AlertEvent> get alertasHistorico => alerts;

  List<DispositivoCardioAlert> get dispositivosEncontrados =>
      List.unmodifiable(_dispositivosReales);

  DispositivoCardioAlert? get dispositivoSeleccionado =>
      _dispositivoBleConectado;

  // Historial de mediciones persistidas localmente
  List<MedicionGuardada> _medicionesGuardadas = [];
  List<MedicionGuardada> get medicionesGuardadas =>
      List.unmodifiable(_medicionesGuardadas);

  MedicionGuardada? _ultimaMedicionGuardada;
  MedicionGuardada? get ultimaMedicionGuardada => _ultimaMedicionGuardada;

  // Datos de la sesión activa
  final List<double> _muestrasSesionActiva = [];
  final List<int> _historialBpmSesion = [];
  int _cmdSeq = 1;

  Future<void> recargarMediciones() => _cargarMedicionesPersistidas();

  Future<void> _cargarMedicionesPersistidas() async {
    try {
      _medicionesGuardadas = await _repositorioMediciones.obtenerMediciones();
      _ultimaMedicionGuardada = await _repositorioMediciones.obtenerUltimaMedicion();
      notifyListeners();
    } catch (e) {
      debugPrint('[CardioAlert] Error al cargar mediciones persistidas: $e');
    }
  }

  void _reiniciarMetricasSesion() {
    _cancelarTimeoutSinLatidos();
    _muestrasSesionActiva.clear();
    _historialBpmSesion.clear();
    _paquetesRecibidos = 0;
    _paquetesPerdidos = 0;
    _paquetesDescartados = 0;
    _muestrasPerdidas = 0;
    _muestrasRecibidasSesion = 0;
    _muestrasDescartadas = 0;
    _totalMuestrasBufferEscritas = 0;
    _paquetesConLeadOff = 0;
    _tuvoSaturacionSesion = false;
    _tuvoOverflowSesion = false;
    _esperadoSeq = null;
    _esperadoSampleIndex = null;
    _ultimaClaseTinyMl = '';
    _ultimaConfianzaTinyMl = null;
    _errorModeloTinyMl = false;
    _mensajeErrorTinyMl = null;
    _inicioAnalisisAt = null;
    _ultimaClasificacionAt = null;
    _ultimoBpmStatusAt = null;
    _estadoTinyMl = EstadoInferenciaTinyMl.esperandoMuestras;
    _detectorPicos.reiniciar();
    _procesadorVisualIncremental.reiniciar();
  }

  String _etiquetaClaseBeat(String beatClass) {
    switch (beatClass) {
      case 'N':
        return 'Normal (N)';
      case 'V':
        return 'Posible latido ventricular (V)';
      case 'S':
      case 'F':
        return 'Latido atípico (S/F) · baja confiabilidad del modelo';
      default:
        return 'Clase $beatClass';
    }
  }

  void _manejarTransicionLeadOff(bool activo) {
    final cambio = _isLeadOff != activo;
    _isLeadOff = activo;
    if (!cambio) return;
    _detectorPicos.reiniciar();
    _procesadorVisualIncremental.reiniciar();
    if (activo) {
      _cancelarTimeoutSinLatidos();
      _ultimaClaseTinyMl = '';
      _ultimaConfianzaTinyMl = null;
      _ultimaClasificacionAt = null;
      if (_estadoTinyMl == EstadoInferenciaTinyMl.clasificacionRecibida ||
          _estadoTinyMl == EstadoInferenciaTinyMl.sinLatidosRecientes) {
        _estadoTinyMl = EstadoInferenciaTinyMl.analizando;
      }
    } else if (_isStreaming && !_errorModeloTinyMl && !_sensorNoDisponible) {
      _inicioAnalisisAt = _reloj();
      _ultimaClasificacionAt = null;
      if (_estadoTinyMl == EstadoInferenciaTinyMl.esperandoMuestras) {
        _estadoTinyMl = EstadoInferenciaTinyMl.analizando;
      }
      _programarTimeoutSinLatidos();
    }
  }

  void _cancelarTimeoutSinLatidos() {
    _timerSinLatidos?.cancel();
    _timerSinLatidos = null;
  }

  void _programarTimeoutSinLatidos() {
    _cancelarTimeoutSinLatidos();
    if (!_isStreaming || _isLeadOff || _errorModeloTinyMl || _sensorNoDisponible) {
      return;
    }
    _timerSinLatidos = Timer(const Duration(seconds: 5), () {
      if (_disposed ||
          !_isStreaming ||
          !_hasReceivedBleSamples ||
          _isLeadOff ||
          _errorModeloTinyMl ||
          _sensorNoDisponible) {
        return;
      }
      _estadoTinyMl = EstadoInferenciaTinyMl.sinLatidosRecientes;
      _ultimaClaseTinyMl = '';
      _ultimaConfianzaTinyMl = null;
      notifyListeners();
    });
  }

  void _registrarResultadoTinyMl(String beatClass, double? confidence) {
    _estadoTinyMl = EstadoInferenciaTinyMl.clasificacionRecibida;
    _ultimaClaseTinyMl = _etiquetaClaseBeat(beatClass);
    _ultimaConfianzaTinyMl = confidence;
    _ultimaClasificacionAt = _reloj();
    _programarTimeoutSinLatidos();
  }

  String _evaluarCalidadSenalObjetiva(List<double> muestras) {
    final validas = muestras.where((v) => !v.isNaN && !v.isInfinite).toList();
    if (validas.length < frecuenciaMuestreoHz.round()) {
      return 'Insuficiente (< 1 s)';
    }

    if (_paquetesRecibidos > 0 && (_paquetesConLeadOff / _paquetesRecibidos) > 0.10) {
      return 'Electrodos desconectados';
    }

    if (_tuvoSaturacionSesion || _tuvoOverflowSesion) {
      return 'Saturada / desbordamiento';
    }

    final totalPaquetesEsperados = _paquetesRecibidos + _paquetesPerdidos;
    final tasaPerdida = totalPaquetesEsperados > 0
        ? (_paquetesPerdidos / totalPaquetesEsperados)
        : 0.0;

    if (tasaPerdida > 0.05) {
      return 'Degradada (${(tasaPerdida * 100).toStringAsFixed(1)}% pérdida)';
    }

    final minVal = validas.reduce(math.min);
    final maxVal = validas.reduce(math.max);
    final picoAPico = maxVal - minVal;
    final umbralMinimo = tieneCalibracionMv ? 0.02 : 10.0;

    if (picoAPico < umbralMinimo) {
      return 'Plana / sin actividad útil';
    }

    if (_paquetesPerdidos > 0) {
      return 'Válida ($_paquetesPerdidos paq. perdidos)';
    }

    return 'Válida (0% pérdida)';
  }

  String _resolverClasificacionTinyMlFinalizada(List<double> muestras) {
    if (_errorModeloTinyMl) {
      return _mensajeErrorTinyMl ?? 'Error de inferencia TinyML';
    }
    if (_ultimaClaseTinyMl.isNotEmpty) {
      return _ultimaClaseTinyMl;
    }
    final validas = muestras.where((v) => !v.isNaN && !v.isInfinite).length;
    if (validas < frecuenciaMuestreoHz.round() ||
        (_paquetesRecibidos > 0 && (_paquetesConLeadOff / _paquetesRecibidos) > 0.5)) {
      return 'Sin señal válida para TinyML';
    }
    return 'Sin clasificación emitida';
  }

  Future<bool> guardarMedicionActual({required int duracionSegundos}) async {
    try {
      final ahora = DateTime.now();
      final id = 'med_${ahora.millisecondsSinceEpoch}';

      // BPM promedio, mínimo y máximo calculados estrictamente sobre los latidos reales de la sesión
      int bpmPromedio = 0;
      int bpmMin = 0;
      int bpmMax = 0;

      if (_historialBpmSesion.isNotEmpty) {
        final suma = _historialBpmSesion.reduce((a, b) => a + b);
        bpmPromedio = (suma / _historialBpmSesion.length).round();
        bpmMin = _historialBpmSesion.reduce(math.min);
        bpmMax = _historialBpmSesion.reduce(math.max);
      } else if (ritmoCardiacoBpm > 0) {
        bpmPromedio = ritmoCardiacoBpm;
        bpmMin = bpmPromedio;
        bpmMax = bpmPromedio;
      }

      // Copiar muestras reales cronológicas sin alterar valores ni simular datos
      final List<double> muestrasAGuardar;
      final bool esRecortado;
      if (_muestrasSesionActiva.isNotEmpty) {
        final maxMuestras = (frecuenciaMuestreoHz * 10).round(); // Hasta 10s fieles en SharedPreferences
        esRecortado = _muestrasSesionActiva.length > maxMuestras;
        final inicio = math.max(0, _muestrasSesionActiva.length - maxMuestras);
        muestrasAGuardar = _muestrasSesionActiva.sublist(inicio);
      } else {
        // Desenrollar el buffer circular en orden cronológico real
        esRecortado = false;
        muestrasAGuardar = List<double>.generate(
          _bleEcgBuffer.length,
          (i) => _bleEcgBuffer[(_bleWriteHead + i) % _bleEcgBuffer.length],
        ).where((v) => !v.isNaN).toList();
      }

      final fsReal = frecuenciaMuestreoHz > 0 ? frecuenciaMuestreoHz : 360.0;
      final muestrasTotalesReal = _muestrasRecibidasSesion > 0
          ? _muestrasRecibidasSesion
          : muestrasAGuardar.where((v) => v.isFinite).length;
      final duracionFragSeg = muestrasAGuardar.length / fsReal;

      final clasificacionFinal = _resolverClasificacionTinyMlFinalizada(muestrasAGuardar);
      final calidadReal = _evaluarCalidadSenalObjetiva(muestrasAGuardar);
      final tinyMlEmitio = _ultimaClaseTinyMl.isNotEmpty && _ultimaConfianzaTinyMl != null;

      final nuevaMedicion = MedicionGuardada(
        id: id,
        fechaHora: ahora,
        duracion: Duration(seconds: duracionSegundos >= 0 ? duracionSegundos : 0),
        bpmPromedio: bpmPromedio,
        bpmMin: bpmMin,
        bpmMax: bpmMax,
        clasificacionTinyMl: clasificacionFinal,
        confianza: tinyMlEmitio ? _ultimaConfianzaTinyMl : null,
        ritmoReglas: _claseRitmoNombre(claseRitmo),
        calidadSenal: calidadReal,
        muestrasEcg: muestrasAGuardar,
        frecuenciaMuestreoHz: fsReal,
        muestrasTotalesRecibidas: muestrasTotalesReal,
        duracionFragmentoSegundos: duracionFragSeg,
        esFragmentoRecortado: esRecortado,
        modeloHardware: _deviceInfo?.hwModel ?? 'No reportado',
        esCalibradaMv: tieneCalibracionMv,
        paquetesRecibidos: _paquetesRecibidos,
        paquetesPerdidos: _paquetesPerdidos,
        muestrasPerdidas: _muestrasPerdidas,
        tuvoLeadOff: _paquetesConLeadOff > 0,
        tuvoSaturacion: _tuvoSaturacionSesion || _tuvoOverflowSesion,
        tinyMlEmitioResultado: tinyMlEmitio,
      );

      final ok = await _repositorioMediciones.guardarMedicion(nuevaMedicion);
      if (ok) {
        _medicionesGuardadas = await _repositorioMediciones.obtenerMediciones();
        _ultimaMedicionGuardada = nuevaMedicion;
        notifyListeners();
      }
      return ok;
    } catch (e) {
      debugPrint('[CardioAlert] Error al guardar medición activa: $e');
      return false;
    }
  }

  String _claseRitmoNombre(int codigo) {
    switch (codigo) {
      case 1:
        return 'Normal';
      case 2:
        return 'Taquicardia';
      case 3:
        return 'Bradicardia';
      case 4:
        return 'Irregular';
      default:
        return 'No clasificado';
    }
  }

  Future<void> iniciarStreaming() async {
    _isStreaming = true;
    _reiniciarMetricasSesion();
    _bleEcgBuffer.fillRange(0, _bleEcgBuffer.length, double.nan);
    _bleEcgVisualBuffer.fillRange(0, _bleEcgVisualBuffer.length, double.nan);
    _bleWriteHead = 0;
    _versionVisualEcg++;
    _repintadoLienzoNotifier.value++;
    notifyListeners();

    if (_dispositivoBleConectado != null) {
      final cmdId = _cmdSeq++;
      final jsonCmd =
          '{"v":1,"type":"cmd","cmd":"start_stream","cmd_id":$cmdId}';
      await _repositorioBle.enviarComandoControl(jsonCmd);
    }
  }

  Future<void> detenerStreaming() async {
    _isStreaming = false;
    _cancelarTimeoutSinLatidos();
    // Al detener, una sesión no debe quedarse en "Analizando señal..."
    if (_estadoTinyMl == EstadoInferenciaTinyMl.analizando ||
        _estadoTinyMl == EstadoInferenciaTinyMl.sinLatidosRecientes) {
      _estadoTinyMl = _ultimaClaseTinyMl.isNotEmpty
          ? EstadoInferenciaTinyMl.clasificacionRecibida
          : EstadoInferenciaTinyMl.sinClasificacion;
    }
    notifyListeners();

    if (_dispositivoBleConectado != null) {
      final cmdId = _cmdSeq++;
      final jsonCmd =
          '{"v":1,"type":"cmd","cmd":"stop_stream","cmd_id":$cmdId}';
      await _repositorioBle.enviarComandoControl(jsonCmd);
    }
  }

  Future<void> iniciarEscaneo() async {
    _isScanning = true;
    notifyListeners();
    await _repositorioBle.iniciarEscaneo();
  }

  Future<void> detenerEscaneo() async {
    _isScanning = false;
    notifyListeners();
    await _repositorioBle.detenerEscaneo();
  }

  Future<void> conectarDispositivo(DispositivoCardioAlert d) async {
    _isScanning = false;
    notifyListeners();
    final ok = await _repositorioBle.conectar(d);
    if (ok) {
      _isConnected = true;
      _dispositivoBleConectado = d;
      _sincronizarDeviceInfo(_repositorioBle.infoDispositivo);
      notifyListeners();
    }
  }

  void _sincronizarDeviceInfo(DeviceInfo? info) {
    _deviceInfo = info;
    if (info != null) {
      _isSimulatedData = info.simulated;
      if ((info.sampleRateHz - _detectorPicos.fs).abs() > 0.5 && info.sampleRateHz > 0) {
        _detectorPicos = DetectorPicosR(fs: info.sampleRateHz);
        _procesadorVisualIncremental.actualizarConfiguracion(
          frecuenciaHz: info.sampleRateHz,
        );
        final nuevaCapacidad = (info.sampleRateHz * 10.0).round().clamp(360, 10800);
        if (_bleEcgBuffer.length != nuevaCapacidad) {
          _bleEcgBuffer = List.filled(nuevaCapacidad, double.nan);
          _bleEcgVisualBuffer = List.filled(nuevaCapacidad, double.nan);
          _bleWriteHead = 0;
          _versionVisualEcg++;
          _repintadoLienzoNotifier.value++;
        }
      }
    }
  }

  Future<void> desconectarDispositivo() async {
    if (_dispositivoBleConectado != null) {
      await _repositorioBle.desconectar();
      _limpiarEstadoConexion();
      notifyListeners();
    }
  }

  void _limpiarEstadoConexion() {
    _cancelarTimeoutSinLatidos();
    _dispositivoBleConectado = null;
    _idDispositivoSesionActiva = null;
    _esperandoReconexion = false;
    _isConnected = false;
    _isScanning = false;
    _isStreaming = false;
    _hasReceivedBleSamples = false;
    _isLeadOff = false;
    _isSourceOverflow = false;
    _isSaturated = false;
    _sensorNoDisponible = false;
    _mensajeSensorNoDisponible = null;
    _inicioAnalisisAt = null;
    _ultimaClasificacionAt = null;
    _ultimoBpmStatusAt = null;
    _bleEcgBuffer.fillRange(0, _bleEcgBuffer.length, double.nan);
    _bleEcgVisualBuffer.fillRange(0, _bleEcgVisualBuffer.length, double.nan);
    _bleWriteHead = 0;
    _totalMuestrasBufferEscritas = 0;
    _esperadoSeq = null;
    _esperadoSampleIndex = null;
    _detectorPicos.reiniciar();
    _procesadorVisualIncremental.reiniciar();
    _repintadoLienzoNotifier.value++;
    _deviceInfo = null;
    _deviceStatus = null;
    if (_estadoTinyMl == EstadoInferenciaTinyMl.analizando ||
        _estadoTinyMl == EstadoInferenciaTinyMl.sinLatidosRecientes) {
      _estadoTinyMl = _ultimaClaseTinyMl.isNotEmpty
          ? EstadoInferenciaTinyMl.clasificacionRecibida
          : EstadoInferenciaTinyMl.sinClasificacion;
    }
  }

  void limpiarAlertas() {
    _alerts.clear();
    notifyListeners();
  }

  void confirmarAlerta(dynamic id) {
    if (id is int) {
      acknowledgeAlert(id);
    } else if (id is String) {
      final parsed = int.tryParse(id);
      if (parsed != null) acknowledgeAlert(parsed);
    }
  }

  AppUiController({
    RepositorioBle? repositorioBle,
    IRepositorioMediciones? repositorioMediciones,
    DateTime Function()? reloj,
  })  : _repositorioBle = repositorioBle ?? RepositorioBleImpl(),
        _repositorioMediciones = repositorioMediciones ?? RepositorioMedicionesImpl(),
        _reloj = reloj ?? DateTime.now {
    _inicializarObservadoresBle();
    _cargarMedicionesPersistidas();
  }

  void _inicializarObservadoresBle() {
    _subEstadoBle = _repositorioBle.flujoEstadoConexion.listen((estado) {
      _estadoBle = estado;
      if (estado == EstadoConexionBle.conectado) {
        final devActual = _repositorioBle.dispositivoConectado;
        final esMismaReconexion = _esperandoReconexion &&
            _idDispositivoSesionActiva != null &&
            devActual?.id == _idDispositivoSesionActiva;
        _isConnected = true;
        _isScanning = false;
        _esperandoReconexion = false;
        _dispositivoBleConectado = devActual;
        _idDispositivoSesionActiva = devActual?.id;
        if (esMismaReconexion) {
          // Tras reconexión automática BLE el ESP32 reinicia seq_=0 en EcgPacketizer:
          // limpiamos la expectativa de secuencia y marcamos un salto NaN sin perder la sesión.
          _esperadoSeq = null;
          _esperadoSampleIndex = null;
          _bleEcgBuffer[_bleWriteHead] = double.nan;
          _bleEcgVisualBuffer[_bleWriteHead] = double.nan;
          _bleWriteHead = (_bleWriteHead + 1) % _bleEcgBuffer.length;
          _muestrasSesionActiva.add(double.nan);
          _totalMuestrasBufferEscritas++;
          _detectorPicos.reiniciar();
          _procesadorVisualIncremental.reiniciar();
          _versionVisualEcg++;
          _repintadoLienzoNotifier.value++;
        } else {
          _hasReceivedBleSamples = false;
          _bleEcgBuffer.fillRange(0, _bleEcgBuffer.length, double.nan);
          _bleEcgVisualBuffer.fillRange(0, _bleEcgVisualBuffer.length, double.nan);
          _bleWriteHead = 0;
          _reiniciarMetricasSesion();
          _repintadoLienzoNotifier.value++;
        }
        _sincronizarDeviceInfo(_repositorioBle.infoDispositivo);
      } else if (estado == EstadoConexionBle.reconectando) {
        _esperandoReconexion = true;
        _isConnected = false;
        _isScanning = false;
        _cancelarTimeoutSinLatidos();
      } else if (estado == EstadoConexionBle.desconectado ||
          estado == EstadoConexionBle.errorConexion ||
          estado == EstadoConexionBle.reconexionAgotada ||
          estado == EstadoConexionBle.apagado ||
          estado == EstadoConexionBle.noDisponible) {
        _limpiarEstadoConexion();
      } else if (estado == EstadoConexionBle.escaneando) {
        _isScanning = true;
      } else if (estado == EstadoConexionBle.conectando) {
        _isScanning = false;
      }
      notifyListeners();
    });

    _subDispositivosBle = _repositorioBle.flujoDispositivos.listen((
      dispositivos,
    ) {
      _dispositivosReales = dispositivos;
      notifyListeners();
    });

    _subRecepcionEcg = _repositorioBle.flujoRecepcionEcg.listen((activa) {
      notifyListeners();
    });

    _subIntentoReconexion = _repositorioBle.flujoIntentoReconexion.listen((
      intento,
    ) {
      notifyListeners();
    });

    // Suscripción al flujo continuo de muestras ECG binarias usando EcgPacketDto normativo
    _subEcgBytes = _repositorioBle.flujoEcgBytes.listen((bytes) {
      try {
        final packet = EcgPacketDto.fromBytes(Uint8List.fromList(bytes));

        // Verificación de secuencia (seq mod 65536) y detección de paquetes perdidos / duplicados
        if (_esperadoSeq != null && _esperadoSampleIndex != null) {
          final diffSeq = (packet.seq - _esperadoSeq!) & 0xFFFF;
          if (diffSeq > 32768) {
            // Paquete antiguo, repetido o fuera de orden: descartar contabilizando métrica
            _paquetesDescartados++;
            _muestrasDescartadas += packet.sampleCount;
            return;
          }
          if (diffSeq > 0) {
            _paquetesPerdidos += diffSeq;
            final diffMuestras =
                (packet.firstSampleIndex - _esperadoSampleIndex!) & 0xFFFFFFFF;
            if (diffMuestras > 0 && diffMuestras < 360 * 60) {
              _muestrasPerdidas += diffMuestras;
              _detectorPicos.registrarHueco(diffMuestras);
              if (diffMuestras >= 4) {
                _procesadorVisualIncremental.reiniciar();
              }
              // Evitar que un salto anómalo borre los 10 s completos del trazado:
              // representar huecos exactos hasta 2 s y acotar saltos mayores a un marcador visible de 0.25 s.
              final maxHuecoFiel = (_detectorPicos.fs * 2.0).round();
              final marcadorAcotado = (_detectorPicos.fs * 0.25).round().clamp(4, 180);
              final huecosAInsertar = diffMuestras <= maxHuecoFiel
                  ? math.min(diffMuestras, _bleEcgBuffer.length)
                  : marcadorAcotado;
              for (int g = 0; g < huecosAInsertar; g++) {
                _bleEcgBuffer[_bleWriteHead] = double.nan;
                _bleEcgVisualBuffer[_bleWriteHead] = double.nan;
                _bleWriteHead = (_bleWriteHead + 1) % _bleEcgBuffer.length;
                _muestrasSesionActiva.add(double.nan);
                _totalMuestrasBufferEscritas++;
              }
            }
          }
        }

        _esperadoSeq = (packet.seq + 1) & 0xFFFF;
        _esperadoSampleIndex =
            (packet.firstSampleIndex + packet.sampleCount) & 0xFFFFFFFF;
        _paquetesRecibidos++;

        // Decodificación de banderas normativas del protocolo v1
        _manejarTransicionLeadOff(packet.isLeadOff);
        _isSourceOverflow = packet.isSourceOverflow;
        _isSimulatedData = packet.isSimulated;
        _isSaturated = packet.isSaturated;

        if (_isLeadOff) _paquetesConLeadOff++;
        if (_isSaturated) _tuvoSaturacionSesion = true;
        if (_isSourceOverflow) _tuvoOverflowSesion = true;

        final rawMvPerCount = _deviceInfo?.mvPerCount;
        final tieneCalibracion = rawMvPerCount != null && rawMvPerCount > 0;

        bool nuevoPicoEnPaquete = false;
        for (final rawSample in packet.samples) {
          // Si está calibrado convierte a mV; si no, conserva las cuentas ADC int16 crudas fieles
          final double sampleValue = tieneCalibracion
              ? (rawSample * rawMvPerCount)
              : rawSample.toDouble();

          final double visualValue = _isLeadOff
              ? double.nan
              : _procesadorVisualIncremental.procesarMuestra(sampleValue);

          _bleEcgBuffer[_bleWriteHead] = sampleValue;
          _bleEcgVisualBuffer[_bleWriteHead] = visualValue;
          _bleWriteHead = (_bleWriteHead + 1) % _bleEcgBuffer.length;
          _muestrasSesionActiva.add(sampleValue);
          _totalMuestrasBufferEscritas++;
          _muestrasRecibidasSesion++;

          if (!_isLeadOff) {
            if (_detectorPicos.procesarMuestra(sampleValue)) {
              nuevoPicoEnPaquete = true;
            }
          }
        }
        _versionVisualEcg++;
        _repintadoLienzoNotifier.value++;

        if (nuevoPicoEnPaquete && _detectorPicos.bpmEstimado > 0) {
          _historialBpmSesion.add(_detectorPicos.bpmEstimado);
        }

        _hasReceivedBleSamples = true;
        _isStreaming = true;

        if (_isLeadOff) {
          _cancelarTimeoutSinLatidos();
        } else if (!_errorModeloTinyMl && !_sensorNoDisponible) {
          _inicioAnalisisAt ??= _reloj();
          if (_estadoTinyMl == EstadoInferenciaTinyMl.esperandoMuestras) {
            _estadoTinyMl = EstadoInferenciaTinyMl.analizando;
            _programarTimeoutSinLatidos();
          }
        }

        notifyListeners();
      } on MalformedPacketException catch (e) {
        _paquetesDescartados++;
        debugPrint('[CardioAlert] Paquete ECG_DATA descartado por formato: $e');
      } catch (e) {
        debugPrint('[CardioAlert] Error al procesar ECG_DATA: $e');
      }
    });

    // Suscripción al flujo de alertas clínicas / eventos de arritmia emitidos por TinyML
    _subAlertasJson = _repositorioBle.flujoAlertasJson.listen((jsonStr) {
      try {
        final map = json.decode(jsonStr) as Map<String, dynamic>;
        final dto = AlertDto.fromJson(map);
        final alerta = dto.toDomain();
        _alerts.removeWhere((a) => a.eventId == alerta.eventId);
        _alerts.insert(0, alerta);

        if (alerta.event == 'lead_off') {
          _manejarTransicionLeadOff(true);
        } else if (!_errorModeloTinyMl &&
            !_sensorNoDisponible &&
            (alerta.event == 'arrhythmia_suspected' ||
                alerta.beatClass == 'V' ||
                alerta.beatClass == 'S' ||
                alerta.beatClass == 'N' ||
                alerta.beatClass == 'F')) {
          _registrarResultadoTinyMl(alerta.beatClass, alerta.confidence);
        }

        notifyListeners();
      } catch (e) {
        debugPrint('[CardioAlert] Error al procesar ALERT: $e');
        _errorModeloTinyMl = true;
        _mensajeErrorTinyMl = 'Error al interpretar alerta TinyML';
        _estadoTinyMl = EstadoInferenciaTinyMl.errorInferencia;
        notifyListeners();
      }
    });

    // Suscripción al flujo de estado operativo del monitor (STATUS / cmd_ack)
    _subEstadoJson = _repositorioBle.flujoEstadoJson.listen((jsonStr) {
      try {
        final map = json.decode(jsonStr) as Map<String, dynamic>;
        final msgType = map['type'] as String?;

        if (msgType == 'cmd_ack') {
          final ack = CommandAckDto.fromJson(map);
          if (!ack.ok) {
            if (ack.errorCode == BleProtocolConstants.errorSensorUnavailable) {
              _sensorNoDisponible = true;
              _isStreaming = false;
              _detectorPicos.reiniciar();
              _ultimaClaseTinyMl = '';
              _ultimaConfianzaTinyMl = null;
              _mensajeSensorNoDisponible =
                  'Sensor AD8232 no disponible en el ESP32 (código 13). Verifique alimentación 3.3V y conexiones GPIO 34, 22 y 4.';
              _cancelarTimeoutSinLatidos();
              notifyListeners();
            } else if (ack.errorCode == BleProtocolConstants.errorMtuTooSmall) {
              _isStreaming = false;
              _cancelarTimeoutSinLatidos();
              notifyListeners();
            }
          }
          return;
        }

        final dto = StatusDto.fromJson(map);
        _deviceStatus = dto.toDomain();
        _manejarTransicionLeadOff(dto.errorCode == BleProtocolConstants.errorLeadOff);
        _sensorNoDisponible =
            dto.errorCode == BleProtocolConstants.errorSensorUnavailable;

        if (_sensorNoDisponible) {
          _detectorPicos.reiniciar();
          _ultimaClaseTinyMl = '';
          _ultimaConfianzaTinyMl = null;
          _mensajeSensorNoDisponible =
              'Sensor AD8232 no disponible en el ESP32 (código 13). Verifique alimentación 3.3V y conexiones GPIO 34, 22 y 4.';
          _cancelarTimeoutSinLatidos();
        } else if (dto.errorCode == BleProtocolConstants.errorModelNotLoaded) {
          _errorModeloTinyMl = true;
          _mensajeErrorTinyMl = 'Modelo TinyML no cargado en ESP32';
          _estadoTinyMl = EstadoInferenciaTinyMl.errorInferencia;
          _cancelarTimeoutSinLatidos();
        } else if (dto.errorCode == BleProtocolConstants.errorInferenceFailed) {
          _errorModeloTinyMl = true;
          _mensajeErrorTinyMl = 'Error de inferencia TinyML en ESP32';
          _estadoTinyMl = EstadoInferenciaTinyMl.errorInferencia;
          _cancelarTimeoutSinLatidos();
        } else if (dto.errorCode == BleProtocolConstants.errorOk) {
          _sensorNoDisponible = false;
          _mensajeSensorNoDisponible = null;
          _errorModeloTinyMl = false;
          _mensajeErrorTinyMl = null;
        }

        if (_isLeadOff) {
          _cancelarTimeoutSinLatidos();
          _ultimoBpmStatusAt = null;
        } else if (!_errorModeloTinyMl &&
            !_sensorNoDisponible &&
            dto.beatClass != null &&
            dto.beatClass!.isNotEmpty) {
          _registrarResultadoTinyMl(dto.beatClass!, dto.confidence);
        }

        final bpmStatus = _deviceStatus?.bpm;
        if (!_isLeadOff && !_sensorNoDisponible && bpmStatus != null && bpmStatus > 0) {
          _ultimoBpmStatusAt = _reloj();
          if (_detectorPicos.bpmEstimado == 0) {
            _historialBpmSesion.add(bpmStatus);
          }
        } else if (bpmStatus == null || bpmStatus == 0) {
          // El firmware caducó BPM o no hay latidos recientes: invalidar respaldo
          _ultimoBpmStatusAt = null;
        }

        notifyListeners();
      } catch (e) {
        debugPrint('[CardioAlert] Error al procesar STATUS: $e');
      }
    });
  }

  void acknowledgeAlert(int eventId) {
    _alerts.removeWhere((a) => a.eventId == eventId);
    notifyListeners();

    if (_dispositivoBleConectado != null) {
      final cmdId = _cmdSeq++;
      final jsonCmd =
          '{"v":1,"type":"cmd","cmd":"ack_alert","cmd_id":$cmdId,"event_id":$eventId}';
      _repositorioBle.enviarComandoControl(jsonCmd);
    }
  }

  void clearAlerts() {
    _alerts.clear();
    notifyListeners();
  }

  bool _disposed = false;

  @override
  void notifyListeners() {
    if (!_disposed) {
      super.notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelarTimeoutSinLatidos();
    _subEstadoBle?.cancel();
    _subDispositivosBle?.cancel();
    _subRecepcionEcg?.cancel();
    _subIntentoReconexion?.cancel();
    _subEcgBytes?.cancel();
    _subAlertasJson?.cancel();
    _subEstadoJson?.cancel();
    _repintadoLienzoNotifier.dispose();
    super.dispose();
  }
}
