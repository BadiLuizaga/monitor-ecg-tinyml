import '../../dominio/entidades/dispositivo_cardio_alert.dart';

/// Interfaz abstracta del cliente Bluetooth Low Energy.
///
/// Desacopla la lógica de negocio y el repositorio del plugin concreto
/// de plataforma (FlutterBluePlus), permitiendo inyección de dependencias
/// y pruebas unitarias exhaustivas con fakes/mocks sin hardware físico.
abstract interface class IClienteBle {
  /// Indica si el hardware del dispositivo móvil soporta Bluetooth Low Energy.
  Future<bool> get esSoportado;

  /// Indica si el adaptador Bluetooth está actualmente encendido.
  Future<bool> get estaEncendido;

  /// Flujo reactivo del estado del adaptador Bluetooth (encendido = true, apagado = false).
  Stream<bool> get flujoEstadoAdaptador;

  /// Flujo reactivo de dispositivos detectados durante el escaneo.
  Stream<List<DispositivoCardioAlert>> get flujoResultadosEscaneo;

  /// Flujo reactivo que indica si el proceso de escaneo está activo.
  Stream<bool> get flujoEscaneando;

  /// Inicia el escaneo de radio BLE filtrado por el UUID del servicio principal.
  Future<void> iniciarEscaneo({
    required String serviceUuid,
    Duration? tiempoLimite,
  });

  /// Detiene el escaneo activo de dispositivos.
  Future<void> detenerEscaneo();

  /// Establece conexión física GATT con el periférico especificado.
  Future<void> conectar(
    String dispositivoId, {
    Duration timeout = const Duration(seconds: 15),
  });

  /// Cierra la conexión física GATT con el periférico.
  Future<void> desconectar(String dispositivoId);

  /// Flujo que notifica si el dispositivo específico continúa conectado.
  Stream<bool> escucharEstadoConexion(String dispositivoId);

  /// Solicita negociación de tamaño de MTU (Maximum Transmission Unit).
  Future<int> solicitarMtu(String dispositivoId, int mtuDeseado);

  /// Descubre los servicios y características expuestos por el periférico GATT.
  Future<List<String>> descubrirCaracteristicas(
    String dispositivoId,
    String serviceUuid,
  );

  /// Lee los bytes contenidos en una característica GATT (ejemplo: DEVICE_INFO).
  Future<List<int>> leerCaracteristica(
    String dispositivoId,
    String serviceUuid,
    String charUuid,
  );

  /// Habilita las notificaciones en una característica GATT y expone su stream de bytes.
  Future<Stream<List<int>>> suscribirNotificaciones(
    String dispositivoId,
    String serviceUuid,
    String charUuid,
  );

  /// Escribe un arreglo de bytes en una característica GATT (ejemplo: CONTROL).
  Future<void> escribirCaracteristica(
    String dispositivoId,
    String serviceUuid,
    String charUuid,
    List<int> bytes, {
    bool sinRespuesta = false,
  });

  /// Solicita al sistema Android activar el adaptador Bluetooth mediante el diálogo del sistema.
  Future<bool> solicitarEncenderBluetooth();
}
