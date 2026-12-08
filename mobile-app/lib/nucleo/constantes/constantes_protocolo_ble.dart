// Constantes normativas del protocolo BLE CardioAlert ESP32 (v1).
// Fuente de verdad: communication/protocol/protocol_config.json y communication/ble/ble_spec.md.

abstract final class BleProtocolConstants {
  // UUIDs GATT (Provisionales según especificación)
  static const String serviceUuid = '61860001-2b45-4f52-a512-0ba5fd3bf0a4';
  static const String ecgDataCharUuid = '61860002-2b45-4f52-a512-0ba5fd3bf0a4';
  static const String alertCharUuid = '61860003-2b45-4f52-a512-0ba5fd3bf0a4';
  static const String statusCharUuid = '61860004-2b45-4f52-a512-0ba5fd3bf0a4';
  static const String deviceInfoCharUuid = '61860005-2b45-4f52-a512-0ba5fd3bf0a4';
  static const String controlCharUuid = '61860006-2b45-4f52-a512-0ba5fd3bf0a4';

  // Nombres de características
  static const String charNameEcgData = 'ECG_DATA';
  static const String charNameAlert = 'ALERT';
  static const String charNameStatus = 'STATUS';
  static const String charNameDeviceInfo = 'DEVICE_INFO';
  static const String charNameControl = 'CONTROL';

  // Parámetros de paquete binario ECG_DATA
  static const int protocolVersion = 1;
  static const int packetTypeEcgSamples = 1;
  static const int ecgHeaderSize = 10;
  static const int bytesPerSample = 2; // int16 little-endian
  static const int attOverhead = 3;
  static const int defaultMtu = 23;
  static const int minMtuForJson = 185;
  static const int requestedMtuAndroid = 247;
  static const int maxSamplesPerPacket = 255;

  // Modos de desbordamiento (wraparound)
  static const int seqModulus = 65536; // 1 << 16
  static const int sampleIndexModulus = 4294967296; // 1 << 32

  // Flags del paquete ECG (Byte 9)
  static const int flagLeadOff = 1; // Bit 0 (0x01)
  static const int flagSourceOverflow = 2; // Bit 1 (0x02)
  static const int flagSimulated = 4; // Bit 2 (0x04)
  static const int flagSaturated = 8; // Bit 3 (0x08)

  // Comandos de CONTROL
  static const String cmdType = 'cmd';
  static const String cmdStartStream = 'start_stream';
  static const String cmdStopStream = 'stop_stream';
  static const String cmdAckAlert = 'ack_alert';

  // Límites JSON
  static const int jsonMaxNotifyBytes = 180;
  static const int jsonMaxReadBytes = 512;

  // Códigos de error del protocolo
  static const int errorOk = 0;
  static const int errorLeadOff = 10;
  static const int errorSignalSaturated = 11;
  static const int errorSignalNoisy = 12;
  static const int errorSensorUnavailable = 13;
  static const int errorSampleBufferOverflow = 20;
  static const int errorBleTxQueueFull = 21;
  static const int errorModelNotLoaded = 30;
  static const int errorInferenceFailed = 31;
  static const int errorConfigMismatch = 32;
  static const int errorInvalidCommand = 40;
  static const int errorUnsupportedProtocolVersion = 41;
  static const int errorMtuTooSmall = 42;
  static const int errorLowBattery = 50;

  // Temporizadores
  static const Duration linkTimeout = Duration(seconds: 3);
  static const Duration rrWarmupDuration = Duration(seconds: 30);
}
