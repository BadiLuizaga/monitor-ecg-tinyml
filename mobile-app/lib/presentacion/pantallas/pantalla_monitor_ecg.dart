import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../aplicacion/controladores/controlador_interfaz.dart';
import '../componentes/componente_avisos_estado_app.dart';
import '../componentes/componente_lienzo_trazado_ecg.dart';
import 'pantalla_dispositivos.dart';

/// Pantalla Monitor ECG rediseñada (Material 3 claro-lavanda + lienzo ECG oscuro):
/// - Barra superior con retorno, título, indicador real de estado y cronómetro.
/// - Lienzo principal negro azulado con cuadrícula calibrada (0.04 s / 0.20 s),
///   referencia 25 mm/s o ventana configurable (6-10 s) y renderizado Ticker desacoplado de BLE.
/// - 3 tarjetas compactas: Frecuencia cardíaca (BPM), Intervalo RR (ms) y Ritmo (reglas).
/// - Tarjeta de estado real de electrodos (solo "Conectados" con muestras reales sin LEAD_OFF).
/// - Tarjeta independiente de análisis TinyML con clasificación e índice de confianza reales.
/// - Controles inferiores: Detener, Pausar/Reanudar (principal) y Guardar.
class PantallaMonitorEcg extends StatefulWidget {
  final ControladorInterfaz controlador;

  const PantallaMonitorEcg({super.key, required this.controlador});

  @override
  State<PantallaMonitorEcg> createState() => _PantallaMonitorEcgState();
}

class _PantallaMonitorEcgState extends State<PantallaMonitorEcg>
    with SingleTickerProviderStateMixin {
  Timer? _timerCronometro;
  Ticker? _tickerSuave;
  Duration? _ultimoTickSuave;
  double _cabeceraVisualContinua = 0.0;
  final ValueNotifier<int> _retrasoVisualNotifier = ValueNotifier<int>(0);
  final ValueNotifier<int> _repintadoLienzoLocal = ValueNotifier<int>(0);
  late final Listenable _repintadoGraficaCombinado;

  double _ventanaSegundos = 6.0;
  bool _modoPapel25MmPorSeg = true;
  double? _escalaVerticalFija;

  int _segundosTranscurridos = 0;
  bool _enPausa = false;
  bool _guardando = false;
  List<double>? _muestrasPausa;
  int _cabeceraPausa = 0;
  int _versionVisualPausa = 0;
  int _retrasoPausa = 0;
  int _bpmPausa = 0;
  int _rrPausa = 0;
  String _ritmoPausa = 'No clasificado';
  bool _haySenalPausa = false;

  static const Color fondoLavanda = Color(0xFFF6F7FC);
  static const Color superficieTarjeta = Colors.white;
  static const Color bordeTarjeta = Color(0xFFE6E8F2);
  static const Color acentoVioleta = Color(0xFF5B5CE6);
  static const Color acentoAzul = Color(0xFF2563EB);
  static const Color violetaSuave = Color(0xFFEEF0FF);
  static const Color azulSuave = Color(0xFFEFF6FF);
  static const Color textoPrincipal = Color(0xFF0F172A);
  static const Color textoSecundario = Color(0xFF64748B);
  static const Color verdeNormal = Color(0xFF10B981);
  static const Color verdeFondo = Color(0xFFECFDF5);
  static const Color ambarAlerta = Color(0xFFD97706);
  static const Color ambarFondo = Color(0xFFFEF3C7);
  static const Color rojoCritico = Color(0xFFDC2626);
  static const Color rojoFondo = Color(0xFFFEE2E2);
  static const Color grisFondo = Color(0xFFF1F5F9);

  @override
  void initState() {
    super.initState();
    _repintadoGraficaCombinado = Listenable.merge([
      widget.controlador.repintadoLienzoNotifier,
      _repintadoLienzoLocal,
    ]);
    _tickerSuave = createTicker(_onTickSuave);
    _cabeceraVisualContinua =
        widget.controlador.totalMuestrasBufferEscritas.toDouble();
    _actualizarEstadoTimer();
  }

  void _onTickSuave(Duration elapsed) {
    if (!mounted || !widget.controlador.streamingActivo || _enPausa) {
      return;
    }
    final dtSec = _ultimoTickSuave == null
        ? 0.016
        : ((elapsed - _ultimoTickSuave!).inMicroseconds / 1000000.0)
            .clamp(0.0, 0.05);
    _ultimoTickSuave = elapsed;

    final fs = widget.controlador.frecuenciaMuestreoHz;
    final totalEscrito = widget.controlador.totalMuestrasBufferEscritas;

    // Jitter Buffer temporal real (~150 ms de colchón objetivo, máx. ~600 ms >> 18 muestras BLE)
    final colchonObjetivo = math.max(18, (fs * 0.15).round());
    final maxColchon = math.max(90, (fs * 0.60).round());

    if (totalEscrito < _cabeceraVisualContinua.floor()) {
      // Reinicio de sesión
      _cabeceraVisualContinua = totalEscrito.toDouble();
    } else if ((totalEscrito - _cabeceraVisualContinua) > maxColchon) {
      // Overrun / ráfaga inicial grande: posicionar preservando el colchón objetivo de 150 ms
      _cabeceraVisualContinua =
          math.max(0, totalEscrito - colchonObjetivo).toDouble();
    } else {
      final double lag = totalEscrito - _cabeceraVisualContinua;
      if (lag > 0) {
        // Control proporcional suave (±8 %) alrededor del colchón para absorber jitter BLE/reloj
        final double error = lag - colchonObjetivo;
        final double factorVelocidad =
            (1.0 + (error / math.max(1.0, fs)) * 0.30).clamp(0.92, 1.12);
        final double avance = fs * factorVelocidad * dtSec;
        _cabeceraVisualContinua = math.min(
          totalEscrito.toDouble(),
          _cabeceraVisualContinua + avance,
        );
      }
    }

    final nuevoRetraso =
        (totalEscrito - _cabeceraVisualContinua).round().clamp(0, maxColchon);
    final cambio = nuevoRetraso != _retrasoVisualNotifier.value;
    if (cambio) {
      _retrasoVisualNotifier.value = nuevoRetraso;
    } else if (_cabeceraVisualContinua < totalEscrito) {
      // Dispara únicamente el repintado aislado del CustomPainter (sin setState() global)
      _repintadoLienzoLocal.value++;
    }
  }

  void _actualizarEstadoTimer() {
    final debeAnimar = widget.controlador.streamingActivo && !_enPausa;
    if (debeAnimar) {
      _timerCronometro ??= Timer.periodic(const Duration(seconds: 1), (timer) {
        if (mounted) {
          setState(() {
            _segundosTranscurridos++;
          });
        }
      });
      if (_tickerSuave != null && !_tickerSuave!.isActive) {
        _ultimoTickSuave = null;
        _tickerSuave!.start();
      }
    } else {
      _timerCronometro?.cancel();
      _timerCronometro = null;
      if (_tickerSuave != null && _tickerSuave!.isActive) {
        _tickerSuave!.stop();
      }
      _ultimoTickSuave = null;
      _retrasoVisualNotifier.value = 0;
    }
  }

  @override
  void dispose() {
    _timerCronometro?.cancel();
    _tickerSuave?.dispose();
    _retrasoVisualNotifier.dispose();
    _repintadoLienzoLocal.dispose();
    super.dispose();
  }

  String _formatearTiempo(int totalSegundos) {
    final horas = totalSegundos ~/ 3600;
    final minutos = (totalSegundos % 3600) ~/ 60;
    final segundos = totalSegundos % 60;
    final hStr = horas.toString().padLeft(2, '0');
    final mStr = minutos.toString().padLeft(2, '0');
    final sStr = segundos.toString().padLeft(2, '0');
    return '$hStr:$mStr:$sStr';
  }

  String _textoTinyMlVisible(String clasificacionReal) {
    if (clasificacionReal == 'Esperando muestras') {
      return 'Esperando señal válida';
    }
    return clasificacionReal;
  }

  Color _obtenerColorTextoTinyMl(String clasificacion) {
    final texto = clasificacion.toLowerCase();
    if (texto.startsWith('sin clasificación') ||
        texto.startsWith('esperando')) {
      return textoSecundario;
    }
    if (texto.contains('normal (n)')) return verdeNormal;
    if (texto.contains('posible arritmia') ||
        texto.contains('ventricular') ||
        texto.contains('(v)')) {
      return rojoCritico;
    }
    if (texto.contains('atípico') ||
        texto.contains('supraventricular') ||
        texto.contains('analizando') ||
        texto.contains('sin latidos')) {
      return ambarAlerta;
    }
    if (texto.contains('error') ||
        texto.contains('no cargado') ||
        texto.contains('no disponible')) {
      return rojoCritico;
    }
    return acentoAzul;
  }

  Color _obtenerColorFondoTinyMl(String clasificacion) {
    final texto = clasificacion.toLowerCase();
    if (texto.startsWith('sin clasificación') ||
        texto.startsWith('esperando')) {
      return grisFondo;
    }
    if (texto.contains('normal (n)')) return verdeFondo;
    if (texto.contains('posible arritmia') ||
        texto.contains('ventricular') ||
        texto.contains('(v)')) {
      return rojoFondo;
    }
    if (texto.contains('atípico') ||
        texto.contains('supraventricular') ||
        texto.contains('analizando') ||
        texto.contains('sin latidos')) {
      return ambarFondo;
    }
    if (texto.contains('error') ||
        texto.contains('no cargado') ||
        texto.contains('no disponible')) {
      return rojoFondo;
    }
    return azulSuave;
  }

  ({String etiqueta, Color colorPunto, Color fondo, Color texto}) _resolverEstadoMedicion({
    required bool conectado,
    required bool streaming,
    required bool enPausa,
    required bool leadOff,
    required bool sensorNoDisponible,
  }) {
    if (!conectado) {
      return (
        etiqueta: 'Sin enlace',
        colorPunto: textoSecundario,
        fondo: grisFondo,
        texto: textoSecundario,
      );
    }
    if (sensorNoDisponible) {
      return (
        etiqueta: 'Sensor N/D',
        colorPunto: rojoCritico,
        fondo: rojoFondo,
        texto: rojoCritico,
      );
    }
    if (leadOff) {
      return (
        etiqueta: 'Electrodo suelto',
        colorPunto: rojoCritico,
        fondo: rojoFondo,
        texto: rojoCritico,
      );
    }
    if (enPausa) {
      return (
        etiqueta: 'En pausa',
        colorPunto: ambarAlerta,
        fondo: ambarFondo,
        texto: ambarAlerta,
      );
    }
    if (streaming) {
      return (
        etiqueta: 'Midiendo',
        colorPunto: verdeNormal,
        fondo: verdeFondo,
        texto: const Color(0xFF047857),
      );
    }
    return (
      etiqueta: 'Conectado',
      colorPunto: acentoAzul,
      fondo: azulSuave,
      texto: acentoAzul,
    );
  }

  void _alternarPausa() {
    setState(() {
      _enPausa = !_enPausa;
      if (_enPausa) {
        _muestrasPausa = List<double>.of(widget.controlador.muestrasVisualesEcg);
        _cabeceraPausa = widget.controlador.cabeceraEscrituraBuffer;
        _versionVisualPausa = widget.controlador.versionVisualEcg;
        _retrasoPausa = _retrasoVisualNotifier.value;
        _bpmPausa = widget.controlador.ritmoCardiacoBpm;
        _rrPausa = widget.controlador.intervaloRrMs;
        _ritmoPausa = widget.controlador.ritmoReglasTexto;
        _haySenalPausa = widget.controlador.haySenal;
      } else {
        _muestrasPausa = null;
        _retrasoPausa = 0;
        _cabeceraVisualContinua =
            widget.controlador.totalMuestrasBufferEscritas.toDouble();
        _retrasoVisualNotifier.value = 0;
      }
    });
  }

  void _mostrarDialogoTinyMl(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Análisis TinyML en dispositivo',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
        ),
        content: const Text(
          'Clasificación experimental de latidos ejecutada localmente en el ESP32 (TFLite Micro INT8, ventana de 252 muestras a 360 Hz).\n\n'
          '• Clases: Normal (N), Supraventricular (S), Ventricular (V), Fusión (F).\n'
          '• El ritmo por reglas RR y el análisis TinyML son independientes.\n'
          '• Prototipo académico experimental: no constituye diagnóstico médico.',
          style: TextStyle(fontSize: 13, height: 1.45, color: textoSecundario),
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: acentoVioleta),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controlador,
      builder: (context, _) {
        final ctrl = widget.controlador;
        final estaConectado = ctrl.conectado;
        final estaStreaming = ctrl.streamingActivo;
        final tieneLeadOff = ctrl.electrodoDesconectado;
        final sensorNoDisponible = ctrl.sensorNoDisponible;

        if (!estaStreaming && _enPausa) {
          _enPausa = false;
          _muestrasPausa = null;
        }

        final muestras = (_enPausa && _muestrasPausa != null)
            ? _muestrasPausa!
            : ctrl.muestrasVisualesEcg;
        final cabecera = (_enPausa && _muestrasPausa != null)
            ? _cabeceraPausa
            : ctrl.cabeceraEscrituraBuffer;
        final versionVisual = (_enPausa && _muestrasPausa != null)
            ? _versionVisualPausa
            : ctrl.versionVisualEcg;
        final retrasoVisual = (_enPausa && _muestrasPausa != null)
            ? _retrasoPausa
            : _retrasoVisualNotifier.value;
        final haySenal = (_enPausa && _muestrasPausa != null)
            ? _haySenalPausa
            : ctrl.haySenal;

        _actualizarEstadoTimer();

        final bpm = (_enPausa && _muestrasPausa != null)
            ? _bpmPausa
            : ctrl.ritmoCardiacoBpm;
        final rrMs = (_enPausa && _muestrasPausa != null)
            ? _rrPausa
            : ctrl.intervaloRrMs;
        final ritmoReglas = (_enPausa && _muestrasPausa != null)
            ? _ritmoPausa
            : ctrl.ritmoReglasTexto;

        final clasificacionReal = ctrl.clasificacionTinyMlTexto;
        final clasificacionVisible = _textoTinyMlVisible(clasificacionReal);
        final confianzaTinyMl = ctrl.ultimaConfianzaTinyMl;
        final colorTextoClasif = _obtenerColorTextoTinyMl(clasificacionReal);
        final colorFondoClasif = _obtenerColorFondoTinyMl(clasificacionReal);

        // Solo "Conectados" cuando hay enlace, muestras reales activas, sin LEAD_OFF y sensor operativo.
        final electrodosConectados =
            estaConectado && haySenal && !tieneLeadOff && !sensorNoDisponible;

        final estadoHeader = _resolverEstadoMedicion(
          conectado: estaConectado,
          streaming: estaStreaming,
          enPausa: _enPausa,
          leadOff: tieneLeadOff,
          sensorNoDisponible: sensorNoDisponible,
        );

        return Scaffold(
          backgroundColor: fondoLavanda,
          appBar: AppBar(
            backgroundColor: fondoLavanda,
            elevation: 0,
            scrolledUnderElevation: 0,
            leading: IconButton(
              icon: const Icon(
                Icons.arrow_back_rounded,
                size: 24,
                color: textoPrincipal,
              ),
              tooltip: 'Volver a Inicio',
              onPressed: () => ctrl.seleccionarPestana(0),
            ),
            titleSpacing: 0,
            title: Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Monitor ECG',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: textoPrincipal,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                      decoration: BoxDecoration(
                        color: estadoHeader.fondo,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: estadoHeader.colorPunto,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              estadoHeader.etiqueta,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: estadoHeader.texto,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  // Cronómetro de duración de sesión
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    decoration: BoxDecoration(
                      color: superficieTarjeta,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: bordeTarjeta),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.timer_outlined,
                          size: 13,
                          color: acentoVioleta,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _formatearTiempo(_segundosTranscurridos),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: textoPrincipal,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final alturaGrafica =
                    (constraints.maxHeight * 0.34).clamp(180.0, 255.0);

                return SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Etiqueta no diagnóstica + insignia de datos simulados si aplica
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          const ChipPrototipoAcademico(),
                          if (ctrl.esSimulado)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: ambarFondo,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: ambarAlerta.withValues(alpha: 0.45),
                                ),
                              ),
                              child: const Text(
                                'DATOS SIMULADOS / PROTOTIPO',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF92400E),
                                ),
                              ),
                            ),
                        ],
                      ),

                      if (sensorNoDisponible) ...[
                        const SizedBox(height: 8),
                        BannerSensorNoDisponible(
                          activo: true,
                          mensaje: ctrl.mensajeSensorNoDisponible,
                        ),
                      ],

                      const SizedBox(height: 10),

                      // B. GRÁFICA ECG PRINCIPAL SOBRE FONDO OSCURO AZULADO
                      ComponenteLienzoTrazadoEcg(
                        muestrasMv: muestras,
                        cabeceraEscritura: cabecera,
                        cabeceraActualGetter: () =>
                            _enPausa ? _cabeceraPausa : ctrl.cabeceraEscrituraBuffer,
                        versionDatos: versionVisual,
                        repintadoListenable:
                            _enPausa ? null : _repintadoGraficaCombinado,
                        retrasoVisualListenable:
                            _enPausa ? null : _retrasoVisualNotifier,
                        muestrasYaFiltradas: true,
                        retrasoVisualMuestras: retrasoVisual,
                        isLeadOff: tieneLeadOff,
                        tieneCalibracion: ctrl.tieneCalibracionMv,
                        frecuenciaHz: ctrl.frecuenciaMuestreoHz,
                        ventanaSegundos: _ventanaSegundos,
                        modoPapel25MmPorSeg: _modoPapel25MmPorSeg,
                        escalaVerticalFija: _escalaVerticalFija,
                        altura: alturaGrafica,
                        mostrarCuadricula: true,
                        temaOscuro: true,
                      ),

                      const SizedBox(height: 8),

                      // B2. Controles configurables compactos (1 fila sin desbordamiento)
                      Row(
                        children: [
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _ChipConfiguracionGrafica(
                                    etiqueta: '25 mm/s',
                                    seleccionado: _modoPapel25MmPorSeg,
                                    onTap: () => setState(() {
                                      _modoPapel25MmPorSeg = true;
                                    }),
                                  ),
                                  const SizedBox(width: 5),
                                  for (final seg in const [6.0, 8.0, 10.0]) ...[
                                    _ChipConfiguracionGrafica(
                                      etiqueta: '${seg.toInt()} s',
                                      seleccionado:
                                          !_modoPapel25MmPorSeg && _ventanaSegundos == seg,
                                      onTap: () => setState(() {
                                        _modoPapel25MmPorSeg = false;
                                        _ventanaSegundos = seg;
                                      }),
                                    ),
                                    const SizedBox(width: 5),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          PopupMenuButton<double>(
                            tooltip: 'Escala vertical',
                            onSelected: (valor) => setState(() {
                              _escalaVerticalFija = valor <= 0 ? null : valor;
                            }),
                            itemBuilder: (ctx) => [
                              const PopupMenuItem<double>(
                                value: -1.0,
                                child: Text('Escala Y: Auto'),
                              ),
                              for (final escala in (ctrl.tieneCalibracionMv
                                  ? const [1.0, 2.0]
                                  : const [250.0, 500.0, 1000.0]))
                                PopupMenuItem<double>(
                                  value: escala,
                                  child: Text(
                                    ctrl.tieneCalibracionMv
                                        ? '±${escala.toStringAsFixed(0)} mV'
                                        : '±${escala.toInt()}',
                                  ),
                                ),
                            ],
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: _escalaVerticalFija != null
                                    ? violetaSuave
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: _escalaVerticalFija != null
                                      ? acentoVioleta
                                      : bordeTarjeta,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _escalaVerticalFija == null
                                        ? 'Auto Y'
                                        : (ctrl.tieneCalibracionMv
                                            ? '±${_escalaVerticalFija!.toStringAsFixed(0)} mV'
                                            : '±${_escalaVerticalFija!.toInt()}'),
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: _escalaVerticalFija != null
                                          ? acentoVioleta
                                          : textoSecundario,
                                    ),
                                  ),
                                  const SizedBox(width: 2),
                                  Icon(
                                    Icons.expand_more_rounded,
                                    size: 14,
                                    color: _escalaVerticalFija != null
                                        ? acentoVioleta
                                        : textoSecundario,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 10),

                      // C. TRES TARJETAS COMPACTAS: BPM, INTERVALO RR Y RITMO
                      Row(
                        children: [
                          Expanded(
                            child: _TarjetaMetricaCompacta(
                              icono: Icons.favorite_rounded,
                              colorIcono: acentoVioleta,
                              fondoIcono: violetaSuave,
                              titulo: 'Frecuencia',
                              valor: (estaConectado && haySenal && bpm > 0)
                                  ? '$bpm'
                                  : '--',
                              subtitulo: (estaStreaming &&
                                      bpm == 0 &&
                                      !tieneLeadOff &&
                                      !sensorNoDisponible)
                                  ? 'Calc...'
                                  : 'BPM',
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _TarjetaMetricaCompacta(
                              icono: Icons.bolt_rounded,
                              colorIcono: acentoAzul,
                              fondoIcono: azulSuave,
                              titulo: 'Intervalo RR',
                              valor: (estaConectado && haySenal && rrMs > 0)
                                  ? '$rrMs'
                                  : '--',
                              subtitulo: 'ms',
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _TarjetaMetricaCompacta(
                              icono: Icons.graphic_eq_rounded,
                              colorIcono: acentoVioleta,
                              fondoIcono: violetaSuave,
                              titulo: 'Ritmo',
                              valor: ritmoReglas,
                              valorCompacto: true,
                              subtitulo: 'Reglas RR',
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 10),

                      // D. TARJETA HORIZONTAL DE ESTADO REAL DE ELECTRODOS
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: superficieTarjeta,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: bordeTarjeta),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: electrodosConectados
                                    ? verdeFondo
                                    : grisFondo,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                Icons.sensors_rounded,
                                size: 19,
                                color: electrodosConectados
                                    ? verdeNormal
                                    : textoSecundario,
                              ),
                            ),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Text(
                                'Electrodos',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: textoPrincipal,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: electrodosConectados
                                    ? verdeFondo
                                    : grisFondo,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: electrodosConectados
                                          ? verdeNormal
                                          : textoSecundario,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    electrodosConectados
                                        ? 'Conectados'
                                        : 'Desconectados',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: electrodosConectados
                                          ? const Color(0xFF047857)
                                          : textoSecundario,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 10),

                      // E. TARJETA INDEPENDIENTE: RESULTADO DEL ANÁLISIS (TINYML)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: superficieTarjeta,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: bordeTarjeta),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 30,
                                  height: 30,
                                  decoration: BoxDecoration(
                                    color: violetaSuave,
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                  child: const Icon(
                                    Icons.psychology_alt_rounded,
                                    color: acentoVioleta,
                                    size: 18,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                const Expanded(
                                  child: Text(
                                    'Resultado del análisis (TinyML)',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: textoPrincipal,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(
                                    Icons.info_outline_rounded,
                                    size: 19,
                                    color: textoSecundario,
                                  ),
                                  constraints: const BoxConstraints(
                                    minWidth: 32,
                                    minHeight: 32,
                                  ),
                                  padding: EdgeInsets.zero,
                                  tooltip: 'Información del análisis TinyML',
                                  onPressed: () =>
                                      _mostrarDialogoTinyMl(context),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 11,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colorFondoClasif,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      clasificacionVisible,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: colorTextoClasif,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    const Text(
                                      'Confianza',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        color: textoSecundario,
                                      ),
                                    ),
                                    Text(
                                      confianzaTinyMl != null
                                          ? '${(confianzaTinyMl * 100).toStringAsFixed(1)} %'
                                          : '-- %',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                        color: confianzaTinyMl != null
                                            ? colorTextoClasif
                                            : textoSecundario,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            if (confianzaTinyMl != null) ...[
                              const SizedBox(height: 8),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: confianzaTinyMl.clamp(0.0, 1.0),
                                  minHeight: 5,
                                  backgroundColor: grisFondo,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    colorTextoClasif,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),

                      // F. CONTROLES DE MEDICIÓN (DETENER, PAUSAR/REANUDAR PRINCIPAL Y GUARDAR)
                      _BarraControlesMonitor(
                        estaConectado: estaConectado,
                        estaStreaming: estaStreaming,
                        enPausa: _enPausa,
                        guardando: _guardando,
                        puedeGuardar: (_segundosTranscurridos > 0 ||
                                muestras.any((m) => !m.isNaN)) &&
                            !_guardando,
                        onConectar: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => PantallaDispositivos(
                                controlador: ctrl,
                              ),
                            ),
                          );
                        },
                        onIniciar: () {
                          ctrl.iniciarStreaming();
                          setState(() {
                            _segundosTranscurridos = 0;
                            _enPausa = false;
                            _muestrasPausa = null;
                          });
                        },
                        onDetener: () {
                          ctrl.detenerStreaming();
                          setState(() {
                            _enPausa = false;
                            _muestrasPausa = null;
                          });
                        },
                        onAlternarPausa: _alternarPausa,
                        onGuardar: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          setState(() {
                            _guardando = true;
                          });
                          final exito = await ctrl.guardarMedicionActual(
                            duracionSegundos: _segundosTranscurridos,
                          );
                          if (!mounted) return;
                          setState(() {
                            _guardando = false;
                          });
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(
                                exito
                                    ? 'Medición de ${_formatearTiempo(_segundosTranscurridos)} guardada correctamente en Registros.'
                                    : 'No se pudo guardar la medición localmente.',
                              ),
                              backgroundColor:
                                  exito ? acentoAzul : rojoCritico,
                              duration: const Duration(seconds: 3),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _TarjetaMetricaCompacta extends StatelessWidget {
  final IconData icono;
  final Color colorIcono;
  final Color fondoIcono;
  final String titulo;
  final String valor;
  final String subtitulo;
  final bool valorCompacto;

  const _TarjetaMetricaCompacta({
    required this.icono,
    required this.colorIcono,
    required this.fondoIcono,
    required this.titulo,
    required this.valor,
    required this.subtitulo,
    this.valorCompacto = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE6E8F2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: fondoIcono,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Icon(icono, size: 14, color: colorIcono),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  titulo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF64748B),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            valor,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: valorCompacto ? 14 : 20,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF0F172A),
              letterSpacing: -0.3,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitulo,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }
}

class _BarraControlesMonitor extends StatelessWidget {
  final bool estaConectado;
  final bool estaStreaming;
  final bool enPausa;
  final bool guardando;
  final bool puedeGuardar;
  final VoidCallback onConectar;
  final VoidCallback onIniciar;
  final VoidCallback onDetener;
  final VoidCallback onAlternarPausa;
  final VoidCallback onGuardar;

  const _BarraControlesMonitor({
    required this.estaConectado,
    required this.estaStreaming,
    required this.enPausa,
    required this.guardando,
    required this.puedeGuardar,
    required this.onConectar,
    required this.onIniciar,
    required this.onDetener,
    required this.onAlternarPausa,
    required this.onGuardar,
  });

  @override
  Widget build(BuildContext context) {
    const acentoVioleta = Color(0xFF5B5CE6);
    const acentoAzul = Color(0xFF2563EB);
    const bordeTarjeta = Color(0xFFE6E8F2);
    const textoPrincipal = Color(0xFF0F172A);
    const textoSecundario = Color(0xFF64748B);

    return Row(
      children: [
        // Botón Detener (izquierda)
        Expanded(
          child: SizedBox(
            height: 50,
            child: OutlinedButton.icon(
              onPressed: estaStreaming ? onDetener : null,
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFFDC2626),
                disabledForegroundColor: textoSecundario.withValues(alpha: 0.45),
                side: BorderSide(
                  color: estaStreaming
                      ? const Color(0xFFFCA5A5)
                      : bordeTarjeta,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              icon: const Icon(Icons.stop_rounded, size: 20),
              label: const Text(
                'Detener',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        // Botón principal: Pausar/Reanudar durante streaming; Iniciar o Conectar cuando inactivo
        Expanded(
          flex: 2,
          child: SizedBox(
            height: 52,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [acentoVioleta, acentoAzul],
                ),
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: acentoVioleta.withValues(alpha: 0.25),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: FilledButton.icon(
                onPressed: !estaConectado
                    ? onConectar
                    : (estaStreaming ? onAlternarPausa : onIniciar),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                icon: Icon(
                  !estaConectado
                      ? Icons.bluetooth_searching_rounded
                      : (estaStreaming
                          ? (enPausa
                              ? Icons.play_arrow_rounded
                              : Icons.pause_rounded)
                          : Icons.play_arrow_rounded),
                  size: 22,
                ),
                label: Text(
                  !estaConectado
                      ? 'Conectar BLE'
                      : (estaStreaming
                          ? (enPausa ? 'Reanudar' : 'Pausar')
                          : 'Iniciar'),
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        // Botón Guardar (conserva funcionalidad existente de persistencia en Registros)
        SizedBox(
          width: 52,
          height: 50,
          child: OutlinedButton(
            onPressed: puedeGuardar ? onGuardar : null,
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: textoPrincipal,
              disabledForegroundColor: textoSecundario.withValues(alpha: 0.45),
              side: const BorderSide(color: bordeTarjeta),
              padding: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: guardando
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: acentoVioleta,
                    ),
                  )
                : const Tooltip(
                    message: 'Guardar medición en Registros',
                    child: Icon(Icons.bookmark_border_rounded, size: 22),
                  ),
          ),
        ),
      ],
    );
  }
}

class _ChipConfiguracionGrafica extends StatelessWidget {
  final String etiqueta;
  final bool seleccionado;
  final VoidCallback onTap;

  const _ChipConfiguracionGrafica({
    required this.etiqueta,
    required this.seleccionado,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: seleccionado
              ? _PantallaMonitorEcgState.violetaSuave
              : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: seleccionado
                ? _PantallaMonitorEcgState.acentoVioleta
                : _PantallaMonitorEcgState.bordeTarjeta,
          ),
        ),
        child: Text(
          etiqueta,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: seleccionado
                ? _PantallaMonitorEcgState.acentoVioleta
                : _PantallaMonitorEcgState.textoSecundario,
          ),
        ),
      ),
    );
  }
}
