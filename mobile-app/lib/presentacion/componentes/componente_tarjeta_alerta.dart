import 'package:flutter/material.dart';
import '../../dominio/entidades/evento_alerta.dart';
import '../../nucleo/tema/tema_luxury_extension.dart';
import 'contenedor_tarjeta_luxury.dart';

/// Tarjeta elegante de evento de alerta clínica no modal con acentos discretos.
class ComponenteTarjetaAlerta extends StatelessWidget {
  final AlertEvent alerta;
  final VoidCallback? alConfirmar;

  const ComponenteTarjetaAlerta({
    super.key,
    required this.alerta,
    this.alConfirmar,
  });

  @override
  Widget build(BuildContext context) {
    final luxury = context.luxury;

    final severidad = alerta.beatClass == 'V' ? 'critical' : 'warning';
    Color colorSeveridad;
    switch (severidad) {
      case 'critical':
        colorSeveridad = TokensLuxuryHealth.estadoCritico;
        break;
      case 'warning':
      default:
        colorSeveridad = TokensLuxuryHealth.estadoAdvertencia;
    }

    return ContenedorTarjetaLuxury(
      margin: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
      padding: const EdgeInsets.all(18.0),
      destacada: alerta.beatClass == 'V',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: colorSeveridad,
                  boxShadow: [
                    BoxShadow(
                      color: colorSeveridad.withValues(alpha: 0.4),
                      blurRadius: 6,
                      spreadRadius: 1,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                alerta.event.toUpperCase(),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: colorSeveridad,
                ),
              ),
              const Spacer(),
              Text(
                'ID: ${alerta.eventId}',
                style: TextStyle(
                  fontSize: 11,
                  fontFamily: 'monospace',
                  color: luxury.textoTerciario,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            alerta.isArrhythmiaSuspected
                ? 'Sospecha de Arritmia Ventricular (Clase ${alerta.beatClass}, Confianza: ${(alerta.confidence * 100).toInt()}%)'
                : 'Evento de electrodo desconectado (Lead-Off detectado)',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: luxury.textoPrincipal,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 10,
            children: [
              Text(
                'Muestra: #${alerta.sampleIndex}',
                style: TextStyle(
                  fontSize: 12,
                  color: luxury.textoSecundario,
                ),
              ),
              if (alConfirmar != null)
                TextButton(
                  onPressed: alConfirmar,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    backgroundColor: luxury.acentoCoralFondo,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(TokensLuxuryHealth.radioInsignia),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_rounded, size: 16, color: luxury.acentoCoral),
                      const SizedBox(width: 6),
                      Text(
                        'Confirmar localmente (ack_alert demo)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: luxury.acentoCoral,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
