/// Estados normativos de conexión y ciclo de vida Bluetooth LE para CardioAlert.
enum EstadoConexionBle {
  /// El adaptador Bluetooth no es compatible o no está presente en el hardware del teléfono.
  noDisponible,

  /// El adaptador Bluetooth está presente pero apagado en los ajustes del sistema.
  apagado,

  /// La aplicación está solicitando al usuario los permisos de sistema (BLUETOOTH_SCAN, etc.).
  solicitandoPermisos,

  /// Escaneando activamente en el aire buscando el Service UUID normativo.
  escaneando,

  /// Se ha detectado al menos un dispositivo CardioAlert compatible en el entorno.
  dispositivoEncontrado,

  /// Proceso de conexión física GATT, descubrimiento de servicios y negociación MTU en curso.
  conectando,

  /// Enlace GATT establecido, MTU >= 185 verificado, características descubiertas y listo.
  conectado,

  /// Bucle de reintento automático con backoff exponencial tras pérdida de enlace.
  reconectando,

  /// Se alcanzó el límite máximo de 10 intentos de reconexión sin éxito.
  reconexionAgotada,

  /// Proceso voluntario de cierre de conexión en curso.
  desconectando,

  /// Sin enlace Bluetooth activo (en reposo).
  desconectado,

  /// Error en cualquier punto de la comunicación (timeout, MTU insuficiente, rechazo GATT).
  errorConexion;

  /// Mensaje legible y amigable para la interfaz de usuario médica.
  String get descripcionUsuario {
    switch (this) {
      case EstadoConexionBle.noDisponible:
        return 'Bluetooth no disponible en este dispositivo';
      case EstadoConexionBle.apagado:
        return 'Bluetooth desactivado. Por favor, actívelo para continuar';
      case EstadoConexionBle.solicitandoPermisos:
        return 'Solicitando permisos de Bluetooth...';
      case EstadoConexionBle.escaneando:
        return 'Buscando monitor CardioAlert ESP32...';
      case EstadoConexionBle.dispositivoEncontrado:
        return 'Dispositivo CardioAlert detectado';
      case EstadoConexionBle.conectando:
        return 'Conectando y configurando enlace GATT...';
      case EstadoConexionBle.conectado:
        return 'Conectado al monitor CardioAlert';
      case EstadoConexionBle.reconectando:
        return 'Reconectando con el monitor CardioAlert...';
      case EstadoConexionBle.reconexionAgotada:
        return 'Reconexión automática agotada (10 intentos). Reintente manualmente';
      case EstadoConexionBle.desconectando:
        return 'Desconectando...';
      case EstadoConexionBle.desconectado:
        return 'Desconectado';
      case EstadoConexionBle.errorConexion:
        return 'Error de conexión con el dispositivo';
    }
  }

  /// Indica si hay una conexión activa y funcional.
  bool get estaConectado => this == EstadoConexionBle.conectado;

  /// Indica si hay una operación en progreso.
  bool get estaEnTransicion =>
      this == EstadoConexionBle.conectando ||
      this == EstadoConexionBle.reconectando ||
      this == EstadoConexionBle.desconectando ||
      this == EstadoConexionBle.solicitandoPermisos;
}
