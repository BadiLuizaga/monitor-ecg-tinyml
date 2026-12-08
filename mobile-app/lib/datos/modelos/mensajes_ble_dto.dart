// DTOs para mensajes JSON (DEVICE_INFO, ALERT, STATUS, CONTROL, cmd_ack).
// Especificación: communication/ble/ble_spec.md §5 y communication/protocol/message_schema.json.

import 'dart:convert';
import 'dart:typed_data';

import '../../nucleo/constantes/constantes_protocolo_ble.dart';
import '../../nucleo/errores/excepciones_protocolo.dart';
import '../../dominio/entidades/evento_alerta.dart';
import '../../dominio/entidades/informacion_dispositivo.dart';
import '../../dominio/entidades/estado_dispositivo.dart';

/// DTO para lectura de la característica DEVICE_INFO (JSON, long read).
class DeviceInfoDto {
  final int version;
  final String deviceId;
  final String fwVersion;
  final String hwModel;
  final double sampleRateHz;
  final String sampleFormat;
  final int? adcBits;
  final double? mvPerCount;
  final int leads;
  final bool simulated;

  const DeviceInfoDto({
    required this.version,
    required this.deviceId,
    required this.fwVersion,
    required this.hwModel,
    required this.sampleRateHz,
    required this.sampleFormat,
    this.adcBits,
    this.mvPerCount,
    required this.leads,
    required this.simulated,
  });

  factory DeviceInfoDto.fromJson(Map<String, dynamic> json) {
    final v = json['v'] as int?;
    if (v != BleProtocolConstants.protocolVersion) {
      throw MalformedPacketException(
        'Versión no soportada en device_info: $v',
      );
    }
    final type = json['type'] as String?;
    if (type != 'device_info') {
      throw MalformedPacketException(
        'Tipo de mensaje inesperado: $type (se esperaba device_info)',
      );
    }

    return DeviceInfoDto(
      version: v!,
      deviceId: json['device_id'] as String? ?? 'UNKNOWN',
      fwVersion: json['fw_version'] as String? ?? '0.0.0',
      hwModel: json['hw_model'] as String? ?? 'TBD',
      sampleRateHz: (json['sample_rate_hz'] as num).toDouble(),
      sampleFormat: json['sample_format'] as String? ?? 'int16',
      adcBits: json['adc_bits'] as int?,
      mvPerCount: (json['mv_per_count'] as num?)?.toDouble(),
      leads: json['leads'] as int? ?? 1,
      simulated: json['simulated'] as bool? ?? false,
    );
  }

  DeviceInfo toDomain() {
    return DeviceInfo(
      deviceId: deviceId,
      fwVersion: fwVersion,
      hwModel: hwModel,
      sampleRateHz: sampleRateHz,
      sampleFormat: sampleFormat,
      adcBits: adcBits,
      mvPerCount: mvPerCount,
      leads: leads,
      simulated: simulated,
    );
  }
}

/// DTO para notificación de la característica ALERT (JSON, max 180B).
class AlertDto {
  final int version;
  final int eventId;
  final String event;
  final String beatClass;
  final double confidence;
  final int sampleIndex;
  final bool simulated;

  const AlertDto({
    required this.version,
    required this.eventId,
    required this.event,
    required this.beatClass,
    required this.confidence,
    required this.sampleIndex,
    required this.simulated,
  });

  factory AlertDto.fromJson(Map<String, dynamic> json) {
    final v = json['v'] as int?;
    if (v != BleProtocolConstants.protocolVersion) {
      throw MalformedPacketException('Versión no soportada en alert: $v');
    }
    final type = json['type'] as String?;
    if (type != 'alert') {
      throw MalformedPacketException(
        'Tipo de mensaje inesperado: $type (se esperaba alert)',
      );
    }

    return AlertDto(
      version: v!,
      eventId: json['event_id'] as int,
      event: json['event'] as String,
      beatClass: json['beat_class'] as String,
      confidence: (json['confidence'] as num).toDouble(),
      sampleIndex: json['sample_index'] as int,
      simulated: json['simulated'] as bool? ?? false,
    );
  }

  AlertEvent toDomain() {
    return AlertEvent(
      eventId: eventId,
      event: event,
      beatClass: beatClass,
      confidence: confidence,
      sampleIndex: sampleIndex,
      simulated: simulated,
    );
  }
}

/// DTO para notificación o lectura de la característica STATUS (JSON, max 180B).
class StatusDto {
  final int version;
  final String state;
  final int errorCode;
  final String error;
  final int uptimeMs;
  final int? batteryPct;
  final int? bpm;
  final int? rrMs;
  final int? rhythmClass;
  final String? beatClass;
  final double? confidence;

  const StatusDto({
    required this.version,
    required this.state,
    required this.errorCode,
    required this.error,
    required this.uptimeMs,
    this.batteryPct,
    this.bpm,
    this.rrMs,
    this.rhythmClass,
    this.beatClass,
    this.confidence,
  });

  factory StatusDto.fromJson(Map<String, dynamic> json) {
    final v = json['v'] as int?;
    if (v != BleProtocolConstants.protocolVersion) {
      throw MalformedPacketException('Versión no soportada en status: $v');
    }
    final type = json['type'] as String?;
    if (type != 'status') {
      throw MalformedPacketException(
        'Tipo de mensaje inesperado: $type (se esperaba status)',
      );
    }

    return StatusDto(
      version: v!,
      state: json['state'] as String,
      errorCode: json['error_code'] as int,
      error: json['error'] as String,
      uptimeMs: json['uptime_ms'] as int,
      batteryPct: json['battery_pct'] as int?,
      bpm: json['bpm'] as int?,
      rrMs: json['rr_ms'] as int? ?? json['rr'] as int?,
      rhythmClass: json['rhythm_class'] as int? ?? json['clase'] as int?,
      beatClass: json['beat_class'] as String?,
      confidence: (json['confidence'] as num?)?.toDouble(),
    );
  }

  DeviceStatus toDomain() {
    return DeviceStatus(
      state: state,
      errorCode: errorCode,
      error: error,
      uptimeMs: uptimeMs,
      batteryPct: batteryPct,
      bpm: bpm,
      rrMs: rrMs,
      rhythmClass: rhythmClass,
      beatClass: beatClass,
      confidence: confidence,
    );
  }
}

/// DTO para acuse de recibo cmd_ack emitido por STATUS.
class CommandAckDto {
  final int version;
  final int cmdId;
  final bool ok;
  final int errorCode;

  const CommandAckDto({
    required this.version,
    required this.cmdId,
    required this.ok,
    required this.errorCode,
  });

  factory CommandAckDto.fromJson(Map<String, dynamic> json) {
    final v = json['v'] as int?;
    if (v != BleProtocolConstants.protocolVersion) {
      throw MalformedPacketException('Versión no soportada en cmd_ack: $v');
    }
    final type = json['type'] as String?;
    if (type != 'cmd_ack') {
      throw MalformedPacketException(
        'Tipo de mensaje inesperado: $type (se esperaba cmd_ack)',
      );
    }

    return CommandAckDto(
      version: v!,
      cmdId: json['cmd_id'] as int,
      ok: json['ok'] as bool,
      errorCode: json['error_code'] as int,
    );
  }

  CommandAck toDomain() {
    return CommandAck(
      cmdId: cmdId,
      ok: ok,
      errorCode: errorCode,
    );
  }
}

/// DTO para comandos escritos hacia la característica CONTROL (write).
class ControlCommandDto {
  final int version;
  final String cmd;
  final int cmdId;
  final int? eventId;

  const ControlCommandDto._({
    required this.version,
    required this.cmd,
    required this.cmdId,
    this.eventId,
  });

  /// Crea comando start_stream: {"v":1,"type":"cmd","cmd":"start_stream","cmd_id":N}
  factory ControlCommandDto.startStream({required int cmdId}) {
    return ControlCommandDto._(
      version: BleProtocolConstants.protocolVersion,
      cmd: BleProtocolConstants.cmdStartStream,
      cmdId: cmdId,
    );
  }

  /// Crea comando stop_stream: {"v":1,"type":"cmd","cmd":"stop_stream","cmd_id":N}
  factory ControlCommandDto.stopStream({required int cmdId}) {
    return ControlCommandDto._(
      version: BleProtocolConstants.protocolVersion,
      cmd: BleProtocolConstants.cmdStopStream,
      cmdId: cmdId,
    );
  }

  /// Crea comando ack_alert: {"v":1,"type":"cmd","cmd":"ack_alert","cmd_id":N,"event_id":eventId}
  factory ControlCommandDto.ackAlert({
    required int cmdId,
    required int eventId,
  }) {
    return ControlCommandDto._(
      version: BleProtocolConstants.protocolVersion,
      cmd: BleProtocolConstants.cmdAckAlert,
      cmdId: cmdId,
      eventId: eventId,
    );
  }

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'v': version,
      'type': BleProtocolConstants.cmdType,
      'cmd': cmd,
      'cmd_id': cmdId,
    };
    if (eventId != null) {
      map['event_id'] = eventId;
    }
    return map;
  }

  /// Serializa a JSON compacto en UTF-8 y valida que no exceda 180 bytes.
  Uint8List toUtf8Bytes() {
    final jsonStr = jsonEncode(toJson());
    final bytes = utf8.encode(jsonStr);
    if (bytes.length > BleProtocolConstants.jsonMaxNotifyBytes) {
      throw InvalidCommandException(
        'El comando serializado excede ${BleProtocolConstants.jsonMaxNotifyBytes} bytes: ${bytes.length} bytes',
      );
    }
    return Uint8List.fromList(bytes);
  }

  String toJsonString() => jsonEncode(toJson());
}
