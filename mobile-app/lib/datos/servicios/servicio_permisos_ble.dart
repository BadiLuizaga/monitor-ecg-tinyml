import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

/// Contrato para la verificación y solicitud de permisos en tiempo de ejecución.
abstract class IServicioPermisosBle {
  /// Retorna `true` si todos los permisos requeridos por la plataforma están otorgados.
  Future<bool> get permisosConcedidos;

  /// Retorna `true` si algún permiso requerido está permanentemente denegado.
  Future<bool> get permanentementeDenegado;

  /// Solicita interactivamente los permisos BLE requeridos al usuario.
  Future<bool> solicitarPermisos();

  /// Abre los ajustes del sistema de la aplicación si los permisos están permanentemente denegados.
  Future<bool> abrirAjustesAplicacion();

  /// Mensaje descriptivo del último estado de permisos.
  String? get ultimoMensajeEstado;
}

/// Implementación de producción basada en la biblioteca estándar [permission_handler].
class ServicioPermisosBle implements IServicioPermisosBle {
  bool _permanente = false;
  String? _ultimoMensaje;
  Future<bool>? _solicitudActiva;

  @override
  Future<bool> get permanentementeDenegado async => _permanente;

  @override
  String? get ultimoMensajeEstado => _ultimoMensaje;

  @override
  Future<bool> get permisosConcedidos async {
    if (kIsWeb || !Platform.isAndroid) {
      return true;
    }

    try {
      final permisos = _obtenerPermisosRequeridos();
      for (final permiso in permisos) {
        final estado = await permiso.status;
        if (!estado.isGranted) {
          _permanente = estado.isPermanentlyDenied;
          return false;
        }
      }
      _permanente = false;
      return true;
    } catch (e) {
      debugPrint('[CardioAlert] Error al verificar permisos con permission_handler: $e');
      return false;
    }
  }

  @override
  Future<bool> solicitarPermisos() async {
    if (kIsWeb || !Platform.isAndroid) {
      return true;
    }

    // Evita solicitudes concurrentes duplicadas
    if (_solicitudActiva != null) {
      return _solicitudActiva!;
    }

    _solicitudActiva = _ejecutarSolicitud();
    try {
      return await _solicitudActiva!;
    } finally {
      _solicitudActiva = null;
    }
  }

  Future<bool> _ejecutarSolicitud() async {
    try {
      final permisos = _obtenerPermisosRequeridos();

      // Comprobar estado previo para identificar bloqueos permanentes
      bool todosConcedidos = true;
      final permisosASolicitar = <Permission>[];

      for (final p in permisos) {
        final estado = await p.status;
        if (estado.isPermanentlyDenied) {
          _permanente = true;
          _ultimoMensaje =
              'Permisos Bluetooth denegados de forma permanente. Active "Dispositivos cercanos" en los Ajustes del sistema.';
          return false;
        }
        if (!estado.isGranted) {
          todosConcedidos = false;
          permisosASolicitar.add(p);
        }
      }

      if (todosConcedidos || permisosASolicitar.isEmpty) {
        _permanente = false;
        _ultimoMensaje = null;
        return true;
      }

      // Solicitar permisos requeridos
      final resultados = await permisosASolicitar.request();
      bool exitoTotal = true;
      bool hayPermanente = false;

      for (final entry in resultados.entries) {
        if (entry.value.isPermanentlyDenied) {
          hayPermanente = true;
          exitoTotal = false;
        } else if (!entry.value.isGranted) {
          exitoTotal = false;
        }
      }

      _permanente = hayPermanente;
      if (hayPermanente) {
        _ultimoMensaje =
            'Permisos Bluetooth denegados de forma permanente. Active "Dispositivos cercanos" en los Ajustes del sistema.';
      } else if (!exitoTotal) {
        _ultimoMensaje = 'Permisos de Bluetooth o ubicación denegados por el usuario.';
      } else {
        _ultimoMensaje = null;
      }

      return exitoTotal;
    } catch (e) {
      debugPrint('[CardioAlert] Error al solicitar permisos con permission_handler: $e');
      _ultimoMensaje = 'Error al procesar solicitud de permisos: $e';
      return false;
    }
  }

  @override
  Future<bool> abrirAjustesAplicacion() async {
    return await openAppSettings();
  }

  List<Permission> _obtenerPermisosRequeridos() {
    final sdk = _obtenerAndroidSdk();
    if (sdk >= 31) {
      // Android 12+ (API 31+): Bluetooth Scan y Bluetooth Connect
      return [
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
      ];
    } else {
      // Android 11 e inferiores (API <= 30): Ubicación para balizas BLE
      return [
        Permission.location,
      ];
    }
  }

  int _obtenerAndroidSdk() => detectarApiAndroid(Platform.operatingSystemVersion);

  @visibleForTesting
  static int detectarApiAndroid(String versionStr) {
    try {
      final apiMatch = RegExp(r'API\s*(\d+)', caseSensitive: false).firstMatch(versionStr);
      if (apiMatch != null) {
        return int.tryParse(apiMatch.group(1)!) ?? 33;
      }
      final androidMatch =
          RegExp(r'android[\s_-]*(\d+)', caseSensitive: false).firstMatch(versionStr);
      if (androidMatch != null) {
        final release = int.tryParse(androidMatch.group(1)!) ?? 12;
        return release >= 12 ? 31 : 30;
      }
      // En Android real, Platform.operatingSystemVersion devuelve uname del kernel Linux;
      // kernels 3.x / 4.x sin etiqueta android12+ corresponden típicamente a Android <= 11 (API <= 30).
      final kernelMatch = RegExp(r'\b([34])\.\d+\.\d+').firstMatch(versionStr);
      if (kernelMatch != null) {
        return 30;
      }
    } catch (_) {}
    return 33;
  }
}

/// Implementación de pruebas/mock para tests unitarios y de widgets.
class ServicioPermisosBleSimulado implements IServicioPermisosBle {
  bool concedidos;
  bool permanentemente;
  String? mensaje;

  ServicioPermisosBleSimulado({
    this.concedidos = true,
    this.permanentemente = false,
    this.mensaje,
  });

  @override
  Future<bool> get permisosConcedidos async => concedidos;

  @override
  Future<bool> get permanentementeDenegado async => permanentemente;

  @override
  Future<bool> solicitarPermisos() async => concedidos;

  @override
  Future<bool> abrirAjustesAplicacion() async => true;

  @override
  String? get ultimoMensajeEstado => mensaje;
}
