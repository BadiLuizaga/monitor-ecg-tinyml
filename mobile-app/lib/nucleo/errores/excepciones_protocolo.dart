// Excepciones de protocolo y decodificación de CardioAlert.

class ProtocolException implements Exception {
  final String message;
  const ProtocolException(this.message);

  @override
  String toString() => 'ProtocolException: $message';
}

class MalformedPacketException extends ProtocolException {
  const MalformedPacketException(super.message);

  @override
  String toString() => 'MalformedPacketException: $message';
}

class InvalidCommandException extends ProtocolException {
  const InvalidCommandException(super.message);

  @override
  String toString() => 'InvalidCommandException: $message';
}
