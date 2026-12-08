import 'dart:math' as math;

/// Detector en tiempo real de picos R y estimador de BPM basado en Pan-Tompkins.
///
/// Etapas DSP para eliminar deriva de línea base, ruido ADC y zumbido de red (50/60 Hz):
/// 1. Filtro pasa-altos IIR (~5 Hz) + pasa-bajos IIR en cascada (~15 Hz).
/// 2. Derivada de 1er orden para realzar pendientes del complejo QRS.
/// 3. Elevación cuadrática no lineal.
/// 4. Integración por ventana móvil de 150 ms.
/// 5. Umbrales adaptativos (SPK/NPK), período refractario de 250 ms y control de timeout (3 s).
class DetectorPicosR {
  final double fs;
  late final int _ventanaIntegracion;
  late final int _periodoRefractario;
  late final int _periodoAprendizaje;
  late final int _timeoutSinLatidoMuestras;

  // Coeficientes pasa-banda (5 - 15 Hz) calculados dinámicamente para fs
  late final double _alphaHp;
  late final double _alphaLp;

  double _hpPrevX = 0.0;
  double _hpPrevY = 0.0;
  double _lp1PrevY = 0.0;
  double _lp2PrevY = 0.0;
  bool _filtroInicializado = false;

  int _indiceMuestra = 0;
  double _muestraAnterior = 0.0;
  double _sumaIntegracion = 0.0;
  final List<double> _bufferCuadrados = [];
  int _posicionCuadrados = 0;

  double _spk = 0.0; // Signal peak
  double _npk = 0.0; // Noise peak
  double _maxAprendizaje = 0.0;

  bool _enQrs = false;
  int _inicioQrs = 0;
  double _maxQrs = 0.0;
  int _ultimoR = -10000;

  double _prevI0 = 0.0;
  double _prevI1 = 0.0;

  final List<int> _intervalosRrMuestras = [];
  int _bpmEstimado = 0;

  int get bpmEstimado => _bpmEstimado;
  int get ultimoIntervaloRrMs {
    if (_intervalosRrMuestras.isEmpty) return 0;
    return (_intervalosRrMuestras.last * 1000.0 / fs).round();
  }

  List<int> get historialBpmIntervalos {
    return _intervalosRrMuestras
        .map((rr) => (60.0 / (rr / fs)).round())
        .where((b) => b >= 30 && b <= 240)
        .toList();
  }

  DetectorPicosR({this.fs = 360.0}) {
    final safeFs = fs > 0 ? fs : 360.0;
    _ventanaIntegracion = math.max(1, (0.150 * safeFs).round()); // 150 ms
    _periodoRefractario = math.max(1, (0.250 * safeFs).round()); // 250 ms (máx 240 BPM)
    _periodoAprendizaje = math.max(1, (1.5 * safeFs).round()); // 1.5 s de aprendizaje
    _timeoutSinLatidoMuestras = math.max(1, (3.0 * safeFs).round()); // 3 s sin latidos -> 0 BPM
    _bufferCuadrados.addAll(List.filled(_ventanaIntegracion, 0.0));

    final dt = 1.0 / safeFs;
    final rcHp = 1.0 / (2.0 * math.pi * 5.0);
    _alphaHp = rcHp / (rcHp + dt);

    final rcLp = 1.0 / (2.0 * math.pi * 15.0);
    _alphaLp = dt / (rcLp + dt);
  }

  void reiniciar() {
    _hpPrevX = 0.0;
    _hpPrevY = 0.0;
    _lp1PrevY = 0.0;
    _lp2PrevY = 0.0;
    _filtroInicializado = false;
    _indiceMuestra = 0;
    _muestraAnterior = 0.0;
    _sumaIntegracion = 0.0;
    _bufferCuadrados.fillRange(0, _bufferCuadrados.length, 0.0);
    _posicionCuadrados = 0;
    _spk = 0.0;
    _npk = 0.0;
    _maxAprendizaje = 0.0;
    _enQrs = false;
    _inicioQrs = 0;
    _maxQrs = 0.0;
    _ultimoR = -10000;
    _prevI0 = 0.0;
    _prevI1 = 0.0;
    _intervalosRrMuestras.clear();
    _bpmEstimado = 0;
  }

  /// Notifica un hueco temporal por pérdida de paquetes BLE para mantener la referencia
  /// temporal exacta de los intervalos R-R sin falsas detecciones en el borde del salto.
  void registrarHueco(int muestrasPerdidas) {
    if (muestrasPerdidas <= 0) return;
    _indiceMuestra += muestrasPerdidas;
    _enQrs = false;
    _filtroInicializado = false;
    if (muestrasPerdidas > _timeoutSinLatidoMuestras) {
      _intervalosRrMuestras.clear();
      _bpmEstimado = 0;
    }
  }

  double _filtrarPasaBanda(double x) {
    if (!_filtroInicializado) {
      _hpPrevX = x;
      _hpPrevY = 0.0;
      _lp1PrevY = 0.0;
      _lp2PrevY = 0.0;
      _filtroInicializado = true;
      return 0.0;
    }

    // Pasa-altos ~5 Hz (suprime deriva DC y onda P/T lenta)
    final hp = _alphaHp * (_hpPrevY + x - _hpPrevX);
    _hpPrevX = x;
    _hpPrevY = hp;

    // Pasa-bajos en cascada de 2do orden ~15 Hz (suprime ruido de 50/60 Hz y cuantización)
    final lp1 = _lp1PrevY + _alphaLp * (hp - _lp1PrevY);
    _lp1PrevY = lp1;
    final lp2 = _lp2PrevY + _alphaLp * (lp1 - _lp2PrevY);
    _lp2PrevY = lp2;

    return lp2;
  }

  /// Procesa una muestra ECG y retorna `true` si se detecta un pico R válido.
  bool procesarMuestra(double x) {
    if (x.isNaN || x.isInfinite) {
      registrarHueco(1);
      return false;
    }

    final n = _indiceMuestra++;

    // Expiración si pasan > 3 segundos sin latido fisiológico
    if (_ultimoR >= 0 && (n - _ultimoR) > _timeoutSinLatidoMuestras) {
      _intervalosRrMuestras.clear();
      _bpmEstimado = 0;
    }

    final filtrada = _filtrarPasaBanda(x);
    final d = n > 0 ? (filtrada - _muestraAnterior) : 0.0;
    _muestraAnterior = filtrada;
    final s = d * d;

    _sumaIntegracion += s - _bufferCuadrados[_posicionCuadrados];
    _bufferCuadrados[_posicionCuadrados] = s;
    _posicionCuadrados = (_posicionCuadrados + 1) % _ventanaIntegracion;

    final integ = math.max(0.0, _sumaIntegracion / _ventanaIntegracion);

    if (n < _periodoAprendizaje) {
      if (integ > _maxAprendizaje) _maxAprendizaje = integ;
      if (n == _periodoAprendizaje - 1) {
        _spk = 0.45 * _maxAprendizaje;
        _npk = 0.1 * _spk;
      }
      _prevI0 = _prevI1;
      _prevI1 = integ;
      return false;
    }

    bool picoDetectado = false;
    // Piso mínimo de energía integrada para rechazar señales planas (ruido térmico residual)
    final umbralDinamico = _npk + 0.30 * (_spk - _npk);
    final umbral = math.max(umbralDinamico, 1e-6);

    if (!_enQrs) {
      if (integ > umbral && (n - _ultimoR) > _periodoRefractario) {
        _enQrs = true;
        _inicioQrs = n;
        _maxQrs = integ;
      } else if (_prevI1 > _prevI0 && _prevI1 >= integ) {
        _npk = 0.125 * _prevI1 + 0.875 * _npk;
      }
    } else {
      if (integ > _maxQrs) _maxQrs = integ;
      if (integ < 0.5 * umbral || (n - _inicioQrs) >= _ventanaIntegracion) {
        if ((n - _ultimoR) > _periodoRefractario) {
          final rr = _ultimoR >= 0 ? (n - _ultimoR) : 0;
          _ultimoR = n;
          picoDetectado = true;

          // Valida intervalo RR fisiológico (250 ms a 2000 ms => 30 a 240 BPM)
          final minRrMuestras = (0.25 * fs).round();
          final maxRrMuestras = (2.0 * fs).round();
          if (rr >= minRrMuestras && rr <= maxRrMuestras) {
            _intervalosRrMuestras.add(rr);
            if (_intervalosRrMuestras.length > 8) {
              _intervalosRrMuestras.removeAt(0);
            }
            _calcularBpm();
          }
        }
        _spk = 0.125 * _maxQrs + 0.875 * _spk;
        _enQrs = false;
      }
    }

    _prevI0 = _prevI1;
    _prevI1 = integ;
    return picoDetectado;
  }

  void _calcularBpm() {
    if (_intervalosRrMuestras.length < 2) return;
    List<int> validos = _intervalosRrMuestras;
    if (_intervalosRrMuestras.length >= 3) {
      final ordenados = List<int>.from(_intervalosRrMuestras)..sort();
      final mediana = ordenados[ordenados.length ~/ 2].toDouble();
      final filtrados = _intervalosRrMuestras
          .where((rr) => (rr - mediana).abs() <= mediana * 0.40)
          .toList();
      if (filtrados.length >= 2) {
        validos = filtrados;
      }
    }
    final promedioMuestras = validos.reduce((a, b) => a + b) / validos.length;
    final segPorLatido = promedioMuestras / fs;
    if (segPorLatido > 0) {
      final bpm = (60.0 / segPorLatido).round();
      if (bpm >= 30 && bpm <= 240) {
        _bpmEstimado = bpm;
      }
    }
  }
}
