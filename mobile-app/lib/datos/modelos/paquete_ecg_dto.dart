// Decodificador y modelo DTO para el paquete binario ECG_DATA.
// Especificación: communication/ble/ble_spec.md §4.

import 'dart:typed_data';

import '../../nucleo/constantes/constantes_protocolo_ble.dart';
import '../../nucleo/errores/excepciones_protocolo.dart';
import '../../dominio/entidades/lote_muestras_ecg.dart';

class EcgPacketDto {
  final int version;
  final int packetType;
  final int seq;
  final int firstSampleIndex;
  final int sampleCount;
  final int flags;
  final List<int> samples;

  const EcgPacketDto({
    required this.version,
    required this.packetType,
    required this.seq,
    required this.firstSampleIndex,
    required this.sampleCount,
    required this.flags,
    required this.samples,
  });

  /// Decodifica un paquete binario ECG_DATA de formato Little-Endian.
  ///
  /// Estructura de cabecera de 10 bytes:
  /// Offset 0: protocol_version (u8 == 1)
  /// Offset 1: packet_type (u8 == 1 ECG_SAMPLES)
  /// Offset 2-3: seq (u16 LE)
  /// Offset 4-7: first_sample_index (u32 LE)
  /// Offset 8: sample_count (u8 1..255)
  /// Offset 9: flags (u8)
  /// Offset 10+: samples (int16[count] LE con signo)
  factory EcgPacketDto.fromBytes(Uint8List bytes) {
    if (bytes.length < BleProtocolConstants.ecgHeaderSize) {
      throw MalformedPacketException(
        'Paquete demasiado corto (${bytes.length} bytes). Se requieren mínimo ${BleProtocolConstants.ecgHeaderSize} bytes de cabecera.',
      );
    }

    final bd = ByteData.sublistView(bytes);

    final version = bd.getUint8(0);
    if (version != BleProtocolConstants.protocolVersion) {
      throw MalformedPacketException(
        'Versión de protocolo no soportada: $version (se esperaba ${BleProtocolConstants.protocolVersion}).',
      );
    }

    final packetType = bd.getUint8(1);
    if (packetType != BleProtocolConstants.packetTypeEcgSamples) {
      throw MalformedPacketException(
        'Tipo de paquete desconocido: $packetType (se esperaba ${BleProtocolConstants.packetTypeEcgSamples} ECG_SAMPLES).',
      );
    }

    final seq = bd.getUint16(2, Endian.little);
    final firstSampleIndex = bd.getUint32(4, Endian.little);
    final sampleCount = bd.getUint8(8);
    final flags = bd.getUint8(9);

    if (sampleCount == 0) {
      throw const MalformedPacketException(
        'sample_count inválido: 0 (debe contener entre 1 y 255 muestras).',
      );
    }

    final expectedLength = BleProtocolConstants.ecgHeaderSize +
        (sampleCount * BleProtocolConstants.bytesPerSample);
    if (bytes.length != expectedLength) {
      throw MalformedPacketException(
        'Longitud inválida del paquete: se recibieron ${bytes.length} bytes, se esperaban $expectedLength para $sampleCount muestras.',
      );
    }

    final samples = List<int>.generate(
      sampleCount,
      (i) => bd.getInt16(
        BleProtocolConstants.ecgHeaderSize +
            (i * BleProtocolConstants.bytesPerSample),
        Endian.little,
      ),
      growable: false,
    );

    return EcgPacketDto(
      version: version,
      packetType: packetType,
      seq: seq,
      firstSampleIndex: firstSampleIndex,
      sampleCount: sampleCount,
      flags: flags,
      samples: samples,
    );
  }

  // Getters de banderas
  bool get isLeadOff => (flags & BleProtocolConstants.flagLeadOff) != 0;
  bool get isSourceOverflow =>
      (flags & BleProtocolConstants.flagSourceOverflow) != 0;
  bool get isSimulated => (flags & BleProtocolConstants.flagSimulated) != 0;
  bool get isSaturated => (flags & BleProtocolConstants.flagSaturated) != 0;

  /// Mapea el DTO a la entidad inmutable de dominio.
  EcgSampleBatch toDomain() {
    return EcgSampleBatch(
      sequenceNumber: seq,
      firstSampleIndex: firstSampleIndex,
      samples: samples,
      flags: flags,
      isLeadOff: isLeadOff,
      isSourceOverflow: isSourceOverflow,
      isSimulated: isSimulated,
      isSaturated: isSaturated,
    );
  }

  /// Calcula el número de paquetes perdidos entre la secuencia previa y la actual,
  /// manejando correctamente el desbordamiento de uint16 (módulo 65536).
  static int calculateLostPackets(int prevSeq, int currentSeq) {
    final diff = (currentSeq - prevSeq) & 0xFFFF;
    if (diff == 0) return 0;
    return diff - 1;
  }

  /// Calcula el número de muestras perdidas entre el lote anterior y el actual,
  /// manejando el desbordamiento de uint32 (módulo 2^32).
  static int calculateLostSamples({
    required int prevFirstIndex,
    required int prevCount,
    required int currentFirstIndex,
  }) {
    final expectedNextIndex =
        (prevFirstIndex + prevCount) % BleProtocolConstants.sampleIndexModulus;
    if (currentFirstIndex >= expectedNextIndex) {
      return currentFirstIndex - expectedNextIndex;
    } else {
      // Manejo del wraparound de 32 bits
      return (currentFirstIndex + BleProtocolConstants.sampleIndexModulus) -
          expectedNextIndex;
    }
  }
}
