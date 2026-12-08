// ignore_for_file: depend_on_referenced_packages
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import 'package:ecg_monitor/aplicacion/controladores/controlador_interfaz.dart';
import 'package:ecg_monitor/aplicacion/controladores/controlador_tema.dart';
import 'package:ecg_monitor/aplicacion/navegacion/andamiaje_navegacion_principal.dart';
import 'package:ecg_monitor/datos/repositorios/repositorio_ble_impl.dart';
import 'package:ecg_monitor/datos/repositorios/repositorio_mediciones_impl.dart';
import 'package:ecg_monitor/datos/servicios/cliente_ble_simulado.dart';
import 'package:ecg_monitor/dominio/entidades/dispositivo_cardio_alert.dart';
import 'package:ecg_monitor/nucleo/constantes/constantes_protocolo_ble.dart';
import 'package:ecg_monitor/presentacion/componentes/componente_lienzo_trazado_ecg.dart';
import '../mocks/mock_webview_platform.dart';

Uint8List _paqueteEcgPrueba({
  required int seq,
  required int firstSampleIndex,
  required List<int> samples,
  int flags = 0,
}) {
  final bd = ByteData(BleProtocolConstants.ecgHeaderSize + samples.length * 2);
  bd.setUint8(0, BleProtocolConstants.protocolVersion);
  bd.setUint8(1, BleProtocolConstants.packetTypeEcgSamples);
  bd.setUint16(2, seq, Endian.little);
  bd.setUint32(4, firstSampleIndex, Endian.little);
  bd.setUint8(8, samples.length);
  bd.setUint8(9, flags);
  for (int i = 0; i < samples.length; i++) {
    bd.setInt16(BleProtocolConstants.ecgHeaderSize + i * 2, samples[i], Endian.little);
  }
  return bd.buffer.asUint8List();
}

List<int> _generarLatidos72Bpm(int totalMuestras) {
  const periodo = 300; // 360 Hz -> 72 BPM
  return List<int>.generate(totalMuestras, (i) {
    final fase = i % periodo;
    if (fase >= 100 && fase <= 114) {
      final norm = (fase - 107) / 7.0;
      return (620.0 * (1.0 - norm * norm)).round();
    }
    if (fase >= 95 && fase < 100) return -85;
    if (fase > 114 && fase <= 120) return -125;
    if (fase >= 165 && fase <= 205) {
      final normT = (fase - 185) / 20.0;
      return (115.0 * (1.0 - normT * normT)).round();
    }
    if (fase >= 55 && fase <= 75) {
      final normP = (fase - 65) / 10.0;
      return (55.0 * (1.0 - normP * normP)).round();
    }
    return 0;
  });
}

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
    WebViewPlatform.instance = MockWebViewPlatform();
  });

  group('Rediseño Monitor ECG - Integración real de tarjetas, controles y renderizado', () {
    testWidgets('Flujo completo BLE -> trazado oscuro/verde -> pausa/reanudar/detener y electrodos reales',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final clienteFake = ClienteBleSimulado()
        ..deviceInfoJson =
            '{"v":1,"type":"device_info","device_id":"1A2B","fw_version":"0.1.0-dev",'
            '"hw_model":"ESP32-AD8232","sample_rate_hz":360.0,"sample_format":"int16",'
            '"adc_bits":12,"mv_per_count":null,"leads":1,"simulated":false}';
      final repoBle = RepositorioBleImpl(cliente: clienteFake);
      final controlador = AppUiController(
        repositorioBle: repoBle,
        repositorioMediciones: RepositorioMedicionesImpl(),
      );
      final themeController = ThemeController();
      final captureKey = GlobalKey();

      addTearDown(() {
        controlador.dispose();
        themeController.dispose();
        repoBle.dispose();
        clienteFake.dispose();
      });

      await tester.runAsync(() async {
        await controlador.conectarDispositivo(
          DispositivoCardioAlert(
            id: '02:00:00:00:1A:2B',
            nombre: 'ECG-TINYML-1A2B',
            rssi: -50,
            ultimoVisto: DateTime(2026, 12, 7),
          ),
        );
      });
      controlador.seleccionarPestana(1);

      await tester.pumpWidget(
        MaterialApp(
          home: RepaintBoundary(
            key: captureKey,
            child: AndamiajeNavegacionPrincipal(
              controlador: controlador,
              controladorTema: themeController,
            ),
          ),
        ),
      );
      await tester.pump();

      // 1. Con BLE conectado pero SIN muestras ECG todavía: inicia en 25 mm/s nominal sin 1 mV ficticio
      expect(find.text('Desconectados'), findsOneWidget);
      expect(find.text('Esperando señal válida'), findsOneWidget);
      expect(find.text('--'), findsNWidgets(2)); // BPM y RR vacíos
      expect(find.text('No clasificado'), findsOneWidget);
      expect(
        find.text('25 mm/s (nominal 0.04 s / 0.20 s) • 360 Hz • Cuentas ADC (sin calibrar mV)'),
        findsOneWidget,
      );
      expect(find.textContaining('1 mV'), findsNothing);

      // 1b. Selector de barrido temporal (25 mm/s, 6 s, 8 s, 10 s) y ganancia vertical
      await tester.tap(find.text('Auto Y'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('±500').last);
      await tester.pumpAndSettle();
      expect(
        find.text('25 mm/s (nominal 0.04 s / 0.20 s) • 360 Hz • Cuentas ADC (sin calibrar mV) • ±500'),
        findsOneWidget,
      );
      await tester.tap(find.text('±500').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Escala Y: Auto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('6 s'));
      await tester.pump();
      expect(find.text('360 Hz • Cuentas ADC (sin calibrar mV) • 6 s'), findsOneWidget);
      await tester.tap(find.text('25 mm/s'));
      await tester.pump();
      expect(
        find.text('25 mm/s (nominal 0.04 s / 0.20 s) • 360 Hz • Cuentas ADC (sin calibrar mV)'),
        findsOneWidget,
      );

      // 2. Iniciar streaming y enviar 3 segundos reales (1080 muestras a 360 Hz) + STATUS real TinyML
      await tester.tap(find.text('Iniciar'));
      await tester.pump();

      final latidos = _generarLatidos72Bpm(1080);
      await tester.runAsync(() async {
        for (int p = 0; p < 27; p++) {
          final chunk = latidos.sublist(p * 40, (p + 1) * 40);
          clienteFake.emitirNotificacion(
            BleProtocolConstants.ecgDataCharUuid,
            _paqueteEcgPrueba(seq: p, firstSampleIndex: p * 40, samples: chunk),
          );
        }
        clienteFake.emitirNotificacion(
          BleProtocolConstants.statusCharUuid,
          utf8.encode(
            json.encode({
              'v': 1,
              'type': 'status',
              'state': 'streaming',
              'error_code': 0,
              'error': 'OK',
              'uptime_ms': 4200,
              'bpm': 72,
              'rr_ms': 833,
              'rhythm_class': 1,
              'beat_class': 'N',
              'confidence': 0.946,
            }),
          ),
        );
        await pumpEventQueue();
      });
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Midiendo'), findsOneWidget);
      expect(find.text('Conectados'), findsOneWidget);
      expect(find.text('Normal'), findsOneWidget);
      expect(find.text('Normal (N)'), findsOneWidget);
      expect(find.text('94.6 %'), findsOneWidget);
      expect(find.byType(ComponenteLienzoTrazadoEcg), findsOneWidget);
      expect(controlador.ritmoCardiacoBpm, inInclusiveRange(70, 74));
      expect(controlador.intervaloRrMs, inInclusiveRange(820, 845));

      // Capturar renderizado PNG real del estado activo en directorio temporal portable
      final boundary = captureKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final pngBytes = await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2.0);
        final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
        return byteData!.buffer.asUint8List();
      });
      if (pngBytes != null) {
        final captureDir = Directory.systemTemp.createTempSync('cardioalert_render_');
        try {
          final archivoSalida = File('${captureDir.path}/monitor_ecg_redisenado_activo.png');
          archivoSalida.writeAsBytesSync(pngBytes);
          expect(archivoSalida.existsSync(), isTrue);
          expect(archivoSalida.lengthSync(), greaterThan(1024));
        } finally {
          if (captureDir.existsSync()) {
            captureDir.deleteSync(recursive: true);
          }
        }
      }

      // 3. Pausar congela el snapshot actual aunque lleguen nuevos paquetes BLE
      final bpmAntesPausa = controlador.ritmoCardiacoBpm;
      await tester.tap(find.text('Pausar'));
      await tester.pump();
      expect(find.text('En pausa'), findsOneWidget);
      expect(find.text('Reanudar'), findsOneWidget);

      await tester.runAsync(() async {
        clienteFake.emitirNotificacion(
          BleProtocolConstants.statusCharUuid,
          utf8.encode(
            json.encode({
              'v': 1,
              'type': 'status',
              'state': 'streaming',
              'error_code': 0,
              'error': 'OK',
              'uptime_ms': 6000,
              'bpm': 118,
              'rr_ms': 508,
              'rhythm_class': 2,
              'beat_class': 'V',
              'confidence': 0.910,
            }),
          ),
        );
        await pumpEventQueue();
      });
      await tester.pump();
      // El valor de Ritmo congelado en la tarjeta sigue mostrando Normal, no Taquicardia
      expect(find.text('Normal'), findsOneWidget);
      expect(bpmAntesPausa, inInclusiveRange(70, 74));

      // 4. Reanudar vuelve a modo en vivo
      await tester.tap(find.text('Reanudar'));
      await tester.pump();
      expect(find.text('Midiendo'), findsOneWidget);

      // 5. LEAD_OFF cambia electrodos a Desconectados sin perder enlace BLE
      await tester.runAsync(() async {
        clienteFake.emitirNotificacion(
          BleProtocolConstants.ecgDataCharUuid,
          _paqueteEcgPrueba(
            seq: 27,
            firstSampleIndex: 1080,
            samples: [0, 0, 0, 0],
            flags: BleProtocolConstants.flagLeadOff,
          ),
        );
        await pumpEventQueue();
      });
      await tester.pump();
      expect(find.text('Desconectados'), findsOneWidget);
      expect(find.text('Electrodo suelto'), findsWidgets);
      expect(find.text('Sin clasificación (electrodo suelto)'), findsOneWidget);

      // 6. Detener finaliza el streaming y vuelve el botón a Iniciar
      await tester.tap(find.text('Detener'));
      await tester.pump();
      expect(find.text('Iniciar'), findsOneWidget);

      // 7. Navegación inferior sigue funcionando hacia Registros
      await tester.tap(find.text('Registros'));
      await tester.pumpAndSettle();
      expect(find.text('Todos'), findsOneWidget);
    });
  });
}
