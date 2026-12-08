// Entidad de dominio que representa una alerta o evento notificado por el dispositivo.
//
// NOTA CLÍNICA Y REGULATORIA:
// CardioAlert es un prototipo académico experimental. Las alertas por eventos de
// arritmia representan sospechas estadísticas del modelo TinyML y no constituyen
// un diagnóstico médico ni reemplazan la evaluación clínica profesional.

class AlertEvent {
  final int eventId;
  final String event;
  final String beatClass;
  final double confidence;
  final int sampleIndex;
  final bool simulated;

  const AlertEvent({
    required this.eventId,
    required this.event,
    required this.beatClass,
    required this.confidence,
    required this.sampleIndex,
    required this.simulated,
  });

  bool get isArrhythmiaSuspected => event == 'arrhythmia_suspected';
  bool get isLeadOff => event == 'lead_off';
  bool get isVentricularSuspect => beatClass == 'V';

  @override
  String toString() =>
      'AlertEvent(id: $eventId, event: $event, class: $beatClass, conf: $confidence, idx: $sampleIndex, sim: $simulated)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AlertEvent &&
          runtimeType == other.runtimeType &&
          eventId == other.eventId &&
          event == other.event &&
          beatClass == other.beatClass &&
          confidence == other.confidence &&
          sampleIndex == other.sampleIndex &&
          simulated == other.simulated;

  @override
  int get hashCode =>
      eventId.hashCode ^
      event.hashCode ^
      beatClass.hashCode ^
      confidence.hashCode ^
      sampleIndex.hashCode ^
      simulated.hashCode;
}
