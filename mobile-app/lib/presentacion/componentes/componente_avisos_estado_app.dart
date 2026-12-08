import 'package:flutter/material.dart';

/// Chip visible en las pantallas principales para dejar explícito el alcance experimental.
class ChipPrototipoAcademico extends StatelessWidget {
  const ChipPrototipoAcademico({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.science_outlined,
            size: 13,
            color: Color(0xFF475569),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              'Prototipo académico · No diagnóstico',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Color(0xFF475569),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Aviso prominente cuando el ESP32 reporta error_code 13 (SENSOR_UNAVAILABLE).
class BannerSensorNoDisponible extends StatelessWidget {
  final bool activo;
  final String? mensaje;

  const BannerSensorNoDisponible({
    super.key,
    required this.activo,
    this.mensaje,
  });

  @override
  Widget build(BuildContext context) {
    if (!activo) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: const Color(0xFFFFEBEE),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFEF4444), width: 1.2),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.sensors_off_rounded,
            size: 22,
            color: Color(0xFFB91C1C),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'SENSOR AD8232 NO DISPONIBLE (ERROR 13)',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF991B1B),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  mensaje ??
                      'El ESP32 no detecta señal válida del módulo AD8232. Revise alimentación 3.3V y pines GPIO 34, 22 y 4.',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFF7F1D1D),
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
