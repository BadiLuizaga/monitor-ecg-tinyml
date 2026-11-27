import 'package:flutter/material.dart';
import '../../aplicacion/controladores/controlador_interfaz.dart';
import '../../nucleo/constantes/constantes_protocolo_ble.dart';
import '../../nucleo/tema/tema_luxury_extension.dart';
import '../componentes/componente_aviso_responsabilidad_medica.dart';
import '../componentes/contenedor_tarjeta_luxury.dart';

/// Pantalla de Especificaciones del Dispositivo bajo Luxury Health UI.
class PantallaInformacionDispositivo extends StatelessWidget {
  final ControladorInterfaz controlador;

  const PantallaInformacionDispositivo({
    super.key,
    required this.controlador,
  });

  @override
  Widget build(BuildContext context) {
    final luxury = context.luxury;

    return AnimatedBuilder(
      animation: controlador,
      builder: (context, _) {
        final info = controlador.infoDispositivo;
        final status = controlador.statusDispositivo;

        return Scaffold(
          backgroundColor: luxury.fondo,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            title: Text(
              'Información del Dispositivo',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
                color: luxury.textoPrincipal,
              ),
            ),
          ),
          body: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ComponenteAvisoResponsabilidadMedica(),

                // Tarjeta Principal de Identificación
                ContenedorTarjetaLuxury(
                  destacada: true,
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: luxury.acentoCoralFondo,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(Icons.memory, color: luxury.acentoCoral, size: 28),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              info?.hwModel ?? 'ESP32 ECG DevKit',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: luxury.textoPrincipal,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'ID: ${info?.deviceId ?? 'No disponible'}',
                              style: TextStyle(
                                fontSize: 12,
                                fontFamily: 'monospace',
                                color: luxury.textoSecundario,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 8.0),
                  child: Text(
                    'TELEMETRÍA Y FIRMWARE',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                      color: luxury.textoTerciario,
                    ),
                  ),
                ),

                ContenedorTarjetaLuxury(
                  child: Column(
                    children: [
                      _FilaDatoTecnico(
                        etiqueta: 'Firmware Version',
                        valor: info?.fwVersion ?? 'No disponible',
                      ),
                      Divider(color: luxury.borde, height: 24),
                      _FilaDatoTecnico(
                        etiqueta: 'Hardware Revision',
                        valor: info?.hwModel ?? 'No disponible',
                      ),
                      Divider(color: luxury.borde, height: 24),
                      _FilaDatoTecnico(
                        etiqueta: 'Frecuencia de Muestreo',
                        valor: info != null ? '${info.sampleRateHz} Hz' : 'No disponible',
                      ),
                      Divider(color: luxury.borde, height: 24),
                      _FilaDatoTecnico(
                        etiqueta: 'Factor de Escala (mV/count)',
                        valor: info?.mvPerCount != null
                            ? '${info!.mvPerCount} mV'
                            : 'No calibrado',
                      ),
                      Divider(color: luxury.borde, height: 24),
                      _FilaDatoTecnico(
                        etiqueta: 'Nivel de Batería',
                        valor: status?.batteryPct != null ? '${status!.batteryPct}%' : 'No disponible',
                        colorValor: (status?.batteryPct != null && status!.batteryPct! < 20)
                            ? TokensLuxuryHealth.estadoCritico
                            : null,
                      ),
                    ],
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 8.0),
                  child: Text(
                    'CONTRATO BLE NORMATIVO',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                      color: luxury.textoTerciario,
                    ),
                  ),
                ),

                ContenedorTarjetaLuxury(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'SERVICIO ECG GATT UUID',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                          color: luxury.textoTerciario,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        BleProtocolConstants.serviceUuid,
                        style: TextStyle(
                          fontSize: 12,
                          fontFamily: 'monospace',
                          color: luxury.acentoCoral,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'CARACTERÍSTICA ECG_DATA (Notify 10B + int16)',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                          color: luxury.textoTerciario,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        BleProtocolConstants.ecgDataCharUuid,
                        style: TextStyle(
                          fontSize: 12,
                          fontFamily: 'monospace',
                          color: luxury.textoSecundario,
                        ),
                      ),
                    ],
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

class _FilaDatoTecnico extends StatelessWidget {
  final String etiqueta;
  final String valor;
  final Color? colorValor;

  const _FilaDatoTecnico({
    required this.etiqueta,
    required this.valor,
    this.colorValor,
  });

  @override
  Widget build(BuildContext context) {
    final luxury = context.luxury;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            etiqueta,
            style: TextStyle(
              fontSize: 13,
              color: luxury.textoSecundario,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          valor,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: colorValor ?? luxury.textoPrincipal,
          ),
        ),
      ],
    );
  }
}
