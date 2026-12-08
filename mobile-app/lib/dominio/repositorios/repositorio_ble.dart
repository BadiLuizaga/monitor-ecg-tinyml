import '../entidades/dispositivo_cardio_alert.dart';
import '../entidades/estado_conexion_ble.dart';
import '../entidades/informacion_dispositivo.dart';

/// Contrato del repositorio de Bluetooth Low Energy (BLE) bajo Clean Architecture.
///
/// Define las operaciones e interfaces reactivas necesarias para el ciclo de vida
/// de conexión, descubrimiento GATT, negociación de MTU y streaming de datos
/// con el monitor biomédico ESP32.
abstract interface class RepositorioBle {
  /// Flujo reactivo del estado de conexión y ciclo de vida BLE.
  Stream<EstadoConexionBle> get flujoEstadoConexion;

  /// Flujo reactivo de la lista de dispositivos descubiertos en el aire sin duplicados.
  Stream<List<DispositivoCardioAlert>> get flujoDispositivos;

  /// Lista actual en memoria de dispositivos descubiertos.
  List<DispositivoCardioAlert> get dispositivosDescubiertos;

  /// Flujo reactivo de bytes crudos recibidos en la característica ECG_DATA (Notify).
  Stream<List<int>> get flujoEcgBytes;

  /// Flujo reactivo de cadenas JSON recibidas en la característica ALERT (Notify/Indicate).
  Stream<String> get flujoAlertasJson;

  /// Flujo reactivo de cadenas JSON recibidas en la característica STATUS (Read/Notify).
  Stream<String> get flujoEstadoJson;

  /// Estado actual sincrónico de la conexión BLE.
  EstadoConexionBle get estadoActual;

  /// Dispositivo actualmente conectado, o null si está desconectado.
  DispositivoCardioAlert? get dispositivoConectado;

  /// Tamaño de MTU efectivamente negociado tras la conexión (mínimo normativo 185, solicitado 247).
  int get mtuNegociado;

  /// Parámetros leídos de la característica DEVICE_INFO tras establecer enlace.
  DeviceInfo? get infoDispositivo;

  /// Descripción del último error presentado durante operaciones BLE.
  String? get ultimoError;

  /// Verifica si el hardware Bluetooth está presente y encendido.
  Future<bool> verificarDisponibilidad();

  /// Solicita al usuario los permisos de tiempo de ejecución del sistema operativo.
  Future<bool> solicitarPermisos();

  /// Inicia el escaneo pasivo o activo filtrado por el Service UUID normativo.
  Future<void> iniciarEscaneo({Duration tiempoLimite = const Duration(seconds: 10)});

  /// Detiene el escaneo activo en el aire.
  Future<void> detenerEscaneo();

  /// Conecta al dispositivo seleccionado, descubre servicios, valida características y negocia MTU.
  Future<bool> conectar(DispositivoCardioAlert dispositivo);

  /// Desconecta voluntariamente el dispositivo y libera suscripciones GATT.
  Future<void> desconectar();

  /// Solicita al sistema Android activar el adaptador Bluetooth.
  Future<bool> solicitarEncenderBluetooth();

  /// Envía un comando JSON a través de la característica CONTROL (Write).
  Future<bool> enviarComandoControl(String comandoJson);

  /// Indica si el flujo de paquetes ECG válidos se encuentra activo (Watchdog de 3 s).
  bool get recepcionEcgActiva;

  /// Flujo reactivo del estado de recepción continua de paquetes ECG.
  Stream<bool> get flujoRecepcionEcg;

  /// Número de intento de reconexión actual (0 si no está en reconexión).
  int get intentoReconexionActual;

  /// Flujo reactivo del número de intento de reconexión (1 a 10).
  Stream<int> get flujoIntentoReconexion;

  /// Cancela cualquier proceso de reconexión automática en curso.
  void cancelarReconexion();

  /// Reintenta manualmente el ciclo de conexión con el último dispositivo enlazado.
  Future<bool> reintentarReconexionManual();

  /// Libera recursos, controladores de streams y cancela suscripciones activas.
  void dispose();
}
