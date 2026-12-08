import 'package:flutter/material.dart';
import '../../aplicacion/controladores/controlador_interfaz.dart';
import '../../dominio/entidades/estado_conexion_ble.dart';
import '../../dominio/entidades/dispositivo_cardio_alert.dart';
import '../../datos/servicios/servicio_permisos_ble.dart';
import '../componentes/dialogo_explicativo_permisos_ble.dart';

/// Pantalla secundaria: Conexión Bluetooth (BLE) (Material 3 Claro / Movesense):
/// - Cabecera: "< Conexión Bluetooth (BLE)" con botón de refrescar / detener escaneo.
/// - Estados informativos claros:
///   1. Bluetooth desactivado (aviso prominente con botón para encender).
///   2. Permisos pendientes (solicitud interactiva de permisos Android).
///   3. Buscando CardioAlert... (animación de escaneo activo).
///   4. Conectando... (progreso de negociación GATT y MTU).
///   5. Conectado (tarjeta de dispositivo con RSSI y botón de desconexión).
///   6. Desconectado (lista de dispositivos encontrados listos para vincular).
///   7. Error al conectar (detalle del error y reintento).
class PantallaDispositivos extends StatelessWidget {
  final ControladorInterfaz controlador;
  final IServicioPermisosBle? servicioPermisos;

  const PantallaDispositivos({
    super.key,
    required this.controlador,
    this.servicioPermisos,
  });

  static const Color fondoBlanco = Colors.white;
  static const Color superficieGris = Color(0xFFF8FAFC);
  static const Color bordeGris = Color(0xFFE2E8F0);
  static const Color azulIntenso = Color(0xFF1565C0);
  static const Color azulContenedor = Color(0xFFE3F2FD);
  static const Color textoPrincipal = Color(0xFF0F172A);
  static const Color textoSecundario = Color(0xFF64748B);
  static const Color verdeNormal = Color(0xFF10B981);
  static const Color verdeFondo = Color(0xFFE8F5E9);
  static const Color ambarAlerta = Color(0xFFF59E0B);
  static const Color ambarFondo = Color(0xFFFEF3C7);
  static const Color rojoDesconectar = Color(0xFFEF4444);
  static const Color rojoFondo = Color(0xFFFFEBEE);

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controlador,
      builder: (context, _) {
        final estadoBle = controlador.estadoBle;
        final estaConectado = controlador.conectado;
        final estaEscaneando = controlador.escaneando;
        final dispositivos = controlador.dispositivosEncontrados;
        final dispositivoConectado = controlador.dispositivoSeleccionado;

        return Scaffold(
          backgroundColor: fondoBlanco,
          appBar: AppBar(
            backgroundColor: fondoBlanco,
            elevation: 0,
            scrolledUnderElevation: 0,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_rounded, color: textoPrincipal),
              onPressed: () => Navigator.pop(context),
            ),
            titleSpacing: 0,
            title: const Text(
              'Conexión Bluetooth (BLE)',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: textoPrincipal,
                letterSpacing: -0.3,
              ),
            ),
            actions: [
              IconButton(
                icon: Icon(
                  estaEscaneando ? Icons.stop_circle_outlined : Icons.refresh_rounded,
                  color: estaEscaneando ? rojoDesconectar : textoPrincipal,
                ),
                tooltip: estaEscaneando ? 'Detener escaneo' : 'Buscar dispositivos',
                onPressed: () {
                  if (estaEscaneando) {
                    controlador.detenerEscaneo();
                  } else {
                    _iniciarEscaneoConPermisos(context);
                  }
                },
              ),
            ],
          ),
          body: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. BANNER CONDICIONAL SEGÚN ESTADO DE BLUETOOTH Y PERMISOS
                if (estadoBle == EstadoConexionBle.apagado)
                  _BannerEstadoBle(
                    icono: Icons.bluetooth_disabled_rounded,
                    colorFondo: ambarFondo,
                    colorTexto: const Color(0xFF92400E),
                    colorIcono: ambarAlerta,
                    titulo: 'Bluetooth desactivado',
                    descripcion: 'El adaptador Bluetooth de tu teléfono está apagado. Actívalo para buscar y sincronizar el ESP32.',
                    textoBoton: 'Activar Bluetooth',
                    alPresionarBoton: () async {
                      final encendido = await controlador.solicitarActivarBluetooth();
                      if (!encendido && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Por favor, activa el Bluetooth desde los ajustes rápidos de tu teléfono.'),
                            duration: Duration(seconds: 3),
                          ),
                        );
                      }
                    },
                  )
                else if (estadoBle == EstadoConexionBle.solicitandoPermisos)
                  _BannerEstadoBle(
                    icono: Icons.security_rounded,
                    colorFondo: azulContenedor,
                    colorTexto: azulIntenso,
                    colorIcono: azulIntenso,
                    titulo: 'Permisos pendientes',
                    descripcion: 'Se requieren permisos de Dispositivos Cercanos y Ubicación para descubrir balizas BLE.',
                    textoBoton: 'Conceder permisos',
                    alPresionarBoton: () => _iniciarEscaneoConPermisos(context),
                  )
                else if (estadoBle == EstadoConexionBle.errorConexion)
                  _BannerEstadoBle(
                    icono: Icons.error_outline_rounded,
                    colorFondo: rojoFondo,
                    colorTexto: rojoDesconectar,
                    colorIcono: rojoDesconectar,
                    titulo: 'Error de conexión',
                    descripcion: controlador.ultimoErrorBle ?? 'No se pudo establecer el enlace GATT con el dispositivo.',
                    textoBoton: 'Reintentar',
                    alPresionarBoton: () => _iniciarEscaneoConPermisos(context),
                  )
                else if (estadoBle == EstadoConexionBle.noDisponible)
                  const _BannerEstadoBle(
                    icono: Icons.phonelink_erase_rounded,
                    colorFondo: rojoFondo,
                    colorTexto: rojoDesconectar,
                    colorIcono: rojoDesconectar,
                    titulo: 'Hardware no disponible',
                    descripcion: 'Este teléfono no cuenta con compatibilidad para Bluetooth Low Energy (BLE).',
                  ),

                const SizedBox(height: 12),

                // 2. ENCABEZADO DE SECCIÓN
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      estaConectado ? 'Dispositivo vinculado' : 'Dispositivos disponibles',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: textoPrincipal,
                      ),
                    ),
                    if (estaEscaneando)
                      Row(
                        children: const [
                          SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2, color: azulIntenso),
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Buscando...',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: azulIntenso,
                            ),
                          ),
                        ],
                      )
                    else if (estadoBle == EstadoConexionBle.conectando)
                      Row(
                        children: const [
                          SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2, color: ambarAlerta),
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Conectando...',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: ambarAlerta,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),

                const SizedBox(height: 12),

                // 3. TARJETA DE DISPOSITIVO CONECTADO O LISTA DE DESCUBIERTOS
                if (estaConectado && dispositivoConectado != null)
                  _TarjetaDispositivoConectado(
                    dispositivo: dispositivoConectado,
                  )
                else if (dispositivos.isNotEmpty)
                  Expanded(
                    child: ListView.separated(
                      itemCount: dispositivos.length,
                      separatorBuilder: (context, index) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final disp = dispositivos[index];
                        return _TarjetaDispositivoEncontrado(
                          dispositivo: disp,
                          alConectar: () => controlador.conectarDispositivo(disp),
                        );
                      },
                    ),
                  )
                else
                  Expanded(
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.bluetooth_searching_rounded,
                            size: 56,
                            color: textoSecundario.withValues(alpha: 0.4),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            estaEscaneando
                                ? 'Buscando monitor CardioAlert ESP32...'
                                : 'No se encontraron dispositivos cercanos',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: textoPrincipal,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 32.0),
                            child: Text(
                              'Asegúrate de que tu ESP32 esté encendido y dentro del alcance Bluetooth.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 12.5, color: textoSecundario),
                            ),
                          ),
                          const SizedBox(height: 16),
                          if (!estaEscaneando)
                            OutlinedButton.icon(
                              icon: const Icon(Icons.refresh_rounded, size: 18),
                              label: const Text('Buscar dispositivos'),
                              onPressed: () => _iniciarEscaneoConPermisos(context),
                            ),
                        ],
                      ),
                    ),
                  ),

                if (estaConectado) const Spacer(),

                // 4. BOTÓN INFERIOR DE ACCIÓN (CONECTAR / DESCONECTAR)
                if (estaConectado)
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: rojoDesconectar,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () => controlador.desconectarDispositivo(),
                    child: const Text(
                      'Desconectar',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                  ),

                const SizedBox(height: 12),
              ],
            ),
          ),
        );
      },
    );
  }

  void _iniciarEscaneoConPermisos(BuildContext context) {
    final permisos = servicioPermisos ?? ServicioPermisosBle();
    DialogoExplicativoPermisosBle.mostrarSiEsNecesario(
      context: context,
      servicioPermisos: permisos,
      alConceder: () => controlador.iniciarEscaneo(),
    );
  }
}

class _BannerEstadoBle extends StatelessWidget {
  final IconData icono;
  final Color colorFondo;
  final Color colorTexto;
  final Color colorIcono;
  final String titulo;
  final String descripcion;
  final String? textoBoton;
  final VoidCallback? alPresionarBoton;

  const _BannerEstadoBle({
    required this.icono,
    required this.colorFondo,
    required this.colorTexto,
    required this.colorIcono,
    required this.titulo,
    required this.descripcion,
    this.textoBoton,
    this.alPresionarBoton,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorFondo,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colorIcono.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icono, color: colorIcono, size: 20),
              const SizedBox(width: 8),
              Text(
                titulo,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: colorTexto,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            descripcion,
            style: TextStyle(fontSize: 12, color: colorTexto.withValues(alpha: 0.9), height: 1.3),
          ),
          if (textoBoton != null && alPresionarBoton != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.tonal(
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  backgroundColor: colorIcono,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: alPresionarBoton,
                child: Text(textoBoton!, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TarjetaDispositivoConectado extends StatelessWidget {
  final DispositivoCardioAlert dispositivo;

  const _TarjetaDispositivoConectado({required this.dispositivo});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(
              color: Color(0xFFE8F5E9),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.bluetooth_connected_rounded,
              color: Color(0xFF10B981),
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dispositivo.nombre,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Color(0xFF10B981),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      'Conectado • AD8232 (360 Hz)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF10B981),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Icon(
            Icons.signal_cellular_alt_rounded,
            color: Color(0xFF10B981),
            size: 24,
          ),
        ],
      ),
    );
  }
}

class _TarjetaDispositivoEncontrado extends StatelessWidget {
  final DispositivoCardioAlert dispositivo;
  final VoidCallback alConectar;

  const _TarjetaDispositivoEncontrado({
    required this.dispositivo,
    required this.alConectar,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: const BoxDecoration(
              color: Color(0xFFE3F2FD),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.bluetooth_rounded,
              color: Color(0xFF1565C0),
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dispositivo.nombre,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'RSSI: ${dispositivo.rssi} dBm',
                  style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                ),
              ],
            ),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
              backgroundColor: const Color(0xFF1565C0),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: alConectar,
            child: const Text('Conectar', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}
