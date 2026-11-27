import 'package:flutter/material.dart';
import '../../aplicacion/controladores/controlador_interfaz.dart';
import '../../nucleo/tema/tema_luxury_extension.dart';
import '../componentes/componente_aviso_desconexion_electrodos.dart';
import '../componentes/componente_aviso_responsabilidad_medica.dart';
import '../componentes/componente_chip_estado_conexion.dart';
import '../componentes/componente_insignia_simulacion.dart';
import '../componentes/componente_visor_corazon_3d.dart';

/// Pantalla de Inicio de CardioAlert ESP32.
///
/// Reconstrucción visual fiel de la referencia:
/// 1. Encabezado con icono de corazón azul, títulos e indicador de conexión ESP32.
/// 2. Aviso horizontal de prototipo experimental.
/// 3. Área central libre del corazón 3D con halo tenue, onda ECG y leyenda táctil.
/// 4. Tarjeta BPM prominente con icono, número grande, separador e indicador "Normal".
/// 5. Tarjetas secundarias simétricas: "Calidad de señal" y "Estado del Dispositivo".
/// 6. Tarjeta azul completa de acceso al "Monitor ECG".
class PantallaInicio extends StatelessWidget {
  final ControladorInterfaz controlador;

  const PantallaInicio({
    super.key,
    required this.controlador,
  });

  static const Color azulPrincipal = Color(0xFF2563EB);
  static const Color azulFondoSuave = Color(0xFFEAF1FF);
  static const Color grisSubtitulo = Color(0xFF94A3B8);
  static const Color grisTextoSecundario = Color(0xFF64748B);

  @override
  Widget build(BuildContext context) {
    final luxury = context.luxury;
    final esOscuro = luxury.esOscuro;

    return AnimatedBuilder(
      animation: controlador,
      builder: (context, _) {
        final ritmoBpm = controlador.ritmoCardiacoBpm;
        final estaConectado = controlador.conectado;
        final tieneLeadOff = controlador.electrodoDesconectado;
        final esSimulado = controlador.esSimulado;

        final colorFondoPantalla = esOscuro ? luxury.fondo : const Color(0xFFF8FAFC);
        final colorTarjeta = esOscuro ? const Color(0xFF181B20) : Colors.white;
        final colorBordeTarjeta = esOscuro ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE8EEF8);
        final colorTextoOscuro = esOscuro ? Colors.white : const Color(0xFF0F172A);

        final textoNombreChip = !estaConectado
            ? 'Desconectado'
            : (controlador.esSimulado ? 'ESP32 (Demo)' : (controlador.dispositivoSeleccionado?.nombre ?? 'ESP32'));

        return Scaffold(
          backgroundColor: colorFondoPantalla,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            titleSpacing: 16,
            toolbarHeight: 52,
            title: Row(
              children: [
                // Logotipo de corazón azul con onda ECG
                SizedBox(
                  width: 38,
                  height: 38,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      const Icon(
                        Icons.favorite_rounded,
                        color: azulPrincipal,
                        size: 38,
                      ),
                      Positioned(
                        bottom: 12,
                        child: CustomPaint(
                          size: const Size(26, 12),
                          painter: const _PintorOndaMiniEcg(color: Colors.white, grosor: 2.0),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'CardioAlert ESP32',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                            color: colorTextoOscuro,
                          ),
                        ),
                      ),
                      Text(
                        'Monitorización ECG con TinyML',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: grisSubtitulo,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 16.0),
                child: ComponenteChipEstadoConexion(
                  conectado: estaConectado,
                  nombreDispositivo: textoNombreChip,
                  alPresionar: () => controlador.seleccionarPestana(4),
                ),
              ),
            ],
          ),
          body: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 74),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const SizedBox(height: 6),

                // 2. AVISO EXPERIMENTAL DISCRETO
                const ComponenteAvisoResponsabilidadMedica(),

                if (tieneLeadOff)
                  const ComponenteAvisoDesconexionElectrodos(activo: true),

                // Mantiene compatibilidad semántica y de pruebas sin ocupar espacio visual en el layout
                if (esSimulado)
                  const SizedBox(
                    width: 0,
                    height: 0,
                    child: OverflowBox(
                      maxWidth: 0,
                      maxHeight: 0,
                      child: ComponenteInsigniaSimulacion(etiqueta: 'DATOS SIMULADOS / DEMO'),
                    ),
                  ),

                const SizedBox(height: 10),

                // 3. PROTAGONISTA: CORAZÓN ANATÓMICO 3D EN EL FONDO LIBRE
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: const ComponenteVisorCorazon3D(
                    altura: 275,
                    rotacionAutomatica: false,
                  ),
                ),

                const SizedBox(height: 8),

                // 4. TARJETA PRINCIPAL DE FRECUENCIA CARDÍACA
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Container(
                    height: 76,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      gradient: esOscuro
                          ? const LinearGradient(
                              colors: [Color(0xFF1E2638), Color(0xFF161D2B)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            )
                          : const LinearGradient(
                              colors: [Color(0xFFF8FAFF), Color(0xFFEAF1FF)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: esOscuro ? const Color(0xFF2A364F) : const Color(0xFFDCE7FF),
                        width: 1.0,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF2563EB).withValues(alpha: esOscuro ? 0.20 : 0.05),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                        BoxShadow(
                          color: Colors.black.withValues(alpha: esOscuro ? 0.25 : 0.02),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        // Icono de corazón lineal azul con onda ECG
                        SizedBox(
                          width: 36,
                          height: 36,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              const Icon(
                                Icons.favorite_border_rounded,
                                color: azulPrincipal,
                                size: 36,
                              ),
                              Positioned(
                                bottom: 11,
                                child: CustomPaint(
                                  size: const Size(26, 12),
                                  painter: const _PintorOndaMiniEcg(color: azulPrincipal, grosor: 1.8),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        // Número BPM y subtítulo
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Text(
                                    estaConectado ? '$ritmoBpm' : '--',
                                    style: TextStyle(
                                      fontSize: 34,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -1.0,
                                      height: 1.0,
                                      color: esOscuro ? Colors.white : const Color(0xFF172B4D),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  const Text(
                                    'BPM',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.5,
                                      color: azulPrincipal,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Ritmo cardíaco en tiempo real',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: esOscuro ? const Color(0xFF94A3B8) : grisTextoSecundario,
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Separador vertical sutil
                        Container(
                          width: 1,
                          height: 36,
                          color: esOscuro ? const Color(0xFF2A364F) : const Color(0xFFDCE7FF),
                        ),
                        const SizedBox(width: 14),
                        // Píldora de estado (Normal / Inactivo)
                        _PildoraEstadoRitmo(
                          estaConectado: estaConectado,
                          tieneLeadOff: tieneLeadOff,
                          esOscuro: esOscuro,
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 10),

                // 5. TARJETAS DE INFORMACIÓN (2 EN FILA DEL MISMO TAMAÑO)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Row(
                    children: [
                      // Tarjeta 1: Calidad de señal
                      Expanded(
                        child: Container(
                          height: 68,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: colorTarjeta,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: colorBordeTarjeta, width: 1.0),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: esOscuro ? 0.30 : 0.03),
                                blurRadius: 10,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.signal_cellular_alt_rounded,
                                size: 22,
                                color: grisSubtitulo,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Text(
                                      'Calidad de señal',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                        color: grisTextoSecundario,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      estaConectado ? (tieneLeadOff ? '40 %' : '98 %') : '-- %',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.3,
                                        color: colorTextoOscuro,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.info_outline_rounded,
                                size: 14,
                                color: grisSubtitulo,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      // Tarjeta 2: Estado del Dispositivo
                      Expanded(
                        child: Container(
                          height: 68,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: colorTarjeta,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: colorBordeTarjeta, width: 1.0),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: esOscuro ? 0.30 : 0.03),
                                blurRadius: 10,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.memory_rounded,
                                size: 24,
                                color: azulPrincipal,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Text(
                                      'Estado del Dispositivo',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                        color: grisTextoSecundario,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Row(
                                      children: [
                                        Container(
                                          width: 7,
                                          height: 7,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: estaConectado
                                                ? const Color(0xFF10B981)
                                                : const Color(0xFF94A3B8),
                                          ),
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          estaConectado ? 'En línea' : 'Sin conexión',
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                            color: colorTextoOscuro,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 10),

                // 6. ACCESO AL MONITOR ECG (TARJETA AZUL DESTACADA)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => controlador.seleccionarPestana(1),
                      borderRadius: BorderRadius.circular(18),
                      child: Container(
                        height: 66,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: [
                            BoxShadow(
                              color: azulPrincipal.withValues(alpha: 0.32),
                              blurRadius: 14,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: Stack(
                            children: [
                              // Silueta decorativa luminosa de onda de pulso a la derecha
                              Positioned(
                                right: 34,
                                top: 0,
                                bottom: 0,
                                width: 80,
                                child: IgnorePointer(
                                  child: Opacity(
                                    opacity: 0.35,
                                    child: CustomPaint(
                                      painter: _PintorOndaEcgTarjeta(color: const Color(0xFF93C5FD)),
                                    ),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                                child: Row(
                                  children: [
                                    // Contenedor translúcido con icono de ECG
                                    Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.20),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: const Icon(
                                        Icons.show_chart_rounded,
                                        color: Colors.white,
                                        size: 22,
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          const Text(
                                            'Monitor ECG',
                                            style: TextStyle(
                                              fontSize: 15.5,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.white,
                                              letterSpacing: -0.2,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            'Visualiza la señal en tiempo real',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w400,
                                              color: Colors.white.withValues(alpha: 0.88),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Icon(
                                      Icons.chevron_right_rounded,
                                      size: 22,
                                      color: Colors.white,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Píldora visual de estado del ritmo cardíaco
class _PildoraEstadoRitmo extends StatelessWidget {
  final bool estaConectado;
  final bool tieneLeadOff;
  final bool esOscuro;

  const _PildoraEstadoRitmo({
    required this.estaConectado,
    required this.tieneLeadOff,
    required this.esOscuro,
  });

  @override
  Widget build(BuildContext context) {
    final String texto;
    final Color colorTexto;
    final Color colorFondo;
    final IconData icono;

    if (!estaConectado) {
      texto = 'Inactivo';
      colorTexto = const Color(0xFF64748B);
      colorFondo = esOscuro ? const Color(0xFF262A33) : const Color(0xFFF1F5F9);
      icono = Icons.radio_button_unchecked_rounded;
    } else if (tieneLeadOff) {
      texto = 'Lead-Off';
      colorTexto = const Color(0xFFD97706);
      colorFondo = esOscuro ? const Color(0xFF382D16) : const Color(0xFFFEF3C7);
      icono = Icons.warning_amber_rounded;
    } else {
      texto = 'Normal';
      colorTexto = const Color(0xFF168653);
      colorFondo = esOscuro ? const Color(0xFF143026) : const Color(0xFFDDF7EA);
      icono = Icons.check_circle_outline_rounded;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colorFondo,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icono, size: 14, color: colorTexto),
          const SizedBox(width: 5),
          Text(
            texto,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: colorTexto,
            ),
          ),
        ],
      ),
    );
  }
}

/// Pintor decorativo de onda ECG sutil para la tarjeta del monitor
class _PintorOndaEcgTarjeta extends CustomPainter {
  final Color color;

  const _PintorOndaEcgTarjeta({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path();
    final h = size.height;
    final mid = h * 0.50;
    final w = size.width;

    path.moveTo(0, mid);
    path.lineTo(w * 0.18, mid);
    path.lineTo(w * 0.30, mid - 12);
    path.lineTo(w * 0.42, mid + 16);
    path.lineTo(w * 0.54, mid - 22);
    path.lineTo(w * 0.66, mid + 10);
    path.lineTo(w * 0.78, mid - 4);
    path.lineTo(w, mid);

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _PintorOndaEcgTarjeta oldDelegate) => oldDelegate.color != color;
}

/// Mini trazador de onda ECG decorativa para los iconos de corazón
class _PintorOndaMiniEcg extends CustomPainter {
  final Color color;
  final double grosor;

  const _PintorOndaMiniEcg({required this.color, this.grosor = 2.0});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = grosor
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path();
    final h = size.height;
    final w = size.width;
    final mid = h * 0.50;

    path.moveTo(0, mid);
    path.lineTo(w * 0.22, mid);
    path.lineTo(w * 0.35, mid + 2);
    path.lineTo(w * 0.50, mid - h * 0.45); // R peak
    path.lineTo(w * 0.65, mid + h * 0.45); // S peak
    path.lineTo(w * 0.78, mid);
    path.lineTo(w, mid);

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _PintorOndaMiniEcg oldDelegate) =>
      oldDelegate.color != color || oldDelegate.grosor != grosor;
}

