import 'package:flutter/material.dart';
import '../../aplicacion/controladores/controlador_interfaz.dart';
import '../../aplicacion/controladores/controlador_tema.dart';
import '../../nucleo/tema/tema_luxury_extension.dart';
import '../componentes/componente_aviso_responsabilidad_medica.dart';
import '../componentes/contenedor_tarjeta_luxury.dart';
import 'pantalla_informacion_dispositivo.dart';

/// Pantalla de Ajustes y Conmutación de Tema en Luxury Health UI.
class PantallaAjustes extends StatelessWidget {
  final ControladorInterfaz controlador;
  final ControladorTema controladorTema;

  const PantallaAjustes({
    super.key,
    required this.controlador,
    required this.controladorTema,
  });

  @override
  Widget build(BuildContext context) {
    final luxury = context.luxury;

    return AnimatedBuilder(
      animation: Listenable.merge([controlador, controladorTema]),
      builder: (context, _) {
        final esOscuro = controladorTema.esModoOscuro;

        return Scaffold(
          backgroundColor: luxury.fondo,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            title: Text(
              'Ajustes y Configuración',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
                color: luxury.textoPrincipal,
              ),
            ),
          ),
          body: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 96),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ComponenteAvisoResponsabilidadMedica(),

                // Selector de Temas Luxury
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 8.0),
                  child: Text(
                    'Tema de la Aplicación',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                      color: luxury.textoTerciario,
                    ),
                  ),
                ),

                ContenedorTarjetaLuxury(
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Icon(
                            esOscuro ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
                            color: luxury.acentoCoral,
                            size: 24,
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  esOscuro ? 'OBSIDIAN LUXURY' : 'PEARL LUXURY',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: luxury.textoPrincipal,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  esOscuro
                                      ? 'Fondo grafito y superficies oscuras de alta gama'
                                      : 'Fondo marfil y superficies blancas pulidas',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: luxury.textoSecundario,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: esOscuro,
                            activeThumbColor: luxury.acentoCoral,
                            onChanged: (_) => controladorTema.alternarTema(),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 8.0),
                  child: Text(
                    'DISPOSITIVO Y HARDWARE',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                      color: luxury.textoTerciario,
                    ),
                  ),
                ),

                ContenedorTarjetaLuxury(
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => PantallaInformacionDispositivo(controlador: controlador),
                      ),
                    );
                  },
                  child: Row(
                    children: [
                      Icon(Icons.info_outline, color: luxury.acentoCoral, size: 22),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Text(
                          'Detalles de Telemetría ESP32',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: luxury.textoPrincipal,
                          ),
                        ),
                      ),
                      Icon(Icons.chevron_right, color: luxury.textoTerciario, size: 20),
                    ],
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 8.0),
                  child: Text(
                    'ACERCA DE CARDIOALERT',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                      color: luxury.textoTerciario,
                    ),
                  ),
                ),

                ContenedorTarjetaLuxury(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'CardioAlert ESP32 (Versión 0.1.0-dev)',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: luxury.textoPrincipal,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Sistema de monitorización electrocardiográfica experimental con procesamiento TinyML en el borde. Arquitectura Clean Code con soporte para Pearl y Obsidian Luxury UI.',
                        style: TextStyle(
                          fontSize: 12,
                          color: luxury.textoSecundario,
                          height: 1.4,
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
