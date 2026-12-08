// Entidades de dominio para el estado del dispositivo y confirmación de comandos.

class DeviceStatus {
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

  const DeviceStatus({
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

  bool get isStreaming => state == 'streaming';
  bool get isConnected => state == 'connected' || state == 'streaming';
  bool get isError => state == 'error' || errorCode != 0;
  bool get isLeadOff => errorCode == 10;
  bool get isSensorUnavailable => errorCode == 13;
  bool get isOk => errorCode == 0;

  @override
  String toString() =>
      'DeviceStatus(state: $state, errCode: $errorCode, err: $error, uptime: $uptimeMs ms, bpm: $bpm, rr: $rrMs, class: $rhythmClass, beat: $beatClass, conf: $confidence)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DeviceStatus &&
          runtimeType == other.runtimeType &&
          state == other.state &&
          errorCode == other.errorCode &&
          error == other.error &&
          uptimeMs == other.uptimeMs &&
          batteryPct == other.batteryPct &&
          bpm == other.bpm &&
          rrMs == other.rrMs &&
          rhythmClass == other.rhythmClass &&
          beatClass == other.beatClass &&
          confidence == other.confidence;

  @override
  int get hashCode =>
      state.hashCode ^
      errorCode.hashCode ^
      error.hashCode ^
      uptimeMs.hashCode ^
      batteryPct.hashCode ^
      bpm.hashCode ^
      rrMs.hashCode ^
      rhythmClass.hashCode ^
      beatClass.hashCode ^
      confidence.hashCode;
}

class CommandAck {
  final int cmdId;
  final bool ok;
  final int errorCode;

  const CommandAck({
    required this.cmdId,
    required this.ok,
    required this.errorCode,
  });

  bool get isSuccess => ok && errorCode == 0;

  @override
  String toString() => 'CommandAck(cmdId: $cmdId, ok: $ok, errorCode: $errorCode)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CommandAck &&
          runtimeType == other.runtimeType &&
          cmdId == other.cmdId &&
          ok == other.ok &&
          errorCode == other.errorCode;

  @override
  int get hashCode => cmdId.hashCode ^ ok.hashCode ^ errorCode.hashCode;
}
