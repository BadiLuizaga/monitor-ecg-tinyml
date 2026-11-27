import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';

import '../../nucleo/constantes/constantes_protocolo_ble.dart';
import '../../dominio/entidades/evento_alerta.dart';
import '../../dominio/entidades/informacion_dispositivo.dart';
import '../../dominio/entidades/estado_dispositivo.dart';
import '../../dominio/entidades/dispositivo_cardio_alert.dart';
import '../../dominio/entidades/estado_conexion_ble.dart';
import '../../dominio/repositorios/repositorio_ble.dart';
import '../../datos/repositorios/repositorio_ble_impl.dart';

/// Alias en español para compatibilidad con la arquitectura
typedef DispositivoDemo = DispositivoCardioAlert;
typedef ControladorInterfaz = AppUiController;

class AppUiController extends ChangeNotifier {
  // Repositorio BLE bajo Clean Architecture
  final RepositorioBle _repositorioBle;
  RepositorioBle get repositorioBle => _repositorioBle;

  StreamSubscription<EstadoConexionBle>? _subEstadoBle;
  StreamSubscription<List<DispositivoCardioAlert>>? _subDispositivosBle;
  StreamSubscription<bool>? _subRecepcionEcg;
  StreamSubscription<int>? _subIntentoReconexion;

  EstadoConexionBle _estadoBle = EstadoConexionBle.desconectado;
  EstadoConexionBle get estadoBle => _estadoBle;
  String? get ultimoErrorBle => _repositorioBle.ultimoError;

  bool get recepcionEcgActiva =>
      _dispositivoBleConectado != null ? _repositorioBle.recepcionEcgActiva : true;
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

  List<DispositivoCardioAlert> _dispositivosReales = [];
  List<DispositivoCardioAlert> get dispositivosReales => List.unmodifiable(_dispositivosReales);

  DispositivoCardioAlert? _dispositivoBleConectado;
  DispositivoCardioAlert? get dispositivoBleConectado => _dispositivoBleConectado;

  // Navegación
  int _currentNavigationIndex = 0;
  int get currentNavigationIndex => _currentNavigationIndex;

  void setNavigationIndex(int index) {
    if (_currentNavigationIndex == index) return;
    _currentNavigationIndex = index;
    notifyListeners();
  }

  // Estado de conexión
  bool _isConnected = false;
  bool _isScanning = false;
  bool _isStreaming = false;
  bool _isLeadOff = false;
  bool _isSimulatedData = true;

  bool get isConnected => _isConnected;
  bool get isScanning => _isScanning;
  bool get isStreaming => _isStreaming;
  bool get isLeadOff => _isLeadOff;
  bool get isSimulatedData => _isSimulatedData;

  // Getters en español para la arquitectura Luxury Health
  int get indicePestana => _currentNavigationIndex;
  void seleccionarPestana(int i) => setNavigationIndex(i);
  bool get conectado => _isConnected;
  bool get escaneando => _isScanning;
  bool get streamingActivo => _isStreaming;
  bool get electrodoDesconectado => _isLeadOff;
  bool get esSimulado => _isSimulatedData;
  int get ritmoCardiacoBpm => 72;
  List<double> get muestrasEcgMv => _ecgDisplayBuffer;
  DeviceInfo? get infoDispositivo => _deviceInfo;
  DeviceStatus? get statusDispositivo => _deviceStatus;
  List<AlertEvent> get alertasHistorico => alerts;

  /// Retorna los dispositivos reales descubiertos en el aire, más el demo virtual claramente rotulado
  List<DispositivoCardioAlert> get dispositivosEncontrados {
    final lista = <DispositivoCardioAlert>[..._dispositivosReales];
    // Dispositivo demo para pruebas sin hardware
    lista.add(const DispositivoCardioAlert(
      id: '61860001-2b45-4f52-a512-0ba5fd3bf0a4',
      nombre: 'CardioAlert ESP32 (Demo Virtual)',
      rssi: -64,
      esSimulado: true,
      esCardioAlert: true,
    ));
    return lista;
  }

  DispositivoCardioAlert? get dispositivoSeleccionado {
    if (_dispositivoBleConectado != null) return _dispositivoBleConectado;
    if (_isConnected) {
      return const DispositivoCardioAlert(
        id: '61860001-2b45-4f52-a512-0ba5fd3bf0a4',
        nombre: 'CardioAlert ESP32 (Demo Virtual)',
        rssi: -64,
        esSimulado: true,
        esCardioAlert: true,
      );
    }
    return null;
  }

  void iniciarStreaming() {
    _isStreaming = true;
    notifyListeners();
  }

  void detenerStreaming() {
    _isStreaming = false;
    notifyListeners();
  }

  void toggleLeadOffDemo() {
    _isLeadOff = !_isLeadOff;
    notifyListeners();
  }

  void conmutarLeadOff() => toggleLeadOffDemo();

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
    if (d.esSimulado) {
      connectDemoDevice();
      return;
    }

    _isScanning = false;
    notifyListeners();
    final ok = await _repositorioBle.conectar(d);
    if (ok) {
      _isConnected = true;
      _dispositivoBleConectado = d;
      _isSimulatedData = _repositorioBle.infoDispositivo?.simulated ?? false;
      notifyListeners();
    }
  }

  Future<void> desconectarDispositivo() async {
    if (_dispositivoBleConectado != null) {
      await _repositorioBle.desconectar();
      _dispositivoBleConectado = null;
      _isConnected = false;
      _isStreaming = false;
      notifyListeners();
    } else {
      disconnectDemoDevice();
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

  // Información del dispositivo activo
  DeviceInfo? _deviceInfo;
  DeviceInfo? get deviceInfo => _deviceInfo;

  DeviceStatus? _deviceStatus;
  DeviceStatus? get deviceStatus => _deviceStatus;

  // Lista de alertas experimentales (no diagnósticas)
  final List<AlertEvent> _alerts = [];
  List<AlertEvent> get alerts => List.unmodifiable(_alerts);

  // Buffer circular para visualización de osciloscopio en demo
  final List<double> _ecgDisplayBuffer = List.filled(360 * 3, 0.0); // 3 segundos a 360 Hz
  List<double> get ecgDisplayBuffer => _ecgDisplayBuffer;

  int _bufferWriteHead = 0;
  int get bufferWriteHead => _bufferWriteHead;

  AppUiController({RepositorioBle? repositorioBle})
      : _repositorioBle = repositorioBle ?? RepositorioBleImpl() {
    _populateInitialDemoAlerts();
    _generateSyntheticDemoBuffer();
    _inicializarObservadoresBle();
  }

  void _inicializarObservadoresBle() {
    _subEstadoBle = _repositorioBle.flujoEstadoConexion.listen((estado) {
      _estadoBle = estado;
      if (estado == EstadoConexionBle.conectado) {
        _isConnected = true;
        _isScanning = false;
        _dispositivoBleConectado = _repositorioBle.dispositivoConectado;
        if (_repositorioBle.infoDispositivo != null) {
          _deviceInfo = _repositorioBle.infoDispositivo;
          _isSimulatedData = _repositorioBle.infoDispositivo!.simulated;
        }
      } else if (estado == EstadoConexionBle.desconectado ||
          estado == EstadoConexionBle.errorConexion ||
          estado == EstadoConexionBle.apagado ||
          estado == EstadoConexionBle.noDisponible) {
        if (_dispositivoBleConectado != null) {
          _isConnected = false;
          _isStreaming = false;
          _dispositivoBleConectado = null;
        }
      } else if (estado == EstadoConexionBle.escaneando) {
        _isScanning = true;
      }
      notifyListeners();
    });

    _subDispositivosBle = _repositorioBle.flujoDispositivos.listen((dispositivos) {
      _dispositivosReales = dispositivos;
      notifyListeners();
    });

    _subRecepcionEcg = _repositorioBle.flujoRecepcionEcg.listen((activa) {
      notifyListeners();
    });

    _subIntentoReconexion = _repositorioBle.flujoIntentoReconexion.listen((intento) {
      notifyListeners();
    });
  }

  void _populateInitialDemoAlerts() {
    _alerts.addAll([
      const AlertEvent(
        eventId: 101,
        event: 'arrhythmia_suspected',
        beatClass: 'V',
        confidence: 0.92,
        sampleIndex: 14500,
        simulated: true,
      ),
      const AlertEvent(
        eventId: 102,
        event: 'lead_off',
        beatClass: '-',
        confidence: 0.0,
        sampleIndex: 21800,
        simulated: true,
      ),
    ]);
  }

  void _generateSyntheticDemoBuffer() {
    // Genera una forma de onda ECG matemática sintética típica (P-Q-R-S-T)
    for (int i = 0; i < _ecgDisplayBuffer.length; i++) {
      final t = (i % 360) / 360.0; // Ciclo de 1 segundo (60 bpm)
      double val = 0.0;
      // Onda P
      if (t >= 0.15 && t < 0.25) {
        val += 0.15 * math.sin((t - 0.15) * math.pi / 0.10);
      }
      // Complejo QRS
      else if (t >= 0.35 && t < 0.37) {
        val -= 0.15 * math.sin((t - 0.35) * math.pi / 0.02); // Q
      } else if (t >= 0.37 && t < 0.41) {
        val += 1.0 * math.sin((t - 0.37) * math.pi / 0.04); // R
      } else if (t >= 0.41 && t < 0.44) {
        val -= 0.25 * math.sin((t - 0.41) * math.pi / 0.03); // S
      }
      // Onda T
      else if (t >= 0.55 && t < 0.70) {
        val += 0.25 * math.sin((t - 0.55) * math.pi / 0.15);
      }
      _ecgDisplayBuffer[i] = val;
    }
  }

  // Acciones UI
  void startScanDemo() {
    _isScanning = true;
    notifyListeners();
    Future.delayed(const Duration(seconds: 2), () {
      _isScanning = false;
      notifyListeners();
    });
  }

  void connectDemoDevice() {
    _isConnected = true;
    _isStreaming = true;
    _deviceInfo = const DeviceInfo(
      deviceId: '1A2B',
      fwVersion: '0.1.0-dev',
      hwModel: 'SIMULATOR', // Según sample_messages.json en simulación
      sampleRateHz: 360.0,
      sampleFormat: 'int16',
      adcBits: null, // No confirmado en hardware: no disponible
      mvPerCount: 0.005, // Calibración demo según fixture
      leads: 1,
      simulated: true,
    );
    _deviceStatus = const DeviceStatus(
      state: 'streaming',
      errorCode: BleProtocolConstants.errorOk,
      error: 'OK',
      uptimeMs: 14200,
      batteryPct: null, // Batería no confirmada en hardware: no disponible
    );
    notifyListeners();
  }

  void disconnectDemoDevice() {
    _isConnected = false;
    _isStreaming = false;
    _deviceInfo = null;
    _deviceStatus = null;
    notifyListeners();
  }

  void toggleStreaming() {
    if (!_isConnected) return;
    _isStreaming = !_isStreaming;
    notifyListeners();
  }

  void toggleLeadOff() {
    _isLeadOff = !_isLeadOff;
    notifyListeners();
  }

  void toggleSimulatedFlag() {
    _isSimulatedData = !_isSimulatedData;
    notifyListeners();
  }

  void acknowledgeAlert(int eventId) {
    _alerts.removeWhere((a) => a.eventId == eventId);
    notifyListeners();
  }

  void clearAlerts() {
    _alerts.clear();
    notifyListeners();
  }

  void advanceBufferHead(int count) {
    _bufferWriteHead = (_bufferWriteHead + count) % _ecgDisplayBuffer.length;
    notifyListeners();
  }

  @override
  void dispose() {
    _subEstadoBle?.cancel();
    _subDispositivosBle?.cancel();
    _subRecepcionEcg?.cancel();
    _subIntentoReconexion?.cancel();
    super.dispose();
  }
}
