import 'package:flutter_test/flutter_test.dart';
import 'package:ecg_monitor/dominio/entidades/filtro_dispositivos_ble.dart';
import 'package:ecg_monitor/dominio/entidades/dispositivo_cardio_alert.dart';

void main() {
  group('FiltroDispositivosBle - Validación de pertenencia al ecosistema', () {
    const uuidNormativo = '61860001-2b45-4f52-a512-0ba5fd3bf0a4';

    test('admite dispositivo con UUID normativo exacto', () {
      final esValido = FiltroDispositivosBle.esDispositivoCardioAlert(
        serviceUuids: [uuidNormativo],
        advName: '',
        platformName: '',
      );

      expect(esValido, isTrue);
    });

    test('admite dispositivo con UUID normativo en mayúsculas (case-insensitive)', () {
      final esValido = FiltroDispositivosBle.esDispositivoCardioAlert(
        serviceUuids: [uuidNormativo.toUpperCase()],
        advName: '',
        platformName: '',
      );

      expect(esValido, isTrue);
    });

    test('admite dispositivo con nombre anunciado ECG-TINYML aunque el UUID no esté en el anuncio primario', () {
      final esValido = FiltroDispositivosBle.esDispositivoCardioAlert(
        serviceUuids: [],
        advName: 'ECG-TINYML-1A2B',
        platformName: '',
      );

      expect(esValido, isTrue);
    });

    test('admite dispositivo con platformName ECG-TINYML', () {
      final esValido = FiltroDispositivosBle.esDispositivoCardioAlert(
        serviceUuids: [],
        advName: '',
        platformName: 'ECG-TINYML-1A2B',
      );

      expect(esValido, isTrue);
    });

    test('descarta dispositivos de terceros (smartwatches, beacons, auriculares)', () {
      final esValido = FiltroDispositivosBle.esDispositivoCardioAlert(
        serviceUuids: ['0000180d-0000-1000-8000-00805f9b34fb', '0000180f-0000-1000-8000-00805f9b34fb'],
        advName: 'Mi Smart Band 6',
        platformName: 'Mi Smart Band 6',
      );

      expect(esValido, isFalse);
    });

    test('descarta periférico sin UUID normativo y sin nombre', () {
      final esValido = FiltroDispositivosBle.esDispositivoCardioAlert(
        serviceUuids: [],
        advName: '',
        platformName: '',
      );

      expect(esValido, isFalse);
    });
  });

  group('FiltroDispositivosBle - Resolución de nombre visual', () {
    test('prioriza advName si está disponible', () {
      final nombre = FiltroDispositivosBle.resolverNombreDispositivo(
        advName: 'ECG-TINYML-1A2B',
        platformName: 'ESP32_GENERIC',
        id: '02:00:00:00:1A:2B',
      );

      expect(nombre, equals('ECG-TINYML-1A2B'));
    });

    test('recurre a platformName si advName está vacío', () {
      final nombre = FiltroDispositivosBle.resolverNombreDispositivo(
        advName: '',
        platformName: 'ECG-TINYML-1A2B',
        id: 'AA:BB:CC:DD:1A:2B',
      );

      expect(nombre, equals('ECG-TINYML-1A2B'));
    });

    test('genera nombre estructurado con sufijo de la MAC cuando ambos nombres están vacíos', () {
      final nombre = FiltroDispositivosBle.resolverNombreDispositivo(
        advName: '',
        platformName: '',
        id: '02:00:00:00:1A:2B',
      );

      expect(nombre, equals('ECG-TINYML-1A2B'));
    });
  });

  group('Distinción estricta de Dispositivo DEMO vs Físico', () {
    test('el dispositivo DEMO virtual tiene bandera esSimulado en true', () {
      const demo = DispositivoCardioAlert(
        id: '61860001-2b45-4f52-a512-0ba5fd3bf0a4',
        nombre: 'CardioAlert ESP32 (Demo Virtual)',
        rssi: -64,
        esSimulado: true,
        esCardioAlert: true,
      );

      expect(demo.esSimulado, isTrue);
    });

    test('el dispositivo físico detectado tiene bandera esSimulado en false', () {
      const fisico = DispositivoCardioAlert(
        id: '02:00:00:00:1A:2D',
        nombre: 'ECG-TINYML-1A2B',
        rssi: -52,
        esSimulado: false,
        esCardioAlert: true,
      );

      expect(fisico.esSimulado, isFalse);
      expect(fisico.nombre, equals('ECG-TINYML-1A2B'));
      expect(fisico.id, isNot(equals('61860001-2b45-4f52-a512-0ba5fd3bf0a4')));
    });
  });
}
