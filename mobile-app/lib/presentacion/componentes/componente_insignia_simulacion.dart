import 'package:flutter/material.dart';
import '../../nucleo/tema/tema_luxury_extension.dart';

/// Insignia minimalista que identifica permanentemente datos de prueba o sintéticos.
/// Alias de clase para compatibilidad con tests y código base
typedef SimulationBadge = ComponenteInsigniaSimulacion;

class ComponenteInsigniaSimulacion extends StatelessWidget {
  final String etiqueta;

  const ComponenteInsigniaSimulacion({
    super.key,
    this.etiqueta = 'DATOS SIMULADOS / DEMO',
  });

  @override
  Widget build(BuildContext context) {
    final luxury = context.luxury;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: luxury.superficieElevada,
        borderRadius: BorderRadius.circular(TokensLuxuryHealth.radioInsignia),
        border: Border.all(color: luxury.borde, width: 1.0),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.science_outlined,
            size: 12,
            color: luxury.acentoCoral,
          ),
          const SizedBox(width: 5),
          Text(
            etiqueta.toUpperCase(),
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: luxury.textoSecundario,
              letterSpacing: 0.8,
            ),
          ),
        ],
      ),
    );
  }
}
