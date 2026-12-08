import 'package:flutter/material.dart';
import '../../aplicacion/controladores/controlador_interfaz.dart';
import 'pantalla_alertas.dart';
import 'pantalla_dispositivos.dart';
import 'pantalla_informacion_dispositivo.dart';

/// Pantalla 4: Ajustes (Estilo Movesense / Material 3 Claro):
/// - Opciones limpias agrupadas con iconos azules en círculos:
///   1. Conexión Bluetooth (BLE): "Buscar y conectar ESP32 >" -> Abre PantallaDispositivos.
///   2. Modelo TinyML: "Clases y versión >" -> Muestra arquitectura TFLM INT8.
///   3. Visualización ECG: "Cuadrícula, velocidad y ganancia >" -> Configuración del trazado.
///   4. Acerca de: "CardioAlert v1.0.0 >" -> Detalles técnicos del proyecto.
/// - NO incluye modo oscuro ni selector de temas (tema claro exclusivo).
class PantallaAjustes extends StatelessWidget {
  final ControladorInterfaz controlador;

  const PantallaAjustes({
    super.key,
    required this.controlador,
  });

  static const Color fondoBlanco = Colors.white;
  static const Color superficieGris = Color(0xFFF8FAFC);
  static const Color bordeGris = Color(0xFFE2E8F0);
  static const Color azulIntenso = Color(0xFF1565C0);
  static const Color azulContenedor = Color(0xFFE3F2FD);
  static const Color textoPrincipal = Color(0xFF0F172A);
  static const Color textoSecundario = Color(0xFF64748B);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: fondoBlanco,
      appBar: AppBar(
        backgroundColor: fondoBlanco,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleSpacing: 16,
        title: const Text(
          'Ajustes',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: textoPrincipal,
            letterSpacing: -0.4,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
        children: [
          // 1. CONEXIÓN BLUETOOTH (BLE)
          _TarjetaOpcionAjuste(
            icono: Icons.bluetooth_rounded,
            titulo: 'Conexión Bluetooth (BLE)',
            subtitulo: 'Buscar y conectar ESP32',
            alPresionar: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => PantallaDispositivos(controlador: controlador),
                ),
              );
            },
          ),

          const SizedBox(height: 12),

          // 2. MODELO TINYML
          _TarjetaOpcionAjuste(
            icono: Icons.memory_rounded,
            titulo: 'Modelo TinyML',
            subtitulo: 'Clases y versión',
            alPresionar: () {
              _mostrarDialogoModelo(context);
            },
          ),

          const SizedBox(height: 12),

          // 3. VISUALIZACIÓN ECG
          _TarjetaOpcionAjuste(
            icono: Icons.show_chart_rounded,
            titulo: 'Visualización ECG',
            subtitulo: 'Cuadrícula, velocidad y ganancia',
            alPresionar: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Configuración activa: 360 Hz • Escala 1.0 mV/div • Filtro 0.5 - 40 Hz.'),
                  backgroundColor: azulIntenso,
                  duration: Duration(seconds: 2),
                ),
              );
            },
          ),

          const SizedBox(height: 12),

          // 4. HISTORIAL DE ALERTAS CLÍNICAS
          _TarjetaOpcionAjuste(
            icono: Icons.notifications_active_outlined,
            titulo: 'Historial de alertas',
            subtitulo: 'Eventos arritmogénicos y avisos del monitor',
            alPresionar: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => PantallaAlertas(controlador: controlador),
                ),
              );
            },
          ),

          const SizedBox(height: 12),

          // 5. ACERCA DE
          _TarjetaOpcionAjuste(
            icono: Icons.info_outline_rounded,
            titulo: 'Acerca de',
            subtitulo: 'CardioAlert v1.0.0',
            alPresionar: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => PantallaInformacionDispositivo(controlador: controlador),
                ),
              );
            },
          ),

          const SizedBox(height: 32),
        ],
      ),
    );
  }

  void _mostrarDialogoModelo(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Modelo TinyML Integrado', style: TextStyle(fontWeight: FontWeight.w700)),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('• Motor: TensorFlow Lite Micro (TFLM)\n'
                '• Cuantización: INT8 Simétrico\n'
                '• Tamaño de entrada: 252 muestras (~0.7 s)\n'
                '• Clases AAMI: Normal (N), Supraventricular (S), Ventricular (V), Fusión (F)\n'
                '• Ubicación de inferencia: ESP32 local\n'
                '• Advertencia: Uso experimental / No diagnóstico'),
          ],
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: azulIntenso),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
  }
}

class _TarjetaOpcionAjuste extends StatelessWidget {
  final IconData icono;
  final String titulo;
  final String subtitulo;
  final VoidCallback alPresionar;

  const _TarjetaOpcionAjuste({
    required this.icono,
    required this.titulo,
    required this.subtitulo,
    required this.alPresionar,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          onTap: alPresionar,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          leading: Container(
            width: 42,
            height: 42,
            decoration: const BoxDecoration(
              color: Color(0xFFE3F2FD),
              shape: BoxShape.circle,
            ),
            child: Icon(icono, color: const Color(0xFF1565C0), size: 22),
          ),
          title: Text(
            titulo,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFF0F172A),
            ),
          ),
          subtitle: Text(
            subtitulo,
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF64748B),
            ),
          ),
          trailing: const Icon(
            Icons.chevron_right_rounded,
            color: Color(0xFF94A3B8),
            size: 22,
          ),
        ),
      ),
    );
  }
}
