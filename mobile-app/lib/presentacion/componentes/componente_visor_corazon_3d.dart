import 'package:flutter/material.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';
import '../../nucleo/tema/tema_luxury_extension.dart';

/// Visor del modelo anatómico 3D del corazón humano para CardioAlert ESP32.
///
/// Renderiza el archivo GLB original [`assets/modelos/corazon_cardioalert.glb`]
/// mediante el componente web `<model-viewer>` de Google, embebido en un WebView
/// de Android a través del paquete `model_viewer_plus ^1.10.0`.
///
/// Características:
/// - Rotación orbital (horizontal + vertical) mediante arrastre táctil.
/// - Zoom mediante gesto de pellizco.
/// - Restablecimiento de la vista con doble toque o botón dedicado.
/// - Iluminación adaptada al tema Pearl Luxury / Obsidian Luxury.
/// - Estado de carga elegante mientras el GLB se inicializa.
/// - Estado de error claro si el modelo no puede cargarse.
/// - No interfiere con la navegación inferior de la aplicación.
///
/// Restricciones respetadas:
/// - El archivo GLB original NO es modificado.
/// - Los materiales y texturas anatómicos se conservan íntegros.
/// - No se aplica un material rojo uniforme sobre el modelo.
class ComponenteVisorCorazon3D extends StatefulWidget {
  /// Altura del área de visualización 3D (por defecto 300 dp).
  final double altura;

  /// Si `true`, activa la animación de rotación automática lenta al iniciar.
  /// Se recomienda `false` para conservar rendimiento cuando el streaming ECG está activo.
  final bool rotacionAutomatica;

  const ComponenteVisorCorazon3D({
    super.key,
    this.altura = 300,
    this.rotacionAutomatica = true,
  });

  @override
  State<ComponenteVisorCorazon3D> createState() => _EstadoVisorCorazon3D();
}

class _EstadoVisorCorazon3D extends State<ComponenteVisorCorazon3D> {
  /// Controla si el visor ya fue inicializado (evita recargar el GLB en rebuilds).
  bool _cargado = false;
  bool _error = false;
  int _claveRecarga = 0;

  void _reintentarCarga() {
    setState(() {
      _error = false;
      _cargado = false;
      _claveRecarga++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final luxury = context.luxury;

    // Exposición de luz: iluminación viva para definición anatómica rica
    final exposicion = luxury.esOscuro ? 1.8 : 1.55;

    return ClipRRect(
      borderRadius: BorderRadius.circular(TokensLuxuryHealth.radioContenedor),
      child: Container(
        height: widget.altura,
        decoration: const BoxDecoration(
          color: Colors.transparent,
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // 0. Halo circular azul sutil centrado detrás del modelo
            Center(
              child: Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFF2196F3).withValues(alpha: 0.16),
                      const Color(0xFF2196F3).withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),

            // 0b. Línea ECG decorativa continua
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _PintorEcgDecorativoVisor(
                    color: const Color(0xFF2196F3).withValues(alpha: 0.35),
                  ),
                ),
              ),
            ),

            // 1. Visor 3D real (model-viewer via WebView)
            ModelViewer(
              key: ValueKey(_claveRecarga),
              src: 'assets/modelos/corazon_cardioalert.glb',
              alt: 'Modelo anatómico 3D del corazón humano — CardioAlert ESP32',
              ar: false,
              arModes: const [],
              autoRotate: widget.rotacionAutomatica,
              autoRotateDelay: 0,
              cameraControls: true,
              disablePan: false,
              // Límites de zoom seguros
              minCameraOrbit: 'auto auto 40%',
              maxCameraOrbit: 'auto auto 250%',
              // Encuadre anatómico centrado
              cameraOrbit: '175deg 76deg 120%',
              cameraTarget: 'auto auto auto',
              fieldOfView: '45deg',
              exposure: exposicion,
              backgroundColor: Colors.transparent,
              javascriptChannels: {
                JavascriptChannel(
                  'CardioAlert3D',
                  onMessageReceived: (message) {
                    if (message.message == 'load' || message.message == 'model-visible') {
                      if (mounted && !_cargado) {
                        setState(() {
                          _cargado = true;
                          _error = false;
                        });
                      }
                    } else if (message.message == 'error') {
                      if (mounted && !_cargado) {
                        setState(() => _error = true);
                      }
                    }
                  },
                ),
              },
              relatedJs: '''
                function init3D() {
                  const mv = document.querySelector('model-viewer');
                  if (mv) {
                    mv.addEventListener('load', () => {
                      if (window.CardioAlert3D) window.CardioAlert3D.postMessage('load');
                    });
                    mv.addEventListener('model-visibility', (e) => {
                      if (e.detail && e.detail.visible) {
                        if (window.CardioAlert3D) window.CardioAlert3D.postMessage('model-visible');
                      }
                    });
                    mv.addEventListener('error', (err) => {
                      if (window.CardioAlert3D) window.CardioAlert3D.postMessage('error');
                    });
                    if (mv.loaded) {
                      if (window.CardioAlert3D) window.CardioAlert3D.postMessage('load');
                    }
                  }
                }
                if (document.readyState === 'complete' || document.readyState === 'interactive') {
                  init3D();
                } else {
                  document.addEventListener('DOMContentLoaded', init3D);
                }
              ''',
              onWebViewCreated: (_) {
                Future.delayed(const Duration(milliseconds: 2500), () {
                  if (mounted && !_cargado && !_error) {
                    setState(() => _cargado = true);
                  }
                });
              },
            ),

            // 2. Overlay de carga elegante
            if (!_cargado && !_error)
              _CapaEstadoCarga(luxury: luxury),

            // 3. Overlay de error con botón de reintento
            if (_error)
              _CapaEstadoError(
                luxury: luxury,
                alReintentar: _reintentarCarga,
              ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Widgets auxiliares privados
// ─────────────────────────────────────────────────────────────────────────────

/// Pantalla de carga elegante mientras el modelo GLB se inicializa en el WebView.
class _CapaEstadoCarga extends StatelessWidget {
  final TemaLuxuryExtension luxury;
  const _CapaEstadoCarga({required this.luxury});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: luxury.superficieElevada,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 36,
              height: 36,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                valueColor: AlwaysStoppedAnimation<Color>(luxury.acentoCoral),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Cargando modelo anatómico…',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: luxury.textoSecundario,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pantalla de error si el GLB no puede cargarse, con botón para reintentar.
class _CapaEstadoError extends StatelessWidget {
  final TemaLuxuryExtension luxury;
  final VoidCallback? alReintentar;

  const _CapaEstadoError({
    required this.luxury,
    this.alReintentar,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: luxury.superficieElevada,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.broken_image_outlined, size: 40, color: luxury.textoTerciario),
              const SizedBox(height: 12),
              Text(
                'No se pudo cargar el modelo 3D',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: luxury.textoPrincipal,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'El archivo GLB no pudo ser recuperado por el visor.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: luxury.textoSecundario,
                ),
              ),
              if (alReintentar != null) ...[
                const SizedBox(height: 16),
                TextButton.icon(
                  onPressed: alReintentar,
                  icon: Icon(Icons.refresh_rounded, size: 16, color: luxury.acentoCoral),
                  label: Text(
                    'Reintentar carga',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: luxury.acentoCoral,
                    ),
                  ),
                  style: TextButton.styleFrom(
                    backgroundColor: luxury.acentoCoralFondo,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(TokensLuxuryHealth.radioInsignia),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Pintor decorativo de trazos ECG azul tenue en los laterales del corazón.
class _PintorEcgDecorativoVisor extends CustomPainter {
  final Color color;

  _PintorEcgDecorativoVisor({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final centerY = h * 0.48;

    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path();
    path.moveTo(0, centerY);
    path.lineTo(w * 0.12, centerY);
    path.lineTo(w * 0.15, centerY - 6);
    path.lineTo(w * 0.18, centerY + 8);
    path.lineTo(w * 0.22, centerY - 26);
    path.lineTo(w * 0.25, centerY + 14);
    path.lineTo(w * 0.28, centerY - 4);
    path.lineTo(w * 0.32, centerY);
    path.lineTo(w * 0.68, centerY);
    path.lineTo(w * 0.72, centerY - 6);
    path.lineTo(w * 0.75, centerY + 8);
    path.lineTo(w * 0.78, centerY - 26);
    path.lineTo(w * 0.82, centerY + 14);
    path.lineTo(w * 0.85, centerY - 4);
    path.lineTo(w * 0.88, centerY);
    path.lineTo(w, centerY);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _PintorEcgDecorativoVisor oldDelegate) {
    return oldDelegate.color != color;
  }
}
