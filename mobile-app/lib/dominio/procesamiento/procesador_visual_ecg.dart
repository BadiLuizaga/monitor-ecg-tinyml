import 'dart:math' as math;
import 'dart:typed_data';

/// Selección regional del filtro notch de red eléctrica para el procesador causal.
enum FrecuenciaNotchRed {
  solo60Hz,
  solo50Hz,
  ambas50Y60Hz,
  ninguno,
}

/// Resultado del acondicionamiento visual sobre una ventana temporal ECG.
///
/// Conserva separadas las muestras crudas recibidas (`muestrasOriginales`) y la
/// señal acondicionada (`muestrasProcesadas`) para auditoría y trazado fiel sin
/// alterar las muestras persistidas ni el detector biomédico Pan-Tompkins.
class ResultadoAcondicionamientoEcg {
  final List<double> muestrasOriginales;
  final List<double> muestrasProcesadas;
  final int muestrasRecibidas;
  final int muestrasRepresentadas;
  final double frecuenciaHz;
  final double ventanaSegundos;
  final double mediaOriginal;
  final double picoAPicoOriginal;
  final double picoAPicoProcesada;
  final double amplitudMaximaAbsoluta;
  final bool filtroAplicado;

  const ResultadoAcondicionamientoEcg({
    required this.muestrasOriginales,
    required this.muestrasProcesadas,
    required this.muestrasRecibidas,
    required this.muestrasRepresentadas,
    required this.frecuenciaHz,
    required this.ventanaSegundos,
    required this.mediaOriginal,
    required this.picoAPicoOriginal,
    required this.picoAPicoProcesada,
    required this.amplitudMaximaAbsoluta,
    required this.filtroAplicado,
  });
}

/// Coeficientes de filtro IIR Biquad en Forma Directa I (`a0` normalizado a 1).
class _CoeficientesBiquad {
  final double b0;
  final double b1;
  final double b2;
  final double a1;
  final double a2;
  final double gananciaDc;

  const _CoeficientesBiquad({
    required this.b0,
    required this.b1,
    required this.b2,
    required this.a1,
    required this.a2,
    required this.gananciaDc,
  });

  factory _CoeficientesBiquad.pasaAltos({
    required double fc,
    required double fs,
    double q = 0.7071067811865476,
  }) {
    final w0 = 2.0 * math.pi * fc / fs;
    final cosW0 = math.cos(w0);
    final alpha = math.sin(w0) / (2.0 * q);
    final a0 = 1.0 + alpha;
    final c = (1.0 + cosW0) * 0.5;
    return _CoeficientesBiquad(
      b0: c / a0,
      b1: -(1.0 + cosW0) / a0,
      b2: c / a0,
      a1: (-2.0 * cosW0) / a0,
      a2: (1.0 - alpha) / a0,
      gananciaDc: 0.0,
    );
  }

  factory _CoeficientesBiquad.pasaBajos({
    required double fc,
    required double fs,
    double q = 0.7071067811865476,
  }) {
    final w0 = 2.0 * math.pi * fc / fs;
    final cosW0 = math.cos(w0);
    final alpha = math.sin(w0) / (2.0 * q);
    final a0 = 1.0 + alpha;
    final c = (1.0 - cosW0) * 0.5;
    return _CoeficientesBiquad(
      b0: c / a0,
      b1: (1.0 - cosW0) / a0,
      b2: c / a0,
      a1: (-2.0 * cosW0) / a0,
      a2: (1.0 - alpha) / a0,
      gananciaDc: 1.0,
    );
  }

  factory _CoeficientesBiquad.rechazoBanda({
    required double f0,
    required double fs,
    double q = 5.0,
  }) {
    final w0 = 2.0 * math.pi * f0 / fs;
    final cosW0 = math.cos(w0);
    final alpha = math.sin(w0) / (2.0 * q);
    final a0 = 1.0 + alpha;
    return _CoeficientesBiquad(
      b0: 1.0 / a0,
      b1: (-2.0 * cosW0) / a0,
      b2: 1.0 / a0,
      a1: (-2.0 * cosW0) / a0,
      a2: (1.0 - alpha) / a0,
      gananciaDc: 1.0,
    );
  }
}

/// Procesador digital exclusivo para visualización clínica del trazado ECG.
///
/// Características implementadas sobre la señal real de 360 Hz:
/// 1. Desenrollado cronológico sin reordenar ni interpolar paquetes perdidos (`NaN`).
/// 2. Ventana temporal móvil de los últimos N segundos (por defecto 3.0 s).
/// 3. Eliminación de desplazamiento DC y deriva de línea base (pasa-altos 0.5 Hz fase cero).
/// 4. Atenuación de zumbido de red eléctrica (50 Hz y 60 Hz) y ruido EMG/cuantización
///    (> 40 Hz) manteniendo la amplitud y posición temporal de los picos R.
class ProcesadorVisualEcg {
  const ProcesadorVisualEcg._();

  /// Extrae cronológicamente la ventana móvil y aplica acondicionamiento visual.
  static ResultadoAcondicionamientoEcg prepararVentana({
    required List<double> muestras,
    int cabeceraEscritura = 0,
    double frecuenciaHz = 360.0,
    double ventanaSegundos = 3.0,
    bool aplicarFiltro = true,
    int ocultarRecientesMuestras = 0,
  }) {
    final safeFs = (frecuenciaHz.isFinite && frecuenciaHz > 10.0) ? frecuenciaHz : 360.0;
    final safeVentana = (ventanaSegundos.isFinite && ventanaSegundos > 0.2) ? ventanaSegundos : 3.0;

    if (muestras.isEmpty) {
      return ResultadoAcondicionamientoEcg(
        muestrasOriginales: const [],
        muestrasProcesadas: const [],
        muestrasRecibidas: 0,
        muestrasRepresentadas: 0,
        frecuenciaHz: safeFs,
        ventanaSegundos: safeVentana,
        mediaOriginal: 0.0,
        picoAPicoOriginal: 0.0,
        picoAPicoProcesada: 0.0,
        amplitudMaximaAbsoluta: 0.0,
        filtroAplicado: false,
      );
    }

    // 1. Desenrollar en orden cronológico real sin perder alineación circular.
    // `ocultarRecientesMuestras` permite desacoplar ráfagas BLE del renderizado
    // a 60 FPS avanzando suavemente sin retroceder ni invadir muestras futuras.
    final total = muestras.length;
    final safeHead = ((cabeceraEscritura % total) + total) % total;
    final lag = math.max(0, math.min(ocultarRecientesMuestras, math.max(0, total - 2)));
    final efectivoHead = ((safeHead - lag) % total + total) % total;
    final disponibles = math.max(1, total - lag);
    final maxMuestrasVentana = math.max(2, (safeFs * safeVentana).round());
    final cantidadSalida = math.min(disponibles, maxMuestrasVentana);
    final inicioCircular = ((efectivoHead - cantidadSalida) % total + total) % total;

    final originales = List<double>.filled(cantidadSalida, double.nan, growable: false);
    double sumaOrig = 0.0;
    double minOrig = double.infinity;
    double maxOrig = double.negativeInfinity;
    int validasOrig = 0;

    for (int i = 0; i < cantidadSalida; i++) {
      final raw = muestras[(inicioCircular + i) % total];
      originales[i] = raw;
      if (raw.isFinite) {
        sumaOrig += raw;
        if (raw < minOrig) minOrig = raw;
        if (raw > maxOrig) maxOrig = raw;
        validasOrig++;
      }
    }

    if (validasOrig < 2) {
      return ResultadoAcondicionamientoEcg(
        muestrasOriginales: originales,
        muestrasProcesadas: List<double>.from(originales, growable: false),
        muestrasRecibidas: validasOrig,
        muestrasRepresentadas: validasOrig,
        frecuenciaHz: safeFs,
        ventanaSegundos: safeVentana,
        mediaOriginal: validasOrig == 1 ? sumaOrig : 0.0,
        picoAPicoOriginal: 0.0,
        picoAPicoProcesada: 0.0,
        amplitudMaximaAbsoluta: 0.0,
        filtroAplicado: false,
      );
    }

    final mediaOrig = sumaOrig / validasOrig;
    final p2pOrig = maxOrig > minOrig ? (maxOrig - minOrig) : 0.0;

    // 2. Condicionar cada segmento continuo válido (respetando huecos NaN intactos)
    final procesadas = List<double>.filled(cantidadSalida, double.nan, growable: false);
    int idx = 0;
    while (idx < cantidadSalida) {
      if (!originales[idx].isFinite) {
        idx++;
        continue;
      }
      int fin = idx;
      while (fin < cantidadSalida && originales[fin].isFinite) {
        fin++;
      }
      final segLen = fin - idx;
      final seg = List<double>.generate(segLen, (k) => originales[idx + k], growable: false);

      final segLimpia = aplicarFiltro
          ? _acondicionarSegmento(seg, safeFs)
          : _centrarMedia(seg);

      for (int k = 0; k < segLen; k++) {
        procesadas[idx + k] = segLimpia[k];
      }
      idx = fin;
    }

    double minProc = double.infinity;
    double maxProc = double.negativeInfinity;
    double absMax = 0.0;
    int validasProc = 0;
    for (final v in procesadas) {
      if (v.isFinite) {
        if (v < minProc) minProc = v;
        if (v > maxProc) maxProc = v;
        final absV = v.abs();
        if (absV > absMax) absMax = absV;
        validasProc++;
      }
    }

    final p2pProc = validasProc >= 2 && maxProc > minProc ? (maxProc - minProc) : 0.0;

    return ResultadoAcondicionamientoEcg(
      muestrasOriginales: originales,
      muestrasProcesadas: procesadas,
      muestrasRecibidas: validasOrig,
      muestrasRepresentadas: validasProc,
      frecuenciaHz: safeFs,
      ventanaSegundos: safeVentana,
      mediaOriginal: mediaOrig,
      picoAPicoOriginal: p2pOrig,
      picoAPicoProcesada: p2pProc,
      amplitudMaximaAbsoluta: absMax,
      filtroAplicado: aplicarFiltro,
    );
  }

  static List<double> _centrarMedia(List<double> seg) {
    double suma = 0.0;
    for (final v in seg) {
      suma += v;
    }
    final media = suma / seg.length;
    return List<double>.generate(seg.length, (i) => seg[i] - media, growable: false);
  }

  static List<double> _acondicionarSegmento(List<double> seg, double fs) {
    final centrada = _centrarMedia(seg);
    if (centrada.length < 16) {
      return centrada;
    }

    // 1. Eliminación de deriva lenta de línea base (< 0.5 Hz) en fase cero
    List<double> s = _aplicarBiquadFaseCero(
      centrada,
      _CoeficientesBiquad.pasaAltos(fc: 0.5, fs: fs),
    );

    // 2. Rechazo de interferencia de red eléctrica (50 Hz y 60 Hz)
    if (fs > 130.0) {
      s = _aplicarBiquadFaseCero(
        s,
        _CoeficientesBiquad.rechazoBanda(f0: 50.0, fs: fs, q: 5.0),
      );
      s = _aplicarBiquadFaseCero(
        s,
        _CoeficientesBiquad.rechazoBanda(f0: 60.0, fs: fs, q: 5.0),
      );
    }

    // 3. Suavizado pasa-bajos de ancho clínico (40 Hz) en fase cero para eliminar ruido HF/ADC
    if (fs > 90.0) {
      s = _aplicarBiquadFaseCero(
        s,
        _CoeficientesBiquad.pasaBajos(fc: 40.0, fs: fs),
      );
    }

    return s;
  }

  /// Aplica filtrado IIR bidireccional (ida y vuelta) con relleno reflejado impar en los
  /// bordes para preservar la posición exacta de los picos R (fase cero) sin transitorios.
  static List<double> _aplicarBiquadFaseCero(
    List<double> entrada,
    _CoeficientesBiquad c,
  ) {
    final n = entrada.length;
    if (n < 4) return List<double>.from(entrada, growable: false);

    final pad = math.min(n - 1, 72);
    final totalPad = n + 2 * pad;
    final extendida = List<double>.filled(totalPad, 0.0, growable: false);

    // Reflejo impar izquierdo
    for (int i = 0; i < pad; i++) {
      extendida[i] = 2.0 * entrada[0] - entrada[pad - i];
    }
    for (int i = 0; i < n; i++) {
      extendida[pad + i] = entrada[i];
    }
    // Reflejo impar derecho
    for (int i = 0; i < pad; i++) {
      extendida[pad + n + i] = 2.0 * entrada[n - 1] - entrada[n - 2 - i];
    }

    final ida = _filtrarDirecto(extendida, c);
    final invertida = List<double>.generate(
      totalPad,
      (i) => ida[totalPad - 1 - i],
      growable: false,
    );
    final vuelta = _filtrarDirecto(invertida, c);

    return List<double>.generate(
      n,
      (i) => vuelta[totalPad - 1 - (pad + i)],
      growable: false,
    );
  }

  static List<double> _filtrarDirecto(
    List<double> x,
    _CoeficientesBiquad c,
  ) {
    final n = x.length;
    final y = List<double>.filled(n, 0.0, growable: false);
    double x1 = x[0];
    double x2 = x[0];
    double y1 = x[0] * c.gananciaDc;
    double y2 = x[0] * c.gananciaDc;

    for (int i = 0; i < n; i++) {
      final xi = x[i];
      final yi = c.b0 * xi + c.b1 * x1 + c.b2 * x2 - c.a1 * y1 - c.a2 * y2;
      y[i] = yi;
      x2 = x1;
      x1 = xi;
      y2 = y1;
      y1 = yi;
    }
    return y;
  }

  /// Extrae cronológicamente la ventana hacia un [Float64List] preasignado sin filtrar
  /// ni asignar listas por cuadro (uso directo en renderizado 60 FPS sobre buffer ya filtrado).
  /// Devuelve `[muestrasValidas, absMax]`.
  static (int validas, double absMax) desenrollarVentanaPreasignada({
    required List<double> muestras,
    required Float64List salida,
    required int cantidadSalida,
    int cabeceraEscritura = 0,
    int ocultarRecientesMuestras = 0,
  }) {
    if (muestras.isEmpty || cantidadSalida <= 0 || salida.length < cantidadSalida) {
      return (0, 0.0);
    }
    final total = muestras.length;
    final safeHead = ((cabeceraEscritura % total) + total) % total;
    final lag = math.max(0, math.min(ocultarRecientesMuestras, math.max(0, total - 2)));
    final efectivoHead = ((safeHead - lag) % total + total) % total;
    final disponibles = math.max(1, total - lag);
    final efectivos = math.min(disponibles, cantidadSalida);
    final padIzquierdo = cantidadSalida - efectivos;
    final inicioCircular = ((efectivoHead - efectivos) % total + total) % total;

    for (int i = 0; i < padIzquierdo; i++) {
      salida[i] = double.nan;
    }

    int validas = 0;
    double absMax = 0.0;
    for (int i = 0; i < efectivos; i++) {
      final v = muestras[(inicioCircular + i) % total];
      salida[padIzquierdo + i] = v;
      if (v.isFinite) {
        validas++;
        final a = v.abs();
        if (a > absMax) absMax = a;
      }
    }
    return (validas, absMax);
  }
}

class _BiquadConEstado {
  final _CoeficientesBiquad c;
  bool _inicializado = false;
  double _x1 = 0.0;
  double _x2 = 0.0;
  double _y1 = 0.0;
  double _y2 = 0.0;

  _BiquadConEstado(this.c);

  void reiniciar() {
    _inicializado = false;
    _x1 = 0.0;
    _x2 = 0.0;
    _y1 = 0.0;
    _y2 = 0.0;
  }

  double procesar(double x) {
    if (!_inicializado) {
      _inicializado = true;
      _x1 = x;
      _x2 = x;
      // Inicializa el estado estacionario DC exacto evitando escalones al arranque o tras NaN
      _y1 = x * c.gananciaDc;
      _y2 = x * c.gananciaDc;
    }
    final y = c.b0 * x + c.b1 * _x1 + c.b2 * _x2 - c.a1 * _y1 - c.a2 * _y2;
    _x2 = _x1;
    _x1 = x;
    _y2 = _y1;
    _y1 = y;
    return y;
  }
}

/// Procesador visual causal incremental con estado persistente por sesión.
///
/// Características técnicas (fs nominal = 360 Hz):
/// - **Pasa-altos Butterworth 0.5 Hz (Q=0.707):** elimina offset DC del AD8232 (~2048 cuentas)
///   y deriva respiratoria (<0.5 Hz). Retardo de grupo < 15 ms en banda QRS (5–25 Hz).
/// - **Notch selectivo 50/60 Hz (Q=8.0):** ancho de banda estrecho (~7 Hz) para rechazar zumbido
///   de red eléctrica (`solo60Hz` por defecto en América) sin distorsionar la onda T ni el QRS.
/// - **Pasa-bajos Butterworth 40 Hz (Q=0.707):** atenúa ruido EMG/ADC de alta frecuencia (>40 Hz)
///   preservando >85 % de la amplitud del complejo QRS con retardo casi lineal (~5–7 ms).
/// - Se ejecuta **una sola vez por muestra nueva** en O(1), manteniendo intacto el buffer crudo.
class ProcesadorVisualIncrementalEcg {
  double _fs;
  FrecuenciaNotchRed _notchRed;
  late _BiquadConEstado _pasaAltos;
  _BiquadConEstado? _notch50;
  _BiquadConEstado? _notch60;
  late _BiquadConEstado _pasaBajos;

  int _muestrasContinuas = 0;

  ProcesadorVisualIncrementalEcg({
    double frecuenciaHz = 360.0,
    FrecuenciaNotchRed notchRed = FrecuenciaNotchRed.solo60Hz,
  })  : _fs = (frecuenciaHz.isFinite && frecuenciaHz > 10.0) ? frecuenciaHz : 360.0,
        _notchRed = FrecuenciaNotchRed.solo60Hz {
    _notchRed = notchRed;
    _construirFiltros();
  }

  double get frecuenciaHz => _fs;
  FrecuenciaNotchRed get notchRed => _notchRed;
  int get muestrasContinuasDesdeReinicio => _muestrasContinuas;

  void _construirFiltros() {
    _pasaAltos = _BiquadConEstado(
      _CoeficientesBiquad.pasaAltos(fc: 0.5, fs: _fs),
    );
    _notch50 = (_fs > 110.0 &&
            (_notchRed == FrecuenciaNotchRed.solo50Hz ||
                _notchRed == FrecuenciaNotchRed.ambas50Y60Hz))
        ? _BiquadConEstado(_CoeficientesBiquad.rechazoBanda(f0: 50.0, fs: _fs, q: 8.0))
        : null;
    _notch60 = (_fs > 130.0 &&
            (_notchRed == FrecuenciaNotchRed.solo60Hz ||
                _notchRed == FrecuenciaNotchRed.ambas50Y60Hz))
        ? _BiquadConEstado(_CoeficientesBiquad.rechazoBanda(f0: 60.0, fs: _fs, q: 8.0))
        : null;
    _pasaBajos = _BiquadConEstado(
      _fs > 90.0
          ? _CoeficientesBiquad.pasaBajos(fc: 40.0, fs: _fs)
          : _CoeficientesBiquad.pasaBajos(fc: _fs * 0.42, fs: _fs),
    );
  }

  void actualizarConfiguracion({
    double? frecuenciaHz,
    FrecuenciaNotchRed? notchRed,
  }) {
    final nuevaFs = frecuenciaHz != null && frecuenciaHz.isFinite && frecuenciaHz > 10.0
        ? frecuenciaHz
        : _fs;
    final nuevoNotch = notchRed ?? _notchRed;
    if ((nuevaFs - _fs).abs() > 0.25 || nuevoNotch != _notchRed) {
      _fs = nuevaFs;
      _notchRed = nuevoNotch;
      _construirFiltros();
      reiniciar();
    }
  }

  void reiniciar() {
    _pasaAltos.reiniciar();
    _notch50?.reiniciar();
    _notch60?.reiniciar();
    _pasaBajos.reiniciar();
    _muestrasContinuas = 0;
  }

  /// Procesa una muestra nueva en forma estrictamente causal (O(1)).
  /// Ante discontinuidades (`NaN` o infinito), reinicia estados IIR de forma controlada.
  double procesarMuestra(double muestra) {
    if (!muestra.isFinite) {
      if (_muestrasContinuas > 0) {
        reiniciar();
      }
      return double.nan;
    }

    var y = _pasaAltos.procesar(muestra);
    if (_notch50 != null) {
      y = _notch50!.procesar(y);
    }
    if (_notch60 != null) {
      y = _notch60!.procesar(y);
    }
    y = _pasaBajos.procesar(y);
    _muestrasContinuas++;
    return y.isFinite ? y : double.nan;
  }
}
