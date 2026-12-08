import 'package:flutter/material.dart';
import '../../nucleo/tema/tema_luxury_extension.dart';

/// Barra de navegación inferior fiel a la imagen de referencia:
/// Fondo negro azulado oscuro con borde sutil, superficie azul grafito.
/// 5 pestañas:
/// 1. Inicio (casa)
/// 2. Monitor (ECG con onda)
/// 3. Dispositivos (Bluetooth en círculo azul prominente)
/// 4. Historial (calendario)
/// 5. Ajustes (engranaje)
class BarraNavegacionIosPremium extends StatelessWidget {
  /// Índice actualmente activo (0: Inicio, 1: Monitor, 2: Dispositivos, 3: Historial, 4: Ajustes).
  final int indiceSeleccionado;
  final ValueChanged<int> alSeleccionar;

  const BarraNavegacionIosPremium({
    super.key,
    required this.indiceSeleccionado,
    required this.alSeleccionar,
  });

  static const Color azulElectrico = Color(0xFF2563EB);
  static const Color azulCian = Color(0xFF00D2FF);

  @override
  Widget build(BuildContext context) {
    final luxury = context.luxury;
    final esOscuro = luxury.esOscuro;

    final colorFondo = esOscuro ? const Color(0xFF131A29) : Colors.white;
    final colorBorde = esOscuro ? const Color(0xFF232E44) : const Color(0xFFE2E8F0);
    final colorInactivo = esOscuro ? const Color(0xFF8E9BAE) : const Color(0xFF94A3B8);

    return Container(
      height: 68,
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: colorFondo,
        borderRadius: BorderRadius.circular(34),
        border: Border.all(color: colorBorde, width: 1.0),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: esOscuro ? 0.40 : 0.08),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          // 1. Inicio (casa)
          _ElementoPestana(
            icono: Icons.home_rounded,
            etiqueta: 'Inicio',
            seleccionado: indiceSeleccionado == 0,
            colorInactivo: colorInactivo,
            colorActivo: azulCian,
            esOscuro: esOscuro,
            alPresionar: () => alSeleccionar(0),
          ),

          // 2. Monitor (ECG con onda)
          _ElementoPestana(
            icono: Icons.show_chart_rounded,
            etiqueta: 'Monitor',
            seleccionado: indiceSeleccionado == 1,
            colorInactivo: colorInactivo,
            colorActivo: azulCian,
            esOscuro: esOscuro,
            alPresionar: () => alSeleccionar(1),
          ),

          // 3. Botón Central Dispositivos BLE (Bluetooth en círculo azul)
          _BotonCentralBluetooth(
            seleccionado: indiceSeleccionado == 2,
            alPresionar: () => alSeleccionar(2),
          ),

          // 4. Historial (calendario)
          _ElementoPestana(
            icono: Icons.calendar_today_outlined,
            etiqueta: 'Historial',
            seleccionado: indiceSeleccionado == 3,
            colorInactivo: colorInactivo,
            colorActivo: azulCian,
            esOscuro: esOscuro,
            alPresionar: () => alSeleccionar(3),
          ),

          // 5. Ajustes (engranaje)
          _ElementoPestana(
            icono: Icons.settings_outlined,
            etiqueta: 'Ajustes',
            seleccionado: indiceSeleccionado == 4,
            colorInactivo: colorInactivo,
            colorActivo: azulCian,
            esOscuro: esOscuro,
            alPresionar: () => alSeleccionar(4),
          ),
        ],
      ),
    );
  }
}

class _BotonCentralBluetooth extends StatelessWidget {
  final bool seleccionado;
  final VoidCallback alPresionar;

  const _BotonCentralBluetooth({
    required this.seleccionado,
    required this.alPresionar,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: alPresionar,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: 50,
        height: 50,
        decoration: BoxDecoration(
          color: const Color(0xFF2563EB),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF2563EB).withValues(alpha: seleccionado ? 0.6 : 0.35),
              blurRadius: seleccionado ? 12 : 8,
              offset: const Offset(0, 3),
            ),
          ],
          border: seleccionado ? Border.all(color: const Color(0xFF00D2FF), width: 1.5) : null,
        ),
        child: const Icon(
          Icons.bluetooth_rounded,
          color: Colors.white,
          size: 26,
        ),
      ),
    );
  }
}

/// Elemento estándar con icono pequeño y etiqueta pequeña inferior.
class _ElementoPestana extends StatelessWidget {
  final IconData icono;
  final String etiqueta;
  final bool seleccionado;
  final Color colorInactivo;
  final Color colorActivo;
  final bool esOscuro;
  final VoidCallback alPresionar;

  const _ElementoPestana({
    required this.icono,
    required this.etiqueta,
    required this.seleccionado,
    required this.colorInactivo,
    required this.colorActivo,
    required this.esOscuro,
    required this.alPresionar,
  });

  @override
  Widget build(BuildContext context) {
    final color = seleccionado ? colorActivo : colorInactivo;

    return Expanded(
      child: Semantics(
        label: etiqueta,
        selected: seleccionado,
        button: true,
        child: InkWell(
          onTap: alPresionar,
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              padding: EdgeInsets.symmetric(
                horizontal: seleccionado ? 12 : 6,
                vertical: 4,
              ),
              decoration: BoxDecoration(
                color: seleccionado
                    ? (esOscuro
                        ? colorActivo.withValues(alpha: 0.18)
                        : const Color(0xFFEAF1FF))
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icono,
                    size: 21,
                    color: color,
                  ),
                  const SizedBox(height: 2),
                  ExcludeSemantics(
                    child: Text(
                      etiqueta,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: seleccionado ? FontWeight.w700 : FontWeight.w500,
                        color: color,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
