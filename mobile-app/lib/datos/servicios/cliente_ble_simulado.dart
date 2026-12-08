import 'dart:async';
import 'dart:convert';

import '../../dominio/entidades/dispositivo_cardio_alert.dart';
import '../../nucleo/constantes/constantes_protocolo_ble.dart';
import 'cliente_ble_interfaz.dart';

/// Cliente BLE de simulación y testing (Fake/Mock) sin hardware físico.
///
/// Permite validar el ciclo de vida completo de escaneo, conexión,
/// negociación de MTU, descubrimiento de características y emisión
/// de notificaciones conforme al protocolo v1 sin requerir un ESP32 real.
class ClienteBleSimulado implements IClienteBle {
  bool soportado;
  bool encendido;
  int mtuConfigurado;
  bool simularFalloMtu;
  bool simularCaracteristicaFaltante;
  bool simularDesconexionInesperada;
  int fallosConexionRestantes;
  int intentosConectar = 0;
  String? deviceInfoJson;
  bool emitirTelemetriaAutomatica;
  Timer? _timerSimulacion;
  int _indicePasoSimulado = 0;
  int _uptimeSimuladoMs = 1000;

  final StreamController<bool> _estadoAdaptadorController =
      StreamController<bool>.broadcast();
  final StreamController<List<DispositivoCardioAlert>> _resultadosEscaneoController =
      StreamController<List<DispositivoCardioAlert>>.broadcast();
  final StreamController<bool> _escaneandoController =
      StreamController<bool>.broadcast();

  final Map<String, StreamController<bool>> _conexionesControllers = {};
  final Map<String, StreamController<List<int>>> _notificacionesControllers = {};

  final List<String> comandosEscritos = [];
  bool conectado = false;

  ClienteBleSimulado({
    this.soportado = true,
    this.encendido = true,
    this.mtuConfigurado = BleProtocolConstants.requestedMtuAndroid,
    this.simularFalloMtu = false,
    this.simularCaracteristicaFaltante = false,
    this.simularDesconexionInesperada = false,
    this.fallosConexionRestantes = 0,
    this.emitirTelemetriaAutomatica = false,
  });

  @override
  Future<bool> get esSoportado async => soportado;

  @override
  Future<bool> get estaEncendido async => encendido;

  @override
  Stream<bool> get flujoEstadoAdaptador => _estadoAdaptadorController.stream;

  @override
  Stream<List<DispositivoCardioAlert>> get flujoResultadosEscaneo =>
      _resultadosEscaneoController.stream;

  @override
  Stream<bool> get flujoEscaneando => _escaneandoController.stream;

  void cambiarEstadoAdaptador(bool nuevoEstado) {
    encendido = nuevoEstado;
    _estadoAdaptadorController.add(nuevoEstado);
  }

  void emitirResultadosEscaneo(List<DispositivoCardioAlert> dispositivos) {
    _resultadosEscaneoController.add(dispositivos);
  }

  void dispararDesconexion(String dispositivoId) {
    conectado = false;
    _conexionesControllers[dispositivoId]?.add(false);
  }

  void emitirEstadoSimulado({
    required String beatClass,
    required double confidence,
    int bpm = 72,
    int rrMs = 833,
    int rhythmClass = 1,
    int errorCode = 0,
    String error = 'OK',
  }) {
    _uptimeSimuladoMs += 1000;
    final statusJson = json.encode({
      'v': BleProtocolConstants.protocolVersion,
      'type': 'status',
      'state': 'streaming',
      'error_code': errorCode,
      'error': error,
      'uptime_ms': _uptimeSimuladoMs,
      'bpm': bpm,
      'rr_ms': rrMs,
      'rhythm_class': rhythmClass,
      'beat_class': beatClass,
      'confidence': confidence,
    });
    emitirNotificacion(BleProtocolConstants.statusCharUuid, utf8.encode(statusJson));
  }

  /// Emite una secuencia periódica simulando latidos N, V y S en STATUS para validar la UI.
  void iniciarSecuenciaClinicaSimulada({
    Duration intervalo = const Duration(milliseconds: 500),
  }) {
    _timerSimulacion?.cancel();
    const pasos = [
      (beat: 'N', conf: 0.962, bpm: 72, rr: 833, rhythm: 1),
      (beat: 'V', conf: 0.894, bpm: 88, rr: 682, rhythm: 4),
      (beat: 'S', conf: 0.615, bpm: 79, rr: 759, rhythm: 1),
    ];
    _timerSimulacion = Timer.periodic(intervalo, (_) {
      if (!conectado) return;
      final p = pasos[_indicePasoSimulado % pasos.length];
      _indicePasoSimulado++;
      emitirEstadoSimulado(
        beatClass: p.beat,
        confidence: p.conf,
        bpm: p.bpm,
        rrMs: p.rr,
        rhythmClass: p.rhythm,
      );
    });
  }

  void detenerSecuenciaClinicaSimulada() {
    _timerSimulacion?.cancel();
    _timerSimulacion = null;
  }

  void emitirNotificacion(String charUuid, List<int> bytes) {
    _notificacionesControllers[charUuid.toLowerCase()]?.add(bytes);
  }

  @override
  Future<void> iniciarEscaneo({
    required String serviceUuid,
    Duration? tiempoLimite,
  }) async {
    _escaneandoController.add(true);
    // Emite dispositivo de prueba con el Service UUID normativo
    Future.microtask(() {
      _resultadosEscaneoController.add([
        DispositivoCardioAlert(
          id: 'AA:BB:CC:11:22:33',
          nombre: 'ECG-TINYML-2233',
          rssi: -58,
          esCardioAlert: true,
          ultimoVisto: DateTime.now(),
          esSimulado: false,
        ),
      ]);
    });
  }

  @override
  Future<void> detenerEscaneo() async {
    _escaneandoController.add(false);
  }

  @override
  Future<void> conectar(
    String dispositivoId, {
    Duration timeout = const Duration(seconds: 15),
  }) async {
    intentosConectar++;
    if (fallosConexionRestantes > 0) {
      fallosConexionRestantes--;
      throw Exception('Fallo de conexión simulado (restantes: $fallosConexionRestantes)');
    }
    conectado = true;
    _obtenerConexionController(dispositivoId).add(true);
  }

  @override
  Future<void> desconectar(String dispositivoId) async {
    detenerSecuenciaClinicaSimulada();
    conectado = false;
    _obtenerConexionController(dispositivoId).add(false);
  }

  StreamController<bool> _obtenerConexionController(String id) {
    return _conexionesControllers.putIfAbsent(
      id,
      () => StreamController<bool>.broadcast(),
    );
  }

  @override
  Stream<bool> escucharEstadoConexion(String dispositivoId) {
    return _obtenerConexionController(dispositivoId).stream;
  }

  @override
  Future<int> solicitarMtu(String dispositivoId, int mtuDeseado) async {
    if (simularFalloMtu) {
      return 23; // Falla deliberadamente retornando el MTU por defecto
    }
    return mtuConfigurado;
  }

  @override
  Future<List<String>> descubrirCaracteristicas(
    String dispositivoId,
    String serviceUuid,
  ) async {
    if (simularCaracteristicaFaltante) {
      // Falta la característica CONTROL a propósito
      return [
        BleProtocolConstants.ecgDataCharUuid.toLowerCase(),
        BleProtocolConstants.alertCharUuid.toLowerCase(),
        BleProtocolConstants.statusCharUuid.toLowerCase(),
        BleProtocolConstants.deviceInfoCharUuid.toLowerCase(),
      ];
    }

    return [
      BleProtocolConstants.ecgDataCharUuid.toLowerCase(),
      BleProtocolConstants.alertCharUuid.toLowerCase(),
      BleProtocolConstants.statusCharUuid.toLowerCase(),
      BleProtocolConstants.deviceInfoCharUuid.toLowerCase(),
      BleProtocolConstants.controlCharUuid.toLowerCase(),
    ];
  }

  @override
  Future<List<int>> leerCaracteristica(
    String dispositivoId,
    String serviceUuid,
    String charUuid,
  ) async {
    if (charUuid.toLowerCase() == BleProtocolConstants.deviceInfoCharUuid.toLowerCase()) {
      // JSON de DEVICE_INFO según sample_messages.json oficial (o personalizado para pruebas)
      const jsonDeviceInfo = '{"v":1,"type":"device_info","device_id":"ESP32-TEST","fw_version":"1.0.0",'
          '"hw_model":"ESP32-WROOM-32","sample_rate_hz":360.0,"sample_format":"int16",'
          '"adc_bits":12,"mv_per_count":0.005,"leads":1,"simulated":false}';
      return utf8.encode(deviceInfoJson ?? jsonDeviceInfo);
    }
    return [];
  }

  @override
  Future<Stream<List<int>>> suscribirNotificaciones(
    String dispositivoId,
    String serviceUuid,
    String charUuid,
  ) async {
    final key = charUuid.toLowerCase();
    final controller = _notificacionesControllers.putIfAbsent(
      key,
      () => StreamController<List<int>>.broadcast(),
    );
    return controller.stream;
  }

  @override
  Future<void> escribirCaracteristica(
    String dispositivoId,
    String serviceUuid,
    String charUuid,
    List<int> bytes, {
    bool sinRespuesta = false,
  }) async {
    final str = utf8.decode(bytes);
    comandosEscritos.add(str);
    if (emitirTelemetriaAutomatica) {
      if (str.contains(BleProtocolConstants.cmdStartStream)) {
        iniciarSecuenciaClinicaSimulada();
      } else if (str.contains(BleProtocolConstants.cmdStopStream)) {
        detenerSecuenciaClinicaSimulada();
      }
    }
  }

  @override
  Future<bool> solicitarEncenderBluetooth() async {
    encendido = true;
    _estadoAdaptadorController.add(true);
    return true;
  }

  void dispose() {
    detenerSecuenciaClinicaSimulada();
    _estadoAdaptadorController.close();
    _resultadosEscaneoController.close();
    _escaneandoController.close();
    for (final c in _conexionesControllers.values) {
      c.close();
    }
    for (final c in _notificacionesControllers.values) {
      c.close();
    }
  }
}
