// Pruebas unitarias para DTOs de mensajes JSON y comandos CONTROL.
// Valida esquemas JSON contra message_schema.json y sample_messages.json.

import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';

import 'package:ecg_monitor/nucleo/constantes/constantes_protocolo_ble.dart';
import 'package:ecg_monitor/nucleo/errores/excepciones_protocolo.dart';
import 'package:ecg_monitor/datos/modelos/mensajes_ble_dto.dart';

void main() {
  group('DeviceInfoDto - Parser JSON', () {
    test('Decodifica DEVICE_INFO de sample_messages.json correctamente', () {
      final json = {
        'v': 1,
        'type': 'device_info',
        'device_id': 'ECG-TINYML-1A2B',
        'fw_version': '0.1.0',
        'hw_model': 'SIMULATOR',
        'sample_rate_hz': 360,
        'sample_format': 'int16',
        'adc_bits': null,
        'mv_per_count': 0.005,
        'leads': 1,
        'simulated': true,
      };

      final dto = DeviceInfoDto.fromJson(json);

      expect(dto.version, equals(1));
      expect(dto.deviceId, equals('ECG-TINYML-1A2B'));
      expect(dto.fwVersion, equals('0.1.0'));
      expect(dto.hwModel, equals('SIMULATOR'));
      expect(dto.sampleRateHz, equals(360.0));
      expect(dto.sampleFormat, equals('int16'));
      expect(dto.adcBits, isNull);
      expect(dto.mvPerCount, equals(0.005));
      expect(dto.leads, equals(1));
      expect(dto.simulated, isTrue);

      final domain = dto.toDomain();
      expect(domain.isCalibrated, isTrue);
      expect(domain.deviceId, equals('ECG-TINYML-1A2B'));
    });

    test('Maneja dispositivo no calibrado (mv_per_count == null)', () {
      final json = {
        'v': 1,
        'type': 'device_info',
        'device_id': 'ECG-TINYML-DEMO',
        'fw_version': '0.1.0',
        'hw_model': 'TBD',
        'sample_rate_hz': 360,
        'sample_format': 'int16',
        'adc_bits': null,
        'mv_per_count': null,
        'leads': 1,
        'simulated': false,
      };

      final dto = DeviceInfoDto.fromJson(json);
      final domain = dto.toDomain();

      expect(domain.isCalibrated, isFalse);
      expect(domain.mvPerCount, isNull);
    });

    test('Rechaza versión distinta a 1', () {
      final json = {'v': 2, 'type': 'device_info'};
      expect(
        () => DeviceInfoDto.fromJson(json),
        throwsA(isA<MalformedPacketException>()),
      );
    });
  });

  group('AlertDto - Parser JSON de Alertas', () {
    test('Decodifica evento arrhythmia_suspected de sample_messages.json', () {
      final json = {
        'v': 1,
        'type': 'alert',
        'event_id': 42,
        'event': 'arrhythmia_suspected',
        'beat_class': 'V',
        'confidence': 0.91,
        'sample_index': 123456,
        'simulated': false,
      };

      final dto = AlertDto.fromJson(json);

      expect(dto.version, equals(1));
      expect(dto.eventId, equals(42));
      expect(dto.event, equals('arrhythmia_suspected'));
      expect(dto.beatClass, equals('V'));
      expect(dto.confidence, equals(0.91));
      expect(dto.sampleIndex, equals(123456));
      expect(dto.simulated, isFalse);

      final domain = dto.toDomain();
      expect(domain.isArrhythmiaSuspected, isTrue);
      expect(domain.isVentricularSuspect, isTrue);
      expect(domain.isLeadOff, isFalse);
    });

    test('Decodifica evento lead_off de sample_messages.json', () {
      final json = {
        'v': 1,
        'type': 'alert',
        'event_id': 43,
        'event': 'lead_off',
        'beat_class': '-',
        'confidence': 0.0,
        'sample_index': 21780,
        'simulated': false,
      };

      final dto = AlertDto.fromJson(json);
      final domain = dto.toDomain();

      expect(domain.isLeadOff, isTrue);
      expect(domain.isArrhythmiaSuspected, isFalse);
      expect(domain.beatClass, equals('-'));
    });
  });

  group('StatusDto y CommandAckDto - Parser JSON', () {
    test('Decodifica status de streaming de sample_messages.json', () {
      final json = {
        'v': 1,
        'type': 'status',
        'state': 'streaming',
        'error_code': 0,
        'error': 'OK',
        'uptime_ms': 1520,
      };

      final dto = StatusDto.fromJson(json);
      expect(dto.state, equals('streaming'));
      expect(dto.errorCode, equals(0));
      expect(dto.error, equals('OK'));
      expect(dto.uptimeMs, equals(1520));

      final domain = dto.toDomain();
      expect(domain.isStreaming, isTrue);
      expect(domain.isOk, isTrue);
      expect(domain.isLeadOff, isFalse);
      expect(domain.beatClass, isNull);
      expect(domain.confidence, isNull);
    });

    test('Decodifica status completo con beat_class, confidence, bpm, rr_ms y rhythm_class', () {
      final json = {
        'v': 1,
        'type': 'status',
        'state': 'streaming',
        'error_code': 0,
        'error': 'OK',
        'uptime_ms': 4200,
        'bpm': 74,
        'rr_ms': 810,
        'rhythm_class': 1,
        'beat_class': 'N',
        'confidence': 0.945,
      };

      final dto = StatusDto.fromJson(json);
      expect(dto.bpm, equals(74));
      expect(dto.rrMs, equals(810));
      expect(dto.rhythmClass, equals(1));
      expect(dto.beatClass, equals('N'));
      expect(dto.confidence, closeTo(0.945, 0.0001));

      final domain = dto.toDomain();
      expect(domain.beatClass, equals('N'));
      expect(domain.confidence, closeTo(0.945, 0.0001));
      expect(domain.isSensorUnavailable, isFalse);
    });

    test('Decodifica status con error 13 SENSOR_UNAVAILABLE sin beat_class', () {
      final json = {
        'v': 1,
        'type': 'status',
        'state': 'error',
        'error_code': BleProtocolConstants.errorSensorUnavailable,
        'error': 'ECG_SENSOR_UNAVAILABLE',
        'uptime_ms': 300,
      };

      final dto = StatusDto.fromJson(json);
      final domain = dto.toDomain();
      expect(domain.errorCode, equals(13));
      expect(domain.isSensorUnavailable, isTrue);
      expect(domain.beatClass, isNull);
    });

    test('Decodifica cmd_ack exitoso de sample_messages.json', () {
      final json = {
        'v': 1,
        'type': 'cmd_ack',
        'cmd_id': 1,
        'ok': true,
        'error_code': 0,
      };

      final dto = CommandAckDto.fromJson(json);
      expect(dto.cmdId, equals(1));
      expect(dto.ok, isTrue);
      expect(dto.errorCode, equals(0));

      final domain = dto.toDomain();
      expect(domain.isSuccess, isTrue);
    });

    test('Decodifica cmd_ack con error de sample_messages.json', () {
      final json = {
        'v': 1,
        'type': 'cmd_ack',
        'cmd_id': -1,
        'ok': false,
        'error_code': 40,
      };

      final dto = CommandAckDto.fromJson(json);
      final domain = dto.toDomain();

      expect(domain.isSuccess, isFalse);
      expect(domain.cmdId, equals(-1));
      expect(domain.errorCode, equals(40)); // INVALID_COMMAND
    });
  });

  group('ControlCommandDto - Serialización de Comandos CONTROL', () {
    test('Genera start_stream con esquema normativo exacto', () {
      final cmd = ControlCommandDto.startStream(cmdId: 1);
      final jsonMap = cmd.toJson();

      expect(
        jsonMap,
        equals({
          'v': 1,
          'type': 'cmd',
          'cmd': 'start_stream',
          'cmd_id': 1,
        }),
      );

      final bytes = cmd.toUtf8Bytes();
      expect(bytes.length, lessThanOrEqualTo(BleProtocolConstants.jsonMaxNotifyBytes));

      final decoded = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      expect(decoded['v'], equals(1));
      expect(decoded['type'], equals('cmd'));
      expect(decoded['cmd'], equals('start_stream'));
      expect(decoded['cmd_id'], equals(1));
    });

    test('Genera stop_stream con esquema normativo exacto', () {
      final cmd = ControlCommandDto.stopStream(cmdId: 2);
      final jsonMap = cmd.toJson();

      expect(
        jsonMap,
        equals({
          'v': 1,
          'type': 'cmd',
          'cmd': 'stop_stream',
          'cmd_id': 2,
        }),
      );

      final bytes = cmd.toUtf8Bytes();
      expect(bytes.length, lessThanOrEqualTo(BleProtocolConstants.jsonMaxNotifyBytes));
    });

    test('Genera ack_alert con event_id obligatorio', () {
      final cmd = ControlCommandDto.ackAlert(cmdId: 3, eventId: 42);
      final jsonMap = cmd.toJson();

      expect(
        jsonMap,
        equals({
          'v': 1,
          'type': 'cmd',
          'cmd': 'ack_alert',
          'cmd_id': 3,
          'event_id': 42,
        }),
      );

      final bytes = cmd.toUtf8Bytes();
      expect(bytes.length, lessThanOrEqualTo(BleProtocolConstants.jsonMaxNotifyBytes));

      final decoded = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      expect(decoded['cmd'], equals('ack_alert'));
      expect(decoded['event_id'], equals(42));
    });
  });
}
