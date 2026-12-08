import 'package:flutter/material.dart';
import '../controladores/controlador_interfaz.dart';
import '../controladores/controlador_tema.dart';
import '../../presentacion/componentes/componente_barra_navegacion_material3.dart';
import '../../presentacion/pantallas/pantalla_inicio.dart';
import '../../presentacion/pantallas/pantalla_monitor_ecg.dart';
import '../../presentacion/pantallas/pantalla_registros.dart';
import '../../presentacion/pantallas/pantalla_ajustes.dart';

/// Andamiaje de navegación principal con Android Material Design 3.
/// 4 destinos oficiales (Estilo Movesense):
/// 0: Inicio (Dashboard principal con corazón 3D y acceso a BLE)
/// 1: Monitor (Trazado ECG continuo y controles de adquisición)
/// 2: Registros (Historial, filtros y detalle con exportación CSV)
/// 3: Ajustes (Configuraciones de la app y del sistema)
typedef MainNavigationScaffold = AndamiajeNavegacionPrincipal;

class AndamiajeNavegacionPrincipal extends StatefulWidget {
  final ControladorInterfaz controlador;
  final ControladorTema controladorTema;

  const AndamiajeNavegacionPrincipal({
    super.key,
    required this.controlador,
    required this.controladorTema,
  });

  factory AndamiajeNavegacionPrincipal.conControladores({
    Key? key,
    ControladorInterfaz? controlador,
    ControladorTema? controladorTema,
    ControladorInterfaz? appController,
    ControladorTema? themeController,
  }) {
    return AndamiajeNavegacionPrincipal(
      key: key,
      controlador: controlador ?? appController!,
      controladorTema: controladorTema ?? themeController!,
    );
  }

  @override
  State<AndamiajeNavegacionPrincipal> createState() =>
      _AndamiajeNavegacionPrincipalState();
}

class _AndamiajeNavegacionPrincipalState
    extends State<AndamiajeNavegacionPrincipal> {
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controlador,
      builder: (context, _) {
        final indiceActual = widget.controlador.indicePestana;

        final pantallas = [
          PantallaInicio(controlador: widget.controlador),
          PantallaMonitorEcg(controlador: widget.controlador),
          PantallaRegistros(controlador: widget.controlador),
          PantallaAjustes(controlador: widget.controlador),
        ];

        return Scaffold(
          backgroundColor: Colors.white,
          body: IndexedStack(
            index: indiceActual.clamp(0, pantallas.length - 1),
            children: pantallas,
          ),
          bottomNavigationBar: BarraNavegacionMaterial3(
            indiceSeleccionado: indiceActual,
            alSeleccionar: (posicionBarra) {
              widget.controlador.seleccionarPestana(posicionBarra);
            },
          ),
        );
      },
    );
  }
}
