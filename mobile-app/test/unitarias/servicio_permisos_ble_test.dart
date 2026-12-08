import 'package:flutter_test/flutter_test.dart';
import 'package:ecg_monitor/datos/repositorios/repositorio_ble_impl.dart';
import 'package:ecg_monitor/datos/servicios/cliente_ble_simulado.dart';
import 'package:ecg_monitor/datos/servicios/servicio_permisos_ble.dart';
import 'package:ecg_monitor/dominio/entidades/estado_conexion_ble.dart';

void main() {
  group('ServicioPermisosBle - Pruebas con implementación simulada', () {
    late ClienteBleSimulado clienteFake;

    setUp(() {
      clienteFake = ClienteBleSimulado();
    });

    tearDown(() {
      clienteFake.dispose();
    });

    test('permite iniciar escaneo cuando los permisos están concedidos', () async {
      final permisosFake = ServicioPermisosBleSimulado(concedidos: true);
      final repo = RepositorioBleImpl(
        cliente: clienteFake,
        servicioPermisos: permisosFake,
      );

      await repo.iniciarEscaneo();

      expect(repo.estadoActual, isIn([EstadoConexionBle.escaneando, EstadoConexionBle.dispositivoEncontrado]));
      repo.dispose();
    });

    test('bloquea el escaneo y actualiza error cuando los permisos son denegados', () async {
      final permisosFake = ServicioPermisosBleSimulado(
        concedidos: false,
        permanentemente: false,
        mensaje: 'Permisos de Bluetooth o ubicación denegados por el usuario.',
      );
      final repo = RepositorioBleImpl(
        cliente: clienteFake,
        servicioPermisos: permisosFake,
      );

      await repo.iniciarEscaneo();

      expect(repo.estadoActual, equals(EstadoConexionBle.errorConexion));
      expect(repo.ultimoError, contains('denegados'));
      repo.dispose();
    });

    test('informa adecuadamente cuando los permisos están permanentemente denegados', () async {
      final permisosFake = ServicioPermisosBleSimulado(
        concedidos: false,
        permanentemente: true,
        mensaje: 'Permisos Bluetooth denegados de forma permanente. Active "Dispositivos cercanos" en los Ajustes del sistema.',
      );
      final repo = RepositorioBleImpl(
        cliente: clienteFake,
        servicioPermisos: permisosFake,
      );

      await repo.iniciarEscaneo();

      expect(repo.estadoActual, equals(EstadoConexionBle.errorConexion));
      expect(repo.ultimoError, contains('permanente'));
      repo.dispose();
    });

    test('detectarApiAndroid distingue Android >= 12 de kernels legacy <= 11 sin asumir siempre 33', () {
      expect(ServicioPermisosBle.detectarApiAndroid('API 34'), equals(34));
      expect(ServicioPermisosBle.detectarApiAndroid('Linux version 5.15.74-android14-4'), greaterThanOrEqualTo(31));
      expect(ServicioPermisosBle.detectarApiAndroid('Linux version 5.10.107-android12-9'), greaterThanOrEqualTo(31));
      expect(ServicioPermisosBle.detectarApiAndroid('Linux version 4.19.157-perf+'), lessThan(31));
      expect(ServicioPermisosBle.detectarApiAndroid('Android 11'), lessThan(31));
    });
  });
}
