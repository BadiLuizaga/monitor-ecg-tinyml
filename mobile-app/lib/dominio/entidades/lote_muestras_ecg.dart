// Entidad inmutable de dominio que representa un lote de muestras ECG recibidas.
// Desacoplada de Flutter y de bibliotecas BLE.

import 'dart:collection';

class EcgSampleBatch {
  final int sequenceNumber;
  final int firstSampleIndex;
  final List<int> samples;
  final int flags;
  final bool isLeadOff;
  final bool isSourceOverflow;
  final bool isSimulated;
  final bool isSaturated;

  EcgSampleBatch({
    required this.sequenceNumber,
    required this.firstSampleIndex,
    required List<int> samples,
    required this.flags,
    required this.isLeadOff,
    required this.isSourceOverflow,
    required this.isSimulated,
    required this.isSaturated,
  }) : samples = UnmodifiableListView(samples);

  int get sampleCount => samples.length;

  /// Retorna el índice absoluto que tendrá la última muestra de este lote.
  int get lastSampleIndex =>
      sampleCount > 0 ? firstSampleIndex + sampleCount - 1 : firstSampleIndex;

  @override
  String toString() =>
      'EcgSampleBatch(seq: $sequenceNumber, firstIdx: $firstSampleIndex, count: $sampleCount, flags: 0x${flags.toRadixString(16).padLeft(2, '0')}, leadOff: $isLeadOff, sim: $isSimulated)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EcgSampleBatch &&
          runtimeType == other.runtimeType &&
          sequenceNumber == other.sequenceNumber &&
          firstSampleIndex == other.firstSampleIndex &&
          flags == other.flags &&
          _listEquals(samples, other.samples);

  @override
  int get hashCode =>
      sequenceNumber.hashCode ^
      firstSampleIndex.hashCode ^
      flags.hashCode ^
      samples.length.hashCode;

  static bool _listEquals(List<int> a, List<int> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
