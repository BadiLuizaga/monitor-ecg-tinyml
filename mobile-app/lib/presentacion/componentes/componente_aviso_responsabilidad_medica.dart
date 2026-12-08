import 'package:flutter/material.dart';
import '../../nucleo/tema/tema_luxury_extension.dart';

/// Banner normativo de aviso médico de responsabilidad (no diagnóstico).
///
/// Refinado como un indicador discreto y elegante en cápsula:
/// "Prototipo experimental · No diagnóstico médico"
/// Al presionarlo, despliega un diálogo con la explicación regulatoria completa.
///
/// Alias de clase para compatibilidad con tests y código base:
typedef MedicalDisclaimerBanner = ComponenteAvisoResponsabilidadMedica;

class ComponenteAvisoResponsabilidadMedica extends StatelessWidget {
  const ComponenteAvisoResponsabilidadMedica({super.key});

  void _mostrarDetalle(BuildContext context) {
    final luxury = context.luxury;

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: luxury.superficie,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: luxury.borde, width: 1.0),
        ),
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: luxury.acentoCoralFondo,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.health_and_safety_outlined,
                size: 20,
                color: luxury.acentoCoral,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Aviso de Responsabilidad',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: luxury.textoPrincipal,
                  letterSpacing: -0.3,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'PROTOTIPO EXPERIMENTAL',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                color: luxury.acentoCoral,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Este sistema es un prototipo académico de investigación y desarrollo. NO constituye un dispositivo médico certificado ni debe utilizarse para diagnóstico clínico o toma de decisiones terapéuticas.',
              style: TextStyle(
                fontSize: 13,
                height: 1.45,
                color: luxury.textoSecundario,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Los algoritmos de inferencia TinyML, ritmos cardíacos estimados y clasificaciones de trazado ECG tienen fines exclusivamente experimentales y de demostración técnica.',
              style: TextStyle(
                fontSize: 12,
                height: 1.4,
                color: luxury.textoTerciario,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            style: TextButton.styleFrom(
              foregroundColor: luxury.acentoCoral,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            ),
            child: const Text('Entendido', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final luxury = context.luxury;
    final esOscuro = luxury.esOscuro;

    final colorFondo = esOscuro ? const Color(0xFF1E2638) : const Color(0xFFEAF1FF);
    final colorBorde = esOscuro ? const Color(0xFF2E3A52) : const Color(0xFFD6E4FF);
    final colorTexto = esOscuro ? const Color(0xFF94A3B8) : const Color(0xFF475569);
    const colorIcono = Color(0xFF2563EB);

    return Center(
      child: InkWell(
        onTap: () => _mostrarDetalle(context),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: colorFondo,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: colorBorde,
              width: 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.info_outline_rounded,
                size: 15,
                color: colorIcono,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Prototipo experimental · No diagnóstico médico',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: colorTexto,
                    letterSpacing: -0.1,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
