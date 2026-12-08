import 'package:flutter/material.dart';
import '../../aplicacion/controladores/controlador_interfaz.dart';
import '../../dominio/entidades/estado_conexion_ble.dart';
import '../componentes/componente_aviso_desconexion_electrodos.dart';
import '../componentes/componente_avisos_estado_app.dart';
import '../componentes/componente_visor_corazon_3d.dart';
import 'pantalla_dispositivos.dart';
import 'pantalla_detalle_registro.dart';

/// Pantalla 1: Inicio de CardioAlert ESP32 (Fiel a la primera imagen de referencia Movesense):
/// 1. Encabezado: Logotipo CardioAlert (corazón azul con silueta de onda), fondo blanco e identidad azul.
/// 2. Corazón anatómico 3D: Reutiliza el archivo GLB real, perfectamente centrado, con halo azul sutil,
///    línea ECG decorativa de fondo, proporciones optimizadas sin superposiciones ni controles flotantes.
/// 3. Título clínico: «Monitoreo ECG» y «con IA local (TinyML)» con jerarquía visual y sin duplicados.
/// 4. Tarjeta BLE «Dispositivo»: Muestra el nombre real del dispositivo ("No conectado" o nombre anunciado),
///    estado real e indicador visual. Al tocarla abre la pantalla secundaria de conexión BLE.
/// 5. Botón principal: «Iniciar medición» con verificación de enlace BLE. Si está desconectado, alerta amablemente
///    al usuario y le ofrece acceso directo a la conexión BLE.
/// 6. Tarjeta «Última medición»: Fecha/hora, BPM promedio, Clasificación TinyML persistida (o estado vacío elegante).
class PantallaInicio extends StatelessWidget {
  final ControladorInterfaz controlador;

  const PantallaInicio({
    super.key,
    required this.controlador,
  });

  static const Color fondoBlanco = Colors.white;
  static const Color superficieBlanca = Colors.white;
  static const Color superficieGris = Color(0xFFF8FAFC);
  static const Color bordeGris = Color(0xFFE2E8F0);
  static const Color azulIntenso = Color(0xFF1565C0);
  static const Color azulContenedor = Color(0xFFE3F2FD);
  static const Color textoPrincipal = Color(0xFF0F172A);
  static const Color textoSecundario = Color(0xFF64748B);
  static const Color verdeNormal = Color(0xFF10B981);
  static const Color rojoAlerta = Color(0xFFEF4444);

  String _formatearFechaRelativa(DateTime dt) {
    final ahora = DateTime.now();
    final hoy = DateTime(ahora.year, ahora.month, ahora.day);
    final ayer = hoy.subtract(const Duration(days: 1));
    final fecha = DateTime(dt.year, dt.month, dt.day);

    if (fecha == hoy) return 'Hoy';
    if (fecha == ayer) return 'Ayer';

    final meses = ['Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun', 'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic'];
    return '${dt.day} ${meses[dt.month - 1]} ${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controlador,
      builder: (context, _) {
        final estadoBle = controlador.estadoBle;
        final estaConectado = controlador.conectado;
        final tieneLeadOff = controlador.electrodoDesconectado;
        final dispositivoConectado = controlador.dispositivoSeleccionado;

        final String nombreDispositivo;
        if (estaConectado) {
          nombreDispositivo = dispositivoConectado?.nombre ?? 'ESP32-CardioAlert';
        } else if (estadoBle == EstadoConexionBle.apagado) {
          nombreDispositivo = 'Bluetooth desactivado';
        } else if (estadoBle == EstadoConexionBle.conectando) {
          nombreDispositivo = 'Conectando...';
        } else if (estadoBle == EstadoConexionBle.reconectando) {
          nombreDispositivo = 'Reconectando...';
        } else if (estadoBle == EstadoConexionBle.errorConexion) {
          nombreDispositivo = 'Error de conexión';
        } else {
          nombreDispositivo = 'No conectado';
        }

        final ultimaMedicion = controlador.ultimaMedicionGuardada;

        return Scaffold(
          backgroundColor: fondoBlanco,
          appBar: AppBar(
            backgroundColor: fondoBlanco,
            elevation: 0,
            scrolledUnderElevation: 0,
            titleSpacing: 16,
            centerTitle: false,
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: azulContenedor,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.monitor_heart_rounded,
                      color: azulIntenso,
                      size: 20,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                const Text(
                  'CardioAlert',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    color: textoPrincipal,
                  ),
                ),
              ],
            ),
          ),
          body: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (tieneLeadOff)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8.0),
                    child: ComponenteAvisoDesconexionElectrodos(activo: true),
                  ),
                if (controlador.sensorNoDisponible)
                  BannerSensorNoDisponible(
                    activo: true,
                    mensaje: controlador.mensajeSensorNoDisponible,
                  ),

                // 2. CORAZÓN ANATÓMICO 3D REAL (GLB) CENTRADO CON HALO Y LÍNEA ECG DECORATIVA
                SizedBox(
                  height: 220,
                  width: double.infinity,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Halo radial azul suave
                      Container(
                        width: 200,
                        height: 200,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              azulContenedor.withValues(alpha: 0.8),
                              Colors.white.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                      // Línea ECG azul decorativa horizontal pasando por detrás
                      Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(
                            painter: _PintorOndaEcgFondoInicio(
                              color: azulIntenso.withValues(alpha: 0.25),
                            ),
                          ),
                        ),
                      ),
                      // Visor 3D limpio (sin controles flotantes invasivos)
                      const ComponenteVisorCorazon3D(
                        altura: 220,
                        rotacionAutomatica: false,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 6),

                // 3. TÍTULO CLÍNICO CON JERARQUÍA NATIVA
                const Text(
                  'Monitoreo ECG',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: textoPrincipal,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'con IA local (TinyML)',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: textoSecundario,
                  ),
                ),
                const SizedBox(height: 8),
                const ChipPrototipoAcademico(),

                const SizedBox(height: 14),

                // 4. TARJETA BLE «DISPOSITIVO»
                Card(
                  elevation: 0,
                  color: superficieBlanca,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: const BorderSide(color: bordeGris, width: 1.0),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PantallaDispositivos(controlador: controlador),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: estaConectado ? const Color(0xFFE8F5E9) : azulContenedor,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.bluetooth_rounded,
                              color: estaConectado ? verdeNormal : azulIntenso,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Dispositivo',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: textoPrincipal,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  nombreDispositivo,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: estaConectado ? verdeNormal : textoSecundario,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: textoSecundario,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 14),

                // 5. BOTÓN PRINCIPAL: «INICIAR MEDICIÓN» CON VALIDACIÓN BLE
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: azulIntenso,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(50),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 0,
                  ),
                  icon: const Icon(Icons.play_arrow_rounded, size: 22),
                  label: const Text(
                    'Iniciar medición',
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                    ),
                  ),
                  onPressed: () {
                    if (!estaConectado) {
                      _mostrarDialogoConexionRequerida(context);
                    } else {
                      controlador.seleccionarPestana(1);
                      if (!controlador.streamingActivo) {
                        controlador.iniciarStreaming();
                      }
                    }
                  },
                ),

                const SizedBox(height: 14),

                if (estaConectado &&
                    (controlador.streamingActivo ||
                        controlador.ultimaClaseTinyMl.isNotEmpty ||
                        controlador.ritmoCardiacoBpm > 0)) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: superficieBlanca,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: bordeGris),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'CLASIFICACIÓN EN VIVO (TINYML)',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.5,
                                color: textoSecundario,
                              ),
                            ),
                            Text(
                              'Ritmo: ${controlador.ritmoReglasTexto}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: azulIntenso,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                controlador.clasificacionTinyMlTexto,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: controlador.clasificacionTinyMlTexto.toLowerCase().contains('normal (n)')
                                      ? verdeNormal
                                      : (controlador.clasificacionTinyMlTexto.toLowerCase().contains('ventricular')
                                          ? rojoAlerta
                                          : azulIntenso),
                                ),
                              ),
                            ),
                            if (controlador.ultimaConfianzaTinyMl != null) ...[
                              const SizedBox(width: 8),
                              Text(
                                '${(controlador.ultimaConfianzaTinyMl! * 100).toStringAsFixed(1)} %',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: textoPrincipal,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                // 6. TARJETA «ÚLTIMA MEDICIÓN» (PERSISTIDA REAL CON NAVEGACIÓN A DETALLE)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: superficieGris,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: bordeGris),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: ultimaMedicion != null
                        ? () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => PantallaDetalleRegistro(
                                  registro: RegistroEcg.desdeMedicion(ultimaMedicion),
                                ),
                              ),
                            );
                          }
                        : null,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'ÚLTIMA MEDICIÓN',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.5,
                                color: textoSecundario,
                              ),
                            ),
                            if (ultimaMedicion != null)
                              Text(
                                _formatearFechaRelativa(ultimaMedicion.fechaHora),
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: textoSecundario,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (ultimaMedicion != null)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Frecuencia cardíaca', style: TextStyle(fontSize: 11.5, color: textoSecundario)),
                                  const SizedBox(height: 2),
                                  Text(
                                    ultimaMedicion.bpmPromedio > 0 ? '${ultimaMedicion.bpmPromedio} BPM' : '--',
                                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: textoPrincipal),
                                  ),
                                ],
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    const Text('Clasificación TinyML', style: TextStyle(fontSize: 11.5, color: textoSecundario)),
                                    const SizedBox(height: 2),
                                    Text(
                                      ultimaMedicion.clasificacionTinyMl,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: ultimaMedicion.esArritmia
                                            ? rojoAlerta
                                            : (ultimaMedicion.clasificacionTinyMl.toLowerCase().contains('normal (n)')
                                                ? verdeNormal
                                                : azulIntenso),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          )
                        else
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 4.0),
                            child: Text(
                              'Sin registros previos. Conecta tu ESP32 para iniciar tu primera medición.',
                              style: TextStyle(
                                fontSize: 12,
                                color: textoSecundario,
                                height: 1.3,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 16),
              ],
            ),
          ),
        );
      },
    );
  }

  void _mostrarDialogoConexionRequerida(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        icon: const Icon(Icons.bluetooth_searching_rounded, size: 36, color: azulIntenso),
        title: const Text(
          'Conexión BLE requerida',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: textoPrincipal),
        ),
        content: const Text(
          'Para iniciar la adquisición en tiempo real, debes vincular tu monitor CardioAlert ESP32 mediante Bluetooth Low Energy.',
          style: TextStyle(fontSize: 13.5, color: textoSecundario, height: 1.4),
          textAlign: TextAlign.center,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar', style: TextStyle(color: textoSecundario, fontWeight: FontWeight.w600)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: azulIntenso,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => PantallaDispositivos(controlador: controlador)),
              );
            },
            child: const Text('Conectar ahora'),
          ),
        ],
      ),
    );
  }
}

/// Pintor personalizado para la onda decorativa horizontal sutil detrás del corazón 3D
class _PintorOndaEcgFondoInicio extends CustomPainter {
  final Color color;

  _PintorOndaEcgFondoInicio({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final midY = h * 0.52;

    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path();
    path.moveTo(0, midY);
    path.lineTo(w * 0.20, midY);

    // Onda P suave
    path.cubicTo(w * 0.23, midY - 6, w * 0.25, midY - 6, w * 0.28, midY);
    path.lineTo(w * 0.35, midY);

    // Complejo QRS sutil
    path.lineTo(w * 0.37, midY + 5);
    path.lineTo(w * 0.40, midY - 32);
    path.lineTo(w * 0.43, midY + 12);
    path.lineTo(w * 0.45, midY);

    // Onda T suave
    path.lineTo(w * 0.52, midY);
    path.cubicTo(w * 0.56, midY - 10, w * 0.60, midY - 10, w * 0.64, midY);

    // Segundo complejo QRS hacia la derecha
    path.lineTo(w * 0.72, midY);
    path.lineTo(w * 0.74, midY + 5);
    path.lineTo(w * 0.77, midY - 30);
    path.lineTo(w * 0.80, midY + 12);
    path.lineTo(w * 0.82, midY);

    path.lineTo(w, midY);

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _PintorOndaEcgFondoInicio oldDelegate) =>
      oldDelegate.color != color;
}
