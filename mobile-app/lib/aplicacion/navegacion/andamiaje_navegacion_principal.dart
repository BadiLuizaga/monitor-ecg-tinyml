import 'package:flutter/material.dart';
import '../controladores/controlador_interfaz.dart';
import '../controladores/controlador_tema.dart';
import '../../nucleo/tema/tema_luxury_extension.dart';
import '../../presentacion/componentes/componente_barra_navegacion_ios_premium.dart';
import '../../presentacion/pantallas/pantalla_alertas.dart';
import '../../presentacion/pantallas/pantalla_dispositivos.dart';
import '../../presentacion/pantallas/pantalla_inicio.dart';
import '../../presentacion/pantallas/pantalla_monitor_ecg.dart';
import '../../presentacion/pantallas/pantalla_ajustes.dart';

/// Andamiaje de navegación principal con barra inferior iOS Premium.
///
/// Distribución exacta solicitada:
/// 0. Inicio: cuadrícula (Panel principal con corazón 3D)
/// 1. Métricas: gráfico (Monitor ECG y telemetría de amplitud/intervalos)
/// 2. Botón central: corazón blanco en círculo azul (#477BFA) -> Acceso directo a Monitor ECG
/// 3. Historial: calendario (Registro de eventos y alertas TinyML)
/// 4. Perfil: usuario (Ajustes, configuración de tema y detalles de hardware)
///
/// Los dispositivos BLE permanecen accesibles desde el chip de estado de conexión
/// en las cabeceras de Inicio y Monitor, o con navegación dedicada.
typedef MainNavigationScaffold = AndamiajeNavegacionPrincipal;

class AndamiajeNavegacionPrincipal extends StatefulWidget {
  final ControladorInterfaz controlador;
  final ControladorTema controladorTema;

  const AndamiajeNavegacionPrincipal({
    super.key,
    required this.controlador,
    required this.controladorTema,
  });

  // Constructor de compatibilidad para código y tests existentes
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
    final luxury = context.luxury;

    return AnimatedBuilder(
      animation: widget.controlador,
      builder: (context, _) {
        final indiceActual = widget.controlador.indicePestana;

        // Lista de pantallas del sistema CardioAlert
        // 0: Inicio
        // 1: Métricas / Monitor ECG
        // 2: Historial (Alertas TinyML)
        // 3: Perfil (Ajustes)
        // 4: Dispositivos BLE (Accesible desde el chip superior)
        final pantallas = [
          PantallaInicio(controlador: widget.controlador),
          PantallaMonitorEcg(controlador: widget.controlador),
          PantallaAlertas(controlador: widget.controlador),
          PantallaAjustes(
            controlador: widget.controlador,
            controladorTema: widget.controladorTema,
          ),
          PantallaDispositivos(controlador: widget.controlador),
        ];

        // Mapeo entre el controlador y la navegación:
        // Controlador 0 -> Pantalla 0 (Inicio), Barra 0
        // Controlador 1 -> Pantalla 1 (Monitor ECG / Métricas), Barra 2 (Corazón central)
        // Controlador 2 -> Pantalla 2 (Historial / Alertas), Barra 3
        // Controlador 3 -> Pantalla 3 (Perfil / Ajustes), Barra 4
        // Controlador 4 -> Pantalla 4 (Dispositivos BLE desde chip de conexión), Barra -1
        int indicePantalla;
        int indiceBarraActivo;

        switch (indiceActual) {
          case 0:
            indicePantalla = 0;
            indiceBarraActivo = 0;
            break;
          case 1:
            indicePantalla = 1;
            indiceBarraActivo = 2;
            break;
          case 2:
            indicePantalla = 2;
            indiceBarraActivo = 3;
            break;
          case 3:
            indicePantalla = 3;
            indiceBarraActivo = 4;
            break;
          case 4:
            indicePantalla = 4;
            indiceBarraActivo = -1;
            break;
          default:
            indicePantalla = 0;
            indiceBarraActivo = 0;
            break;
        }

        return Scaffold(
          backgroundColor: luxury.fondo,
          extendBody: true,
          body: IndexedStack(
            index: indicePantalla.clamp(0, pantallas.length - 1),
            children: pantallas,
          ),
          bottomNavigationBar: SafeArea(
            top: false,
            minimum: const EdgeInsets.only(bottom: 12),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: BarraNavegacionIosPremium(
                indiceSeleccionado: indiceBarraActivo,
                alSeleccionar: (posicionBarra) {
                  // Mapear selección de la barra (0..4) al índice del controlador:
                  // 0 -> Inicio (0)
                  // 1 -> Métricas (1)
                  // 2 -> Corazón central (Monitor ECG -> 1)
                  // 3 -> Historial (2)
                  // 4 -> Perfil (3)
                  switch (posicionBarra) {
                    case 0:
                      widget.controlador.seleccionarPestana(0);
                      break;
                    case 1:
                    case 2:
                      widget.controlador.seleccionarPestana(1);
                      break;
                    case 3:
                      widget.controlador.seleccionarPestana(2);
                      break;
                    case 4:
                      widget.controlador.seleccionarPestana(3);
                      break;
                  }
                },
              ),
            ),
          ),
        );
      },
    );
  }
}
