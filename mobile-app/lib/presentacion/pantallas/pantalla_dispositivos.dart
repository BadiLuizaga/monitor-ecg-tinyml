import 'package:flutter/material.dart';
import '../../aplicacion/controladores/controlador_interfaz.dart';
import '../../dominio/entidades/estado_conexion_ble.dart';
import '../../nucleo/tema/tema_luxury_extension.dart';
import '../componentes/componente_aviso_responsabilidad_medica.dart';
import '../componentes/contenedor_tarjeta_luxury.dart';

/// Pantalla de Dispositivos BLE bajo Luxury Health UI.
class PantallaDispositivos extends StatelessWidget {
  final ControladorInterfaz controlador;

  const PantallaDispositivos({
    super.key,
    required this.controlador,
  });

  @override
  Widget build(BuildContext context) {
    final luxury = context.luxury;

    return AnimatedBuilder(
      animation: controlador,
      builder: (context, _) {
        final estaEscaneando = controlador.escaneando;
        final estadoBle = controlador.estadoBle;
        final dispositivos = controlador.dispositivosEncontrados;
        final actual = controlador.dispositivoSeleccionado;

        final dispositivosReales = dispositivos.where((d) => !d.esSimulado).toList();
        final dispositivosDemo = dispositivos.where((d) => d.esSimulado).toList();

        return Scaffold(
          backgroundColor: luxury.fondo,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            leading: IconButton(
              icon: Icon(Icons.arrow_back_ios_new_rounded, size: 20, color: luxury.textoPrincipal),
              onPressed: () => controlador.seleccionarPestana(0),
              tooltip: 'Volver a Inicio',
            ),
            title: Text(
              'Dispositivos BLE',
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
            padding: const EdgeInsets.only(bottom: 96),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ComponenteAvisoResponsabilidadMedica(),

                // Banner Informativo de Estado de Adaptador o Error
                if (estadoBle == EstadoConexionBle.apagado)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: TokensLuxuryHealth.estadoAdvertencia.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(TokensLuxuryHealth.radioTarjeta),
                        border: Border.all(color: TokensLuxuryHealth.estadoAdvertencia.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.bluetooth_disabled_rounded, color: TokensLuxuryHealth.estadoAdvertencia, size: 24),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'El adaptador Bluetooth está apagado. Actívelo en los ajustes del sistema para escanear sensores.',
                              style: TextStyle(fontSize: 12, color: luxury.textoPrincipal, height: 1.3),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (estadoBle == EstadoConexionBle.noDisponible)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: TokensLuxuryHealth.estadoCritico.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(TokensLuxuryHealth.radioTarjeta),
                        border: Border.all(color: TokensLuxuryHealth.estadoCritico.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline_rounded, color: TokensLuxuryHealth.estadoCritico, size: 24),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Hardware BLE no disponible o no compatible en este dispositivo móvil.',
                              style: TextStyle(fontSize: 12, color: luxury.textoPrincipal, height: 1.3),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (estadoBle == EstadoConexionBle.reconectando)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: TokensLuxuryHealth.estadoAdvertencia.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(TokensLuxuryHealth.radioTarjeta),
                        border: Border.all(color: TokensLuxuryHealth.estadoAdvertencia.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(TokensLuxuryHealth.estadoAdvertencia),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Reconectando con el sensor ESP32 (Intento ${controlador.intentoReconexionActual} de 10)...',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: luxury.textoPrincipal),
                            ),
                          ),
                          TextButton(
                            onPressed: () => controlador.cancelarReconexion(),
                            child: const Text('Cancelar'),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (estadoBle == EstadoConexionBle.reconexionAgotada)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: TokensLuxuryHealth.estadoCritico.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(TokensLuxuryHealth.radioTarjeta),
                        border: Border.all(color: TokensLuxuryHealth.estadoCritico.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.sync_problem_rounded, color: TokensLuxuryHealth.estadoCritico, size: 24),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Reconexión automática agotada tras 10 intentos. Verifique el ESP32.',
                              style: TextStyle(fontSize: 12, color: luxury.textoPrincipal),
                            ),
                          ),
                          TextButton(
                            onPressed: () => controlador.reintentarReconexionManual(),
                            child: const Text('Reintentar'),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (controlador.ultimoErrorBle != null && estadoBle == EstadoConexionBle.errorConexion)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: TokensLuxuryHealth.estadoCritico.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(TokensLuxuryHealth.radioTarjeta),
                        border: Border.all(color: TokensLuxuryHealth.estadoCritico.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.warning_amber_rounded, color: TokensLuxuryHealth.estadoCritico, size: 24),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              controlador.ultimoErrorBle!,
                              style: TextStyle(fontSize: 12, color: luxury.textoPrincipal, height: 1.3),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                // Botón de Escaneo Luxury
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: estaEscaneando
                              ? controlador.detenerEscaneo
                              : controlador.iniciarEscaneo,
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            decoration: BoxDecoration(
                              color: estaEscaneando
                                  ? luxury.superficieElevada
                                  : luxury.acentoCoral,
                              borderRadius: BorderRadius.circular(TokensLuxuryHealth.radioBoton),
                              boxShadow: !estaEscaneando
                                  ? [
                                      BoxShadow(
                                        color: luxury.acentoCoral.withValues(alpha: 0.3),
                                        blurRadius: 12,
                                        offset: const Offset(0, 4),
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (estaEscaneando)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8.0),
                                    child: SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        valueColor: AlwaysStoppedAnimation<Color>(luxury.textoPrincipal),
                                      ),
                                    ),
                                  )
                                else
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8.0),
                                    child: Icon(Icons.search_rounded, color: Colors.white, size: 20),
                                  ),
                                Text(
                                  estaEscaneando ? 'DETENER BÚSQUEDA' : 'BUSCAR DISPOSITIVOS',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.6,
                                    color: estaEscaneando ? luxury.textoPrincipal : Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Sección Dispositivo Conectado Actual
                if (actual != null) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 8.0),
                    child: Text(
                      'CONEXIÓN ACTIVA',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.0,
                        color: luxury.textoTerciario,
                      ),
                    ),
                  ),
                  ContenedorTarjetaLuxury(
                    destacada: true,
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: TokensLuxuryHealth.estadoNormal.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.bluetooth_connected,
                            color: TokensLuxuryHealth.estadoNormal,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    actual.nombre,
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: luxury.textoPrincipal,
                                    ),
                                  ),
                                  if (actual.esSimulado) ...[
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: luxury.acentoCoral.withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        'DEMO',
                                        style: TextStyle(
                                          fontSize: 9,
                                          fontWeight: FontWeight.w700,
                                          color: luxury.acentoCoral,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${actual.id} • RSSI ${actual.rssi} dBm',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: luxury.textoSecundario,
                                ),
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: () => controlador.desconectarDispositivo(),
                          style: TextButton.styleFrom(
                            foregroundColor: TokensLuxuryHealth.estadoCritico,
                          ),
                          child: const Text('Desconectar'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 8.0),
                  child: Text(
                    'Filtro de Escaneo Normativo',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                      color: luxury.textoTerciario,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20.0),
                  child: Text(
                    '61860001-2b45-4f52-a512-0ba5fd3bf0a4',
                    style: TextStyle(
                      fontSize: 11,
                      fontFamily: 'monospace',
                      color: luxury.textoSecundario,
                    ),
                  ),
                ),
                const SizedBox(height: 8),

                // DISPOSITIVOS FÍSICOS DESCUBIERTOS
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 8.0),
                  child: Text(
                    'DISPOSITIVOS FÍSICOS DISPONIBLES',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                      color: luxury.textoTerciario,
                    ),
                  ),
                ),

                if (dispositivosReales.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
                    child: Center(
                      child: Text(
                        estaEscaneando
                            ? 'Buscando dispositivos físicos en el aire...'
                            : 'No se encontraron dispositivos físicos en el aire. Presione "BUSCAR DISPOSITIVOS" con su ESP32 encendido.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: luxury.textoSecundario,
                          height: 1.4,
                        ),
                      ),
                    ),
                  )
                else
                  ...dispositivosReales.map((d) {
                    final esActual = d.id == actual?.id;
                    return ContenedorTarjetaLuxury(
                      onTap: esActual ? null : () => controlador.conectarDispositivo(d),
                      child: Row(
                        children: [
                          Icon(
                            Icons.bluetooth,
                            color: esActual ? luxury.acentoCoral : luxury.textoTerciario,
                            size: 24,
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  d.nombre,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: luxury.textoPrincipal,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'ID: ${d.id} • Señal: ${d.rssi} dBm',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: luxury.textoSecundario,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (esActual)
                            Text(
                              'ENLAZADO',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: TokensLuxuryHealth.estadoNormal,
                              ),
                            )
                          else
                            Icon(Icons.arrow_forward_ios, size: 14, color: luxury.textoTerciario),
                        ],
                      ),
                    );
                  }),

                const SizedBox(height: 16),

                // DISPOSITIVOS VIRTUALES (MODO DEMO / SIMULACIÓN)
                if (dispositivosDemo.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 8.0),
                    child: Row(
                      children: [
                        Text(
                          'MODO DEMOSTRACIÓN (SIMULADO)',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.0,
                            color: luxury.textoTerciario,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: luxury.acentoCoral.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'SIN HARDWARE',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: luxury.acentoCoral,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  ...dispositivosDemo.map((d) {
                    final esActual = d.id == actual?.id;
                    return ContenedorTarjetaLuxury(
                      onTap: esActual ? null : () => controlador.conectarDispositivo(d),
                      child: Row(
                        children: [
                          Icon(
                            Icons.memory_rounded,
                            color: esActual ? luxury.acentoCoral : luxury.textoTerciario,
                            size: 24,
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      d.nombre,
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: luxury.textoPrincipal,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Prototipo virtual en memoria • Señal de prueba',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: luxury.textoSecundario,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (esActual)
                            Text(
                              'ENLAZADO',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: TokensLuxuryHealth.estadoNormal,
                              ),
                            )
                          else
                            Icon(Icons.arrow_forward_ios, size: 14, color: luxury.textoTerciario),
                        ],
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

