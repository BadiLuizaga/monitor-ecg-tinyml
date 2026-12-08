import 'dart:convert';

/// Entidad inmutable que representa una sesión de medición electrocardiográfica
/// almacenada localmente en el dispositivo con trazabilidad real de hardware,
/// duración total, fragmento almacenado y frecuencia efectiva.
class MedicionGuardada {
  final String id;
  final DateTime fechaHora;
  final Duration duracion;
  final int bpmPromedio;
  final int bpmMin;
  final int bpmMax;
  final String clasificacionTinyMl;
  final double? confianza;
  final String ritmoReglas;
  final String calidadSenal;
  final List<double> muestrasEcg;
  final double frecuenciaMuestreoHz;
  final int muestrasTotalesRecibidas;
  final double duracionFragmentoSegundos;
  final bool esFragmentoRecortado;
  final String modeloHardware;
  final bool esCalibradaMv;
  final int paquetesRecibidos;
  final int paquetesPerdidos;
  final int muestrasPerdidas;
  final bool tuvoLeadOff;
  final bool tuvoSaturacion;
  final bool tinyMlEmitioResultado;

  const MedicionGuardada({
    required this.id,
    required this.fechaHora,
    required this.duracion,
    required this.bpmPromedio,
    required this.bpmMin,
    required this.bpmMax,
    required this.clasificacionTinyMl,
    this.confianza,
    required this.ritmoReglas,
    required this.calidadSenal,
    required this.muestrasEcg,
    this.frecuenciaMuestreoHz = 360.0,
    this.muestrasTotalesRecibidas = 0,
    this.duracionFragmentoSegundos = 0.0,
    this.esFragmentoRecortado = false,
    this.modeloHardware = 'No reportado',
    this.esCalibradaMv = false,
    this.paquetesRecibidos = 0,
    this.paquetesPerdidos = 0,
    this.muestrasPerdidas = 0,
    this.tuvoLeadOff = false,
    this.tuvoSaturacion = false,
    this.tinyMlEmitioResultado = false,
  });

  int get muestrasTotalesEfectivas => muestrasTotalesRecibidas > 0
      ? muestrasTotalesRecibidas
      : muestrasEcg.where((v) => v.isFinite).length;

  double get duracionFragmentoEfectivaSeg {
    if (duracionFragmentoSegundos > 0) return duracionFragmentoSegundos;
    final fs = frecuenciaMuestreoHz > 0 ? frecuenciaMuestreoHz : 360.0;
    return muestrasEcg.length / fs;
  }

  double get frecuenciaEfectivaHz {
    final seg = duracion.inSeconds;
    if (seg > 0 && muestrasTotalesRecibidas > 0) {
      return muestrasTotalesRecibidas / seg;
    }
    return frecuenciaMuestreoHz > 0 ? frecuenciaMuestreoHz : 360.0;
  }

  double get offsetInicioFragmentoSegundos {
    if (!esFragmentoRecortado) return 0.0;
    final diff = duracion.inSeconds - duracionFragmentoEfectivaSeg;
    return diff > 0 ? diff : 0.0;
  }

  bool get esArritmia {
    final t = clasificacionTinyMl.toLowerCase();
    if (t.startsWith('sin ')) return false;
    return t.contains('arritmia') ||
        t.contains('ventricular') ||
        clasificacionTinyMl.contains('(V)');
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'fechaHora': fechaHora.toIso8601String(),
      'duracionSegundos': duracion.inSeconds,
      'bpmPromedio': bpmPromedio,
      'bpmMin': bpmMin,
      'bpmMax': bpmMax,
      'clasificacionTinyMl': clasificacionTinyMl,
      'confianza': confianza,
      'ritmoReglas': ritmoReglas,
      'calidadSenal': calidadSenal,
      'muestrasEcg': muestrasEcg.map((e) => (e.isNaN || e.isInfinite) ? null : e).toList(),
      'frecuenciaMuestreoHz': frecuenciaMuestreoHz,
      'muestrasTotalesRecibidas': muestrasTotalesEfectivas,
      'duracionFragmentoSegundos': duracionFragmentoEfectivaSeg,
      'esFragmentoRecortado': esFragmentoRecortado,
      'modeloHardware': modeloHardware,
      'esCalibradaMv': esCalibradaMv,
      'paquetesRecibidos': paquetesRecibidos,
      'paquetesPerdidos': paquetesPerdidos,
      'muestrasPerdidas': muestrasPerdidas,
      'tuvoLeadOff': tuvoLeadOff,
      'tuvoSaturacion': tuvoSaturacion,
      'tinyMlEmitioResultado': tinyMlEmitioResultado,
    };
  }

  factory MedicionGuardada.fromJson(Map<String, dynamic> json) {
    final muestras = (json['muestrasEcg'] as List<dynamic>?)
            ?.map((e) => e == null ? double.nan : (e as num).toDouble())
            .toList() ??
        const [];
    final fs = (json['frecuenciaMuestreoHz'] as num?)?.toDouble() ?? 360.0;
    final durSeg = json['duracionSegundos'] as int? ?? 0;
    final durFrag = (json['duracionFragmentoSegundos'] as num?)?.toDouble() ??
        (fs > 0 ? muestras.length / fs : 0.0);
    final muestrasRec = json['muestrasTotalesRecibidas'] as int? ??
        muestras.where((v) => v.isFinite).length;
    final recortado = json['esFragmentoRecortado'] as bool? ??
        (durSeg > 0 && durFrag > 0 && (durSeg - durFrag) > 1.0);

    return MedicionGuardada(
      id: json['id'] as String? ?? 'med_${DateTime.now().millisecondsSinceEpoch}',
      fechaHora: DateTime.tryParse(json['fechaHora'] as String? ?? '') ?? DateTime.now(),
      duracion: Duration(seconds: durSeg),
      bpmPromedio: json['bpmPromedio'] as int? ?? 0,
      bpmMin: json['bpmMin'] as int? ?? 0,
      bpmMax: json['bpmMax'] as int? ?? 0,
      clasificacionTinyMl: json['clasificacionTinyMl'] as String? ?? 'Sin resultado TinyML',
      confianza: (json['confianza'] as num?)?.toDouble(),
      ritmoReglas: json['ritmoReglas'] as String? ?? 'No reportado',
      calidadSenal: json['calidadSenal'] as String? ?? 'No evaluada',
      muestrasEcg: muestras,
      frecuenciaMuestreoHz: fs,
      muestrasTotalesRecibidas: muestrasRec,
      duracionFragmentoSegundos: durFrag,
      esFragmentoRecortado: recortado,
      modeloHardware: json['modeloHardware'] as String? ?? 'No reportado',
      esCalibradaMv: json['esCalibradaMv'] as bool? ?? false,
      paquetesRecibidos: json['paquetesRecibidos'] as int? ?? 0,
      paquetesPerdidos: json['paquetesPerdidos'] as int? ?? 0,
      muestrasPerdidas: json['muestrasPerdidas'] as int? ?? 0,
      tuvoLeadOff: json['tuvoLeadOff'] as bool? ?? false,
      tuvoSaturacion: json['tuvoSaturacion'] as bool? ?? false,
      tinyMlEmitioResultado: json['tinyMlEmitioResultado'] as bool? ?? false,
    );
  }

  String toJsonString() => json.encode(toJson());

  factory MedicionGuardada.fromJsonString(String source) =>
      MedicionGuardada.fromJson(json.decode(source) as Map<String, dynamic>);
}
