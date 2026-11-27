// Entidad de dominio que representa los parámetros técnicos de identificación del sensor.

class DeviceInfo {
  final String deviceId;
  final String fwVersion;
  final String hwModel;
  final double sampleRateHz;
  final String sampleFormat;
  final int? adcBits;
  final double? mvPerCount;
  final int leads;
  final bool simulated;

  const DeviceInfo({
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

  bool get isCalibrated => mvPerCount != null && mvPerCount! > 0;

  @override
  String toString() =>
      'DeviceInfo(id: $deviceId, fw: $fwVersion, hw: $hwModel, fs: $sampleRateHz Hz, mvPerCount: $mvPerCount, sim: $simulated)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DeviceInfo &&
          runtimeType == other.runtimeType &&
          deviceId == other.deviceId &&
          fwVersion == other.fwVersion &&
          hwModel == other.hwModel &&
          sampleRateHz == other.sampleRateHz &&
          sampleFormat == other.sampleFormat &&
          adcBits == other.adcBits &&
          mvPerCount == other.mvPerCount &&
          leads == other.leads &&
          simulated == other.simulated;

  @override
  int get hashCode =>
      deviceId.hashCode ^
      fwVersion.hashCode ^
      hwModel.hashCode ^
      sampleRateHz.hashCode ^
      mvPerCount.hashCode ^
      simulated.hashCode;
}
