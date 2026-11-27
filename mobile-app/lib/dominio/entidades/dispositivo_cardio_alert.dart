/// Entidad de dominio que representa un dispositivo Bluetooth Low Energy
/// descubierto o emparejado en el ecosistema CardioAlert ESP32.
class DispositivoCardioAlert {
  /// Dirección MAC (Android) o UUID de periférico (iOS).
  final String id;

  /// Nombre anunciado por el periférico (ejemplo normativo: 'ECG-TINYML-XXXX').
  final String nombre;

  /// Intensidad de la señal recibida en decibelios-milivatio (dBm).
  final int rssi;

  /// Indica si el anuncio incluye el UUID del servicio primario CardioAlert.
  final bool esCardioAlert;

  /// Marca temporal del último paquete publicitario recibido.
  final DateTime? ultimoVisto;

  /// Bandera para distinguir dispositivos virtuales/simulados de hardware real.
  final bool esSimulado;

  const DispositivoCardioAlert({
    required this.id,
    required this.nombre,
    required this.rssi,
    this.esCardioAlert = true,
    this.ultimoVisto,
    this.esSimulado = false,
  });

  /// Crea una copia inmutable actualizando campos específicos.
  DispositivoCardioAlert copyWith({
    String? id,
    String? nombre,
    int? rssi,
    bool? esCardioAlert,
    DateTime? ultimoVisto,
    bool? esSimulado,
  }) {
    return DispositivoCardioAlert(
      id: id ?? this.id,
      nombre: nombre ?? this.nombre,
      rssi: rssi ?? this.rssi,
      esCardioAlert: esCardioAlert ?? this.esCardioAlert,
      ultimoVisto: ultimoVisto ?? this.ultimoVisto,
      esSimulado: esSimulado ?? this.esSimulado,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DispositivoCardioAlert &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() =>
      'DispositivoCardioAlert(id: $id, nombre: $nombre, rssi: $rssi dBm, simulado: $esSimulado)';
}
