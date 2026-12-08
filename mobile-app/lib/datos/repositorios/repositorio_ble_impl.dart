import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';

import '../../dominio/entidades/dispositivo_cardio_alert.dart';
import '../../dominio/entidades/estado_conexion_ble.dart';
import '../../dominio/entidades/informacion_dispositivo.dart';
import '../../dominio/repositorios/repositorio_ble.dart';
import '../../nucleo/constantes/constantes_protocolo_ble.dart';
import '../modelos/mensajes_ble_dto.dart';
import '../servicios/cliente_ble_interfaz.dart';
import '../servicios/cliente_flutter_blue_plus.dart';
import '../servicios/servicio_permisos_ble.dart';

/// Implementación del repositorio de Bluetooth Low Energy (BLE) bajo Clean Architecture.
///
/// Gestiona la máquina de estados de conexión, deduplicación de periféricos,
/// descubrimiento del servicio normativo, validación de las 5 características GATT,
/// negociación de MTU >= 185, suscripciones a flujos binarios y JSON,
/// bucle de reconexión automática con backoff exponencial (10 intentos)
/// y perro guardián (watchdog) de 3 segundos para el flujo de ECG.
class RepositorioBleImpl implements RepositorioBle {
  final IClienteBle _cliente;
  final IServicioPermisosBle _servicioPermisos;
  final Duration Function(int intento) _estrategiaBackoff;
  final Duration _timeoutWatchdog;

  // Límite normativo de reconexión
  static const int maxIntentosReconexion = 10;

  // Controladores de flujos reactivos
  final StreamController<EstadoConexionBle> _estadoConexionController =
      StreamController<EstadoConexionBle>.broadcast();
  final StreamController<List<DispositivoCardioAlert>> _dispositivosController =
      StreamController<List<DispositivoCardioAlert>>.broadcast();

  final StreamController<List<int>> _flujoEcgBytesController =
      StreamController<List<int>>.broadcast();
  final StreamController<String> _flujoAlertasJsonController =
      StreamController<String>.broadcast();
  final StreamController<String> _flujoEstadoJsonController =
      StreamController<String>.broadcast();

  final StreamController<bool> _flujoRecepcionEcgController =
      StreamController<bool>.broadcast();
  final StreamController<int> _flujoIntentoReconexionController =
      StreamController<int>.broadcast();

  // Suscripciones activas
  StreamSubscription<bool>? _subEstadoAdaptador;
  StreamSubscription<List<DispositivoCardioAlert>>? _subResultadosEscaneo;
  StreamSubscription<bool>? _subEscaneando;
  StreamSubscription<bool>? _subConexionPeriferico;
  StreamSubscription<List<int>>? _subEcgData;
  StreamSubscription<List<int>>? _subAlert;
  StreamSubscription<List<int>>? _subStatus;

  // Temporizadores
  Timer? _timerWatchdogEcg;
  Timer? _timerReconexion;

  // Estado interno
  EstadoConexionBle _estadoActual = EstadoConexionBle.desconectado;
  DispositivoCardioAlert? _dispositivoConectado;
  DispositivoCardioAlert? _ultimoDispositivoConectado;
  int _mtuNegociado = BleProtocolConstants.defaultMtu;
  DeviceInfo? _infoDispositivo;
  String? _ultimoError;

  bool _desconexionVoluntaria = false;
  bool _estabaEnStreaming = false;
  bool _recepcionEcgActiva = false;
  int _intentoReconexionActual = 0;
  bool _reconexionEnProgreso = false;
  bool _conexionEnProgreso = false;
  bool _escaneoEnProgreso = false;

  // Mapa de dispositivos descubiertos indexados por MAC/ID para evitar duplicados
  final Map<String, DispositivoCardioAlert> _dispositivosMap = {};

  RepositorioBleImpl({
    IClienteBle? cliente,
    IServicioPermisosBle? servicioPermisos,
    Duration Function(int intento)? estrategiaBackoff,
    this._timeoutWatchdog = BleProtocolConstants.linkTimeout,
  })  : _cliente = cliente ?? ClienteFlutterBluePlus.crear(),
        _servicioPermisos = servicioPermisos ?? ServicioPermisosBle(),
        _estrategiaBackoff = estrategiaBackoff ?? backoffPorDefecto {
    _inicializarObservadores();
  }

  /// Política contractual de reconexión: 1s, 2s, 4s, 8s, 16s, y 30s para los restantes.
  static Duration backoffPorDefecto(int intento) {
    switch (intento) {
      case 1:
        return const Duration(seconds: 1);
      case 2:
        return const Duration(seconds: 2);
      case 3:
        return const Duration(seconds: 4);
      case 4:
        return const Duration(seconds: 8);
      case 5:
        return const Duration(seconds: 16);
      default:
        return const Duration(seconds: 30);
    }
  }

  void _inicializarObservadores() {
    _subEstadoAdaptador = _cliente.flujoEstadoAdaptador.listen((encendido) {
      if (!encendido) {
        cancelarReconexion();
        _cancelarWatchdogEcg();
        _actualizarEstado(EstadoConexionBle.apagado);
        if (_dispositivoConectado != null) {
          _limpiarSuscripcionesConexion();
        }
      } else if (_estadoActual == EstadoConexionBle.apagado) {
        _actualizarEstado(EstadoConexionBle.desconectado);
      }
    }, onError: (_) {});

    _subEscaneando = _cliente.flujoEscaneando.listen((escaneando) {
      if (!escaneando && _estadoActual == EstadoConexionBle.escaneando) {
        if (_dispositivosMap.isNotEmpty) {
          _actualizarEstado(EstadoConexionBle.dispositivoEncontrado);
        } else {
          _actualizarEstado(EstadoConexionBle.desconectado);
        }
      }
    }, onError: (_) {});
  }

  void _actualizarEstado(EstadoConexionBle nuevoEstado) {
    if (_estadoActual != nuevoEstado) {
      _estadoActual = nuevoEstado;
      _estadoConexionController.add(nuevoEstado);
    }
  }

  @override
  Stream<EstadoConexionBle> get flujoEstadoConexion => _estadoConexionController.stream;

  @override
  Stream<List<DispositivoCardioAlert>> get flujoDispositivos => _dispositivosController.stream;

  @override
  List<DispositivoCardioAlert> get dispositivosDescubiertos =>
      List.unmodifiable(_dispositivosMap.values.toList());

  @override
  Stream<List<int>> get flujoEcgBytes => _flujoEcgBytesController.stream;

  @override
  Stream<String> get flujoAlertasJson => _flujoAlertasJsonController.stream;

  @override
  Stream<String> get flujoEstadoJson => _flujoEstadoJsonController.stream;

  @override
  bool get recepcionEcgActiva => _recepcionEcgActiva;

  @override
  Stream<bool> get flujoRecepcionEcg => _flujoRecepcionEcgController.stream;

  @override
  int get intentoReconexionActual => _intentoReconexionActual;

  @override
  Stream<int> get flujoIntentoReconexion => _flujoIntentoReconexionController.stream;

  @override
  EstadoConexionBle get estadoActual => _estadoActual;

  @override
  DispositivoCardioAlert? get dispositivoConectado => _dispositivoConectado;

  @override
  int get mtuNegociado => _mtuNegociado;

  @override
  DeviceInfo? get infoDispositivo => _infoDispositivo;

  @override
  String? get ultimoError => _ultimoError;

  @override
  Future<bool> verificarDisponibilidad() async {
    final soportado = await _cliente.esSoportado;
    if (!soportado) {
      _ultimoError = 'El dispositivo no cuenta con hardware BLE';
      _actualizarEstado(EstadoConexionBle.noDisponible);
      return false;
    }

    final encendido = await _cliente.estaEncendido;
    if (!encendido) {
      _ultimoError = 'Bluetooth apagado en ajustes';
      _actualizarEstado(EstadoConexionBle.apagado);
      return false;
    }

    if (_estadoActual == EstadoConexionBle.apagado || _estadoActual == EstadoConexionBle.noDisponible) {
      _actualizarEstado(EstadoConexionBle.desconectado);
    }
    return true;
  }

  @override
  Future<bool> solicitarPermisos() async {
    _actualizarEstado(EstadoConexionBle.solicitandoPermisos);
    final concedidos = await _servicioPermisos.solicitarPermisos();
    if (!concedidos) {
      if (await _servicioPermisos.permanentementeDenegado) {
        _ultimoError = _servicioPermisos.ultimoMensajeEstado ??
            'Permisos Bluetooth denegados de forma permanente. Active "Dispositivos cercanos" en los Ajustes del sistema.';
      } else {
        _ultimoError = _servicioPermisos.ultimoMensajeEstado ??
            'Permisos de Bluetooth o ubicación denegados por el usuario.';
      }
      _actualizarEstado(EstadoConexionBle.errorConexion);
      return false;
    }

    final soportado = await _cliente.esSoportado;
    if (!soportado) {
      _ultimoError = 'El dispositivo no cuenta con hardware BLE';
      _actualizarEstado(EstadoConexionBle.noDisponible);
      return false;
    }

    final encendido = await _cliente.estaEncendido;
    if (!encendido) {
      _ultimoError = 'Bluetooth apagado en ajustes';
      _actualizarEstado(EstadoConexionBle.apagado);
      final encendio = await _cliente.solicitarEncenderBluetooth();
      if (!encendio) {
        return false;
      }
    }

    _actualizarEstado(EstadoConexionBle.desconectado);
    return true;
  }

  @override
  Future<void> iniciarEscaneo({
    Duration tiempoLimite = const Duration(seconds: 10),
  }) async {
    if (_escaneoEnProgreso || _estadoActual == EstadoConexionBle.escaneando) {
      return;
    }
    _escaneoEnProgreso = true;
    try {
      // Comprobar el estado de los permisos antes de iniciar el escaneo
      final yaConcedidos = await _servicioPermisos.permisosConcedidos;
      if (!yaConcedidos) {
        final permisosOk = await solicitarPermisos();
        if (!permisosOk) {
          // Bloquea el escaneo si faltan permisos de sistema
          return;
        }
      } else {
        final disponible = await verificarDisponibilidad();
        if (!disponible) return;
      }

      _dispositivosMap.clear();
      _dispositivosController.add([]);
      _actualizarEstado(EstadoConexionBle.escaneando);

      await _subResultadosEscaneo?.cancel();
      _subResultadosEscaneo = _cliente.flujoResultadosEscaneo.listen(
        (lista) {
          for (final dev in lista) {
            // Prevención de duplicados: actualiza RSSI y último visto si ya existe
            _dispositivosMap[dev.id] = dev;
          }
          final listaActualizada = _dispositivosMap.values.toList();
          _dispositivosController.add(listaActualizada);

          if (listaActualizada.isNotEmpty && _estadoActual == EstadoConexionBle.escaneando) {
            _actualizarEstado(EstadoConexionBle.dispositivoEncontrado);
          }
        },
        onError: (error) {
          _ultimoError = 'Error durante el escaneo BLE: $error';
          _actualizarEstado(EstadoConexionBle.errorConexion);
        },
      );

      try {
        await _cliente.iniciarEscaneo(
          serviceUuid: BleProtocolConstants.serviceUuid,
          tiempoLimite: tiempoLimite,
        );
      } catch (e) {
        _ultimoError = 'Error al iniciar escaneo BLE: $e';
        _actualizarEstado(EstadoConexionBle.errorConexion);
      }
    } finally {
      _escaneoEnProgreso = false;
    }
  }

  @override
  Future<void> detenerEscaneo() async {
    _escaneoEnProgreso = false;
    await _cliente.detenerEscaneo();
    await _subResultadosEscaneo?.cancel();
    _subResultadosEscaneo = null;

    if (_estadoActual == EstadoConexionBle.escaneando) {
      _actualizarEstado(
        _dispositivosMap.isNotEmpty
            ? EstadoConexionBle.dispositivoEncontrado
            : EstadoConexionBle.desconectado,
      );
    }
  }

  @override
  Future<bool> conectar(DispositivoCardioAlert dispositivo) async {
    // Evita conexiones simultáneas mientras ya hay un intento o sesión activa en el mismo dispositivo
    if (_conexionEnProgreso) {
      return false;
    }
    if (_dispositivoConectado?.id == dispositivo.id &&
        _estadoActual == EstadoConexionBle.conectado) {
      return true;
    }

    _conexionEnProgreso = true;
    try {
      // Si había otro periférico conectado, cerrar su enlace limpiamente antes de reconectar
      if (_dispositivoConectado != null && _dispositivoConectado!.id != dispositivo.id) {
        await desconectar();
      }

      _desconexionVoluntaria = false;
      cancelarReconexion();
      await detenerEscaneo();
      _actualizarEstado(EstadoConexionBle.conectando);
      _ultimoError = null;

      final exito = await _ejecutarFlujoConexion(dispositivo);
      if (exito) {
        _ultimoDispositivoConectado = dispositivo;
        _actualizarEstado(EstadoConexionBle.conectado);
        return true;
      }
      return false;
    } finally {
      _conexionEnProgreso = false;
    }
  }

  Future<bool> _ejecutarFlujoConexion(DispositivoCardioAlert dispositivo) async {
    try {
      // 1. Conexión física GATT
      await _cliente.conectar(dispositivo.id);

      // Monitoreo de desconexión física inesperada
      await _subConexionPeriferico?.cancel();
      _subConexionPeriferico = _cliente.escucharEstadoConexion(dispositivo.id).listen((conectado) {
        if (!conectado &&
            (_estadoActual == EstadoConexionBle.conectado ||
                _estadoActual == EstadoConexionBle.reconectando)) {
          _manejarDesconexionInesperada();
        }
      });

      // 2. Negociación obligatoria de MTU (Mínimo 185 bytes, solicitado 247)
      try {
        _mtuNegociado = await _cliente.solicitarMtu(
          dispositivo.id,
          BleProtocolConstants.requestedMtuAndroid,
        );
      } catch (_) {
        _mtuNegociado = BleProtocolConstants.defaultMtu;
      }

      if (_mtuNegociado < BleProtocolConstants.minMtuForJson) {
        _ultimoError =
            'MTU negociado ($_mtuNegociado B) insuficiente. El protocolo exige mínimo ${BleProtocolConstants.minMtuForJson} B.';
        await _cliente.desconectar(dispositivo.id);
        _actualizarEstado(EstadoConexionBle.errorConexion);
        return false;
      }

      // 3. Descubrimiento y validación de las 5 características GATT normativas
      final chars = await _cliente.descubrirCaracteristicas(
        dispositivo.id,
        BleProtocolConstants.serviceUuid,
      );

      final requeridas = [
        BleProtocolConstants.ecgDataCharUuid.toLowerCase(),
        BleProtocolConstants.alertCharUuid.toLowerCase(),
        BleProtocolConstants.statusCharUuid.toLowerCase(),
        BleProtocolConstants.deviceInfoCharUuid.toLowerCase(),
        BleProtocolConstants.controlCharUuid.toLowerCase(),
      ];

      for (final req in requeridas) {
        if (!chars.contains(req)) {
          _ultimoError = 'Característica GATT requerida no encontrada: $req';
          await _cliente.desconectar(dispositivo.id);
          _actualizarEstado(EstadoConexionBle.errorConexion);
          return false;
        }
      }

      // 4. Lectura de DEVICE_INFO (sample_rate_hz, mv_per_count, simulated, etc.)
      try {
        final infoBytes = await _cliente.leerCaracteristica(
          dispositivo.id,
          BleProtocolConstants.serviceUuid,
          BleProtocolConstants.deviceInfoCharUuid,
        );
        final jsonStr = utf8.decode(infoBytes);
        final jsonMap = json.decode(jsonStr) as Map<String, dynamic>;
        final dto = DeviceInfoDto.fromJson(jsonMap);
        _infoDispositivo = DeviceInfo(
          deviceId: dto.deviceId,
          fwVersion: dto.fwVersion,
          hwModel: dto.hwModel,
          sampleRateHz: dto.sampleRateHz,
          sampleFormat: dto.sampleFormat,
          adcBits: dto.adcBits,
          mvPerCount: dto.mvPerCount,
          leads: dto.leads,
          simulated: dto.simulated,
        );
      } catch (e) {
        _ultimoError = 'Error al leer DEVICE_INFO: $e';
        await _cliente.desconectar(dispositivo.id);
        _actualizarEstado(EstadoConexionBle.errorConexion);
        return false;
      }

      // 4b. Lectura inicial de STATUS (estado operativo inicial del monitor)
      try {
        final statusBytes = await _cliente.leerCaracteristica(
          dispositivo.id,
          BleProtocolConstants.serviceUuid,
          BleProtocolConstants.statusCharUuid,
        );
        if (statusBytes.isNotEmpty && !_flujoEstadoJsonController.isClosed) {
          _flujoEstadoJsonController.add(utf8.decode(statusBytes));
        }
      } catch (e) {
        // Registro no bloqueante si el estado inicial se transmite vía notificación posterior
        debugPrint('[CardioAlert BLE] Lectura inicial de STATUS: $e');
      }

      // 5. Suscripción a notificaciones GATT
      final streamEcg = await _cliente.suscribirNotificaciones(
        dispositivo.id,
        BleProtocolConstants.serviceUuid,
        BleProtocolConstants.ecgDataCharUuid,
      );
      _subEcgData = streamEcg.listen((bytes) {
        _procesarRecepcionEcg(bytes);
        if (!_flujoEcgBytesController.isClosed) {
          _flujoEcgBytesController.add(bytes);
        }
      });

      final streamAlert = await _cliente.suscribirNotificaciones(
        dispositivo.id,
        BleProtocolConstants.serviceUuid,
        BleProtocolConstants.alertCharUuid,
      );
      _subAlert = streamAlert.listen((bytes) {
        if (!_flujoAlertasJsonController.isClosed) {
          _flujoAlertasJsonController.add(utf8.decode(bytes));
        }
      });

      final streamStatus = await _cliente.suscribirNotificaciones(
        dispositivo.id,
        BleProtocolConstants.serviceUuid,
        BleProtocolConstants.statusCharUuid,
      );
      _subStatus = streamStatus.listen((bytes) {
        if (!_flujoEstadoJsonController.isClosed) {
          _flujoEstadoJsonController.add(utf8.decode(bytes));
        }
      });

      _dispositivoConectado = dispositivo;

      // 6. Inicio normativo de streaming tras suscripciones exitosas (ble_spec.md §3)
      try {
        await enviarComandoControl('{"v":1,"type":"cmd","cmd":"start_stream","cmd_id":1}');
      } catch (e) {
        debugPrint('[CardioAlert BLE] Envío inicial de start_stream: $e');
      }

      return true;
    } catch (e) {
      _ultimoError = 'Fallo durante el enlace GATT: $e';
      _actualizarEstado(EstadoConexionBle.errorConexion);
      return false;
    }
  }

  // Procesa tramas ECG y alimenta el Watchdog de 3 segundos
  void _procesarRecepcionEcg(List<int> bytes) {
    if (bytes.length < BleProtocolConstants.ecgHeaderSize) return;

    try {
      // Valida cabecera normativa oficial
      final version = bytes[0];
      final packetType = bytes[1];
      if (version != BleProtocolConstants.protocolVersion ||
          packetType != BleProtocolConstants.packetTypeEcgSamples) {
        return;
      }

      // Notifica recepción activa
      if (!_recepcionEcgActiva) {
        _recepcionEcgActiva = true;
        _flujoRecepcionEcgController.add(true);
      }

      // Reinicia el contador de perro guardián (watchdog de 3 s)
      _timerWatchdogEcg?.cancel();
      _timerWatchdogEcg = Timer(_timeoutWatchdog, () {
        _recepcionEcgActiva = false;
        _flujoRecepcionEcgController.add(false);
        _ultimoError = 'Pérdida de flujo de datos ECG (más de ${_timeoutWatchdog.inSeconds} s sin paquetes)';
      });
    } catch (_) {
      // Ignora tramas corruptas sin alterar el temporizador
    }
  }

  void _cancelarWatchdogEcg() {
    _timerWatchdogEcg?.cancel();
    _timerWatchdogEcg = null;
    if (_recepcionEcgActiva) {
      _recepcionEcgActiva = false;
      _flujoRecepcionEcgController.add(false);
    }
  }

  void _manejarDesconexionInesperada() {
    _cancelarWatchdogEcg();

    if (_desconexionVoluntaria) {
      _limpiarSuscripcionesConexion();
      _actualizarEstado(EstadoConexionBle.desconectado);
      return;
    }

    if (_reconexionEnProgreso) return;

    if (_dispositivoConectado != null) {
      _ultimoDispositivoConectado = _dispositivoConectado;
    }

    _limpiarSuscripcionesConexion();
    _ultimoError = 'El dispositivo CardioAlert se ha desconectado inesperadamente';

    _iniciarCicloReconexion();
  }

  void _iniciarCicloReconexion() {
    if (_desconexionVoluntaria || _ultimoDispositivoConectado == null) {
      cancelarReconexion();
      _actualizarEstado(EstadoConexionBle.desconectado);
      return;
    }

    if (_intentoReconexionActual >= maxIntentosReconexion) {
      _reconexionEnProgreso = false;
      _timerReconexion?.cancel();
      _timerReconexion = null;
      _actualizarEstado(EstadoConexionBle.reconexionAgotada);
      _ultimoError = 'Reconexión automática agotada tras $maxIntentosReconexion intentos. Reintente manualmente.';
      return;
    }

    _reconexionEnProgreso = true;
    _intentoReconexionActual++;
    _flujoIntentoReconexionController.add(_intentoReconexionActual);
    _actualizarEstado(EstadoConexionBle.reconectando);

    final delay = _estrategiaBackoff(_intentoReconexionActual);

    _timerReconexion?.cancel();
    _timerReconexion = Timer(delay, () async {
      if (_estadoActual != EstadoConexionBle.reconectando) return;

      final disponible = await _cliente.estaEncendido;
      if (!disponible) {
        cancelarReconexion();
        _actualizarEstado(EstadoConexionBle.apagado);
        return;
      }

      final dev = _ultimoDispositivoConectado;
      if (dev == null) {
        cancelarReconexion();
        _actualizarEstado(EstadoConexionBle.desconectado);
        return;
      }

      final exito = await _ejecutarFlujoConexion(dev);
      if (exito) {
        _intentoReconexionActual = 0;
        _reconexionEnProgreso = false;
        _flujoIntentoReconexionController.add(0);
        _actualizarEstado(EstadoConexionBle.conectado);

        // Si estaba transmitiendo antes de la desconexión, reanuda streaming automáticamente
        if (_estabaEnStreaming) {
          await enviarComandoControl(
            '{"v":1,"type":"cmd","cmd":"start_stream","cmd_id":1}',
          );
        }
      } else {
        // Programa el siguiente intento con backoff
        _iniciarCicloReconexion();
      }
    });
  }

  @override
  void cancelarReconexion() {
    _timerReconexion?.cancel();
    _timerReconexion = null;
    _reconexionEnProgreso = false;
    _intentoReconexionActual = 0;
    _flujoIntentoReconexionController.add(0);

    if (_estadoActual == EstadoConexionBle.reconectando) {
      _actualizarEstado(EstadoConexionBle.desconectado);
    }
  }

  @override
  Future<bool> reintentarReconexionManual() async {
    cancelarReconexion();
    final dev = _ultimoDispositivoConectado;
    if (dev != null) {
      return await conectar(dev);
    }
    return false;
  }

  void _limpiarSuscripcionesConexion() {
    _subConexionPeriferico?.cancel();
    _subConexionPeriferico = null;
    _subEcgData?.cancel();
    _subEcgData = null;
    _subAlert?.cancel();
    _subAlert = null;
    _subStatus?.cancel();
    _subStatus = null;
    _dispositivoConectado = null;
    _infoDispositivo = null;
    _mtuNegociado = BleProtocolConstants.defaultMtu;
  }

  @override
  Future<void> desconectar() async {
    _desconexionVoluntaria = true;
    _estabaEnStreaming = false;
    cancelarReconexion();
    _cancelarWatchdogEcg();

    final dev = _dispositivoConectado;
    _actualizarEstado(EstadoConexionBle.desconectando);

    try {
      if (dev != null) {
        await _cliente.desconectar(dev.id);
      }
    } catch (e) {
      _ultimoError = 'Error al desconectar: $e';
    } finally {
      _limpiarSuscripcionesConexion();
      _actualizarEstado(EstadoConexionBle.desconectado);
    }
  }

  @override
  Future<bool> solicitarEncenderBluetooth() async {
    final encendio = await _cliente.solicitarEncenderBluetooth();
    if (encendio) {
      await verificarDisponibilidad();
    }
    return encendio;
  }

  @override
  Future<bool> enviarComandoControl(String comandoJson) async {
    final dev = _dispositivoConectado;
    if (dev == null || _estadoActual != EstadoConexionBle.conectado) {
      _ultimoError = 'No es posible enviar comandos: no hay dispositivo conectado';
      return false;
    }

    try {
      if (comandoJson.contains(BleProtocolConstants.cmdStartStream)) {
        _estabaEnStreaming = true;
      } else if (comandoJson.contains(BleProtocolConstants.cmdStopStream)) {
        _estabaEnStreaming = false;
        _cancelarWatchdogEcg();
      }

      final bytes = utf8.encode(comandoJson);
      await _cliente.escribirCaracteristica(
        dev.id,
        BleProtocolConstants.serviceUuid,
        BleProtocolConstants.controlCharUuid,
        bytes,
      );
      return true;
    } catch (e) {
      _ultimoError = 'Error al escribir en característica CONTROL: $e';
      return false;
    }
  }

  @override
  void dispose() {
    cancelarReconexion();
    _cancelarWatchdogEcg();

    _subEstadoAdaptador?.cancel();
    _subResultadosEscaneo?.cancel();
    _subEscaneando?.cancel();
    _limpiarSuscripcionesConexion();

    _estadoConexionController.close();
    _dispositivosController.close();
    _flujoEcgBytesController.close();
    _flujoAlertasJsonController.close();
    _flujoEstadoJsonController.close();
    _flujoRecepcionEcgController.close();
    _flujoIntentoReconexionController.close();
  }
}
