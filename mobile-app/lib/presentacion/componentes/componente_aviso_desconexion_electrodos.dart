import 'package:flutter/material.dart';
import '../../nucleo/tema/tema_luxury_extension.dart';

/// Banner sobrio y de alta gama para advertencia de electrodo desconectado (`lead_off`).
/// Alias de clase para compatibilidad con tests y código base
typedef LeadOffWarningBanner = ComponenteAvisoDesconexionElectrodos;

class ComponenteAvisoDesconexionElectrodos extends StatelessWidget {
  final bool activo;

  const ComponenteAvisoDesconexionElectrodos({
    super.key,
    required this.activo,
  });

  @override
  Widget build(BuildContext context) {
    if (!activo) return const SizedBox.shrink();

    final luxury = context.luxury;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: luxury.superficie,
        borderRadius: BorderRadius.circular(TokensLuxuryHealth.radioTarjeta),
        border: Border.all(color: TokensLuxuryHealth.estadoAdvertencia.withValues(alpha: 0.6), width: 1.2),
        boxShadow: luxury.sombraSuave,
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: TokensLuxuryHealth.estadoAdvertencia.withValues(alpha: 0.12),
            ),
            child: const Icon(
              Icons.warning_amber_rounded,
              size: 20,
              color: TokensLuxuryHealth.estadoAdvertencia,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ELECTRODOS DESCONECTADOS (LEAD_OFF)',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: luxury.textoPrincipal,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Señal comprometida. Verifique la fijación de los electrodos en el sujeto.',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: luxury.textoSecundario,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
