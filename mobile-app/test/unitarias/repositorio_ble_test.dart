import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';

import 'package:ecg_monitor/datos/repositorios/repositorio_ble_impl.dart';
import 'package:ecg_monitor/datos/servicios/cliente_ble_simulado.dart';
import 'package:ecg_monitor/dominio/entidades/dispositivo_cardio_alert.dart';
import 'package:ecg_monitor/dominio/entidades/estado_conexion_ble.dart';
import 'package:ecg_monitor/nucleo/constantes/constantes_protocolo_ble.dart';

void main() {
  group('RepositorioBle - Pruebas Unitarias de Ciclo de Vida BLE (Mocked)', () {
    late ClienteBleSimulado clienteFake;
    late RepositorioBleImpl repositorio;

    setUp(() {
      clienteFake = ClienteBleSimulado();
      repositorio = RepositorioBleImpl(cliente: clienteFake);
    });

    tearDown(() {
      repositorio.dispose();
      clienteFake.dispose();
    });

    test('Verificación de adaptador: Detecta adaptador apagado y no soportado', () async {
      // 1. Hardware no soportado
      clienteFake.soportado = false;
      final soportado = await repositorio.verificarDisponibilidad();
      expect(soportado, isFalse);
      expect(repositorio.estadoActual, EstadoConexionBle.noDisponible);

      // 2. Hardware soportado pero Bluetooth apagado
      clienteFake.soportado = true;
      clienteFake.encendido = false;
      final encendido = await repositorio.verificarDisponibilidad();
      expect(encendido, isFalse);
      expect(repositorio.estadoActual, EstadoConexionBle.apagado);

      // 3. Reactividad ante encendido de Bluetooth
      clienteFake.cambiarEstadoAdaptador(true);
      await pumpEventQueue();
      expect(repositorio.estadoActual, EstadoConexionBle.desconectado);
    });

    test('Escaneo y Deduplicación: Previene dispositivos duplicados y actualiza RSSI', () async {
      final estados = <EstadoConexionBle>[];
      final subEstados = repositorio.flujoEstadoConexion.listen(estados.add);

      final listasDispositivos = <List<DispositivoCardioAlert>>[];
      final subDispositivos = repositorio.flujoDispositivos.listen(listasDispositivos.add);

      await repositorio.iniciarEscaneo();
      expect(repositorio.estadoActual, EstadoConexionBle.escaneando);

      // Emite primer dispositivo
      final dev1 = DispositivoCardioAlert(
        id: 'AA:BB:CC:11:22:33',
        nombre: 'ECG-TINYML-2233',
        rssi: -70,
        ultimoVisto: DateTime.now(),
      );
      clienteFake.emitirResultadosEscaneo([dev1]);
      await pumpEventQueue();

      expect(repositorio.estadoActual, EstadoConexionBle.dispositivoEncontrado);

      // Emite el mismo dispositivo con RSSI mejorado (-55 dBm)
      final dev1Actualizado = DispositivoCardioAlert(
        id: 'AA:BB:CC:11:22:33',
        nombre: 'ECG-TINYML-2233',
        rssi: -55,
        ultimoVisto: DateTime.now(),
      );
      clienteFake.emitirResultadosEscaneo([dev1Actualizado]);
      await pumpEventQueue();

      expect(repositorio.dispositivosDescubiertos.length, 1);
      expect(repositorio.dispositivosDescubiertos.first.rssi, -55);

      await repositorio.detenerEscaneo();
      expect(repositorio.estadoActual, EstadoConexionBle.dispositivoEncontrado);

      await subEstados.cancel();
      await subDispositivos.cancel();
    });

    test('Flujo de Conexión Exitoso: Descubrimiento GATT, MTU >= 185 y lectura DEVICE_INFO', () async {
      final dispositivo = DispositivoCardioAlert(
        id: 'AA:BB:CC:11:22:33',
        nombre: 'ECG-TINYML-2233',
        rssi: -60,
        ultimoVisto: DateTime.now(),
      );

      final exito = await repositorio.conectar(dispositivo);
      expect(exito, isTrue);
      expect(repositorio.estadoActual, EstadoConexionBle.conectado);
      expect(repositorio.dispositivoConectado?.id, dispositivo.id);
      expect(repositorio.mtuNegociado, BleProtocolConstants.requestedMtuAndroid);

      // Verificación de lectura de DEVICE_INFO
      final info = repositorio.infoDispositivo;
      expect(info, isNotNull);
      expect(info?.deviceId, 'ESP32-TEST');
      expect(info?.sampleRateHz, 360.0);
      expect(info?.mvPerCount, 0.005);
      expect(info?.isCalibrated, isTrue);
      expect(info?.simulated, isFalse);
    });

    test('Seguridad Normativa MTU: Rechaza conexión si el MTU negociado es menor a 185 bytes', () async {
      clienteFake.simularFalloMtu = true; // Retorna MTU de 23 bytes (por defecto BLE)

      final dispositivo = DispositivoCardioAlert(
        id: 'AA:BB:CC:11:22:33',
        nombre: 'ECG-TINYML-2233',
        rssi: -60,
        ultimoVisto: DateTime.now(),
      );

      final exito = await repositorio.conectar(dispositivo);
      expect(exito, isFalse);
      expect(repositorio.estadoActual, EstadoConexionBle.errorConexion);
      expect(repositorio.ultimoError, contains('MTU negociado'));
      expect(repositorio.dispositivoConectado, isNull);
    });

    test('Seguridad GATT: Rechaza conexión si falta alguna de las 5 características normativas', () async {
      clienteFake.simularCaracteristicaFaltante = true; // Omite CONTROL

      final dispositivo = DispositivoCardioAlert(
        id: 'AA:BB:CC:11:22:33',
        nombre: 'ECG-TINYML-2233',
        rssi: -60,
        ultimoVisto: DateTime.now(),
      );

      final exito = await repositorio.conectar(dispositivo);
      expect(exito, isFalse);
      expect(repositorio.estadoActual, EstadoConexionBle.errorConexion);
      expect(repositorio.ultimoError, contains('Característica GATT requerida no encontrada'));
    });

    test('Canal de Control: Envía comandos JSON normativos a la característica CONTROL', () async {
      final dispositivo = DispositivoCardioAlert(
        id: 'AA:BB:CC:11:22:33',
        nombre: 'ECG-TINYML-2233',
        rssi: -60,
        ultimoVisto: DateTime.now(),
      );

      await repositorio.conectar(dispositivo);

      const comandoStart = '{"v":1,"type":"cmd","cmd":"start_stream","cmd_id":1}';
      final enviado = await repositorio.enviarComandoControl(comandoStart);

      expect(enviado, isTrue);
      expect(clienteFake.comandosEscritos.length, 1);
      expect(clienteFake.comandosEscritos.first, comandoStart);
    });

    test('Suscripciones de Notificaciones: Recibe tramas binarias de ECG y alertas JSON', () async {
      final dispositivo = DispositivoCardioAlert(
        id: 'AA:BB:CC:11:22:33',
        nombre: 'ECG-TINYML-2233',
        rssi: -60,
        ultimoVisto: DateTime.now(),
      );

      await repositorio.conectar(dispositivo);

      final paquetesEcg = <List<int>>[];
      final subEcg = repositorio.flujoEcgBytes.listen(paquetesEcg.add);

      final alertasJson = <String>[];
      final subAlert = repositorio.flujoAlertasJson.listen(alertasJson.add);

      // Emisión simulada de paquete binario ECG
      final dummyBytes = [0x01, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x10, 0x00];
      clienteFake.emitirNotificacion(BleProtocolConstants.ecgDataCharUuid, dummyBytes);

      // Emisión simulada de alerta JSON
      const dummyAlert = '{"v":1,"type":"alert","event_id":101,"event":"lead_off"}';
      clienteFake.emitirNotificacion(BleProtocolConstants.alertCharUuid, utf8.encode(dummyAlert));

      await pumpEventQueue();

      expect(paquetesEcg.length, 1);
      expect(paquetesEcg.first, dummyBytes);

      expect(alertasJson.length, 1);
      expect(alertasJson.first, dummyAlert);

      await subEcg.cancel();
      await subAlert.cancel();
    });

    test('Desconexión Voluntaria: Transiciona a desconectando y luego a desconectado', () async {
      final dispositivo = DispositivoCardioAlert(
        id: 'AA:BB:CC:11:22:33',
        nombre: 'ECG-TINYML-2233',
        rssi: -60,
        ultimoVisto: DateTime.now(),
      );

      await repositorio.conectar(dispositivo);
      await repositorio.desconectar();

      expect(repositorio.estadoActual, EstadoConexionBle.desconectado);
      expect(repositorio.dispositivoConectado, isNull);
    });
  });

  group('RepositorioBle - Reconexión Automática con Backoff y Watchdog (10 Escenarios)', () {
    late ClienteBleSimulado clienteFake;
    late RepositorioBleImpl repositorio;
    const testDeviceId = 'AA:BB:CC:11:22:33';

    Duration backoffInmediato(int intento) => const Duration(milliseconds: 5);
    const Duration watchdogRapido = Duration(milliseconds: 50);

    setUp(() {
      clienteFake = ClienteBleSimulado();
      repositorio = RepositorioBleImpl(
        cliente: clienteFake,
        estrategiaBackoff: backoffInmediato,
        timeoutWatchdog: watchdogRapido,
      );
    });

    tearDown(() {
      repositorio.dispose();
      clienteFake.dispose();
    });

    final dispositivoPrueba = DispositivoCardioAlert(
      id: testDeviceId,
      nombre: 'ECG-TINYML-2233',
      rssi: -60,
      ultimoVisto: DateTime.now(),
    );

    test('Escenario 1: Reconexión exitosa en el primer intento tras desconexión física', () async {
      await repositorio.conectar(dispositivoPrueba);
      expect(repositorio.estadoActual, EstadoConexionBle.conectado);

      final estados = <EstadoConexionBle>[];
      final subEstados = repositorio.flujoEstadoConexion.listen(estados.add);

      final intentos = <int>[];
      final subIntentos = repositorio.flujoIntentoReconexion.listen(intentos.add);

      clienteFake.dispararDesconexion(testDeviceId);
      await Future<void>.delayed(const Duration(milliseconds: 25));

      expect(estados, contains(EstadoConexionBle.reconectando));
      expect(estados.last, EstadoConexionBle.conectado);
      expect(repositorio.estadoActual, EstadoConexionBle.conectado);
      expect(repositorio.intentoReconexionActual, 0);
      expect(intentos, contains(1));

      await subEstados.cancel();
      await subIntentos.cancel();
    });

    test('Escenario 2: Reconexión exitosa tras varios intentos fallidos (3er intento)', () async {
      await repositorio.conectar(dispositivoPrueba);
      clienteFake.fallosConexionRestantes = 2;

      final intentos = <int>[];
      final subIntentos = repositorio.flujoIntentoReconexion.listen(intentos.add);

      clienteFake.dispararDesconexion(testDeviceId);
      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(intentos, containsAllInOrder([1, 2, 3, 0]));
      expect(repositorio.estadoActual, EstadoConexionBle.conectado);
      expect(repositorio.intentoReconexionActual, 0);

      await subIntentos.cancel();
    });

    test('Escenario 3: Detención tras alcanzar los 10 intentos máximos (reconexionAgotada) y reintento manual', () async {
      await repositorio.conectar(dispositivoPrueba);
      clienteFake.fallosConexionRestantes = 20;

      final estados = <EstadoConexionBle>[];
      final subEstados = repositorio.flujoEstadoConexion.listen(estados.add);

      clienteFake.dispararDesconexion(testDeviceId);
      await Future<void>.delayed(const Duration(milliseconds: 150));

      expect(repositorio.estadoActual, EstadoConexionBle.reconexionAgotada);
      expect(repositorio.ultimoError, contains('Reconexión automática agotada tras 10 intentos'));

      // Reintento manual posterior
      clienteFake.fallosConexionRestantes = 0;
      final reintentoExitoso = await repositorio.reintentarReconexionManual();
      expect(reintentoExitoso, isTrue);
      expect(repositorio.estadoActual, EstadoConexionBle.conectado);

      await subEstados.cancel();
    });

    test('Escenario 4: Cancelación de reconexión tras desconexión voluntaria o llamada a cancelarReconexion', () async {
      await repositorio.conectar(dispositivoPrueba);
      clienteFake.fallosConexionRestantes = 10;

      clienteFake.dispararDesconexion(testDeviceId);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(repositorio.estadoActual, EstadoConexionBle.reconectando);

      repositorio.cancelarReconexion();
      await pumpEventQueue();

      expect(repositorio.estadoActual, EstadoConexionBle.desconectado);
      expect(repositorio.intentoReconexionActual, 0);

      final intentosAntes = clienteFake.intentosConectar;
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(clienteFake.intentosConectar, intentosAntes);
    });

    test('Escenario 5: Bluetooth apagado durante reconexión cancela reintentos y transiciona a apagado', () async {
      await repositorio.conectar(dispositivoPrueba);
      clienteFake.fallosConexionRestantes = 10;

      clienteFake.dispararDesconexion(testDeviceId);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(repositorio.estadoActual, EstadoConexionBle.reconectando);

      clienteFake.cambiarEstadoAdaptador(false);
      await pumpEventQueue();

      expect(repositorio.estadoActual, EstadoConexionBle.apagado);
      expect(repositorio.intentoReconexionActual, 0);
    });

    test('Escenario 6: Ausencia de ciclos de reconexión duplicados ante múltiples eventos de desconexión', () async {
      await repositorio.conectar(dispositivoPrueba);

      final intentos = <int>[];
      final subIntentos = repositorio.flujoIntentoReconexion.listen(intentos.add);

      clienteFake.dispararDesconexion(testDeviceId);
      clienteFake.dispararDesconexion(testDeviceId);
      clienteFake.dispararDesconexion(testDeviceId);

      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(intentos.where((i) => i == 1).length, 1);
      expect(repositorio.estadoActual, EstadoConexionBle.conectado);

      await subIntentos.cancel();
    });

    test('Escenario 7: Activación del watchdog tras periodo sin datos ECG (recepcionEcgActiva == false)', () async {
      await repositorio.conectar(dispositivoPrueba);

      final estadosFlujo = <bool>[];
      final subFlujo = repositorio.flujoRecepcionEcg.listen(estadosFlujo.add);

      // Trama ECG válida (v1, type 1, 10 bytes)
      final tramaValida = [0x01, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x50, 0x00];
      clienteFake.emitirNotificacion(BleProtocolConstants.ecgDataCharUuid, tramaValida);
      await pumpEventQueue();

      expect(repositorio.recepcionEcgActiva, isTrue);
      expect(estadosFlujo, contains(true));

      // Espera expiración del watchdog (50ms)
      await Future<void>.delayed(const Duration(milliseconds: 70));

      expect(repositorio.recepcionEcgActiva, isFalse);
      expect(estadosFlujo.last, isFalse);
      expect(repositorio.estadoActual, EstadoConexionBle.conectado);

      await subFlujo.cancel();
    });

    test('Escenario 8: Reinicio continuo del watchdog con tramas válidas, incluso con FLAG_LEAD_OFF', () async {
      await repositorio.conectar(dispositivoPrueba);

      final tramaNormal = [0x01, 0x01, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x50, 0x00];
      clienteFake.emitirNotificacion(BleProtocolConstants.ecgDataCharUuid, tramaNormal);
      await pumpEventQueue();
      expect(repositorio.recepcionEcgActiva, isTrue);

      await Future<void>.delayed(const Duration(milliseconds: 30));
      // Trama con LEAD_OFF (flags: 0x0001 little-endian)
      final tramaLeadOff = [0x01, 0x01, 0x02, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00];
      clienteFake.emitirNotificacion(BleProtocolConstants.ecgDataCharUuid, tramaLeadOff);
      await pumpEventQueue();

      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(repositorio.recepcionEcgActiva, isTrue);

      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(repositorio.recepcionEcgActiva, isFalse);
    });

    test('Escenario 9: Cancelación inmediata del watchdog al enviar stop_stream o desconectar', () async {
      await repositorio.conectar(dispositivoPrueba);

      final tramaValida = [0x01, 0x01, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x50, 0x00];
      clienteFake.emitirNotificacion(BleProtocolConstants.ecgDataCharUuid, tramaValida);
      await pumpEventQueue();
      expect(repositorio.recepcionEcgActiva, isTrue);

      await repositorio.enviarComandoControl('{"v":1,"type":"cmd","cmd":"stop_stream","cmd_id":2}');
      expect(repositorio.recepcionEcgActiva, isFalse);
    });

    test('Escenario 10: Diferenciación entre pérdida de flujo ECG y caída de enlace físico GATT', () async {
      await repositorio.conectar(dispositivoPrueba);

      final tramaValida = [0x01, 0x01, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x50, 0x00];
      clienteFake.emitirNotificacion(BleProtocolConstants.ecgDataCharUuid, tramaValida);
      await pumpEventQueue();

      // Pérdida de flujo por timeout: enlace sigue conectado
      await Future<void>.delayed(const Duration(milliseconds: 70));
      expect(repositorio.recepcionEcgActiva, isFalse);
      expect(repositorio.estadoActual, EstadoConexionBle.conectado);

      // Pérdida física de conexión: transiciona a reconectando
      clienteFake.dispararDesconexion(testDeviceId);
      await pumpEventQueue();
      expect(repositorio.estadoActual, isNot(EstadoConexionBle.conectado));
    });

    test('Reanudación automática de streaming tras reconexión si estaba activo', () async {
      await repositorio.conectar(dispositivoPrueba);

      await repositorio.enviarComandoControl('{"v":1,"type":"cmd","cmd":"start_stream","cmd_id":1}');
      expect(clienteFake.comandosEscritos.length, 1);

      clienteFake.dispararDesconexion(testDeviceId);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(repositorio.estadoActual, EstadoConexionBle.conectado);
      expect(clienteFake.comandosEscritos.length, 2);
      expect(clienteFake.comandosEscritos.last, contains('start_stream'));
    });

    test('Verificación de política contractual de tiempos de backoff', () {
      expect(RepositorioBleImpl.backoffPorDefecto(1), const Duration(seconds: 1));
      expect(RepositorioBleImpl.backoffPorDefecto(2), const Duration(seconds: 2));
      expect(RepositorioBleImpl.backoffPorDefecto(3), const Duration(seconds: 4));
      expect(RepositorioBleImpl.backoffPorDefecto(4), const Duration(seconds: 8));
      expect(RepositorioBleImpl.backoffPorDefecto(5), const Duration(seconds: 16));
      expect(RepositorioBleImpl.backoffPorDefecto(6), const Duration(seconds: 30));
      expect(RepositorioBleImpl.backoffPorDefecto(10), const Duration(seconds: 30));
    });

    test('Bloquea escaneos y conexiones concurrentes duplicadas sin corromper estado', () async {
      final scan1 = repositorio.iniciarEscaneo();
      final scan2 = repositorio.iniciarEscaneo();
      await Future.wait([scan1, scan2]);
      await pumpEventQueue();
      expect(repositorio.dispositivosDescubiertos.length, 1);

      // Si otro intento concurrente de conectar arranca mientras _ejecutarFlujoConexion está en curso,
      // el segundo debe rechazarse sin interrumpir el primero.
      final f1 = repositorio.conectar(dispositivoPrueba);
      final f2 = repositorio.conectar(dispositivoPrueba);
      final resultados = await Future.wait([f1, f2]);
      expect(resultados[0], isTrue);
      expect(resultados[1], isFalse);
      expect(repositorio.estadoActual, EstadoConexionBle.conectado);
    });
  });
}
