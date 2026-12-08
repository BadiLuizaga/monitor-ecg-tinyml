import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../../dominio/entidades/dispositivo_cardio_alert.dart';
import '../../dominio/entidades/filtro_dispositivos_ble.dart';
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
    return FlutterBluePlus.scanResults.map((resultados) {
      final dispositivosFiltrados = <DispositivoCardioAlert>[];

      for (final r in resultados) {
        final serviceUuids = r.advertisementData.serviceUuids.map((g) => g.str).toList();
        final advName = r.advertisementData.advName;
        final platformName = r.device.platformName;

        // Filtrado normativo en Dart: UUID 61860001-... o nombre 'ECG-TINYML'
        if (FiltroDispositivosBle.esDispositivoCardioAlert(
          serviceUuids: serviceUuids,
          advName: advName,
          platformName: platformName,
        )) {
          final device = r.device;
          _dispositivosInstanciados[device.remoteId.str] = device;

          final nombreAnunciado = FiltroDispositivosBle.resolverNombreDispositivo(
            advName: advName,
            platformName: platformName,
            id: device.remoteId.str,
          );

          dispositivosFiltrados.add(DispositivoCardioAlert(
            id: device.remoteId.str,
            nombre: nombreAnunciado,
            rssi: r.rssi,
            esCardioAlert: true,
            ultimoVisto: r.timeStamp,
            esSimulado: false,
          ));
        }
      }

      return dispositivosFiltrados;
    });
  }

  @override
  Future<void> iniciarEscaneo({
    required String serviceUuid,
    Duration? tiempoLimite,
  }) async {
    // Escaneo general sin filtro de hardware withServices para evitar que chipsets Android
    // descarten balizas con UUID de 128 bits. El filtrado se realiza de forma segura en Dart.
    debugPrint('[CardioAlert BLE] Iniciando escaneo sin filtro de hardware (duración: 10s)...');
    await FlutterBluePlus.startScan(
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

  @override
  Future<bool> solicitarEncenderBluetooth() async {
    try {
      await FlutterBluePlus.turnOn();
      final estado = await FlutterBluePlus.adapterState.firstWhere(
        (s) => s == BluetoothAdapterState.on,
        orElse: () => BluetoothAdapterState.off,
      ).timeout(const Duration(seconds: 5), onTimeout: () => BluetoothAdapterState.off);
      return estado == BluetoothAdapterState.on;
    } catch (e) {
      debugPrint('[CardioAlert BLE] Error al encender Bluetooth: $e');
      return false;
    }
  }
}
