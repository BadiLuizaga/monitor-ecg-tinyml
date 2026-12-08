import 'package:flutter/material.dart';

/// Barra de navegación flotante Luxury Dock.
///
/// Características visuales premium:
/// - Forma de cápsula horizontal completamente redondeada.
/// - Fondo negro o gris carbón muy oscuro (`Color(0xFF14171C)` / `Color(0xFF0D0F12)`).
/// - Cuatro iconos distribuidos uniformemente:
///   1. Inicio (`Icons.home_outlined` / `Icons.home_rounded`)
///   2. Monitor (`Icons.monitor_heart_outlined` / `Icons.monitor_heart_rounded`)
///   3. Historial (`Icons.calendar_month_outlined` / `Icons.calendar_month_rounded`)
///   4. Ajustes (`Icons.settings_outlined` / `Icons.settings_rounded`)
/// - Estado seleccionado: Círculo blanco (`#FFFFFF`) con icono oscuro en su interior.
/// - Estado no seleccionado: Icono gris suave (`#8E95A3`), sin etiquetas de texto.
/// - Transiciones suaves mediante [AnimatedContainer].
/// - Área táctil cómoda (48x48 mínimo por pestaña) con respuesta háptica y visual sutil.
class BarraNavegacionFlotanteLuxury extends StatelessWidget {
  final int indiceSeleccionado;
  final ValueChanged<int> alSeleccionar;

  const BarraNavegacionFlotanteLuxury({
    super.key,
    required this.indiceSeleccionado,
    required this.alSeleccionar,
  });

  static const List<_DestinoNavegacion> _destinos = [
    _DestinoNavegacion(
      iconoActivo: Icons.home_rounded,
      iconoInactivo: Icons.home_outlined,
      etiquetaAccesibilidad: 'Inicio',
    ),
    _DestinoNavegacion(
      iconoActivo: Icons.monitor_heart_rounded,
      iconoInactivo: Icons.monitor_heart_outlined,
      etiquetaAccesibilidad: 'Monitor',
    ),
    _DestinoNavegacion(
      iconoActivo: Icons.calendar_month_rounded,
      iconoInactivo: Icons.calendar_month_outlined,
      etiquetaAccesibilidad: 'Historial',
    ),
    _DestinoNavegacion(
      iconoActivo: Icons.settings_rounded,
      iconoInactivo: Icons.settings_outlined,
      etiquetaAccesibilidad: 'Ajustes',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF121418), // Gris carbón muy oscuro de lujo
        borderRadius: BorderRadius.circular(32),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.08),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 24,
            spreadRadius: 2,
            offset: const Offset(0, 10),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: List.generate(_destinos.length, (indice) {
          final seleccionado = indice == indiceSeleccionado;
          final destino = _destinos[indice];

          return _ElementoBotonDock(
            destino: destino,
            seleccionado: seleccionado,
            alPresionar: () => alSeleccionar(indice),
          );
        }),
      ),
    );
  }
}

class _DestinoNavegacion {
  final IconData iconoActivo;
  final IconData iconoInactivo;
  final String etiquetaAccesibilidad;

  const _DestinoNavegacion({
    required this.iconoActivo,
    required this.iconoInactivo,
    required this.etiquetaAccesibilidad,
  });
}

class _ElementoBotonDock extends StatelessWidget {
  final _DestinoNavegacion destino;
  final bool seleccionado;
  final VoidCallback alPresionar;

  const _ElementoBotonDock({
    required this.destino,
    required this.seleccionado,
    required this.alPresionar,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: destino.etiquetaAccesibilidad,
      selected: seleccionado,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: alPresionar,
        child: Container(
          width: 58,
          height: 48,
          alignment: Alignment.center,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            width: seleccionado ? 44 : 38,
            height: seleccionado ? 44 : 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: seleccionado ? Colors.white : Colors.transparent,
              boxShadow: seleccionado
                  ? [
                      BoxShadow(
                        color: Colors.white.withValues(alpha: 0.25),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: Icon(
              seleccionado ? destino.iconoActivo : destino.iconoInactivo,
              size: seleccionado ? 22 : 23,
              color: seleccionado
                  ? const Color(0xFF121418) // Icono oscuro dentro de círculo blanco
                  : const Color(0xFF9EA3AE), // Icono gris claro inactivo
            ),
          ),
        ),
      ),
    );
  }
}
