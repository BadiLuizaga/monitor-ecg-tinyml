import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ecg_monitor/aplicacion/controladores/controlador_interfaz.dart';
import 'package:ecg_monitor/datos/repositorios/repositorio_ble_impl.dart';
import 'package:ecg_monitor/datos/repositorios/repositorio_mediciones_impl.dart';
import 'package:ecg_monitor/datos/servicios/cliente_ble_simulado.dart';
import 'package:ecg_monitor/datos/servicios/servicio_permisos_ble.dart';
import 'package:ecg_monitor/dominio/entidades/dispositivo_cardio_alert.dart';
import 'package:ecg_monitor/dominio/entidades/medicion_guardada.dart';
import 'package:ecg_monitor/dominio/procesamiento/detector_picos_r.dart';
import 'package:ecg_monitor/nucleo/constantes/constantes_protocolo_ble.dart';
import 'package:ecg_monitor/presentacion/pantallas/pantalla_detalle_registro.dart';

Uint8List _construirPaqueteEcg({
  required int seq,
  required int firstSampleIndex,
  required List<int> samples,
  int flags = 0,
}) {
  final totalBytes = BleProtocolConstants.ecgHeaderSize + samples.length * 2;
  final bd = ByteData(totalBytes);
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

void main() {
  group('DetectorPicosR (Pan-Tompkins con pasa-banda 5-15 Hz)', () {
    test('Calcula BPM fisiológico con picos R periódicos a 360 Hz (72 BPM)', () {
      final detector = DetectorPicosR(fs: 360.0);
      const periodoMuestras = 300; // 360 * 60 / 72 = 300 muestras (833 ms)
      int picosDetectados = 0;

      for (int i = 0; i < 5400; i++) {
        final fase = i % periodoMuestras;
        double valor = 0.0;
        if (fase >= 100 && fase <= 114) {
          final t = (fase - 107) / 7.0;
          valor = 600.0 * (1.0 - t * t); // Cuentas ADC típicas AD8232
        } else if (fase >= 95 && fase < 100) {
          valor = -80.0;
        } else if (fase > 114 && fase <= 120) {
          valor = -120.0;
        } else if (fase >= 160 && fase <= 200) {
          valor = 90.0;
        }
        if (detector.procesarMuestra(valor)) {
          picosDetectados++;
        }
      }

      expect(picosDetectados, greaterThanOrEqualTo(10));
      expect(detector.bpmEstimado, inInclusiveRange(70, 74));
      expect(detector.ultimoIntervaloRrMs, inInclusiveRange(820, 845));
    });

    test('Suprime deriva de línea base e interferencia de 60 Hz calculando taquicardia sintética de 120 BPM', () {
      final detector = DetectorPicosR(fs: 360.0);
      const periodoMuestras = 180; // 120 BPM a 360 Hz (500 ms)

      for (int i = 0; i < 5400; i++) {
        final fase = i % periodoMuestras;
        final tSeg = i / 360.0;
        // Deriva lenta + zumbido 60 Hz de red eléctrica
        double valor = 350.0 + 120.0 * math.sin(2.0 * math.pi * 0.25 * tSeg) +
            35.0 * math.sin(2.0 * math.pi * 60.0 * tSeg);

        if (fase >= 50 && fase <= 64) {
          final t = (fase - 57) / 7.0;
          valor += 700.0 * (1.0 - t * t);
        }
        detector.procesarMuestra(valor);
      }

      expect(detector.bpmEstimado, inInclusiveRange(116, 124));
      expect(detector.ultimoIntervaloRrMs, inInclusiveRange(485, 515));
    });

    test('Señal plana o ruido térmico mínimo mantiene BPM en 0 sin falsos latidos', () {
      final detector = DetectorPicosR(fs: 360.0);
      for (int i = 0; i < 3600; i++) {
        detector.procesarMuestra(200.0); // DC constante sin complejos QRS
      }
      expect(detector.bpmEstimado, equals(0));
      expect(detector.ultimoIntervaloRrMs, equals(0));
    });

    test('Expiración por ausencia de latidos (> 3 segundos) reinicia BPM a 0', () {
      final detector = DetectorPicosR(fs: 360.0);
      const periodoMuestras = 300; // 72 BPM
      for (int i = 0; i < 3600; i++) {
        final fase = i % periodoMuestras;
        double valor = 0.0;
        if (fase >= 100 && fase <= 114) {
          final t = (fase - 107) / 7.0;
          valor = 500.0 * (1.0 - t * t);
        }
        detector.procesarMuestra(valor);
      }
      expect(detector.bpmEstimado, inInclusiveRange(70, 74));

      // 4 segundos de línea plana
      for (int i = 0; i < 360 * 4; i++) {
        detector.procesarMuestra(0.0);
      }
      expect(detector.bpmEstimado, equals(0));
    });

    test('Reiniciar limpia el estado del detector', () {
      final detector = DetectorPicosR(fs: 360.0);
      for (int i = 0; i < 1000; i++) {
        detector.procesarMuestra(1.0);
      }
      detector.reiniciar();
      expect(detector.bpmEstimado, equals(0));
      expect(detector.ultimoIntervaloRrMs, equals(0));
    });
  });

  group('MedicionGuardada y Persistencia Local', () {
    test('Serializa y deserializa correctamente conservando confianza null y huecos NaN', () {
      final ahora = DateTime.now();
      final medicion = MedicionGuardada(
        id: 'med_test_null_conf',
        fechaHora: ahora,
        duracion: const Duration(seconds: 45),
        bpmPromedio: 0,
        bpmMin: 0,
        bpmMax: 0,
        clasificacionTinyMl: 'Sin alerta TinyML (protocolo solo notifica clase V)',
        confianza: null,
        ritmoReglas: 'Normal',
        calidadSenal: 'Válida (0% pérdida)',
        muestrasEcg: [100.0, double.nan, -50.0, 25.0],
        frecuenciaMuestreoHz: 360.0,
        modeloHardware: 'ESP32-AD8232',
        esCalibradaMv: false,
        paquetesRecibidos: 120,
        paquetesPerdidos: 1,
      );

      final jsonStr = medicion.toJsonString();
      final reconstruida = MedicionGuardada.fromJsonString(jsonStr);

      expect(reconstruida.id, equals('med_test_null_conf'));
      expect(reconstruida.confianza, isNull);
      expect(reconstruida.esArritmia, isFalse);
      expect(reconstruida.muestrasEcg[0], equals(100.0));
      expect(reconstruida.muestrasEcg[1].isNaN, isTrue);
      expect(reconstruida.muestrasEcg[2], equals(-50.0));
      expect(reconstruida.paquetesRecibidos, equals(120));
      expect(reconstruida.paquetesPerdidos, equals(1));
    });

    test('Ciclo de persistencia real: guardar medicion, reiniciar repositorio y verificar existencia', () async {
      SharedPreferences.setMockInitialValues({});

      final repoA = RepositorioMedicionesImpl();
      final ahora = DateTime.now();
      final medicionSintetica = MedicionGuardada(
        id: 'med_persistencia_abc_999',
        fechaHora: ahora,
        duracion: const Duration(seconds: 60),
        bpmPromedio: 72,
        bpmMin: 68,
        bpmMax: 76,
        clasificacionTinyMl: 'Posible arritmia (V)',
        confianza: 0.912,
        ritmoReglas: 'Irregular',
        calidadSenal: 'Válida (0% pérdida)',
        muestrasEcg: [0.0, 150.0, 420.0, -90.0, 10.0],
        tinyMlEmitioResultado: true,
      );

      final guardado = await repoA.guardarMedicion(medicionSintetica);
      expect(guardado, isTrue);

      // Simular cierre completo y reinicio instanciando un nuevo repositorio desde cero
      final repoB = RepositorioMedicionesImpl();
      final listaB = await repoB.obtenerMediciones();
      expect(listaB.isNotEmpty, isTrue);

      final recuperada = await repoB.obtenerUltimaMedicion();
      expect(recuperada, isNotNull);
      expect(recuperada!.id, equals('med_persistencia_abc_999'));
      expect(recuperada.bpmPromedio, equals(72));
      expect(recuperada.clasificacionTinyMl, equals('Posible arritmia (V)'));
      expect(recuperada.confianza, closeTo(0.912, 0.001));
      expect(recuperada.muestrasEcg.length, equals(5));
    });
  });

  group('Auditoría Funcional AppUiController (TinyML, Paquetes Perdidos, Sin Datos Falsos)', () {
    late ClienteBleSimulado clienteFake;
    late RepositorioBleImpl repoBle;
    late AppUiController controlador;

    final dispositivo = DispositivoCardioAlert(
      id: '02:00:00:00:1A:2B',
      nombre: 'ECG-TINYML-1A2B',
      rssi: -58,
      ultimoVisto: DateTime.now(),
    );

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      clienteFake = ClienteBleSimulado();
      repoBle = RepositorioBleImpl(
        cliente: clienteFake,
        servicioPermisos: ServicioPermisosBleSimulado(concedidos: true),
      );
      controlador = AppUiController(repositorioBle: repoBle);

      // DEVICE_INFO sin calibración mV (como hardware_config.h real: mv_per_count: null)
      clienteFake.deviceInfoJson = json.encode({
        'v': 1,
        'type': 'device_info',
        'device_id': '1A2B',
        'fw_version': '0.1.0-dev',
        'hw_model': 'ESP32-AD8232',
        'sample_rate_hz': 360.0,
        'sample_format': 'int16',
        'adc_bits': 12,
        'mv_per_count': null,
        'leads': 1,
        'simulated': false,
      });

      await controlador.conectarDispositivo(dispositivo);
    });

    tearDown(() {
      controlador.dispose();
      repoBle.dispose();
      clienteFake.dispose();
    });

    test('TinyML nunca queda en Analizando señal ni inventa 95% al finalizar sin alerta V', () async {
      await controlador.iniciarStreaming();

      // Enviar 400 muestras reales dinámicas (sin alertas ALERT emitidas por ESP32)
      for (int p = 0; p < 10; p++) {
        final muestras = List<int>.generate(40, (i) => (i == 10) ? 450 : -20);
        final pkt = _construirPaqueteEcg(
          seq: p,
          firstSampleIndex: p * 40,
          samples: muestras,
        );
        clienteFake.emitirNotificacion(BleProtocolConstants.ecgDataCharUuid, pkt);
      }
      await pumpEventQueue();

      // Durante streaming muestra Analizando señal...
      expect(controlador.clasificacionTinyMlTexto, equals('Analizando señal...'));

      // Detener sesión: ya NO puede seguir en "Analizando señal..."
      await controlador.detenerStreaming();
      expect(controlador.clasificacionTinyMlTexto, isNot(contains('Analizando')));

      final guardado = await controlador.guardarMedicionActual(duracionSegundos: 12);
      expect(guardado, isTrue);

      final med = controlador.ultimaMedicionGuardada!;
      expect(med.clasificacionTinyMl, isNot(contains('Analizando')));
      expect(med.clasificacionTinyMl, isNot(equals('Ritmo normal')));
      expect(med.confianza, isNull); // Sin confianza inventada (antes era 0.95)
      expect(med.tinyMlEmitioResultado, isFalse);
      expect(med.calidadSenal, equals('Válida (0% pérdida)'));
      expect(med.duracion.inSeconds, equals(12));
    });

    test('TinyML refleja error de modelo no cargado recibido en STATUS (error_code 30)', () async {
      await controlador.iniciarStreaming();
      final statusJson = json.encode({
        'v': 1,
        'type': 'status',
        'state': 'streaming',
        'error_code': BleProtocolConstants.errorModelNotLoaded,
        'error': 'MODEL_NOT_LOADED',
        'uptime_ms': 2000,
      });
      clienteFake.emitirNotificacion(BleProtocolConstants.statusCharUuid, utf8.encode(statusJson));
      await pumpEventQueue();

      expect(controlador.estadoTinyMl, equals(EstadoInferenciaTinyMl.errorInferencia));
      expect(controlador.clasificacionTinyMlTexto, contains('no cargado'));
    });

    test('TinyML recibe evento real arrhythmia_suspected (V) y persiste clase y confianza exacta', () async {
      await controlador.iniciarStreaming();

      for (int p = 0; p < 10; p++) {
        final muestras = List<int>.generate(40, (i) => (i == 10) ? 500 : 0);
        final pkt = _construirPaqueteEcg(seq: p, firstSampleIndex: p * 40, samples: muestras);
        clienteFake.emitirNotificacion(BleProtocolConstants.ecgDataCharUuid, pkt);
      }

      final alertJson = json.encode({
        'v': 1,
        'type': 'alert',
        'event_id': 1,
        'event': 'arrhythmia_suspected',
        'beat_class': 'V',
        'confidence': 0.873,
        'sample_index': 250,
        'simulated': false,
      });
      clienteFake.emitirNotificacion(BleProtocolConstants.alertCharUuid, utf8.encode(alertJson));
      await pumpEventQueue();

      expect(controlador.clasificacionTinyMlTexto, equals('Posible latido ventricular (V)'));
      expect(controlador.ultimaConfianzaTinyMl, closeTo(0.873, 0.001));

      await controlador.guardarMedicionActual(duracionSegundos: 5);
      final med = controlador.ultimaMedicionGuardada!;
      expect(med.clasificacionTinyMl, equals('Posible latido ventricular (V)'));
      expect(med.confianza, closeTo(0.873, 0.001));
      expect(med.tinyMlEmitioResultado, isTrue);
    });

    test('STATUS con beat_class N, V y S/F actualiza clasificacion, confianza y ritmoReglasTexto', () async {
      await controlador.iniciarStreaming();

      final pkt = _construirPaqueteEcg(seq: 0, firstSampleIndex: 0, samples: [10, 20, 30, 40]);
      clienteFake.emitirNotificacion(BleProtocolConstants.ecgDataCharUuid, pkt);
      await pumpEventQueue();
      expect(controlador.clasificacionTinyMlTexto, equals('Analizando señal...'));

      clienteFake.emitirEstadoSimulado(beatClass: 'N', confidence: 0.96, bpm: 72, rrMs: 833, rhythmClass: 1);
      await pumpEventQueue();
      expect(controlador.clasificacionTinyMlTexto, equals('Normal (N)'));
      expect(controlador.ultimaConfianzaTinyMl, closeTo(0.96, 0.001));
      expect(controlador.ritmoReglasTexto, equals('Normal'));

      clienteFake.emitirEstadoSimulado(beatClass: 'V', confidence: 0.89, bpm: 112, rrMs: 536, rhythmClass: 2);
      await pumpEventQueue();
      expect(controlador.clasificacionTinyMlTexto, equals('Posible latido ventricular (V)'));
      expect(controlador.ritmoReglasTexto, equals('Taquicardia'));

      clienteFake.emitirEstadoSimulado(beatClass: 'S', confidence: 0.62, bpm: 52, rrMs: 1154, rhythmClass: 3);
      await pumpEventQueue();
      expect(
        controlador.clasificacionTinyMlTexto,
        equals('Latido atípico (S/F) · baja confiabilidad del modelo'),
      );
      expect(controlador.ritmoReglasTexto, equals('Bradicardia'));

      clienteFake.emitirEstadoSimulado(beatClass: 'F', confidence: 0.55, bpm: 80, rrMs: 750, rhythmClass: 4);
      await pumpEventQueue();
      expect(
        controlador.clasificacionTinyMlTexto,
        equals('Latido atípico (S/F) · baja confiabilidad del modelo'),
      );
      expect(controlador.ritmoReglasTexto, equals('Irregular'));
    });

    test('Error 13 (SENSOR_UNAVAILABLE) activa y limpia sensorNoDisponible en controlador', () async {
      await controlador.iniciarStreaming();
      final pkt = _construirPaqueteEcg(seq: 0, firstSampleIndex: 0, samples: [10, 20, 30, 40]);
      clienteFake.emitirNotificacion(BleProtocolConstants.ecgDataCharUuid, pkt);

      final errJson = json.encode({
        'v': 1,
        'type': 'status',
        'state': 'error',
        'error_code': BleProtocolConstants.errorSensorUnavailable,
        'error': 'ECG_SENSOR_UNAVAILABLE',
        'uptime_ms': 1000,
      });
      clienteFake.emitirNotificacion(BleProtocolConstants.statusCharUuid, utf8.encode(errJson));
      await pumpEventQueue();

      expect(controlador.sensorNoDisponible, isTrue);
      expect(controlador.mensajeSensorNoDisponible, contains('AD8232'));
      expect(controlador.clasificacionTinyMlTexto, contains('no disponible'));

      clienteFake.emitirEstadoSimulado(beatClass: 'N', confidence: 0.95);
      await pumpEventQueue();
      expect(controlador.sensorNoDisponible, isFalse);
      expect(controlador.clasificacionTinyMlTexto, equals('Normal (N)'));
    });

    test('Tras > 5 s sin clasificar con señal activa muestra Sin latidos recientes', () async {
      var ahora = DateTime(2026, 12, 1, 12, 0, 0);
      final ctrlReloj = AppUiController(
        repositorioBle: repoBle,
        repositorioMediciones: RepositorioMedicionesImpl(),
        reloj: () => ahora,
      );
      addTearDown(ctrlReloj.dispose);

      await ctrlReloj.conectarDispositivo(
        DispositivoCardioAlert(
          id: 'AA:BB:CC:11:22:33',
          nombre: 'ECG-TINYML-2233',
          rssi: -50,
          ultimoVisto: ahora,
        ),
      );
      await ctrlReloj.iniciarStreaming();

      final pkt = _construirPaqueteEcg(seq: 0, firstSampleIndex: 0, samples: [10, 20, 30, 40]);
      clienteFake.emitirNotificacion(BleProtocolConstants.ecgDataCharUuid, pkt);
      await pumpEventQueue();
      expect(ctrlReloj.clasificacionTinyMlTexto, equals('Analizando señal...'));

      ahora = ahora.add(const Duration(seconds: 6));
      expect(ctrlReloj.clasificacionTinyMlTexto, equals('Sin latidos recientes'));
    });

    test('Detecta paquetes perdidos mediante seq/firstSampleIndex y conserva cuentas ADC crudas fieles', () async {
      await controlador.iniciarStreaming();

      // Paquete seq=0 (10 muestras)
      final pkt0 = _construirPaqueteEcg(
        seq: 0,
        firstSampleIndex: 0,
        samples: [10, 20, 30, 40, 50, 60, 70, 80, 90, 100],
      );
      clienteFake.emitirNotificacion(BleProtocolConstants.ecgDataCharUuid, pkt0);

      // Se pierde seq=1 (indices 10..19), llega seq=2 (firstSampleIndex=20)
      final pkt2 = _construirPaqueteEcg(
        seq: 2,
        firstSampleIndex: 20,
        samples: [-10, -20, -30, -40, -50, -60, -70, -80, -90, -100],
      );
      clienteFake.emitirNotificacion(BleProtocolConstants.ecgDataCharUuid, pkt2);
      await pumpEventQueue();

      expect(controlador.paquetesRecibidos, equals(2));
      expect(controlador.paquetesPerdidos, equals(1));
      expect(controlador.muestrasPerdidas, equals(10));

      await controlador.guardarMedicionActual(duracionSegundos: 1);
      final med = controlador.ultimaMedicionGuardada!;
      // Cuentas crudas int16 exactas (sin división arbitraria entre 1000)
      expect(med.muestrasEcg.first, equals(10.0));
      expect(med.muestrasEcg[10].isNaN, isTrue); // Hueco de paquete perdido marcado con NaN
      expect(med.muestrasEcg.last, equals(-100.0));
      expect(med.paquetesPerdidos, equals(1));
    });

    test('guardarMedicion retorna false si SharedPreferences falla al persistir', () async {
      final repoFalla = RepositorioMedicionesImpl(
        prefsProvider: () => Future.error(Exception('Fallo simulado de disco')),
      );
      final ok = await repoFalla.guardarMedicion(
        MedicionGuardada(
          id: 'med_fail_test',
          fechaHora: DateTime(2026, 12, 6),
          duracion: const Duration(seconds: 5),
          bpmPromedio: 70,
          bpmMin: 68,
          bpmMax: 72,
          clasificacionTinyMl: 'Normal (N)',
          ritmoReglas: 'Normal',
          calidadSenal: 'Válida (0% pérdida)',
          muestrasEcg: const [10.0, 20.0, 30.0],
        ),
      );
      expect(ok, isFalse);
    });

    test('cmd_ack sobre STATUS se interpreta sin error y reporta error_code 13 al rechazar start_stream', () async {
      await controlador.iniciarStreaming();

      clienteFake.emitirEstadoSimulado(beatClass: 'N', confidence: 0.94, bpm: 74, rrMs: 810, rhythmClass: 1);
      final pkt = _construirPaqueteEcg(seq: 0, firstSampleIndex: 0, samples: [10, 20, 30, 40]);
      clienteFake.emitirNotificacion(BleProtocolConstants.ecgDataCharUuid, pkt);
      await pumpEventQueue();

      // Acuse OK normal emitido por ESP32 en STATUS no borra el estado clínico previo
      final ackOk = json.encode({'v': 1, 'type': 'cmd_ack', 'cmd_id': 1, 'ok': true, 'error_code': 0});
      clienteFake.emitirNotificacion(BleProtocolConstants.statusCharUuid, utf8.encode(ackOk));
      await pumpEventQueue();
      expect(controlador.estadoTinyMl, equals(EstadoInferenciaTinyMl.clasificacionRecibida));
      expect(controlador.clasificacionTinyMlTexto, equals('Normal (N)'));

      // Acuse de error SENSOR_UNAVAILABLE (13) detiene streaming y muestra aviso AD8232
      final ackErr = json.encode({
        'v': 1,
        'type': 'cmd_ack',
        'cmd_id': 2,
        'ok': false,
        'error_code': BleProtocolConstants.errorSensorUnavailable,
      });
      clienteFake.emitirNotificacion(BleProtocolConstants.statusCharUuid, utf8.encode(ackErr));
      await pumpEventQueue();
      expect(controlador.sensorNoDisponible, isTrue);
      expect(controlador.streamingActivo, isFalse);
      expect(controlador.ritmoCardiacoBpm, equals(0));
      expect(controlador.ritmoReglasTexto, equals('No clasificado'));
    });

    test('FLAG_LEAD_OFF limpia BPM, ritmoReglasTexto y clasificacion TinyML sin dejar metricas obsoletas', () async {
      await controlador.iniciarStreaming();

      final pktOk = _construirPaqueteEcg(seq: 0, firstSampleIndex: 0, samples: [20, 40, 60, 20]);
      clienteFake.emitirNotificacion(BleProtocolConstants.ecgDataCharUuid, pktOk);
      clienteFake.emitirEstadoSimulado(beatClass: 'N', confidence: 0.96, bpm: 72, rrMs: 833, rhythmClass: 1);
      await pumpEventQueue();
      expect(controlador.ritmoCardiacoBpm, equals(72));
      expect(controlador.ritmoReglasTexto, equals('Normal'));
      expect(controlador.clasificacionTinyMlTexto, equals('Normal (N)'));

      // Desconexión de electrodos vía flag binario en ECG_DATA
      final pktLeadOff = _construirPaqueteEcg(
        seq: 1,
        firstSampleIndex: 4,
        samples: [0, 0, 0, 0],
        flags: BleProtocolConstants.flagLeadOff,
      );
      clienteFake.emitirNotificacion(BleProtocolConstants.ecgDataCharUuid, pktLeadOff);
      await pumpEventQueue();

      expect(controlador.electrodoDesconectado, isTrue);
      expect(controlador.ritmoCardiacoBpm, equals(0));
      expect(controlador.intervaloRrMs, equals(0));
      expect(controlador.ritmoReglasTexto, equals('No clasificado'));
      expect(controlador.clasificacionTinyMlTexto, equals('Sin clasificación (electrodo suelto)'));
      expect(controlador.ultimaClaseTinyMl, isEmpty);
      expect(controlador.ultimaConfianzaTinyMl, isNull);
    });

    test('DetectorPicosR filtra intervalo RR atípico aislado mediante mediana móvil', () {
      final detector = DetectorPicosR(fs: 360.0);
      const periodo72Bpm = 300; // 833 ms -> 72 BPM
      const int duracionTotal = 360 * 16;

      for (int i = 0; i < duracionTotal; i++) {
        double valor = 0.0;
        // 1 artefacto aislado muy cercano entre latido regular en i ~ 2820 (+120 muestras = 333 ms)
        final esPicoReg = (i % periodo72Bpm) < 12;
        final esArtefacto = (i >= 2815 && i < 2827);
        if (esPicoReg || esArtefacto) {
          final fase = esPicoReg ? (i % periodo72Bpm) : (i - 2815);
          final t = (fase - 6) / 4.0;
          valor = 650.0 * (1.0 - t * t);
        }
        detector.procesarMuestra(valor);
      }

      // Gracias al filtro por mediana, BPM estable cercano a 72 y no disparado a >110
      expect(detector.bpmEstimado, inInclusiveRange(66, 78));
    });

    test('Reconexión BLE conserva sesión previa, inserta salto NaN y acepta seq=0', () async {
      final repoReconexion = RepositorioBleImpl(
        cliente: clienteFake,
        servicioPermisos: ServicioPermisosBleSimulado(concedidos: true),
        estrategiaBackoff: (_) => const Duration(milliseconds: 5),
        timeoutWatchdog: const Duration(milliseconds: 50),
      );
      final ctrl = AppUiController(repositorioBle: repoReconexion);
      try {
        await ctrl.conectarDispositivo(dispositivo);
        await ctrl.iniciarStreaming();

        // 1. Llega trama inicial seq=0..1 (80 muestras)
        clienteFake.emitirNotificacion(
          BleProtocolConstants.ecgDataCharUuid,
          _construirPaqueteEcg(
            seq: 0,
            firstSampleIndex: 0,
            samples: List<int>.filled(40, 120),
          ),
        );
        clienteFake.emitirNotificacion(
          BleProtocolConstants.ecgDataCharUuid,
          _construirPaqueteEcg(
            seq: 1,
            firstSampleIndex: 40,
            samples: List<int>.filled(40, 130),
          ),
        );
        await pumpEventQueue();
        expect(ctrl.totalMuestrasBufferEscritas, equals(80));

        // 2. Desconexión física + reconexión automática
        clienteFake.dispararDesconexion(dispositivo.id);
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(ctrl.conectado, isTrue);

        // Se insertó 1 hueco NaN manteniendo las 80 muestras previas -> 81
        expect(ctrl.totalMuestrasBufferEscritas, equals(81));

        // 3. ESP32 reinicia seq=0 tras reconectar: NO debe descartarse como duplicado
        clienteFake.emitirNotificacion(
          BleProtocolConstants.ecgDataCharUuid,
          _construirPaqueteEcg(
            seq: 0,
            firstSampleIndex: 0,
            samples: List<int>.filled(40, 200),
          ),
        );
        await pumpEventQueue();
        expect(ctrl.totalMuestrasBufferEscritas, equals(121));
      } finally {
        ctrl.dispose();
        repoReconexion.dispose();
      }
    });

    test('Caducidad de BPM, RR y confianza TinyML cuando reloj avanza sin latidos (>5 s)', () async {
      var ahora = DateTime(2026, 12, 7, 12, 0, 0);
      final ctrl = AppUiController(
        repositorioBle: repoBle,
        reloj: () => ahora,
      );
      try {
        await ctrl.conectarDispositivo(dispositivo);
        await ctrl.iniciarStreaming();

        clienteFake.emitirNotificacion(
          BleProtocolConstants.ecgDataCharUuid,
          _construirPaqueteEcg(seq: 0, firstSampleIndex: 0, samples: [20, 40, 60, 20]),
        );
        clienteFake.emitirEstadoSimulado(
          beatClass: 'N',
          confidence: 0.96,
          bpm: 72,
          rrMs: 833,
          rhythmClass: 1,
        );
        await pumpEventQueue();
        expect(ctrl.ritmoCardiacoBpm, equals(72));
        expect(ctrl.ultimaConfianzaTinyMl, closeTo(0.96, 0.001));

        // Simular ausencia de latidos recientes durante 6 segundos (>= 4 s y 5 s)
        ahora = ahora.add(const Duration(seconds: 6));
        expect(ctrl.ritmoCardiacoBpm, equals(0));
        expect(ctrl.intervaloRrMs, equals(0));
        expect(ctrl.ritmoReglasTexto, equals('No clasificado'));
        expect(ctrl.ultimaConfianzaTinyMl, isNull);
        expect(ctrl.clasificacionTinyMlTexto, equals('Sin latidos recientes'));
      } finally {
        ctrl.dispose();
      }
    });

    test('Trazabilidad completa 80 s / 3600 muestras (10 s) en MedicionGuardada, JSON legado y CSV', () {
      final med = MedicionGuardada(
        id: 'med_80s',
        fechaHora: DateTime(2026, 12, 7, 10, 0, 0),
        duracion: const Duration(seconds: 80),
        bpmPromedio: 72,
        bpmMin: 68,
        bpmMax: 78,
        clasificacionTinyMl: 'Normal (N)',
        confianza: 0.94,
        ritmoReglas: 'Normal',
        calidadSenal: 'Válida (0% pérdida)',
        muestrasEcg: List<double>.filled(3600, 150.0),
        frecuenciaMuestreoHz: 360.0,
        muestrasTotalesRecibidas: 28800,
        duracionFragmentoSegundos: 10.0,
        esFragmentoRecortado: true,
        modeloHardware: 'ESP32-AD8232',
        paquetesRecibidos: 720,
      );

      expect(med.duracionFragmentoEfectivaSeg, closeTo(10.0, 0.01));
      expect(med.offsetInicioFragmentoSegundos, closeTo(70.0, 0.01));
      expect(med.frecuenciaEfectivaHz, closeTo(360.0, 0.01));

      final reg = RegistroEcg.desdeMedicion(med);
      final csv = reg.exportarCsv();
      expect(csv, contains('# Duración total de sesión: 80 segundos'));
      expect(csv, contains('# Fragmento almacenado: 10.00 segundos (ventana recortada final desde 70.00 s)'));
      expect(csv, contains('# Muestras guardadas / totales recibidas: 3600 / 28800'));
      expect(csv, contains('70000.00,150,72,Normal (N)'));

      // Compatibilidad retroactiva con JSON histórico completo (3 s / 1080 muestras)
      // y detección automática de recorte en legado (80 s / 3600 muestras)
      final legacyCompleto = MedicionGuardada.fromJson({
        'id': 'legacy_ok',
        'fechaHora': '2026-11-01T10:00:00.000',
        'duracionSegundos': 3,
        'bpmPromedio': 70,
        'bpmMin': 68,
        'bpmMax': 74,
        'clasificacionTinyMl': 'Normal (N)',
        'ritmoReglas': 'Normal',
        'calidadSenal': 'Válida',
        'muestrasEcg': List<double>.filled(1080, 100.0),
      });
      expect(legacyCompleto.muestrasTotalesEfectivas, equals(1080));
      expect(legacyCompleto.duracionFragmentoEfectivaSeg, closeTo(3.0, 0.01));
      expect(legacyCompleto.esFragmentoRecortado, isFalse);

      final legacyRecortado = MedicionGuardada.fromJson({
        'id': 'legacy_clipped',
        'fechaHora': '2026-11-01T10:05:00.000',
        'duracionSegundos': 80,
        'bpmPromedio': 72,
        'bpmMin': 68,
        'bpmMax': 75,
        'clasificacionTinyMl': 'Normal (N)',
        'ritmoReglas': 'Normal',
        'calidadSenal': 'Válida',
        'muestrasEcg': List<double>.filled(3600, 100.0),
      });
      expect(legacyRecortado.esFragmentoRecortado, isTrue);
      expect(legacyRecortado.duracionFragmentoEfectivaSeg, closeTo(10.0, 0.01));
      expect(legacyRecortado.offsetInicioFragmentoSegundos, closeTo(70.0, 0.01));
    });

    test('Estrés BLE con ráfagas de 18 muestras, duplicados y huecos: preserva datos crudos, filtra buffer visual y contabiliza métricas', () async {
      // DATO SINTÉTICO DE PRUEBA para estrés de paquetes BLE
      await controlador.iniciarStreaming();

      int sampleIdx = 0;
      // 1. Enviar 20 paquetes de 18 muestras (360 muestras = 1 s) con fuerte offset DC (+1100)
      for (int s = 0; s < 20; s++) {
        final chunk = List<int>.generate(18, (k) => 1100 + ((k == 5) ? 450 : 0));
        clienteFake.emitirNotificacion(
          BleProtocolConstants.ecgDataCharUuid,
          _construirPaqueteEcg(seq: s, firstSampleIndex: sampleIdx, samples: chunk),
        );
        sampleIdx += 18;
      }

      // 2. Paquete duplicado/desordenado (seq=19): debe descartarse y contar métricas descartadas
      clienteFake.emitirNotificacion(
        BleProtocolConstants.ecgDataCharUuid,
        _construirPaqueteEcg(seq: 19, firstSampleIndex: sampleIdx - 18, samples: List<int>.filled(18, 999)),
      );

      // 3. Salto de seq (esperaba 20, llega seq=22 -> 36 muestras perdidas), seguido de paquete corto
      clienteFake.emitirNotificacion(
        BleProtocolConstants.ecgDataCharUuid,
        _construirPaqueteEcg(
          seq: 22,
          firstSampleIndex: sampleIdx + 36,
          samples: List<int>.filled(9, 1100),
        ),
      );
      await pumpEventQueue();

      expect(controlador.muestrasRecibidasSesion, equals(369));
      expect(controlador.paquetesRecibidos, equals(21));
      expect(controlador.paquetesPerdidos, equals(2));
      expect(controlador.muestrasPerdidas, equals(36));
      expect(controlador.paquetesDescartados, equals(1));
      expect(controlador.muestrasDescartadas, equals(18));

      // Buffer crudo conserva exactamente +1100 / +1550 ADC, mientras buffer visual ya filtró el offset DC
      final ultCrudo = controlador.muestrasEcgMv[controlador.cabeceraEscrituraBuffer - 1];
      final ultVisual = controlador.muestrasVisualesEcg[controlador.cabeceraEscrituraBuffer - 1];
      expect(ultCrudo, equals(1100.0));
      expect(ultVisual.abs(), lessThan(50.0));
    });
  });
}
