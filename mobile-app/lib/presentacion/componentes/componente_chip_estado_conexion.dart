import 'package:flutter/material.dart';
import '../../nucleo/tema/tema_luxury_extension.dart';

/// Chip de estado de conexión Bluetooth con acabado de alta gama.
class ComponenteChipEstadoConexion extends StatelessWidget {
  final bool conectado;
  final String? nombreDispositivo;
  final VoidCallback? alPresionar;

  const ComponenteChipEstadoConexion({
    super.key,
    required this.conectado,
    this.nombreDispositivo,
    this.alPresionar,
  });

  @override
  Widget build(BuildContext context) {
    final luxury = context.luxury;
    final colorPunto = conectado ? TokensLuxuryHealth.estadoNormal : TokensLuxuryHealth.estadoInactivo;
    final textoEstado = conectado
        ? (nombreDispositivo ?? 'ESP32 Conectado')
        : 'Desconectado';

    return GestureDetector(
      onTap: alPresionar,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: luxury.superficie,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: luxury.borde, width: 1.0),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: luxury.esOscuro ? 0.2 : 0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: colorPunto,
                boxShadow: conectado
                    ? [
                        BoxShadow(
                          color: colorPunto.withValues(alpha: 0.5),
                          blurRadius: 6,
                          spreadRadius: 1,
                        ),
                      ]
                    : null,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              textoEstado,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: luxury.textoPrincipal,
                letterSpacing: -0.2,
              ),
            ),
            if (alPresionar != null) ...[
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right,
                size: 16,
                color: luxury.textoTerciario,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
