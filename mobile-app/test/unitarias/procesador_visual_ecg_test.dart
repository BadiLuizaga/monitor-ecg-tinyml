import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ecg_monitor/aplicacion/controladores/controlador_interfaz.dart';
import 'package:ecg_monitor/datos/repositorios/repositorio_ble_impl.dart';
import 'package:ecg_monitor/datos/repositorios/repositorio_mediciones_impl.dart';
import 'package:ecg_monitor/datos/servicios/cliente_ble_simulado.dart';
import 'package:ecg_monitor/dominio/entidades/dispositivo_cardio_alert.dart';
import 'package:ecg_monitor/dominio/procesamiento/procesador_visual_ecg.dart';
import 'package:ecg_monitor/nucleo/constantes/constantes_protocolo_ble.dart';
import 'package:ecg_monitor/presentacion/componentes/componente_lienzo_trazado_ecg.dart';

Uint8List _paqueteEcgRaw({
  required int seq,
  required int firstSampleIndex,
  required List<int> samples,
}) {
  final bd = ByteData(BleProtocolConstants.ecgHeaderSize + samples.length * 2);
  bd.setUint8(0, BleProtocolConstants.protocolVersion);
  bd.setUint8(1, BleProtocolConstants.packetTypeEcgSamples);
  bd.setUint16(2, seq, Endian.little);
  bd.setUint32(4, firstSampleIndex, Endian.little);
  bd.setUint8(8, samples.length);
  bd.setUint8(9, 0);
  for (int i = 0; i < samples.length; i++) {
    bd.setInt16(BleProtocolConstants.ecgHeaderSize + i * 2, samples[i], Endian.little);
  }
  return bd.buffer.asUint8List();
}

void main() {
  group('ProcesadorVisualEcg - Condicionamiento visual y ventana temporal 360 Hz', () {
    test('Desenrolla buffer circular y recorta ventana móvil exacta de los últimos 3 s sin duplicados', () {
      const fs = 360.0;
      const cap = 1080; // 3 segundos a 360 Hz
      final circular = List<double>.filled(cap, double.nan);
      int head = 0;

      for (int i = 0; i < 1500; i++) {
        circular[head] = i.toDouble();
        head = (head + 1) % cap;
      }

      final res = ProcesadorVisualEcg.prepararVentana(
        muestras: circular,
        cabeceraEscritura: head,
        frecuenciaHz: fs,
        ventanaSegundos: 3.0,
        aplicarFiltro: false,
      );

      expect(res.muestrasRecibidas, equals(1080));
      expect(res.muestrasRepresentadas, equals(1080));
      expect(res.muestrasOriginales.first, equals(420.0));
      expect(res.muestrasOriginales.last, equals(1499.0));

      for (int i = 1; i < res.muestrasOriginales.length; i++) {
        expect(res.muestrasOriginales[i], equals(res.muestrasOriginales[i - 1] + 1.0));
      }

      // Incluso si llega un registro de 10 s (3600 muestras), muestra solo los últimos 3 s (1080)
      final largo = List<double>.generate(3600, (i) => i.toDouble());
      final resRecortado = ProcesadorVisualEcg.prepararVentana(
        muestras: largo,
        cabeceraEscritura: 0,
        frecuenciaHz: fs,
        ventanaSegundos: 3.0,
        aplicarFiltro: false,
      );
      expect(resRecortado.muestrasOriginales.length, equals(1080));
      expect(resRecortado.muestrasOriginales.first, equals(2520.0));
      expect(resRecortado.muestrasOriginales.last, equals(3599.0));
    });

    test('Suprime deriva de línea base y ruido 50/60 Hz preservando picos R sin desfase ni saturación', () {
      const fs = 360.0;
      const total = 1080; // 3 s
      const periodo = 300; // 72 BPM

      final senalLimpia = List<double>.filled(total, 0.0);
      final senalContaminada = List<double>.filled(total, 0.0);
      final indicesPicosEsperados = <int>[];

      for (int i = 0; i < total; i++) {
        final fase = i % periodo;
        final tSeg = i / fs;
        double qrs = 0.0;
        if (fase >= 100 && fase <= 114) {
          final norm = (fase - 107) / 7.0;
          qrs = 600.0 * (1.0 - norm * norm);
          if (fase == 107) indicesPicosEsperados.add(i);
        } else if (fase >= 95 && fase < 100) {
          qrs = -80.0;
        } else if (fase > 114 && fase <= 120) {
          qrs = -120.0;
        } else if (fase >= 165 && fase <= 205) {
          final normT = (fase - 185) / 20.0;
          qrs = 110.0 * (1.0 - normT * normT);
        }

        senalLimpia[i] = qrs;
        // Offset DC alto + deriva respiratoria 0.25 Hz + zumbido 50 Hz / 60 Hz
        senalContaminada[i] = qrs +
            850.0 +
            180.0 * math.sin(2.0 * math.pi * 0.25 * tSeg) +
            140.0 * math.sin(2.0 * math.pi * 50.0 * tSeg) +
            120.0 * math.sin(2.0 * math.pi * 60.0 * tSeg);
      }

      final res = ProcesadorVisualEcg.prepararVentana(
        muestras: senalContaminada,
        frecuenciaHz: fs,
        ventanaSegundos: 3.0,
        aplicarFiltro: true,
      );

      expect(res.muestrasRecibidas, equals(total));
      expect(res.muestrasRepresentadas, equals(total));
      expect(res.mediaOriginal, greaterThan(800.0));

      // Media residual de la señal procesada cercana a 0 (línea base corregida)
      final mediaProcesada =
          res.muestrasProcesadas.reduce((a, b) => a + b) / res.muestrasProcesadas.length;
      expect(mediaProcesada.abs(), lessThan(15.0));

      // Verificar que el zumbido de red en tramos isoeléctricos (entre complejos) fue suprimido >= 90 %
      double energiaRuidoAntes = 0.0;
      double energiaRuidoDespues = 0.0;
      int muestrasSilencio = 0;
      for (int i = 20; i < total - 20; i++) {
        final fase = i % periodo;
        if (fase >= 230 && fase <= 280) {
          final diffAntes = senalContaminada[i] - senalContaminada[i - 1];
          final diffDespues = res.muestrasProcesadas[i] - res.muestrasProcesadas[i - 1];
          energiaRuidoAntes += diffAntes * diffAntes;
          energiaRuidoDespues += diffDespues * diffDespues;
          muestrasSilencio++;
        }
      }
      expect(muestrasSilencio, greaterThan(50));
      expect(energiaRuidoDespues, lessThan(energiaRuidoAntes * 0.05));

      // Verificar que cada pico R conserva su posición temporal exacta (fase cero) y >= 80 % de amplitud
      for (final idxPico in indicesPicosEsperados) {
        if (idxPico < 30 || idxPico > total - 30) continue;
        int idxMaxLocal = idxPico;
        double valMaxLocal = double.negativeInfinity;
        for (int k = idxPico - 3; k <= idxPico + 3; k++) {
          if (res.muestrasProcesadas[k] > valMaxLocal) {
            valMaxLocal = res.muestrasProcesadas[k];
            idxMaxLocal = k;
          }
        }
        expect((idxMaxLocal - idxPico).abs(), lessThanOrEqualTo(1));
        expect(valMaxLocal, greaterThan(600.0 * 0.80));
        expect(valMaxLocal, lessThan(600.0 * 1.15)); // Sin sobreimpulso ni saturación artificial
      }
    });

    test('Preserva huecos NaN de paquetes perdidos sin contaminar segmentos válidos contiguos', () {
      final datos = List<double>.generate(300, (i) => 500.0 + (i % 50 == 25 ? 400.0 : 0.0));
      for (int g = 140; g < 160; g++) {
        datos[g] = double.nan;
      }

      final res = ProcesadorVisualEcg.prepararVentana(
        muestras: datos,
        frecuenciaHz: 360.0,
        ventanaSegundos: 3.0,
        aplicarFiltro: true,
      );

      expect(res.muestrasRecibidas, equals(280));
      expect(res.muestrasRepresentadas, equals(280));
      for (int g = 140; g < 160; g++) {
        expect(res.muestrasProcesadas[g].isNaN, isTrue);
      }
      expect(res.muestrasProcesadas[139].isFinite, isTrue);
      expect(res.muestrasProcesadas[160].isFinite, isTrue);
    });
  });

  group('Integración Controlador + Lienzo Verde ECG', () {
    test('Contabiliza exactamente muestras recibidas sin duplicados para trazado de 360 Hz', () async {
      SharedPreferences.setMockInitialValues({});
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
      addTearDown(() {
        controlador.dispose();
        repoBle.dispose();
        clienteFake.dispose();
      });

      await controlador.conectarDispositivo(
        DispositivoCardioAlert(
          id: 'AA:BB:CC:11:22:33',
          nombre: 'ECG-TINYML-2233',
          rssi: -52,
          ultimoVisto: DateTime(2026, 12, 7),
        ),
      );
      await controlador.iniciarStreaming();

      // Enviar 360 muestras reales (1 segundo exacto a 360 Hz en 9 paquetes de 40 muestras)
      for (int p = 0; p < 9; p++) {
        final muestras = List<int>.generate(40, (i) => i == 10 ? 520 : 12);
        clienteFake.emitirNotificacion(
          BleProtocolConstants.ecgDataCharUuid,
          _paqueteEcgRaw(seq: p, firstSampleIndex: p * 40, samples: muestras),
        );
      }
      await pumpEventQueue();

      expect(controlador.muestrasRecibidasSesion, equals(360));
      expect(controlador.tieneCalibracionMv, isFalse);
      expect(controlador.frecuenciaMuestreoHz, equals(360.0));
      expect(controlador.versionVisualEcg, greaterThan(0));
      await controlador.detenerStreaming();
    });

    testWidgets('Renderiza trazo ECG verde dentro de RepaintBoundary sin calibración ficticia', (tester) async {
      final muestras = List<double>.generate(1080, (i) => (i % 300 == 120) ? 520.0 : 15.0);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ComponenteLienzoTrazadoEcg(
              muestrasMv: muestras,
              cabeceraEscritura: 0,
              versionDatos: 1,
              isLeadOff: false,
              tieneCalibracion: false,
              frecuenciaHz: 360.0,
              ventanaSegundos: 3.0,
            ),
          ),
        ),
      );

      expect(PintorLienzoEcg.colorTrazoEcgVerde, equals(const Color(0xFF00C853)));
      expect(find.byType(RepaintBoundary), findsWidgets);
      expect(find.text('360 Hz • Cuentas ADC (sin calibrar mV) • 3 s'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ComponenteLienzoTrazadoEcg(
              muestrasMv: muestras,
              cabeceraEscritura: 0,
              versionDatos: 2,
              isLeadOff: true,
              tieneCalibracion: false,
              frecuenciaHz: 360.0,
              ventanaSegundos: 3.0,
            ),
          ),
        ),
      );
      expect(find.byType(ComponenteLienzoTrazadoEcg), findsOneWidget);
    });

    test('ocultarRecientesMuestras permite barrido suave sin invadir muestras ocultas', () {
      const n = 360 * 10;
      final muestras = List<double>.generate(n, (i) => i.toDouble());
      // Simular buffer lleno con cabecera=0 (índice 0 es el más antiguo, n-1 el más nuevo)
      final r = ProcesadorVisualEcg.prepararVentana(
        muestras: muestras,
        cabeceraEscritura: 0,
        frecuenciaHz: 360.0,
        ventanaSegundos: 6.0,
        aplicarFiltro: false,
        ocultarRecientesMuestras: 40,
      );

      final ultimaOrig = r.muestrasOriginales.last;
      expect(ultimaOrig, equals((n - 41).toDouble()));
      expect(r.muestrasOriginales.length, equals(360 * 6));
    });

    testWidgets('Modo 25 mm/s calcula ventana por densidad dp/mm y acepta escala vertical fija',
        (tester) async {
      final ventana25Mm = ComponenteLienzoTrazadoEcg.calcularVentanaPara25MmPorSeg(
        25.0 * ComponenteLienzoTrazadoEcg.kDpPorMilimetro * 2.5,
      );
      expect(ventana25Mm, closeTo(2.5, 0.01));

      final muestras = List<double>.generate(
        1080,
        (i) => 200.0 * math.sin(2.0 * math.pi * 1.2 * (i / 360.0)),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ComponenteLienzoTrazadoEcg(
              muestrasMv: muestras,
              modoPapel25MmPorSeg: true,
              escalaVerticalFija: 500.0,
              frecuenciaHz: 360.0,
              tieneCalibracion: false,
            ),
          ),
        ),
      );

      expect(
        find.text('25 mm/s (nominal 0.04 s / 0.20 s) • 360 Hz • Cuentas ADC (sin calibrar mV) • ±500'),
        findsOneWidget,
      );
    });

    test('ProcesadorVisualIncrementalEcg (señal sintética de prueba): elimina DC/deriva sin bombeo, aplica notch selectivo y reinicia en NaN', () {
      // DATO SINTÉTICO DE PRUEBA (nunca medición clínica): 6 s a 360 Hz en bloques de 18 muestras
      const fs = 360.0;
      const n = 360 * 6;
      final proc60 = ProcesadorVisualIncrementalEcg(
        frecuenciaHz: fs,
        notchRed: FrecuenciaNotchRed.solo60Hz,
      );

      final salida = <double>[];
      for (int i = 0; i < n; i++) {
        final t = i / fs;
        final offsetDc = 900.0;
        final derivaLenta = 160.0 * math.sin(2.0 * math.pi * 0.20 * t);
        final ruido60Hz = 110.0 * math.sin(2.0 * math.pi * 60.0 * t);
        final pulso = (i % 300 == 120) ? 620.0 : 0.0;
        salida.add(proc60.procesarMuestra(offsetDc + derivaLenta + ruido60Hz + pulso));
      }

      // Tras estabilización (> 1.5 s), la media isoeléctrica en zonas planas no bombea ni retiene offset DC
      final segmentoIsoTardio = <double>[];
      for (int i = 900; i < n; i++) {
        if ((i % 300) >= 210 && (i % 300) <= 270) {
          segmentoIsoTardio.add(salida[i]);
        }
      }
      final mediaIso = segmentoIsoTardio.reduce((a, b) => a + b) / segmentoIsoTardio.length;
      final maxAbsIso = segmentoIsoTardio.map((v) => v.abs()).reduce(math.max);
      expect(mediaIso.abs(), lessThan(15.0)); // Offset DC de 900 suprimido >98 %
      expect(maxAbsIso, lessThan(35.0)); // Deriva 0.20 Hz (160) y 60 Hz (110) atenuados >96 %

      // El notch selectivo solo60Hz no atenúa indebidamente señales en 50 Hz; ambas50Y60Hz sí atenúa 50 Hz
      final procAmbas = ProcesadorVisualIncrementalEcg(
        frecuenciaHz: fs,
        notchRed: FrecuenciaNotchRed.ambas50Y60Hz,
      );
      double maxOut60OnlyOn50 = 0.0;
      double maxOutAmbasOn50 = 0.0;
      final proc60Test = ProcesadorVisualIncrementalEcg(
        frecuenciaHz: fs,
        notchRed: FrecuenciaNotchRed.solo60Hz,
      );
      for (int i = 0; i < 720; i++) {
        final s50 = 100.0 * math.sin(2.0 * math.pi * 50.0 * (i / fs));
        final y1 = proc60Test.procesarMuestra(s50);
        final y2 = procAmbas.procesarMuestra(s50);
        if (i >= 540) {
          maxOut60OnlyOn50 = math.max(maxOut60OnlyOn50, y1.abs());
          maxOutAmbasOn50 = math.max(maxOutAmbasOn50, y2.abs());
        }
      }
      // Sin notch 50 Hz, a 50 Hz solo actúa la caída natural del LPF 40 Hz (~50 %);
      // con notch 50 Hz activo la atenuación cae por debajo de 12 %.
      expect(maxOut60OnlyOn50, greaterThan(40.0));
      expect(maxOutAmbasOn50, lessThan(12.0));

      // Ante NaN reinicia sin escalón gigante en la muestra posterior con DC=1100
      expect(proc60.procesarMuestra(double.nan).isNaN, isTrue);
      expect(proc60.muestrasContinuasDesdeReinicio, equals(0));
      final postNaN = proc60.procesarMuestra(1100.0);
      expect(postNaN.abs(), lessThan(1e-6));
    });

    test('EstadoEscalaVerticalEcg evita amplificar ruido basal y estabiliza picos entrando/saliendo', () {
      final escala = EstadoEscalaVerticalEcg();
      // Ruido basal de 30 cuentas NO amplifica al 100% gracias al piso mínimo de 120 cuentas
      final rRuido = escala.calcularRango(absMaxVentana: 30.0, tieneCalibracion: false);
      expect(rRuido, equals(120.0));

      // Ataque rápido ante pico QRS de 650 cuentas (~747.5 objetivo)
      double rPico = rRuido;
      for (int f = 0; f < 6; f++) {
        rPico = escala.calcularRango(absMaxVentana: 650.0, tieneCalibracion: false);
      }
      expect(rPico, greaterThan(680.0));

      // Decaimiento lento si en el frame siguiente cae absMax a 120 (sin cambio brusco vertical)
      final rDespues = escala.calcularRango(absMaxVentana: 120.0, tieneCalibracion: false);
      expect((rPico - rDespues) / rPico, lessThan(0.05));
    });

    test('PintorLienzoEcg.construirPathEcg conserva picos R/S durante decimación Min-Max en 10 s (3600 muestras)', () {
      const n = 3600;
      final serie = List<double>.filled(n, 0.0);
      serie[1234] = 880.0; // Pico R estrecho
      serie[1237] = -320.0; // Onda S estrecha
      final path = Path();
      PintorLienzoEcg.construirPathEcg(
        path: path,
        serie: serie,
        total: n,
        ancho: 350.0,
        alto: 220.0,
        factorEscalaY: (220.0 * 0.42) / 1000.0,
        dpr: 1.0,
      );
      final bounds = path.getBounds();
      final midY = 110.0;
      final scaleY = (220.0 * 0.42) / 1000.0;
      expect(bounds.top, closeTo(midY - 880.0 * scaleY, 1.5));
      expect(bounds.bottom, closeTo(midY + 320.0 * scaleY, 1.5));
    });
  });
}
