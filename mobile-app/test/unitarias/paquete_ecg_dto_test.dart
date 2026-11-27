// Pruebas unitarias para EcgPacketDto y decodificación binaria Little-Endian.
// Utiliza los tres fixtures oficiales exactos de communication/examples/sample_messages.json.

import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';

import 'package:ecg_monitor/nucleo/constantes/constantes_protocolo_ble.dart';
import 'package:ecg_monitor/nucleo/errores/excepciones_protocolo.dart';
import 'package:ecg_monitor/datos/modelos/paquete_ecg_dto.dart';

Uint8List hexToBytes(String hex) {
  final cleanHex = hex.replaceAll(' ', '');
  final bytes = Uint8List(cleanHex.length ~/ 2);
  for (var i = 0; i < cleanHex.length; i += 2) {
    bytes[i ~/ 2] = int.parse(cleanHex.substring(i, i + 2), radix: 16);
  }
  return bytes;
}

Uint8List buildSyntheticPacket({
  int version = 1,
  int packetType = 1,
  int seq = 0,
  int firstSampleIndex = 0,
  int sampleCount = 1,
  int flags = 0,
  List<int>? samples,
}) {
  final count = samples?.length ?? sampleCount;
  final totalBytes = BleProtocolConstants.ecgHeaderSize + (count * 2);
  final buffer = Uint8List(totalBytes);
  final bd = ByteData.sublistView(buffer);

  bd.setUint8(0, version);
  bd.setUint8(1, packetType);
  bd.setUint16(2, seq, Endian.little);
  bd.setUint32(4, firstSampleIndex, Endian.little);
  bd.setUint8(8, count);
  bd.setUint8(9, flags);

  if (samples != null) {
    for (var i = 0; i < samples.length; i++) {
      bd.setInt16(10 + (i * 2), samples[i], Endian.little);
    }
  }

  return buffer;
}

void main() {
  group('EcgPacketDto - Fixtures Oficiales de sample_messages.json', () {
    test('Fixture 1: MTU 23 con 5 muestras [12, 15, 20, 31, 55]', () {
      const hex = '010100000000000005000c000f0014001f003700';
      final bytes = hexToBytes(hex);

      final packet = EcgPacketDto.fromBytes(bytes);

      expect(packet.version, equals(1));
      expect(packet.packetType, equals(1));
      expect(packet.seq, equals(0));
      expect(packet.firstSampleIndex, equals(0));
      expect(packet.sampleCount, equals(5));
      expect(packet.flags, equals(0));
      expect(packet.isLeadOff, isFalse);
      expect(packet.isSimulated, isFalse);
      expect(packet.isSourceOverflow, isFalse);
      expect(packet.isSaturated, isFalse);
      expect(packet.samples, equals([12, 15, 20, 31, 55]));

      final domain = packet.toDomain();
      expect(domain.sequenceNumber, equals(0));
      expect(domain.firstSampleIndex, equals(0));
      expect(domain.sampleCount, equals(5));
      expect(domain.lastSampleIndex, equals(4));
      expect(domain.samples, equals([12, 15, 20, 31, 55]));
    });

    test('Fixture 2: Secuencia 1 con muestras int16 negativas [-30, -12]', () {
      const hex = '010101000500000005008c00d2005f00e2fff4ff';
      final bytes = hexToBytes(hex);

      final packet = EcgPacketDto.fromBytes(bytes);

      expect(packet.version, equals(1));
      expect(packet.packetType, equals(1));
      expect(packet.seq, equals(1));
      expect(packet.firstSampleIndex, equals(5));
      expect(packet.sampleCount, equals(5));
      expect(packet.flags, equals(0));
      expect(packet.samples, equals([140, 210, 95, -30, -12]));
    });

    test('Fixture 3: Pérdida de paquetes y flag LEAD_OFF (bit 0 = 1)', () {
      const hex = '0101070023000000050100000000000000000000';
      final bytes = hexToBytes(hex);

      final packet = EcgPacketDto.fromBytes(bytes);

      expect(packet.seq, equals(7));
      expect(packet.firstSampleIndex, equals(35)); // 0x23 == 35
      expect(packet.sampleCount, equals(5));
      expect(packet.flags, equals(1));
      expect(packet.isLeadOff, isTrue);
      expect(packet.isSimulated, isFalse);
      expect(packet.samples, equals([0, 0, 0, 0, 0]));

      final domain = packet.toDomain();
      expect(domain.isLeadOff, isTrue);
      expect(domain.sequenceNumber, equals(7));
      expect(domain.firstSampleIndex, equals(35));
    });
  });

  group('EcgPacketDto - Validación de Paquetes Truncados y Longitud', () {
    test('Rechaza buffers menores a 10 bytes de cabecera', () {
      expect(
        () => EcgPacketDto.fromBytes(Uint8List(0)),
        throwsA(isA<MalformedPacketException>()),
      );
      expect(
        () => EcgPacketDto.fromBytes(Uint8List(5)),
        throwsA(isA<MalformedPacketException>()),
      );
      expect(
        () => EcgPacketDto.fromBytes(Uint8List(9)),
        throwsA(isA<MalformedPacketException>()),
      );
    });

    test('Rechaza paquete con sample_count == 0', () {
      final bytes = buildSyntheticPacket(sampleCount: 0);
      expect(
        () => EcgPacketDto.fromBytes(bytes),
        throwsA(isA<MalformedPacketException>()),
      );
    });

    test('Rechaza paquete con longitud menor a la esperada', () {
      // Cabecera declara 5 muestras (espera 20 bytes), pero enviamos 18 bytes
      final bytes = Uint8List(18);
      final bd = ByteData.sublistView(bytes);
      bd.setUint8(0, 1);
      bd.setUint8(1, 1);
      bd.setUint8(8, 5); // 5 muestras

      expect(
        () => EcgPacketDto.fromBytes(bytes),
        throwsA(isA<MalformedPacketException>()),
      );
    });

    test('Rechaza paquete con longitud mayor a la esperada', () {
      // Cabecera declara 5 muestras (espera 20 bytes), pero enviamos 22 bytes
      final bytes = Uint8List(22);
      final bd = ByteData.sublistView(bytes);
      bd.setUint8(0, 1);
      bd.setUint8(1, 1);
      bd.setUint8(8, 5); // 5 muestras

      expect(
        () => EcgPacketDto.fromBytes(bytes),
        throwsA(isA<MalformedPacketException>()),
      );
    });

    test('Rechaza versión de protocolo no soportada', () {
      final bytes = buildSyntheticPacket(version: 2, samples: [100]);
      expect(
        () => EcgPacketDto.fromBytes(bytes),
        throwsA(isA<MalformedPacketException>()),
      );
    });

    test('Rechaza packet_type no soportado', () {
      final bytes = buildSyntheticPacket(packetType: 99, samples: [100]);
      expect(
        () => EcgPacketDto.fromBytes(bytes),
        throwsA(isA<MalformedPacketException>()),
      );
    });
  });

  group('EcgPacketDto - Interpretación Completa de Flags', () {
    test('Flag LEAD_OFF (bit 0 = 0x01)', () {
      final bytes = buildSyntheticPacket(flags: 0x01, samples: [0]);
      final packet = EcgPacketDto.fromBytes(bytes);
      expect(packet.isLeadOff, isTrue);
      expect(packet.isSourceOverflow, isFalse);
      expect(packet.isSimulated, isFalse);
      expect(packet.isSaturated, isFalse);
    });

    test('Flag SOURCE_OVERFLOW (bit 1 = 0x02)', () {
      final bytes = buildSyntheticPacket(flags: 0x02, samples: [0]);
      final packet = EcgPacketDto.fromBytes(bytes);
      expect(packet.isLeadOff, isFalse);
      expect(packet.isSourceOverflow, isTrue);
      expect(packet.isSimulated, isFalse);
      expect(packet.isSaturated, isFalse);
    });

    test('Flag SIMULATED (bit 2 = 0x04)', () {
      final bytes = buildSyntheticPacket(flags: 0x04, samples: [0]);
      final packet = EcgPacketDto.fromBytes(bytes);
      expect(packet.isLeadOff, isFalse);
      expect(packet.isSourceOverflow, isFalse);
      expect(packet.isSimulated, isTrue);
      expect(packet.isSaturated, isFalse);
    });

    test('Flag SATURATED (bit 3 = 0x08)', () {
      final bytes = buildSyntheticPacket(flags: 0x08, samples: [0]);
      final packet = EcgPacketDto.fromBytes(bytes);
      expect(packet.isLeadOff, isFalse);
      expect(packet.isSourceOverflow, isFalse);
      expect(packet.isSimulated, isFalse);
      expect(packet.isSaturated, isTrue);
    });

    test('Flags combinados (0x0F: todos activos)', () {
      final bytes = buildSyntheticPacket(flags: 0x0F, samples: [0]);
      final packet = EcgPacketDto.fromBytes(bytes);
      expect(packet.isLeadOff, isTrue);
      expect(packet.isSourceOverflow, isTrue);
      expect(packet.isSimulated, isTrue);
      expect(packet.isSaturated, isTrue);
    });
  });

  group('EcgPacketDto - Rango Extremo int16', () {
    test('Decodifica límites mínimos y máximos de int16 (-32768 y 32767)', () {
      final bytes = buildSyntheticPacket(
        samples: [-32768, -1, 0, 1, 32767],
      );
      final packet = EcgPacketDto.fromBytes(bytes);
      expect(packet.samples, equals([-32768, -1, 0, 1, 32767]));
    });
  });

  group('EcgPacketDto - Cálculos de Secuencia y Wraparound', () {
    test('Calcula paquetes perdidos secuenciales sin pérdida', () {
      expect(EcgPacketDto.calculateLostPackets(0, 1), equals(0));
      expect(EcgPacketDto.calculateLostPackets(100, 101), equals(0));
    });

    test('Calcula paquetes perdidos ante salto de secuencia', () {
      // De seq 1 a 7 hubo 5 paquetes perdidos (seq 2, 3, 4, 5, 6)
      expect(EcgPacketDto.calculateLostPackets(1, 7), equals(5));
    });

    test('Calcula paquetes perdidos en wraparound uint16 (65535 a 0)', () {
      // 65535 -> 0 es consecutivo: 0 paquetes perdidos
      expect(EcgPacketDto.calculateLostPackets(65535, 0), equals(0));
      // 65534 -> 1 perdió seq 65535 y 0 (2 paquetes perdidos)
      expect(EcgPacketDto.calculateLostPackets(65534, 1), equals(2));
    });

    test('Calcula muestras perdidas sin pérdida', () {
      final lost = EcgPacketDto.calculateLostSamples(
        prevFirstIndex: 0,
        prevCount: 5,
        currentFirstIndex: 5,
      );
      expect(lost, equals(0));
    });

    test('Calcula muestras perdidas con salto (ejemplo Fixture 2 a 3)', () {
      // Fixture 2 terminó en idx 5 con count 5 (siguiente esperada: 10)
      // Fixture 3 arranca en idx 35
      final lost = EcgPacketDto.calculateLostSamples(
        prevFirstIndex: 5,
        prevCount: 5,
        currentFirstIndex: 35,
      );
      expect(lost, equals(25)); // 25 muestras perdidas
    });

    test('Calcula muestras perdidas con wraparound uint32', () {
      // Índice previo cerca del límite 2^32 - 1 (4294967295)
      const prevFirstIndex = 4294967290;
      const prevCount = 10; // Próxima esperada: (4294967290 + 10) % 2^32 = 4
      final lost = EcgPacketDto.calculateLostSamples(
        prevFirstIndex: prevFirstIndex,
        prevCount: prevCount,
        currentFirstIndex: 4,
      );
      expect(lost, equals(0));

      final lostWithGap = EcgPacketDto.calculateLostSamples(
        prevFirstIndex: prevFirstIndex,
        prevCount: prevCount,
        currentFirstIndex: 14,
      );
      expect(lostWithGap, equals(10));
    });
  });
}
