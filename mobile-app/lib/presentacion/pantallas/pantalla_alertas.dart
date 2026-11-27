import 'package:flutter/material.dart';
import '../../aplicacion/controladores/controlador_interfaz.dart';
import '../../nucleo/tema/tema_luxury_extension.dart';
import '../componentes/componente_aviso_responsabilidad_medica.dart';
import '../componentes/componente_tarjeta_alerta.dart';

/// Pantalla de Alertas Clínicas bajo Luxury Health UI.
class PantallaAlertas extends StatelessWidget {
  final ControladorInterfaz controlador;

  const PantallaAlertas({
    super.key,
    required this.controlador,
  });

  @override
  Widget build(BuildContext context) {
    final luxury = context.luxury;

    return AnimatedBuilder(
      animation: controlador,
      builder: (context, _) {
        final alertas = controlador.alertasHistorico;

        return Scaffold(
          backgroundColor: luxury.fondo,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            title: Text(
              'Historial de Alertas',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
                color: luxury.textoPrincipal,
              ),
            ),
            actions: [
              if (alertas.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 8.0),
                  child: TextButton(
                    onPressed: () => controlador.limpiarAlertas(),
                    style: TextButton.styleFrom(
                      foregroundColor: luxury.textoSecundario,
                    ),
                    child: const Text('Limpiar'),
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

                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 8.0),
                  child: Row(
                    children: [
                      Text(
                        'REGISTRO DE INFERENCIA TINYML',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                          color: luxury.textoTerciario,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${alertas.length} Eventos Detectados',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: luxury.textoSecundario,
                        ),
                      ),
                    ],
                  ),
                ),

                if (alertas.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32.0, vertical: 64.0),
                    child: Center(
                      child: Column(
                        children: [
                          Icon(
                            Icons.check_circle_outline,
                            size: 48,
                            color: TokensLuxuryHealth.estadoNormal.withValues(alpha: 0.6),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No hay eventos registrados',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: luxury.textoPrincipal,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Las sospechas de arritmia clasificadas por el modelo TinyML aparecerán aquí para confirmación del profesional.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: luxury.textoSecundario,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ...alertas.map(
                    (alerta) => ComponenteTarjetaAlerta(
                      alerta: alerta,
                      alConfirmar: () => controlador.confirmarAlerta(alerta.eventId),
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
