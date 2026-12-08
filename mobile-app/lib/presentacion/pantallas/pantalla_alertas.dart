import 'package:flutter/material.dart';

import '../../aplicacion/controladores/controlador_interfaz.dart';

/// Pantalla 4: Historial según la imagen de referencia:
/// - Cabecera: "< Historial" con botón atrás.
/// - Selector de dos pestañas tipo píldora: "Monitoreos" (activa en azul claro #2563EB) y "Eventos" (gris oscuro).
/// - Sección: "Sesiones registradas".
/// - Lista de tarjetas con:
///   - Icono pulso ECG en recuadro cian tenue.
///   - Fecha y horario (ej. "28 de noviembre de 2026", "19:47 - 20:10 (23 min)").
///   - Píldora de clasificación (Verde "Normal", Ámbar "Taquicardia", Rojo "Arritmia V").
///   - Flecha de detalle >.
/// - Si no hay sesiones, muestra un estado vacío profesional sin inventar datos falsos.
class PantallaAlertas extends StatefulWidget {
  final ControladorInterfaz controlador;

  const PantallaAlertas({super.key, required this.controlador});

  @override
  State<PantallaAlertas> createState() => _PantallaAlertasState();
}

class _PantallaAlertasState extends State<PantallaAlertas> {
  int _pestanaSeleccionada = 0; // 0: Monitoreos, 1: Eventos

  static const Color azulFondo = Color(0xFF080D16);
  static const Color azulSuperficie = Color(0xFF131E30);
  static const Color azulBorde = Color(0xFF233550);
  static const Color azulBoton = Color(0xFF2196F3);
  static const Color verdeNormal = Color(0xFF10B981);
  static const Color verdeFondoPildora = Color(0xFF143026);
  static const Color ambarAlerta = Color(0xFFF59E0B);
  static const Color ambarFondoPildora = Color(0xFF2F2414);
  static const Color rojoCritico = Color(0xFFEF4444);
  static const Color rojoFondoPildora = Color(0xFF33171A);
  static const Color textoGris = Color(0xFF94A3B8);
  static const Color textoBlanco = Color(0xFFF1F5F9);

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controlador,
      builder: (context, _) {
        final alertas = widget.controlador.alertasHistorico;
        final estaConectado = widget.controlador.conectado;

        return Scaffold(
          backgroundColor: azulFondo,
          appBar: AppBar(
            backgroundColor: azulFondo,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(
                Icons.arrow_back_rounded,
                size: 24,
                color: textoBlanco,
              ),
              onPressed: () {
                if (Navigator.canPop(context)) {
                  Navigator.pop(context);
                } else {
                  widget.controlador.seleccionarPestana(0);
                }
              },
            ),
            titleSpacing: 0,
            title: const Text(
              'Historial',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: textoBlanco,
                letterSpacing: -0.3,
              ),
            ),
          ),
          body: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(
              horizontal: 16.0,
              vertical: 8.0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // SELECTOR DE PESTAÑAS TIPO PÍLDORA (MONITOREOS / EVENTOS)
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _pestanaSeleccionada = 0),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: _pestanaSeleccionada == 0
                                ? azulBoton
                                : const Color(0xFF161F30),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            'Monitoreos',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: _pestanaSeleccionada == 0
                                  ? Colors.white
                                  : textoGris,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _pestanaSeleccionada = 1),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: _pestanaSeleccionada == 1
                                ? azulBoton
                                : const Color(0xFF161F30),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          alignment: Alignment.center,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'Eventos',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: _pestanaSeleccionada == 1
                                      ? Colors.white
                                      : textoGris,
                                ),
                              ),
                              if (alertas.isNotEmpty) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: const BoxDecoration(
                                    color: rojoCritico,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Text(
                                    '${alertas.length}',
                                    style: const TextStyle(
                                      fontSize: 10,
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // TÍTULO DE SECCIÓN
                Text(
                  _pestanaSeleccionada == 0
                      ? 'Sesiones registradas'
                      : 'Alertas e Infracciones de Ritmo',
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: textoBlanco,
                  ),
                ),

                const SizedBox(height: 12),

                // CONTENIDO SEGÚN LA PESTAÑA SELECCIONADA
                if (_pestanaSeleccionada == 0) ...[
                  // Lista de sesiones de monitoreo reales
                  if (estaConectado && widget.controlador.streamingActivo)
                    _TarjetaSesionHistorial(
                      fecha: 'Sesión activa en tiempo real',
                      horario: 'Transmisión BLE activa · 360 Hz',
                      clasificacion: 'En curso',
                      colorClase: verdeNormal,
                      colorFondoClase: verdeFondoPildora,
                      alPresionar: () =>
                          widget.controlador.seleccionarPestana(1),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: azulSuperficie,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: azulBorde),
                      ),
                      child: const Center(
                        child: Text(
                          'No hay sesiones de monitoreo guardadas todavía.\nInicia un monitoreo desde la pantalla principal para registrar telemetría.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: textoGris,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ),
                ] else ...[
                  // Lista de Eventos y Alertas TinyML reales recibidas
                  if (alertas.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: azulSuperficie,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: azulBorde),
                      ),
                      child: const Center(
                        child: Text(
                          'No se han registrado eventos anómalos ni alertas de arritmia.\nEl ritmo actual se mantiene normal.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: textoGris,
                            height: 1.4,
                          ),
                        ),
                      ),
                    )
                  else
                    ...alertas.map(
                      (alerta) => _TarjetaSesionHistorial(
                        fecha: 'Evento ID #${alerta.eventId}',
                        horario:
                            'Muestra #${alerta.sampleIndex} · Confianza ${(alerta.confidence * 100).toStringAsFixed(1)}%',
                        clasificacion: 'Clase ${alerta.beatClass}',
                        colorClase: alerta.beatClass == 'V'
                            ? rojoCritico
                            : ambarAlerta,
                        colorFondoClase: alerta.beatClass == 'V'
                            ? rojoFondoPildora
                            : ambarFondoPildora,
                        alPresionar: () {},
                      ),
                    ),
                ],

                const SizedBox(height: 32),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _TarjetaSesionHistorial extends StatelessWidget {
  final String fecha;
  final String horario;
  final String clasificacion;
  final Color colorClase;
  final Color colorFondoClase;
  final VoidCallback alPresionar;

  const _TarjetaSesionHistorial({
    required this.fecha,
    required this.horario,
    required this.clasificacion,
    required this.colorClase,
    required this.colorFondoClase,
    required this.alPresionar,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF131A29),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF232E44), width: 1.0),
      ),
      child: ListTile(
        onTap: alPresionar,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: const Color(0xFF1B2438),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(
            Icons.show_chart_rounded,
            color: Color(0xFF00D2FF),
            size: 24,
          ),
        ),
        title: Text(
          fecha,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 3),
            Text(
              horario,
              style: const TextStyle(fontSize: 12, color: Color(0xFF8E9BAE)),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: colorFondoClase,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                clasificacion,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: colorClase,
                ),
              ),
            ),
          ],
        ),
        trailing: const Icon(
          Icons.chevron_right_rounded,
          color: Color(0xFF8E9BAE),
          size: 20,
        ),
      ),
    );
  }
}
