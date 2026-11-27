import 'package:flutter/material.dart';
import '../../nucleo/tema/tema_luxury_extension.dart';

/// Lienzo de trazado ECG técnico de alta precisión con cuadrícula milimétrica sutil
/// y curva color naranja coral característica de la referencia Luxury Health.
/// Alias de clase para compatibilidad con tests y código base
typedef EcgPlotCanvas = ComponenteLienzoTrazadoEcg;

class ComponenteLienzoTrazadoEcg extends StatelessWidget {
  final List<double> muestrasMv;
  final bool isLeadOff;
  final double altura;
  final bool mostrarCuadricula;

  const ComponenteLienzoTrazadoEcg({
    super.key,
    required this.muestrasMv,
    this.isLeadOff = false,
    this.altura = 240,
    this.mostrarCuadricula = true,
  });

  @override
  Widget build(BuildContext context) {
    final luxury = context.luxury;

    return Container(
      height: altura,
      width: double.infinity,
      decoration: BoxDecoration(
        color: luxury.superficie,
        borderRadius: BorderRadius.circular(TokensLuxuryHealth.radioTarjeta),
        border: Border.all(color: luxury.borde, width: 1.0),
        boxShadow: luxury.sombraSuave,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(TokensLuxuryHealth.radioTarjeta),
        child: Stack(
          children: [
            // Cuadrícula y trazado
            CustomPaint(
              size: Size.infinite,
              painter: _PintorLienzoEcgLuxury(
                muestrasMv: muestrasMv,
                isLeadOff: isLeadOff,
                mostrarCuadricula: mostrarCuadricula,
                esOscuro: luxury.esOscuro,
                colorTrazo: luxury.acentoCoral,
                colorBorde: luxury.borde,
              ),
            ),
            // Indicador de escala visual técnica y frecuencia de adquisición
            Positioned(
              left: 14,
              bottom: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: luxury.superficieElevada.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: luxury.borde, width: 0.5),
                ),
                child: Text(
                  'FS: 360 Hz • Escala relativa',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    fontFamily: 'monospace',
                    color: luxury.textoTerciario,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PintorLienzoEcgLuxury extends CustomPainter {
  final List<double> muestrasMv;
  final bool isLeadOff;
  final bool mostrarCuadricula;
  final bool esOscuro;
  final Color colorTrazo;
  final Color colorBorde;

  _PintorLienzoEcgLuxury({
    required this.muestrasMv,
    required this.isLeadOff,
    required this.mostrarCuadricula,
    required this.esOscuro,
    required this.colorTrazo,
    required this.colorBorde,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. Cuadrícula médica de alta fidelidad (Líneas menores y mayores)
    if (mostrarCuadricula) {
      final pasoMenor = 12.0;
      final pasoMayor = pasoMenor * 5.0;

      final colorMenor = esOscuro
          ? const Color(0xFF1E2229)
          : const Color(0xFFF1F3F6);

      final colorMayor = esOscuro
          ? const Color(0xFF282D37)
          : const Color(0xFFE5E7EB);

      final paintMenor = Paint()
        ..color = colorMenor
        ..strokeWidth = 0.5;

      final paintMayor = Paint()
        ..color = colorMayor
        ..strokeWidth = 0.9;

      // Líneas verticales
      for (double x = 0; x < w; x += pasoMenor) {
        final esMayor = (x % pasoMayor) < 0.5;
        canvas.drawLine(Offset(x, 0), Offset(x, h), esMayor ? paintMayor : paintMenor);
      }

      // Líneas horizontales
      for (double y = 0; y < h; y += pasoMenor) {
        final esMayor = (y % pasoMayor) < 0.5;
        canvas.drawLine(Offset(0, y), Offset(w, y), esMayor ? paintMayor : paintMenor);
      }
    }

    // 2. Línea Isoeléctrica central
    final centerY = h * 0.5;
    final isoelectricPaint = Paint()
      ..color = (esOscuro ? Colors.white : Colors.black).withValues(alpha: 0.08)
      ..strokeWidth = 1.0;
    canvas.drawLine(Offset(0, centerY), Offset(w, centerY), isoelectricPaint);

    if (muestrasMv.isEmpty) {
      // Línea plana cuando no hay datos
      canvas.drawLine(
        Offset(0, centerY),
        Offset(w, centerY),
        Paint()
          ..color = colorTrazo.withValues(alpha: 0.4)
          ..strokeWidth = 1.8,
      );
      return;
    }

    // 3. Trazado de la Onda ECG en Color Naranja Coral Luxury
    final path = Path();
    final stepX = w / (muestrasMv.length - 1).clamp(1, 9999);
    final escalaMv = h * 0.32; // Factor de amplificación visual

    for (int i = 0; i < muestrasMv.length; i++) {
      final x = i * stepX;
      // Inversión: voltajes positivos van hacia arriba
      final mv = isLeadOff ? 0.0 : muestrasMv[i];
      final y = (centerY - (mv * escalaMv)).clamp(4.0, h - 4.0);

      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    // Resplandor cálido (glow) para el trazo en modo oscuro
    if (esOscuro && !isLeadOff) {
      canvas.drawPath(
        path,
        Paint()
          ..color = colorTrazo.withValues(alpha: 0.3)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.5
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.0),
      );
    }

    // Trazo nítido principal
    final trazoPaint = Paint()
      ..color = isLeadOff ? const Color(0xFFF59E0B) : colorTrazo
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(path, trazoPaint);
  }

  @override
  bool shouldRepaint(covariant _PintorLienzoEcgLuxury oldDelegate) {
    return oldDelegate.muestrasMv != muestrasMv ||
        oldDelegate.isLeadOff != isLeadOff ||
        oldDelegate.esOscuro != esOscuro;
  }
}
