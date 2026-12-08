import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../../dominio/entidades/evento_alerta.dart';
import '../../dominio/entidades/medicion_guardada.dart';
import '../componentes/componente_lienzo_trazado_ecg.dart';

/// Modelo de datos que representa una sesión de medición ECG real persistida.
class RegistroEcg {
  final String id;
  final DateTime fechaHora;
  final Duration duracion;
  final int bpmPromedio;
  final int bpmMax;
  final int bpmMin;
  final String clasificacionTinyMl;
  final double? confianza;
  final String ritmoReglas;
  final String calidadSenal;
  final List<double> muestrasEcg;
  final List<AlertEvent> eventos;
  final double frecuenciaMuestreoHz;
  final int muestrasTotalesRecibidas;
  final double duracionFragmentoSegundos;
  final bool esFragmentoRecortado;
  final String modeloHardware;
  final bool esCalibradaMv;
  final int paquetesRecibidos;
  final int paquetesPerdidos;
  final int muestrasPerdidas;
  final bool tinyMlEmitioResultado;

  const RegistroEcg({
    required this.id,
    required this.fechaHora,
    required this.duracion,
    required this.bpmPromedio,
    required this.bpmMax,
    required this.bpmMin,
    required this.clasificacionTinyMl,
    this.confianza,
    this.ritmoReglas = 'No clasificado',
    required this.calidadSenal,
    required this.muestrasEcg,
    required this.eventos,
    this.frecuenciaMuestreoHz = 360.0,
    this.muestrasTotalesRecibidas = 0,
    this.duracionFragmentoSegundos = 0.0,
    this.esFragmentoRecortado = false,
    this.modeloHardware = 'No reportado',
    this.esCalibradaMv = false,
    this.paquetesRecibidos = 0,
    this.paquetesPerdidos = 0,
    this.muestrasPerdidas = 0,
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

  factory RegistroEcg.desdeMedicion(MedicionGuardada m) {
    return RegistroEcg(
      id: m.id,
      fechaHora: m.fechaHora,
      duracion: m.duracion,
      bpmPromedio: m.bpmPromedio,
      bpmMax: m.bpmMax,
      bpmMin: m.bpmMin,
      clasificacionTinyMl: m.clasificacionTinyMl,
      confianza: m.confianza,
      ritmoReglas: m.ritmoReglas,
      calidadSenal: m.calidadSenal,
      muestrasEcg: m.muestrasEcg,
      eventos: const [],
      frecuenciaMuestreoHz: m.frecuenciaMuestreoHz,
      muestrasTotalesRecibidas: m.muestrasTotalesEfectivas,
      duracionFragmentoSegundos: m.duracionFragmentoEfectivaSeg,
      esFragmentoRecortado: m.esFragmentoRecortado,
      modeloHardware: m.modeloHardware,
      esCalibradaMv: m.esCalibradaMv,
      paquetesRecibidos: m.paquetesRecibidos,
      paquetesPerdidos: m.paquetesPerdidos,
      muestrasPerdidas: m.muestrasPerdidas,
      tinyMlEmitioResultado: m.tinyMlEmitioResultado,
    );
  }

  /// Genera contenido en formato CSV estándar con trazabilidad real de unidades, duración total y fragmento
  String exportarCsv() {
    final buffer = StringBuffer();
    final confStr = confianza != null
        ? '${(confianza! * 100).toStringAsFixed(1)}%'
        : 'No emitida por protocolo';
    final unidad = esCalibradaMv ? 'Amplitud_mV' : 'Amplitud_ADC_cuentas';
    final fs = frecuenciaMuestreoHz > 0 ? frecuenciaMuestreoHz : 360.0;
    final fragSeg = duracionFragmentoEfectivaSeg;
    final offsetMs = offsetInicioFragmentoSegundos * 1000.0;

    buffer.writeln('# CardioAlert ESP32 - Reporte de Medición ECG');
    buffer.writeln('# Hardware: $modeloHardware');
    buffer.writeln('# Fecha: ${fechaHora.toIso8601String()}');
    buffer.writeln('# Duración total de sesión: ${duracion.inSeconds} segundos');
    buffer.writeln(
      '# Fragmento almacenado: ${fragSeg.toStringAsFixed(2)} segundos '
      '(${esFragmentoRecortado ? 'ventana recortada final desde ${offsetInicioFragmentoSegundos.toStringAsFixed(2)} s' : 'registro completo'})',
    );
    buffer.writeln(
      '# Muestras guardadas / totales recibidas: ${muestrasEcg.length} / $muestrasTotalesEfectivas',
    );
    buffer.writeln(
      '# Frecuencia nominal / efectiva: ${fs.toStringAsFixed(1)} Hz nominal / ${frecuenciaEfectivaHz.toStringAsFixed(1)} Hz efectiva',
    );
    buffer.writeln('# BPM Promedio: ${bpmPromedio > 0 ? "$bpmPromedio (Min: $bpmMin, Max: $bpmMax)" : "No disponible"}');
    buffer.writeln('# Clasificación TinyML: $clasificacionTinyMl (Confianza: $confStr)');
    buffer.writeln('# Ritmo reglas RR: $ritmoReglas');
    buffer.writeln('# Calidad de Señal: $calidadSenal ($paquetesRecibidos paq., $paquetesPerdidos perdidos, $muestrasPerdidas muestras perdidas)');
    buffer.writeln('Tiempo_ms,$unidad,BPM,Clasificacion_TinyML');

    final dtMs = 1000.0 / fs;
    for (int i = 0; i < muestrasEcg.length; i++) {
      final t = (offsetMs + (i * dtMs)).toStringAsFixed(2);
      final raw = muestrasEcg[i];
      final amp = raw.isNaN ? 'NaN' : (esCalibradaMv ? raw.toStringAsFixed(4) : raw.toStringAsFixed(0));
      buffer.writeln('$t,$amp,$bpmPromedio,$clasificacionTinyMl');
    }
    return buffer.toString();
  }
}

/// Pantalla independiente de Detalle de Medición con visualización ECG fiel y exportación CSV.
class PantallaDetalleRegistro extends StatelessWidget {
  final RegistroEcg registro;

  const PantallaDetalleRegistro({
    super.key,
    required this.registro,
  });

  static const Color fondoBlanco = Colors.white;
  static const Color superficieGris = Color(0xFFF8FAFC);
  static const Color bordeGris = Color(0xFFE2E8F0);
  static const Color azulIntenso = Color(0xFF1565C0);
  static const Color azulContenedor = Color(0xFFE3F2FD);
  static const Color textoPrincipal = Color(0xFF0F172A);
  static const Color textoSecundario = Color(0xFF64748B);
  static const Color verdeNormal = Color(0xFF10B981);
  static const Color rojoAlerta = Color(0xFFEF4444);

  @override
  Widget build(BuildContext context) {
    final textoLower = registro.clasificacionTinyMl.toLowerCase();
    final esArritmia = !textoLower.startsWith('sin ') &&
        (textoLower.contains('arritmia') ||
            textoLower.contains('ventricular') ||
            textoLower.contains('(v)'));
    final esNormal = textoLower.contains('normal (n)');

    final Color bgBadge = esArritmia
        ? const Color(0xFFFFEBEE)
        : (esNormal ? const Color(0xFFE8F5E9) : azulContenedor);
    final Color fgBadge = esArritmia
        ? rojoAlerta
        : (esNormal ? verdeNormal : azulIntenso);

    return Scaffold(
      backgroundColor: fondoBlanco,
      appBar: AppBar(
        backgroundColor: fondoBlanco,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: textoPrincipal),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Detalle de medición',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: textoPrincipal,
            letterSpacing: -0.3,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_outlined, color: azulIntenso),
            tooltip: 'Exportar CSV',
            onPressed: () => _compartirCsv(context),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // INFORMACIÓN GENERAL
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: superficieGris,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: bordeGris),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${registro.fechaHora.day}/${registro.fechaHora.month}/${registro.fechaHora.year} • ${_pad(registro.fechaHora.hour)}:${_pad(registro.fechaHora.minute)}',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: textoPrincipal,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: bgBadge,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            registro.clasificacionTinyMl,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: fgBadge,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _ElementoEstadistica(
                        etiqueta: 'Duración',
                        valor: '${registro.duracion.inSeconds} s',
                      ),
                      _ElementoEstadistica(
                        etiqueta: 'BPM Prom',
                        valor: registro.bpmPromedio > 0 ? '${registro.bpmPromedio}' : '--',
                      ),
                      _ElementoEstadistica(
                        etiqueta: 'Rango BPM',
                        valor: (registro.bpmMin > 0 && registro.bpmMax > 0)
                            ? '${registro.bpmMin} - ${registro.bpmMax}'
                            : '--',
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: bordeGris),
                    ),
                    child: Text(
                      'Calidad de señal: ${registro.calidadSenal}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: textoPrincipal,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),

            // VISUALIZADOR DE SEÑAL COMPLETA GUARDADA (MISMO RENDERIZADOR FIEL QUE MONITOR)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Text(
                    'Trazado electrocardiográfico registrado',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: textoPrincipal,
                    ),
                  ),
                ),
                Text(
                  '${registro.muestrasEcg.where((v) => !v.isNaN).length} muestras (${registro.duracionFragmentoEfectivaSeg.toStringAsFixed(1)} s)',
                  style: const TextStyle(fontSize: 11.5, color: textoSecundario),
                ),
              ],
            ),
            if (registro.esFragmentoRecortado) ...[
              const SizedBox(height: 6),
              Text(
                'Se almacenaron los últimos ${registro.duracionFragmentoEfectivaSeg.toStringAsFixed(1)} s '
                '(desde ${registro.offsetInicioFragmentoSegundos.toStringAsFixed(1)} s de ${registro.duracion.inSeconds} s totales).',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: textoSecundario,
                ),
              ),
            ],
            const SizedBox(height: 8),

            ComponenteLienzoTrazadoEcg(
              muestrasMv: registro.muestrasEcg,
              cabeceraEscritura: 0,
              isLeadOff: false,
              tieneCalibracion: registro.esCalibradaMv,
              frecuenciaHz: registro.frecuenciaMuestreoHz,
              ventanaSegundos: math.max(3.0, registro.duracionFragmentoEfectivaSeg.clamp(3.0, 10.0)),
              altura: 220,
              mostrarCuadricula: true,
              mostrarEtiquetaEscala: true,
            ),

            const SizedBox(height: 18),

            // INFERENCIA TINYML Y TELEMETRÍA REAL (SIN VALORES INVENTADOS)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: superficieGris,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: bordeGris),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Telemetría y Estado TinyML',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: textoPrincipal,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '• Hardware / Fuente: ${registro.modeloHardware}\n'
                    '• Estado TinyML: ${registro.clasificacionTinyMl}\n'
                    '• Confianza estadística: ${registro.confianza != null ? '${(registro.confianza! * 100).toStringAsFixed(1)}%' : 'No emitida por protocolo (sin alerta V)'}\n'
                    '• Ritmo (reglas RR ESP32): ${registro.ritmoReglas}\n'
                    '• Duración sesión / fragmento: ${registro.duracion.inSeconds} s totales / ${registro.duracionFragmentoEfectivaSeg.toStringAsFixed(1)} s guardados\n'
                    '• Muestras guardadas / totales: ${registro.muestrasEcg.length} / ${registro.muestrasTotalesEfectivas}\n'
                    '• Frecuencia nominal / efectiva: ${registro.frecuenciaMuestreoHz > 0 ? '${registro.frecuenciaMuestreoHz.toStringAsFixed(1)} Hz' : 'No reportada'} / ${registro.frecuenciaEfectivaHz.toStringAsFixed(1)} Hz efectiva\n'
                    '• Integridad BLE: ${registro.paquetesRecibidos} paquetes recibidos, ${registro.paquetesPerdidos} perdidos, ${registro.muestrasPerdidas} muestras perdidas\n'
                    '• Unidades de muestra: ${registro.esCalibradaMv ? 'Milivoltios calibrados (mV)' : 'Cuentas ADC crudas (sin calibrar mV)'}\n'
                    '• Uso: Prototipo experimental / No diagnóstico médico',
                    style: const TextStyle(
                      fontSize: 12,
                      color: textoSecundario,
                      height: 1.55,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // BOTÓN EXPORTAR CSV
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: azulIntenso,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(50),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.download_rounded, size: 22),
              label: const Text(
                'Exportar archivo CSV',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              onPressed: () => _compartirCsv(context),
            ),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Future<void> _compartirCsv(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final csvContenido = registro.exportarCsv();
    try {
      final dir = await getApplicationDocumentsDirectory();
      final nombreArchivo = 'cardioalert_${registro.id.replaceAll(RegExp(r"[^a-zA-Z0-9_-]"), "_")}.csv';
      final archivo = File('${dir.path}${Platform.pathSeparator}$nombreArchivo');
      await archivo.writeAsString(csvContenido);
      messenger.showSnackBar(
        SnackBar(
          content: Text('CSV guardado en ${archivo.path} (${csvContenido.length} bytes).'),
          backgroundColor: azulIntenso,
          duration: const Duration(seconds: 3),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('No se pudo guardar el archivo CSV: $e'),
          backgroundColor: const Color(0xFFEF4444),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  static String _pad(int n) => n.toString().padLeft(2, '0');
}

class _ElementoEstadistica extends StatelessWidget {
  final String etiqueta;
  final String valor;

  const _ElementoEstadistica({
    required this.etiqueta,
    required this.valor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          valor,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: Color(0xFF0F172A),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          etiqueta,
          style: const TextStyle(
            fontSize: 11,
            color: Color(0xFF64748B),
          ),
        ),
      ],
    );
  }
}
