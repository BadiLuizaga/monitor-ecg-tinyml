import 'package:flutter/material.dart';

/// Barra de navegación nativa Android Material Design 3 (Material You) para CardioAlert ESP32.
/// Diseño Movesense minimalista:
/// 4 destinos oficiales fijos:
/// 0: Inicio (Icono home / home_outlined)
/// 1: Monitor (Icono monitor_heart / monitor_heart_outlined)
/// 2: Registros (Icono folder / folder_outlined)
/// 3: Ajustes (Icono settings / settings_outlined)
class BarraNavegacionMaterial3 extends StatelessWidget {
  final int indiceSeleccionado;
  final ValueChanged<int> alSeleccionar;

  const BarraNavegacionMaterial3({
    super.key,
    required this.indiceSeleccionado,
    required this.alSeleccionar,
  });

  static const Color fondoBarra = Colors.white;
  static const Color azulIntenso = Color(0xFF1565C0);
  static const Color azulContenedor = Color(0xFFE3F2FD);
  static const Color textoSecundario = Color(0xFF64748B);
  static const Color bordeSuperior = Color(0xFFE2E8F0);

  @override
  Widget build(BuildContext context) {
    final indiceSeguro = indiceSeleccionado.clamp(0, 3);

    return Container(
      decoration: const BoxDecoration(
        color: fondoBarra,
        border: Border(
          top: BorderSide(color: bordeSuperior, width: 1.0),
        ),
      ),
      child: NavigationBarTheme(
        data: NavigationBarThemeData(
          backgroundColor: fondoBarra,
          indicatorColor: azulContenedor,
          elevation: 0,
          height: 68,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          labelTextStyle: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: azulIntenso,
                letterSpacing: 0.1,
              );
            }
            return const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: textoSecundario,
              letterSpacing: 0.1,
            );
          }),
          iconTheme: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return const IconThemeData(color: azulIntenso, size: 24);
            }
            return const IconThemeData(color: textoSecundario, size: 24);
          }),
        ),
        child: NavigationBar(
          selectedIndex: indiceSeguro,
          onDestinationSelected: alSeleccionar,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Inicio',
              tooltip: 'Pantalla principal',
            ),
            NavigationDestination(
              icon: Icon(Icons.monitor_heart_outlined),
              selectedIcon: Icon(Icons.monitor_heart_rounded),
              label: 'Monitor',
              tooltip: 'Monitor ECG',
            ),
            NavigationDestination(
              icon: Icon(Icons.folder_outlined),
              selectedIcon: Icon(Icons.folder_rounded),
              label: 'Registros',
              tooltip: 'Historial de registros',
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings_rounded),
              label: 'Ajustes',
              tooltip: 'Configuración de la app',
            ),
          ],
        ),
      ),
    );
  }
}
