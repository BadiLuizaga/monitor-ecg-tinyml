import 'dart:async';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../../dominio/entidades/dispositivo_cardio_alert.dart';
import 'cliente_ble_interfaz.dart';
import 'cliente_ble_simulado.dart';

/// Implementación de producción de [IClienteBle] sobre la librería oficial FlutterBluePlus.
class ClienteFlutterBluePlus implements IClienteBle {
  /// Fábrica estricta que retorna [ClienteFlutterBluePlus] en plataformas con soporte
  /// o recurre a [ClienteBleSimulado] en runners de pruebas sin canales nativos.
  static IClienteBle crear() {
    try {
      FlutterBluePlus.isScanning;
      return ClienteFlutterBluePlus();
    } catch (_) {
      return ClienteBleSimulado();
    }
  }
  // Caché de dispositivos conocidos durante la sesión
  final Map<String, BluetoothDevice> _dispositivosInstanciados = {};

  BluetoothDevice _obtenerDispositivo(String id) {
    return _dispositivosInstanciados.putIfAbsent(
      id,
      () => BluetoothDevice.fromId(id),
    );
  }

  @override
  Future<bool> get esSoportado async {
    try {
      return await FlutterBluePlus.isSupported;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> get estaEncendido async {
    try {
      final estado = await FlutterBluePlus.adapterState.first;
      return estado == BluetoothAdapterState.on;
    } catch (_) {
      return false;
    }
  }

  @override
  Stream<bool> get flujoEstadoAdaptador {
    try {
      return FlutterBluePlus.adapterState
          .map((estado) => estado == BluetoothAdapterState.on)
          .handleError((_) {});
    } catch (_) {
      return const Stream.empty();
    }
  }

  @override
  Stream<bool> get flujoEscaneando {
    try {
      return FlutterBluePlus.isScanning.handleError((_) {});
    } catch (_) {
      return const Stream.empty();
    }
  }

  @override
  Stream<List<DispositivoCardioAlert>> get flujoResultadosEscaneo {
    try {
      return FlutterBluePlus.scanResults.map((resultados) {
        return resultados.map((r) {
          final device = r.device;
          _dispositivosInstanciados[device.remoteId.str] = device;

          // Nombre anunciado preferido: advertisementData.advName o device.platformName
          final nombreAnunciado = r.advertisementData.advName.isNotEmpty
              ? r.advertisementData.advName
              : (device.platformName.isNotEmpty ? device.platformName : 'Dispositivo Desconocido');

          return DispositivoCardioAlert(
            id: device.remoteId.str,
            nombre: nombreAnunciado,
            rssi: r.rssi,
            esCardioAlert: true,
            ultimoVisto: r.timeStamp,
            esSimulado: false,
          );
        }).toList();
      }).handleError((_) {});
    } catch (_) {
      return const Stream.empty();
    }
  }

  @override
  Future<void> iniciarEscaneo({
    required String serviceUuid,
    Duration? tiempoLimite,
  }) async {
    // Escaneo normativo filtrado por el Service UUID
    await FlutterBluePlus.startScan(
      withServices: [Guid(serviceUuid)],
      timeout: tiempoLimite ?? const Duration(seconds: 10),
    );
  }

  @override
  Future<void> detenerEscaneo() async {
    await FlutterBluePlus.stopScan();
  }

  @override
  Future<void> conectar(
    String dispositivoId, {
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final device = _obtenerDispositivo(dispositivoId);
    await device.connect(
      timeout: timeout,
      autoConnect: false,
    );
  }

  @override
  Future<void> desconectar(String dispositivoId) async {
    final device = _obtenerDispositivo(dispositivoId);
    await device.disconnect();
  }

  @override
  Stream<bool> escucharEstadoConexion(String dispositivoId) {
    final device = _obtenerDispositivo(dispositivoId);
    return device.connectionState.map(
      (estado) => estado == BluetoothConnectionState.connected,
    );
  }

  @override
  Future<int> solicitarMtu(String dispositivoId, int mtuDeseado) async {
    final device = _obtenerDispositivo(dispositivoId);
    return await device.requestMtu(mtuDeseado);
  }

  @override
  Future<List<String>> descubrirCaracteristicas(
    String dispositivoId,
    String serviceUuid,
  ) async {
    final device = _obtenerDispositivo(dispositivoId);
    final servicios = await device.discoverServices();
    final guidServicio = Guid(serviceUuid);

    for (final s in servicios) {
      if (s.uuid == guidServicio) {
        return s.characteristics.map((c) => c.uuid.str.toLowerCase()).toList();
      }
    }
    return [];
  }

  BluetoothCharacteristic? _buscarCaracteristica(
    BluetoothDevice device,
    String serviceUuid,
    String charUuid,
  ) {
    final guidServicio = Guid(serviceUuid);
    final guidChar = Guid(charUuid);

    for (final s in device.servicesList) {
      if (s.uuid == guidServicio) {
        for (final c in s.characteristics) {
          if (c.uuid == guidChar) {
            return c;
          }
        }
      }
    }
    return null;
  }

  @override
  Future<List<int>> leerCaracteristica(
    String dispositivoId,
    String serviceUuid,
    String charUuid,
  ) async {
    final device = _obtenerDispositivo(dispositivoId);
    final char = _buscarCaracteristica(device, serviceUuid, charUuid);
    if (char == null) {
      throw StateError('Característica no encontrada en periférico: $charUuid');
    }
    return await char.read();
  }

  @override
  Future<Stream<List<int>>> suscribirNotificaciones(
    String dispositivoId,
    String serviceUuid,
    String charUuid,
  ) async {
    final device = _obtenerDispositivo(dispositivoId);
    final char = _buscarCaracteristica(device, serviceUuid, charUuid);
    if (char == null) {
      throw StateError('Característica no encontrada para suscripción: $charUuid');
    }

    await char.setNotifyValue(true);
    return char.onValueReceived;
  }

  @override
  Future<void> escribirCaracteristica(
    String dispositivoId,
    String serviceUuid,
    String charUuid,
    List<int> bytes, {
    bool sinRespuesta = false,
  }) async {
    final device = _obtenerDispositivo(dispositivoId);
    final char = _buscarCaracteristica(device, serviceUuid, charUuid);
    if (char == null) {
      throw StateError('Característica no encontrada para escritura: $charUuid');
    }

    await char.write(bytes, withoutResponse: sinRespuesta);
  }
}
