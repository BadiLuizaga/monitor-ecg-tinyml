import '../../nucleo/constantes/constantes_protocolo_ble.dart';

/// Utilidad pura del dominio para filtrar y validar dispositivos Bluetooth LE
/// pertenecientes al ecosistema CardioAlert ESP32.
class FiltroDispositivosBle {
  /// UUID normativo de servicio CardioAlert (ble_spec.md §2)
  static const String uuidServicioNormativo = BleProtocolConstants.serviceUuid;

  /// Prefijo normativo del nombre anunciado (ECG-TINYML-XXXX)
  static const String prefijoNombreNormativo = 'ECG-TINYML';

  /// Determina si un dispositivo anunciado corresponde al monitor CardioAlert.
  ///
  /// Criterios de admisión:
  /// 1. Coincidencia con el Service UUID normativo (61860001-2b45-4f52-a512-0ba5fd3bf0a4).
  /// 2. O coincidencia complementaria con el nombre anunciado que contenga 'ECG-TINYML'.
  static bool esDispositivoCardioAlert({
    required List<String> serviceUuids,
    String advName = '',
    String platformName = '',
  }) {
    final uuidNorm = uuidServicioNormativo.toLowerCase();
    final tieneUuid = serviceUuids.any((u) => u.toLowerCase() == uuidNorm);

    final nombre = advName.isNotEmpty ? advName : platformName;
    final tieneNombre = nombre.toUpperCase().contains(prefijoNombreNormativo);

    return tieneUuid || tieneNombre;
  }

  /// Resuelve el nombre visual a presentar para el dispositivo detectado.
  ///
  /// Prioriza [advName], recurre a [platformName], y si ambos están vacíos
  /// genera un identificador estructurado con los últimos dígitos de la MAC/ID.
  static String resolverNombreDispositivo({
    String advName = '',
    String platformName = '',
    String id = '',
  }) {
    final advLimpio = advName.trim();
    if (advLimpio.isNotEmpty) return advLimpio;

    final platLimpio = platformName.trim();
    if (platLimpio.isNotEmpty) return platLimpio;

    // Fallback cuando el Scan Response aún no ha sido recibido
    final idLimpio = id.replaceAll(':', '').replaceAll('-', '').trim();
    final sufijo = idLimpio.length >= 4
        ? idLimpio.substring(idLimpio.length - 4).toUpperCase()
        : 'ESP32';
    return '$prefijoNombreNormativo-$sufijo';
  }
}
