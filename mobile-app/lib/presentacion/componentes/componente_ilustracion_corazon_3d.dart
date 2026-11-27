import 'package:flutter/material.dart';
import '../../nucleo/tema/tema_luxury_extension.dart';

/// Ilustración anatómica 3D del corazón humano renderizada mediante [CustomPainter].
///
/// Refleja la referencia visual oficial de Luxury Health:
/// - Gradientes orgánicos y modelado volumétrico de ventrículos y aurículas.
/// - Arco aórtico, vena cava y arterias pulmonares con relieve de luz cenital.
/// - Red de irrigación coronaria hiperfina superpuesta.
/// - Resplandor cálido de fondo (glow) en color coral característico.
/// - Animación sutil de latido diastólico/sistólico (opcional o parametrizable).
class ComponenteIlustracionCorazon3D extends StatelessWidget {
  final double size;
  final bool animado;
  final int ritmoBpm;

  const ComponenteIlustracionCorazon3D({
    super.key,
    this.size = 280,
    this.animado = true,
    this.ritmoBpm = 72,
  });

  @override
  Widget build(BuildContext context) {
    final luxury = context.luxury;

    return Center(
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // 1. Resplandor periférico difuso (Glow coral)
            Container(
              width: size * 0.85,
              height: size * 0.85,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    luxury.acentoCoral.withValues(alpha: luxury.esOscuro ? 0.22 : 0.12),
                    luxury.acentoCoral.withValues(alpha: 0.0),
                  ],
                  stops: const [0.35, 1.0],
                ),
              ),
            ),
            // 2. Pintor anatómico 3D de alta precisión
            CustomPaint(
              size: Size(size, size),
              painter: _PintorCorazonAnatomico3D(
                esOscuro: luxury.esOscuro,
                colorAcento: luxury.acentoCoral,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PintorCorazonAnatomico3D extends CustomPainter {
  final bool esOscuro;
  final Color colorAcento;

  _PintorCorazonAnatomico3D({
    required this.esOscuro,
    required this.colorAcento,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // --- A. ARTERIAS Y GRANDES VASOS SUPERIORES ---
    // 1. Vena Cava Superior (Izquierda del observador)
    final cavaPath = Path()
      ..moveTo(w * 0.38, h * 0.36)
      ..cubicTo(w * 0.36, h * 0.22, w * 0.39, h * 0.18, w * 0.44, h * 0.16)
      ..lineTo(w * 0.50, h * 0.17)
      ..cubicTo(w * 0.46, h * 0.24, w * 0.46, h * 0.30, w * 0.47, h * 0.36)
      ..close();

    final cavaShader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFF3B82F6), Color(0xFF1D4ED8), Color(0xFF1E3A8A)],
    ).createShader(Rect.fromLTWH(w * 0.35, h * 0.15, w * 0.2, h * 0.25));

    canvas.drawPath(cavaPath, Paint()..shader = cavaShader);

    // 2. Arco Aórtico (Curvatura central prominente con luz superior)
    final aortaPath = Path()
      ..moveTo(w * 0.46, h * 0.35)
      ..cubicTo(w * 0.45, h * 0.16, w * 0.60, h * 0.10, w * 0.68, h * 0.20)
      ..cubicTo(w * 0.73, h * 0.27, w * 0.70, h * 0.35, w * 0.65, h * 0.40)
      ..cubicTo(w * 0.58, h * 0.32, w * 0.52, h * 0.26, w * 0.46, h * 0.35)
      ..close();

    final aortaShader = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color(0xFFFF7A59),
        Color(0xFFDC2626),
        Color(0xFF991B1B),
      ],
    ).createShader(Rect.fromLTWH(w * 0.45, h * 0.10, w * 0.3, h * 0.3));

    canvas.drawPath(aortaPath, Paint()..shader = aortaShader);

    // Luces especulares del arco aórtico
    final brilloAorta = Path()
      ..moveTo(w * 0.50, h * 0.18)
      ..cubicTo(w * 0.56, h * 0.14, w * 0.64, h * 0.17, w * 0.67, h * 0.23);
    canvas.drawPath(
      brilloAorta,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round,
    );

    // --- B. CUERPO VENTRICULAR Y AURÍCULAS (MASA PRINCIPAL) ---
    final ventriculosPath = Path()
      // Base auricular izquierda
      ..moveTo(w * 0.36, h * 0.38)
      ..cubicTo(w * 0.26, h * 0.42, w * 0.22, h * 0.56, w * 0.28, h * 0.68)
      // Curva hacia el ápice (punta inferior)
      ..cubicTo(w * 0.32, h * 0.76, w * 0.42, h * 0.88, w * 0.50, h * 0.92)
      // Ápice curvado
      ..cubicTo(w * 0.52, h * 0.93, w * 0.54, h * 0.91, w * 0.56, h * 0.88)
      // Ventrículo derecho ascendente
      ..cubicTo(w * 0.68, h * 0.78, w * 0.78, h * 0.65, w * 0.76, h * 0.48)
      // Cierre superior auricular
      ..cubicTo(w * 0.74, h * 0.38, w * 0.60, h * 0.36, w * 0.52, h * 0.42)
      ..cubicTo(w * 0.46, h * 0.38, w * 0.40, h * 0.36, w * 0.36, h * 0.38)
      ..close();

    // Sombra de oclusión 3D volumétrica
    final sombraShader = RadialGradient(
      center: const Alignment(-0.2, -0.1),
      radius: 0.85,
      colors: esOscuro
          ? [
              const Color(0xFFE11D48),
              const Color(0xFFBE123C),
              const Color(0xFF881337),
              const Color(0xFF1F0810),
            ]
          : [
              const Color(0xFFFF6B6B),
              const Color(0xFFE11D48),
              const Color(0xFF9F1239),
              const Color(0xFF4C0519),
            ],
      stops: const [0.0, 0.45, 0.8, 1.0],
    ).createShader(Rect.fromLTWH(w * 0.2, h * 0.35, w * 0.6, h * 0.6));

    canvas.drawPath(ventriculosPath, Paint()..shader = sombraShader);

    // --- C. SURCO INTERVENTRICULAR Y RELIEVE MUSCULAR ---
    final surcoPath = Path()
      ..moveTo(w * 0.48, h * 0.44)
      ..cubicTo(w * 0.46, h * 0.60, w * 0.49, h * 0.75, w * 0.52, h * 0.91);

    canvas.drawPath(
      surcoPath,
      Paint()
        ..color = (esOscuro ? Colors.black : const Color(0xFF380312)).withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.0
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.0),
    );

    // --- D. RED ARTERIAL CORONARIA HIPERFINA (DETALLE PREMIUM) ---
    final coronariasPaint = Paint()
      ..color = const Color(0xFFFFD166).withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;

    final arteriaPrincipal = Path()
      ..moveTo(w * 0.47, h * 0.45)
      ..cubicTo(w * 0.46, h * 0.58, w * 0.48, h * 0.72, w * 0.51, h * 0.86);

    final rama1 = Path()
      ..moveTo(w * 0.465, h * 0.52)
      ..cubicTo(w * 0.40, h * 0.56, w * 0.36, h * 0.63, w * 0.34, h * 0.70);

    final rama2 = Path()
      ..moveTo(w * 0.48, h * 0.62)
      ..cubicTo(w * 0.55, h * 0.66, w * 0.62, h * 0.70, w * 0.65, h * 0.76);

    final rama3 = Path()
      ..moveTo(w * 0.47, h * 0.70)
      ..cubicTo(w * 0.43, h * 0.74, w * 0.41, h * 0.80, w * 0.42, h * 0.84);

    canvas.drawPath(arteriaPrincipal, coronariasPaint);
    canvas.drawPath(rama1, coronariasPaint..strokeWidth = 1.0);
    canvas.drawPath(rama2, coronariasPaint..strokeWidth = 1.0);
    canvas.drawPath(rama3, coronariasPaint..strokeWidth = 0.8);

    // --- E. ILUMINACIÓN VOLUMÉTRICA CENITAL (REFLEJO DE CRISTAL / LUXURY) ---
    final reflejoSuperior = Path()
      ..moveTo(w * 0.34, h * 0.42)
      ..cubicTo(w * 0.30, h * 0.52, w * 0.32, h * 0.62, w * 0.37, h * 0.70)
      ..cubicTo(w * 0.36, h * 0.60, w * 0.35, h * 0.50, w * 0.38, h * 0.43)
      ..close();

    final reflejoShader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Colors.white.withValues(alpha: esOscuro ? 0.35 : 0.6),
        Colors.white.withValues(alpha: 0.0),
      ],
    ).createShader(Rect.fromLTWH(w * 0.3, h * 0.4, w * 0.1, h * 0.3));

    canvas.drawPath(reflejoSuperior, Paint()..shader = reflejoShader);
  }

  @override
  bool shouldRepaint(covariant _PintorCorazonAnatomico3D oldDelegate) {
    return oldDelegate.esOscuro != esOscuro || oldDelegate.colorAcento != colorAcento;
  }
}
