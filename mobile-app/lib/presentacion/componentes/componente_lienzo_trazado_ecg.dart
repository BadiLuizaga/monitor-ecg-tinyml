import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../dominio/procesamiento/procesador_visual_ecg.dart';

/// Estado persistente del autoescalado vertical con ataque rápido y decaimiento lento.
/// Evita el "efecto acordeón" al entrar o salir picos y previene amplificación de ruido basal.
class EstadoEscalaVerticalEcg {
  double? _rangoActual;

  double? get rangoActual => _rangoActual;

  void reiniciar() {
    _rangoActual = null;
  }

  double calcularRango({
    required double absMaxVentana,
    required bool tieneCalibracion,
    double? escalaVerticalFija,
  }) {
    if (escalaVerticalFija != null && escalaVerticalFija > 0) {
      return escalaVerticalFija;
    }
    final pisoMinimo = tieneCalibracion ? 1.5 : 120.0;
    final objetivo = math.max(pisoMinimo, absMaxVentana * 1.15);

    if (_rangoActual == null || !_rangoActual!.isFinite) {
      _rangoActual = objetivo;
      return _rangoActual!;
    }

    if (objetivo > _rangoActual!) {
      // Ataque rápido (~3-4 cuadros) para no recortar picos QRS entrantes
      _rangoActual = _rangoActual! + 0.35 * (objetivo - _rangoActual!);
    } else {
      // Decaimiento lento (~2-3 s) para evitar cambios bruscos al salir un pico
      _rangoActual = _rangoActual! + 0.025 * (objetivo - _rangoActual!);
    }
    return _rangoActual!;
  }
}

/// Lienzo de trazado ECG clínico de alta precisión:
/// - Soporta modo oscuro clínico (fondo negro azulado #0A111F + señal verde brillante #00E676)
///   para monitoreo en vivo y modo claro (#FFFFFF) para revisión de registros guardados.
/// - Aislamiento en RepaintBoundary + ValueListenable repaint para 60 FPS sin reconstruir la pantalla.
/// - Acepta muestras prefiltradas de forma causal o aplica ProcesadorVisualEcg en revisión estática.
/// - Decimación visual Min-Max para ventanas densas (6-10 s) y envolvente vertical suavizada.
typedef EcgPlotCanvas = ComponenteLienzoTrazadoEcg;

class ComponenteLienzoTrazadoEcg extends StatefulWidget {
  /// Densidad lógica estándar de Flutter: 160 dp por pulgada = 6.2992 dp/mm.
  static const double kDpPorMilimetro = 160.0 / 25.4;
  static const double kVelocidadPapelMmPorSeg = 25.0;

  final List<double> muestrasMv;
  final int cabeceraEscritura;
  final int Function()? cabeceraActualGetter;
  final int versionDatos;
  final Listenable? repintadoListenable;
  final ValueListenable<int>? retrasoVisualListenable;
  final bool muestrasYaFiltradas;
  final bool isLeadOff;
  final bool tieneCalibracion;
  final double frecuenciaHz;
  final double ventanaSegundos;
  final bool modoPapel25MmPorSeg;
  final double? escalaVerticalFija;
  final int retrasoVisualMuestras;
  final bool aplicarFiltroVisual;
  final double altura;
  final bool mostrarCuadricula;
  final bool mostrarEtiquetaEscala;
  final bool temaOscuro;

  const ComponenteLienzoTrazadoEcg({
    super.key,
    required this.muestrasMv,
    this.cabeceraEscritura = 0,
    this.cabeceraActualGetter,
    this.versionDatos = 0,
    this.repintadoListenable,
    this.retrasoVisualListenable,
    this.muestrasYaFiltradas = false,
    this.isLeadOff = false,
    this.tieneCalibracion = false,
    this.frecuenciaHz = 360.0,
    this.ventanaSegundos = 3.0,
    this.modoPapel25MmPorSeg = false,
    this.escalaVerticalFija,
    this.retrasoVisualMuestras = 0,
    this.aplicarFiltroVisual = true,
    this.altura = 320,
    this.mostrarCuadricula = true,
    this.mostrarEtiquetaEscala = true,
    this.temaOscuro = false,
  });

  /// Calcula la duración visible real (s) para un ancho en dp a 25 mm/s nominales.
  static double calcularVentanaPara25MmPorSeg(double anchoDp) {
    if (!anchoDp.isFinite || anchoDp <= 0) return 2.5;
    final dpPorSegundo = kVelocidadPapelMmPorSeg * kDpPorMilimetro;
    return math.max(0.5, anchoDp / dpPorSegundo);
  }

  @override
  State<ComponenteLienzoTrazadoEcg> createState() =>
      _ComponenteLienzoTrazadoEcgState();
}

class _ComponenteLienzoTrazadoEcgState extends State<ComponenteLienzoTrazadoEcg> {
  final EstadoEscalaVerticalEcg _estadoEscalaY = EstadoEscalaVerticalEcg();
  Float64List _bufferTrabajo = Float64List(4096);
  final Path _pathTrabajo = Path();
  Listenable? _repaintCombinado;

  @override
  void initState() {
    super.initState();
    _reconstruirRepaintListenable();
  }

  @override
  void didUpdateWidget(covariant ComponenteLienzoTrazadoEcg oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.repintadoListenable != oldWidget.repintadoListenable ||
        widget.retrasoVisualListenable != oldWidget.retrasoVisualListenable) {
      _reconstruirRepaintListenable();
    }
    if (widget.tieneCalibracion != oldWidget.tieneCalibracion ||
        (widget.isLeadOff && !oldWidget.isLeadOff)) {
      _estadoEscalaY.reiniciar();
    }
  }

  void _reconstruirRepaintListenable() {
    final fuentes = <Listenable>[
      if (widget.repintadoListenable != null) widget.repintadoListenable!,
      if (widget.retrasoVisualListenable != null) widget.retrasoVisualListenable!,
    ];
    _repaintCombinado = fuentes.isEmpty ? null : Listenable.merge(fuentes);
  }

  Float64List _asegurarBuffer(int longitud) {
    if (_bufferTrabajo.length < longitud) {
      _bufferTrabajo = Float64List(math.max(longitud, 4096));
    }
    return _bufferTrabajo;
  }

  String _construirTextoEscala() {
    final unidad = widget.tieneCalibracion
        ? 'mV calibrado'
        : 'Cuentas ADC (sin calibrar mV)';
    final escalaY = widget.escalaVerticalFija != null
        ? ' • ±${widget.escalaVerticalFija!.toStringAsFixed(widget.tieneCalibracion ? 1 : 0)}'
        : '';
    if (widget.modoPapel25MmPorSeg) {
      return '25 mm/s (nominal 0.04 s / 0.20 s) • ${widget.frecuenciaHz.toStringAsFixed(0)} Hz • $unidad$escalaY';
    }
    return '${widget.frecuenciaHz.toStringAsFixed(0)} Hz • $unidad • ${widget.ventanaSegundos.toStringAsFixed(0)} s$escalaY';
  }

  @override
  Widget build(BuildContext context) {
    final fondoContenedor = widget.temaOscuro ? const Color(0xFF0A111F) : Colors.white;
    final bordeContenedor =
        widget.temaOscuro ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
    final radio = widget.temaOscuro ? 20.0 : 16.0;
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0;

    return Container(
      height: widget.altura,
      width: double.infinity,
      decoration: BoxDecoration(
        color: fondoContenedor,
        borderRadius: BorderRadius.circular(radio),
        border: Border.all(color: bordeContenedor, width: 1.0),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radio),
        child: Stack(
          children: [
            // Aislamiento de repintado + Listenable directo para evitar invalidar widgets vecinos
            RepaintBoundary(
              child: CustomPaint(
                size: Size.infinite,
                painter: PintorLienzoEcg(
                  muestrasMv: widget.muestrasMv,
                  cabeceraEscritura: widget.cabeceraEscritura,
                  cabeceraActualGetter: widget.cabeceraActualGetter,
                  versionDatos: widget.versionDatos,
                  retrasoVisualListenable: widget.retrasoVisualListenable,
                  muestrasYaFiltradas: widget.muestrasYaFiltradas,
                  isLeadOff: widget.isLeadOff,
                  tieneCalibracion: widget.tieneCalibracion,
                  frecuenciaHz: widget.frecuenciaHz,
                  ventanaSegundos: widget.ventanaSegundos,
                  modoPapel25MmPorSeg: widget.modoPapel25MmPorSeg,
                  escalaVerticalFija: widget.escalaVerticalFija,
                  retrasoVisualMuestras: widget.retrasoVisualMuestras,
                  devicePixelRatio: dpr,
                  aplicarFiltroVisual: widget.aplicarFiltroVisual,
                  mostrarCuadricula: widget.mostrarCuadricula,
                  temaOscuro: widget.temaOscuro,
                  estadoEscalaY: _estadoEscalaY,
                  bufferTrabajo: _asegurarBuffer,
                  pathTrabajo: _pathTrabajo,
                  repaintListenable: _repaintCombinado,
                ),
              ),
            ),
            if (widget.isLeadOff)
              Positioned(
                top: 10,
                left: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: widget.temaOscuro
                        ? const Color(0xCC7F1D1D)
                        : const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFEF4444), width: 0.9),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.link_off_rounded,
                        size: 13,
                        color: Color(0xFFEF4444),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Electrodo desconectado — señal inválida',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: widget.temaOscuro
                              ? Colors.white
                              : const Color(0xFF991B1B),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            // Indicador técnico discreto inferior con calibración real (nunca 1 mV ficticio)
            if (widget.mostrarEtiquetaEscala)
              Positioned(
                left: 12,
                right: 12,
                bottom: 10,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: widget.temaOscuro
                              ? const Color(0xCC0F172A)
                              : Colors.white.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: widget.temaOscuro
                                ? const Color(0xFF233554)
                                : const Color(0xFFE2E8F0),
                            width: 0.8,
                          ),
                        ),
                        child: Text(
                          _construirTextoEscala(),
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            fontFamily: 'monospace',
                            color: widget.temaOscuro
                                ? const Color(0xFF94A3B8)
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class PintorLienzoEcg extends CustomPainter {
  final List<double> muestrasMv;
  final int cabeceraEscritura;
  final int Function()? cabeceraActualGetter;
  final int versionDatos;
  final ValueListenable<int>? retrasoVisualListenable;
  final bool muestrasYaFiltradas;
  final bool isLeadOff;
  final bool tieneCalibracion;
  final double frecuenciaHz;
  final double ventanaSegundos;
  final bool modoPapel25MmPorSeg;
  final double? escalaVerticalFija;
  final int retrasoVisualMuestras;
  final double devicePixelRatio;
  final bool aplicarFiltroVisual;
  final bool mostrarCuadricula;
  final bool temaOscuro;
  final EstadoEscalaVerticalEcg? estadoEscalaY;
  final Float64List Function(int longitud)? bufferTrabajo;
  final Path? pathTrabajo;

  static const Color colorTrazoEcgVerde = Color(0xFF00C853);
  static const Color colorTrazoEcgVerdeBrillante = Color(0xFF00E676);

  PintorLienzoEcg({
    required this.muestrasMv,
    required this.cabeceraEscritura,
    this.cabeceraActualGetter,
    this.versionDatos = 0,
    this.retrasoVisualListenable,
    this.muestrasYaFiltradas = false,
    required this.isLeadOff,
    required this.tieneCalibracion,
    this.frecuenciaHz = 360.0,
    this.ventanaSegundos = 3.0,
    this.modoPapel25MmPorSeg = false,
    this.escalaVerticalFija,
    this.retrasoVisualMuestras = 0,
    this.devicePixelRatio = 1.0,
    this.aplicarFiltroVisual = true,
    required this.mostrarCuadricula,
    this.temaOscuro = false,
    this.estadoEscalaY,
    this.bufferTrabajo,
    this.pathTrabajo,
    Listenable? repaintListenable,
  }) : super(repaint: repaintListenable);

  /// Construye la ruta visual usando trazado directo o decimación Min-Max por columna física
  /// para ventanas densas, conservando exactamente los extremos positivos/negativos (picos R y ondas S).
  static void construirPathEcg({
    required Path path,
    required List<double> serie,
    required int total,
    required double ancho,
    required double alto,
    required double factorEscalaY,
    required double dpr,
  }) {
    path.reset();
    if (total < 2 || ancho <= 0 || alto <= 0) return;
    final midY = alto * 0.5;
    final safeDpr = dpr > 0 ? dpr : 1.0;
    final maxColumnas = math.max(2, (ancho * safeDpr).round());

    if (total <= (maxColumnas * 1.5).round()) {
      bool trazoActivo = false;
      for (int i = 0; i < total; i++) {
        final v = serie[i];
        if (!v.isFinite) {
          trazoActivo = false;
          continue;
        }
        final x = (i / (total - 1)) * ancho;
        final y = (midY - (v * factorEscalaY)).clamp(2.0, alto - 2.0);
        if (!trazoActivo) {
          path.moveTo(x, y);
          trazoActivo = true;
        } else {
          path.lineTo(x, y);
        }
      }
      return;
    }

    // Decimación Min-Max por columna: preserva picos R/S en 6-10 s sin segmentos apilados
    bool trazoActivo = false;
    final double pasoX = ancho / (maxColumnas - 1);
    for (int col = 0; col < maxColumnas; col++) {
      final int inicio = (col * total) ~/ maxColumnas;
      final int fin = math.max(inicio + 1, ((col + 1) * total) ~/ maxColumnas);
      double? firstV;
      double? lastV;
      double minV = double.infinity;
      double maxV = double.negativeInfinity;
      bool tieneHueco = false;

      for (int i = inicio; i < fin && i < total; i++) {
        final v = serie[i];
        if (!v.isFinite) {
          tieneHueco = true;
          continue;
        }
        firstV ??= v;
        lastV = v;
        if (v < minV) minV = v;
        if (v > maxV) maxV = v;
      }

      if (firstV == null || lastV == null) {
        trazoActivo = false;
        continue;
      }

      final x = col * pasoX;
      final yFirst = (midY - (firstV * factorEscalaY)).clamp(2.0, alto - 2.0);
      final yMax = (midY - (maxV * factorEscalaY)).clamp(2.0, alto - 2.0);
      final yMin = (midY - (minV * factorEscalaY)).clamp(2.0, alto - 2.0);
      final yLast = (midY - (lastV * factorEscalaY)).clamp(2.0, alto - 2.0);

      if (!trazoActivo) {
        path.moveTo(x, yFirst);
        trazoActivo = true;
      } else {
        path.lineTo(x, yFirst);
      }
      if (yMax < yMin) {
        path.lineTo(x, yMax);
        path.lineTo(x, yMin);
      } else if (yMin < yMax) {
        path.lineTo(x, yMin);
        path.lineTo(x, yMax);
      }
      if ((yLast - yMin).abs() > 0.25 && (yLast - yMax).abs() > 0.25) {
        path.lineTo(x, yLast);
      }
      if (tieneHueco && !serie[math.min(fin - 1, total - 1)].isFinite) {
        trazoActivo = false;
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;

    // Recorte explícito y limpieza de fondo para impedir acumulación visual entre cuadros
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = temaOscuro ? const Color(0xFF0A111F) : Colors.white,
    );

    final ventanaEfectivaSeg = modoPapel25MmPorSeg
        ? ComponenteLienzoTrazadoEcg.calcularVentanaPara25MmPorSeg(w)
        : ventanaSegundos;
    final dpPorSeg = modoPapel25MmPorSeg
        ? (ComponenteLienzoTrazadoEcg.kVelocidadPapelMmPorSeg *
            ComponenteLienzoTrazadoEcg.kDpPorMilimetro)
        : (w / math.max(0.2, ventanaEfectivaSeg));

    // 1. Cuadrícula electrocardiográfica proporcional y uniforme:
    //    - 25 mm/s: cajas cuadradas exactas (0.04 s = 1 mm, 0.20 s = 5 mm)
    //    - 6-10 s: divisiones verticales proporcionales al paso temporal mayor (0.20 s)
    final safeDpr = devicePixelRatio > 0 ? devicePixelRatio : 1.0;
    final midY = h * 0.5;
    if (mostrarCuadricula) {
      final strokeMenor = math.max(0.5, 1.0 / safeDpr);
      final strokeMayor = math.max(0.9, 1.8 / safeDpr);

      final paintMenor = Paint()
        ..color = temaOscuro ? const Color(0xFF132036) : const Color(0xFFF1F5F9)
        ..strokeWidth = strokeMenor;

      final paintMayor = Paint()
        ..color = temaOscuro ? const Color(0xFF1D314F) : const Color(0xFFE2E8F0)
        ..strokeWidth = strokeMayor;

      final pasoMenorX = 0.04 * dpPorSeg;
      final pasoMayorX = 0.20 * dpPorSeg;
      final dibujarMenorX = pasoMenorX * safeDpr >= 3.0;

      if (dibujarMenorX) {
        for (int idx = 0;; idx++) {
          final x = idx * pasoMenorX;
          if (x > w) break;
          if (idx % 5 != 0) {
            canvas.drawLine(Offset(x, 0), Offset(x, h), paintMenor);
          }
        }
      }
      if (pasoMayorX > 0.5) {
        for (int idx = 0;; idx++) {
          final x = idx * pasoMayorX;
          if (x > w) break;
          canvas.drawLine(Offset(x, 0), Offset(x, h), paintMayor);
        }
      }

      const mmPx = ComponenteLienzoTrazadoEcg.kDpPorMilimetro;
      final pasoMayorY = modoPapel25MmPorSeg
          ? mmPx * 5.0
          : math.max(mmPx * 2.5, pasoMayorX);
      final pasoMenorY = pasoMayorY / 5.0;
      final dibujarMenorY = pasoMenorY * safeDpr >= 3.0;

      canvas.drawLine(Offset(0, midY), Offset(w, midY), paintMayor);
      for (int k = 1;; k++) {
        final dy = k * pasoMenorY;
        if (midY - dy < 0 && midY + dy > h) break;
        final esMayor = (k % 5 == 0);
        if (!esMayor && !dibujarMenorY) continue;
        final paint = esMayor ? paintMayor : paintMenor;
        if (midY - dy >= 0) {
          canvas.drawLine(Offset(0, midY - dy), Offset(w, midY - dy), paint);
        }
        if (midY + dy <= h) {
          canvas.drawLine(Offset(0, midY + dy), Offset(w, midY + dy), paint);
        }
      }
      if (pasoMayorY > 0.5 && !dibujarMenorY) {
        for (int k = 1;; k++) {
          final dy = k * pasoMayorY;
          if (midY - dy < 0 && midY + dy > h) break;
          if (midY - dy >= 0) {
            canvas.drawLine(Offset(0, midY - dy), Offset(w, midY - dy), paintMayor);
          }
          if (midY + dy <= h) {
            canvas.drawLine(Offset(0, midY + dy), Offset(w, midY + dy), paintMayor);
          }
        }
      }
    }

    // 2. Indicación discontinua explícita ante electrodo desconectado (LEAD_OFF)
    if (isLeadOff) {
      final paintLeadOff = Paint()
        ..color = const Color(0xFFEF4444)
        ..strokeWidth = 1.5
        ..isAntiAlias = true
        ..style = PaintingStyle.stroke;
      const dashLen = 8.0;
      const gapLen = 6.0;
      for (double x = 0; x < w; x += dashLen + gapLen) {
        final xFin = math.min(x + dashLen, w);
        canvas.drawLine(Offset(x, midY), Offset(xFin, midY), paintLeadOff);
      }
      canvas.restore();
      return;
    }

    // 3. Desenrollado cronológico sin re-filtrar en paint() cuando llegan muestras causales prefiltradas
    final headActual = cabeceraActualGetter != null
        ? cabeceraActualGetter!()
        : cabeceraEscritura;
    final retrasoActual = retrasoVisualListenable != null
        ? retrasoVisualListenable!.value
        : retrasoVisualMuestras;

    late final List<double> serie;
    late final int total;
    late final int muestrasValidas;
    late final double absMax;

    if (muestrasYaFiltradas && muestrasMv.isNotEmpty) {
      final safeFs = (frecuenciaHz.isFinite && frecuenciaHz > 10.0) ? frecuenciaHz : 360.0;
      final cantidadObjetivo = math.max(2, (safeFs * ventanaEfectivaSeg).round());
      final buf = bufferTrabajo != null
          ? bufferTrabajo!(cantidadObjetivo)
          : Float64List(cantidadObjetivo);
      final res = ProcesadorVisualEcg.desenrollarVentanaPreasignada(
        muestras: muestrasMv,
        salida: buf,
        cantidadSalida: cantidadObjetivo,
        cabeceraEscritura: headActual,
        ocultarRecientesMuestras: retrasoActual,
      );
      serie = buf;
      total = cantidadObjetivo;
      muestrasValidas = res.$1;
      absMax = res.$2;
    } else {
      final resultado = ProcesadorVisualEcg.prepararVentana(
        muestras: muestrasMv,
        cabeceraEscritura: headActual,
        frecuenciaHz: frecuenciaHz,
        ventanaSegundos: ventanaEfectivaSeg,
        aplicarFiltro: aplicarFiltroVisual,
        ocultarRecientesMuestras: retrasoActual,
      );
      serie = resultado.muestrasProcesadas;
      total = serie.length;
      muestrasValidas = resultado.muestrasRepresentadas;
      absMax = resultado.amplitudMaximaAbsoluta;
    }

    if (muestrasValidas < 2) {
      final paintIso = Paint()
        ..color = temaOscuro ? const Color(0xFF334155) : const Color(0xFF94A3B8)
        ..strokeWidth = 1.1
        ..isAntiAlias = true
        ..style = PaintingStyle.stroke;
      canvas.drawLine(Offset(0, midY), Offset(w, midY), paintIso);
      canvas.restore();
      return;
    }

    // 4. Escalado vertical simétrico estable mediante envolvente con ataque rápido / decaimiento lento
    final rangoY = estadoEscalaY != null
        ? estadoEscalaY!.calcularRango(
            absMaxVentana: absMax,
            tieneCalibracion: tieneCalibracion,
            escalaVerticalFija: escalaVerticalFija,
          )
        : (escalaVerticalFija != null && escalaVerticalFija! > 0
            ? escalaVerticalFija!
            : math.max(tieneCalibracion ? 1.5 : 120.0, absMax * 1.15));
    final factorEscalaY = (h * 0.42) / rangoY;

    // 5. Construcción de trazo limpio (punto a punto o decimación Min-Max en ventanas densas)
    final path = pathTrabajo ?? Path();
    construirPathEcg(
      path: path,
      serie: serie,
      total: total,
      ancho: w,
      alto: h,
      factorEscalaY: factorEscalaY,
      dpr: safeDpr,
    );

    if (temaOscuro) {
      final paintHalo = Paint()
        ..color = const Color(0x2800E676)
        ..strokeWidth = 3.2
        ..isAntiAlias = true
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(path, paintHalo);
    }

    final paintTrazo = Paint()
      ..color = temaOscuro ? colorTrazoEcgVerdeBrillante : colorTrazoEcgVerde
      ..strokeWidth = temaOscuro ? 1.55 : 1.45
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(path, paintTrazo);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant PintorLienzoEcg oldDelegate) {
    if (versionDatos != oldDelegate.versionDatos ||
        cabeceraEscritura != oldDelegate.cabeceraEscritura ||
        retrasoVisualMuestras != oldDelegate.retrasoVisualMuestras ||
        muestrasYaFiltradas != oldDelegate.muestrasYaFiltradas ||
        isLeadOff != oldDelegate.isLeadOff ||
        tieneCalibracion != oldDelegate.tieneCalibracion ||
        frecuenciaHz != oldDelegate.frecuenciaHz ||
        ventanaSegundos != oldDelegate.ventanaSegundos ||
        modoPapel25MmPorSeg != oldDelegate.modoPapel25MmPorSeg ||
        escalaVerticalFija != oldDelegate.escalaVerticalFija ||
        devicePixelRatio != oldDelegate.devicePixelRatio ||
        aplicarFiltroVisual != oldDelegate.aplicarFiltroVisual ||
        mostrarCuadricula != oldDelegate.mostrarCuadricula ||
        temaOscuro != oldDelegate.temaOscuro ||
        muestrasMv.length != oldDelegate.muestrasMv.length) {
      return true;
    }
    return !identical(muestrasMv, oldDelegate.muestrasMv);
  }
}
