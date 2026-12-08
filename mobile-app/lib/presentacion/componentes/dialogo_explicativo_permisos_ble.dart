import 'package:flutter/material.dart';
import '../../datos/servicios/servicio_permisos_ble.dart';

/// Diálogo o pantalla explicativa previa para permisos Bluetooth en Android Material Design 3.
/// Cumple con las directrices de diseño de Android y los requisitos específicos:
/// - Título: "Conectemos tu CardioAlert"
/// - Descripción: "CardioAlert necesita acceder a Bluetooth para encontrar y conectarse con tu monitor ECG ESP32."
/// - Explicación clara de los 3 puntos:
///   1. Buscar dispositivos BLE cercanos.
///   2. Establecer conexión con el ESP32.
///   3. Recibir las muestras ECG y los estados del dispositivo.
/// - Botón: "Continuar" que invoca el diálogo nativo del sistema.
class DialogoExplicativoPermisosBle extends StatelessWidget {
  final IServicioPermisosBle servicioPermisos;
  final VoidCallback alConceder;

  const DialogoExplicativoPermisosBle({
    super.key,
    required this.servicioPermisos,
    required this.alConceder,
  });

  static const Color fondoSuperficie = Color(0xFF131E30);
  static const Color bordeColor = Color(0xFF233550);
  static const Color azulPrincipal = Color(0xFF2196F3);
  static const Color azulCian = Color(0xFF29B6F6);
  static const Color textoPrincipal = Color(0xFFF1F5F9);
  static const Color textoSecundario = Color(0xFF94A3B8);

  static Future<void> mostrarSiEsNecesario({
    required BuildContext context,
    required IServicioPermisosBle servicioPermisos,
    required VoidCallback alConceder,
  }) async {
    final concedidos = await servicioPermisos.permisosConcedidos;
    if (concedidos) {
      alConceder();
      return;
    }

    if (!context.mounted) return;

    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => DialogoExplicativoPermisosBle(
        servicioPermisos: servicioPermisos,
        alConceder: alConceder,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: fondoSuperficie,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: bordeColor, width: 1),
      ),
      icon: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: azulPrincipal.withValues(alpha: 0.15),
          shape: BoxShape.circle,
        ),
        child: const Icon(
          Icons.bluetooth_searching_rounded,
          size: 36,
          color: azulCian,
        ),
      ),
      title: const Text(
        'Conectemos tu CardioAlert',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: textoPrincipal,
          letterSpacing: -0.3,
        ),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'CardioAlert necesita acceder a Bluetooth para encontrar y conectarse con tu monitor ECG ESP32.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: textoSecundario,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 20),
            _ElementoExplicativo(
              icono: Icons.radar_rounded,
              titulo: 'Dispositivos cercanos',
              descripcion: 'Buscar dispositivos BLE cercanos.',
            ),
            const SizedBox(height: 12),
            _ElementoExplicativo(
              icono: Icons.link_rounded,
              titulo: 'Conexión segura',
              descripcion: 'Establecer conexión con el ESP32.',
            ),
            const SizedBox(height: 12),
            _ElementoExplicativo(
              icono: Icons.monitor_heart_rounded,
              titulo: 'Telemetría biomédica',
              descripcion: 'Recibir las muestras ECG y los estados del dispositivo.',
            ),
          ],
        ),
      ),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(
            'Cancelar',
            style: TextStyle(color: textoSecundario, fontWeight: FontWeight.w600),
          ),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: azulPrincipal,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          ),
          onPressed: () async {
            Navigator.of(context).pop();
            final permanente = await servicioPermisos.permanentementeDenegado;
            if (permanente) {
              await servicioPermisos.abrirAjustesAplicacion();
            } else {
              final concedidos = await servicioPermisos.solicitarPermisos();
              if (concedidos) {
                alConceder();
              }
            }
          },
          child: const Text(
            'Continuar',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class _ElementoExplicativo extends StatelessWidget {
  final IconData icono;
  final String titulo;
  final String descripcion;

  const _ElementoExplicativo({
    required this.icono,
    required this.titulo,
    required this.descripcion,
  });

  static const Color azulPrincipal = Color(0xFF2196F3);
  static const Color textoPrincipal = Color(0xFFF1F5F9);
  static const Color textoSecundario = Color(0xFF94A3B8);

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: azulPrincipal.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icono, size: 20, color: azulPrincipal),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                titulo,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: textoPrincipal,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                descripcion,
                style: const TextStyle(
                  fontSize: 12,
                  color: textoSecundario,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
