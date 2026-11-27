import 'package:flutter/material.dart';
import '../../aplicacion/controladores/controlador_interfaz.dart';
import '../../nucleo/tema/tema_luxury_extension.dart';
import '../componentes/componente_aviso_desconexion_electrodos.dart';
import '../componentes/componente_aviso_responsabilidad_medica.dart';
import '../componentes/componente_chip_estado_conexion.dart';
import '../componentes/componente_insignia_simulacion.dart';
import '../componentes/componente_lienzo_trazado_ecg.dart';
import '../componentes/contenedor_tarjeta_luxury.dart';

/// Pantalla de Monitorización ECG en vivo bajo Luxury Health UI.
class PantallaMonitorEcg extends StatelessWidget {
  final ControladorInterfaz controlador;

  const PantallaMonitorEcg({
    super.key,
    required this.controlador,
  });

  @override
  Widget build(BuildContext context) {
    final luxury = context.luxury;

    return AnimatedBuilder(
      animation: controlador,
      builder: (context, _) {
        final estaConectado = controlador.conectado;
        final estaStreaming = controlador.streamingActivo;
        final tieneLeadOff = controlador.electrodoDesconectado;
        final muestras = controlador.muestrasEcgMv;

        return Scaffold(
          backgroundColor: luxury.fondo,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            title: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                'Monitor ECG en Tiempo Real',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                  color: luxury.textoPrincipal,
                ),
              ),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 16.0),
                child: ComponenteChipEstadoConexion(
                  conectado: estaConectado,
                  nombreDispositivo: controlador.dispositivoSeleccionado?.nombre,
                  alPresionar: () => controlador.seleccionarPestana(4),
                ),
              ),
            ],
          ),
          body: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 96),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ComponenteAvisoResponsabilidadMedica(),
                if (tieneLeadOff)
                  const ComponenteAvisoDesconexionElectrodos(activo: true),

                // Cabecera de estado técnico
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: estaStreaming
                              ? TokensLuxuryHealth.estadoNormal.withValues(alpha: 0.12)
                              : luxury.superficieElevada,
                          borderRadius: BorderRadius.circular(TokensLuxuryHealth.radioInsignia),
                          border: Border.all(
                            color: estaStreaming
                                ? TokensLuxuryHealth.estadoNormal.withValues(alpha: 0.5)
                                : luxury.borde,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: estaStreaming
                                    ? TokensLuxuryHealth.estadoNormal
                                    : luxury.textoTerciario,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              estaStreaming ? 'STREAMING ACTIVO (360 Hz)' : 'EN PAUSA',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.5,
                                color: estaStreaming
                                    ? TokensLuxuryHealth.estadoNormal
                                    : luxury.textoSecundario,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      if (controlador.esSimulado)
                        const ComponenteInsigniaSimulacion(etiqueta: 'DATOS SIMULADOS / DEMO'),
                    ],
                  ),
                ),

                const SizedBox(height: 6),

                // 2. PANEL DE BOTONES DE CONTROL DE FLUJO BLE (start_stream / stop_stream)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            if (estaStreaming) {
                              controlador.detenerStreaming();
                            } else {
                              if (!estaConectado) {
                                controlador.connectDemoDevice();
                              } else {
                                controlador.iniciarStreaming();
                              }
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            decoration: BoxDecoration(
                              color: estaStreaming
                                  ? luxury.superficieElevada
                                  : luxury.acentoCoral,
                              borderRadius: BorderRadius.circular(TokensLuxuryHealth.radioBoton),
                              border: Border.all(
                                color: estaStreaming ? luxury.borde : luxury.acentoCoral,
                              ),
                              boxShadow: !estaStreaming
                                  ? [
                                      BoxShadow(
                                        color: luxury.acentoCoral.withValues(alpha: 0.3),
                                        blurRadius: 14,
                                        offset: const Offset(0, 4),
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  estaStreaming ? Icons.stop_rounded : Icons.play_arrow_rounded,
                                  color: estaStreaming ? luxury.textoPrincipal : Colors.white,
                                  size: 22,
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    estaStreaming ? 'Pausar trazado (Demostración local)' : 'Iniciar flujo (Demostración local)',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.5,
                                      color: estaStreaming ? luxury.textoPrincipal : Colors.white,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      // Conmutador de simulación de lead-off
                      IconButton(
                        tooltip: 'Simular evento local LEAD_OFF (Demostración)',
                        onPressed: () => controlador.toggleLeadOffDemo(),
                        style: IconButton.styleFrom(
                          backgroundColor: luxury.superficie,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(TokensLuxuryHealth.radioBoton),
                            side: BorderSide(
                              color: tieneLeadOff
                                  ? TokensLuxuryHealth.estadoAdvertencia
                                  : luxury.borde,
                            ),
                          ),
                          padding: const EdgeInsets.all(14),
                        ),
                        icon: Icon(
                          tieneLeadOff ? Icons.link_off : Icons.link,
                          color: tieneLeadOff
                              ? TokensLuxuryHealth.estadoAdvertencia
                              : luxury.textoSecundario,
                          size: 22,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 10),

                // 1. LIENZO ECG TÉCNICO AMPLIADO (PROTAGONISTA DEL MONITOR)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: ComponenteLienzoTrazadoEcg(
                    muestrasMv: muestras,
                    isLeadOff: tieneLeadOff,
                    altura: 200,
                    mostrarCuadricula: true,
                  ),
                ),

                const SizedBox(height: 16),

                // 3. TELEMETRÍA DE LA SEÑAL EN MOSAICO
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Row(
                    children: [
                      Expanded(
                        child: ContenedorTarjetaLuxury(
                          margin: EdgeInsets.zero,
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'AMPLITUD (ADC)',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.8,
                                  color: luxury.textoTerciario,
                                ),
                              ),
                              const SizedBox(height: 4),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  estaConectado ? '1.24 rel.' : '--',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: luxury.textoPrincipal,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'No calibrada',
                                style: TextStyle(
                                  fontSize: 9,
                                  color: luxury.textoTerciario,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ContenedorTarjetaLuxury(
                          margin: EdgeInsets.zero,
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'INTERVALO R-R',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.8,
                                  color: luxury.textoTerciario,
                                ),
                              ),
                              const SizedBox(height: 4),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  estaConectado ? '~832 ms' : '--',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: luxury.textoPrincipal,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Estimado',
                                style: TextStyle(
                                  fontSize: 9,
                                  color: luxury.textoTerciario,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ContenedorTarjetaLuxury(
                          margin: EdgeInsets.zero,
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'PAQUETES/SEG',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.8,
                                  color: luxury.textoTerciario,
                                ),
                              ),
                              const SizedBox(height: 4),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  estaStreaming ? '12.0 pkt/s' : '0.0',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: luxury.textoPrincipal,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'BLE v1',
                                style: TextStyle(
                                  fontSize: 9,
                                  color: luxury.textoTerciario,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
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
