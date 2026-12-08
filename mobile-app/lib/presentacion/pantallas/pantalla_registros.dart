import 'package:flutter/material.dart';
import '../../aplicacion/controladores/controlador_interfaz.dart';
import '../../dominio/entidades/medicion_guardada.dart';
import 'pantalla_alertas.dart';
import 'pantalla_detalle_registro.dart';

/// Pantalla 3: Registros según el diseño oficial Movesense:
/// - Barra superior con título "Registros" + lupa de búsqueda e icono de opciones.
/// - Filtros tipo píldora: "Todos", "Normales", "Arritmias".
/// - Listado cronológico agrupado por fechas ("Hoy", "Ayer", fechas anteriores).
/// - Cada elemento muestra:
///   - Miniatura del pulso ECG.
///   - Hora y duración (ej. "10:18 • 30 s").
///   - Píldora de clasificación ("Normal (N)" / "Posible arritmia (V)").
///   - BPM prominente ("72 BPM >").
/// - Al tocar un registro se abre la PantallaDetalleRegistro con la señal completa y exportación CSV.
class PantallaRegistros extends StatefulWidget {
  final ControladorInterfaz controlador;

  const PantallaRegistros({
    super.key,
    required this.controlador,
  });

  @override
  State<PantallaRegistros> createState() => _PantallaRegistrosState();
}

class _PantallaRegistrosState extends State<PantallaRegistros> {
  int _filtroSeleccionado = 0; // 0: Todos, 1: Normales, 2: Arritmias
  bool _busquedaActiva = false;
  String _consultaBusqueda = '';
  final TextEditingController _controladorBusqueda = TextEditingController();

  static const Color fondoBlanco = Colors.white;
  static const Color textoPrincipal = Color(0xFF0F172A);
  static const Color textoSecundario = Color(0xFF64748B);

  @override
  void dispose() {
    _controladorBusqueda.dispose();
    super.dispose();
  }

  RegistroEcg _convertirARegistroEcg(MedicionGuardada m) =>
      RegistroEcg.desdeMedicion(m);

  String _etiquetaFecha(DateTime dt) {
    final ahora = DateTime.now();
    final hoy = DateTime(ahora.year, ahora.month, ahora.day);
    final ayer = hoy.subtract(const Duration(days: 1));
    final fecha = DateTime(dt.year, dt.month, dt.day);

    if (fecha == hoy) return 'Hoy';
    if (fecha == ayer) return 'Ayer';

    final meses = [
      'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
      'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'
    ];
    return '${dt.day} de ${meses[dt.month - 1]} de ${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controlador,
      builder: (context, _) {
        final mediciones = widget.controlador.medicionesGuardadas;
        final consultaNorm = _consultaBusqueda.trim().toLowerCase();

        final registrosFiltrados = mediciones.where((m) {
          if (_filtroSeleccionado == 1 && m.esArritmia) {
            return false;
          }
          if (_filtroSeleccionado == 2 && !m.esArritmia) {
            return false;
          }
          if (consultaNorm.isNotEmpty) {
            final etiquetaFecha = _etiquetaFecha(m.fechaHora).toLowerCase();
            final texto = '${m.clasificacionTinyMl} ${m.ritmoReglas} ${m.bpmPromedio} ${m.modeloHardware} $etiquetaFecha'
                .toLowerCase();
            if (!texto.contains(consultaNorm)) return false;
          }
          return true;
        }).toList();

        // Agrupar registros por fecha
        final gruposPorFecha = <String, List<MedicionGuardada>>{};
        for (final m in registrosFiltrados) {
          final etiqueta = _etiquetaFecha(m.fechaHora);
          gruposPorFecha.putIfAbsent(etiqueta, () => []).add(m);
        }

        return Scaffold(
          backgroundColor: fondoBlanco,
          appBar: AppBar(
            backgroundColor: fondoBlanco,
            elevation: 0,
            scrolledUnderElevation: 0,
            titleSpacing: 16,
            title: _busquedaActiva
                ? TextField(
                    controller: _controladorBusqueda,
                    autofocus: true,
                    decoration: const InputDecoration(
                      hintText: 'Buscar por clase, ritmo o BPM...',
                      border: InputBorder.none,
                    ),
                    onChanged: (valor) {
                      setState(() {
                        _consultaBusqueda = valor;
                      });
                    },
                  )
                : const Text(
                    'Registros',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: textoPrincipal,
                      letterSpacing: -0.4,
                    ),
                  ),
            actions: [
              IconButton(
                icon: Icon(
                  _busquedaActiva ? Icons.close_rounded : Icons.search_rounded,
                  color: textoPrincipal,
                ),
                onPressed: () {
                  setState(() {
                    if (_busquedaActiva) {
                      _busquedaActiva = false;
                      _consultaBusqueda = '';
                      _controladorBusqueda.clear();
                    } else {
                      _busquedaActiva = true;
                    }
                  });
                },
              ),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert_rounded, color: textoPrincipal),
                onSelected: (opcion) async {
                  if (opcion == 'alertas') {
                    if (!mounted) return;
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PantallaAlertas(controlador: widget.controlador),
                      ),
                    );
                  } else if (opcion == 'recargar') {
                    await widget.controlador.recargarMediciones();
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem<String>(
                    value: 'alertas',
                    child: Text('Ver historial de alertas'),
                  ),
                  const PopupMenuItem<String>(
                    value: 'recargar',
                    child: Text('Recargar mediciones'),
                  ),
                ],
              ),
            ],
          ),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // FILTROS TIPO PÍLDORA (TODOS, NORMALES, ARRITMIAS)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _PildoraFiltro(
                      etiqueta: 'Todos',
                      seleccionado: _filtroSeleccionado == 0,
                      alPresionar: () => setState(() => _filtroSeleccionado = 0),
                    ),
                    _PildoraFiltro(
                      etiqueta: 'Normales',
                      seleccionado: _filtroSeleccionado == 1,
                      alPresionar: () => setState(() => _filtroSeleccionado = 1),
                    ),
                    _PildoraFiltro(
                      etiqueta: 'Arritmias',
                      seleccionado: _filtroSeleccionado == 2,
                      alPresionar: () => setState(() => _filtroSeleccionado = 2),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 8),

              // LISTADO CRONOLÓGICO PERSISTIDO
              Expanded(
                child: registrosFiltrados.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.folder_open_rounded,
                              size: 56,
                              color: textoSecundario.withValues(alpha: 0.5),
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Sin mediciones registradas',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: textoPrincipal,
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 32.0),
                              child: Text(
                                'Inicia una sesión en el Monitor y presiona Guardar para registrar la señal ECG.',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 13, color: textoSecundario),
                              ),
                            ),
                            const SizedBox(height: 18),
                            OutlinedButton.icon(
                              icon: const Icon(Icons.show_chart_rounded, size: 18),
                              label: const Text('Ir al Monitor ECG'),
                              onPressed: () => widget.controlador.seleccionarPestana(1),
                            ),
                          ],
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
                        children: [
                          for (final entry in gruposPorFecha.entries) ...[
                            _EncabezadoGrupoFecha(titulo: entry.key),
                            ...entry.value.map(
                              (medicion) => _TarjetaRegistroItem(
                                registro: _convertirARegistroEcg(medicion),
                                alPresionar: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => PantallaDetalleRegistro(
                                        registro: _convertirARegistroEcg(medicion),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ],
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PildoraFiltro extends StatelessWidget {
  final String etiqueta;
  final bool seleccionado;
  final VoidCallback alPresionar;

  const _PildoraFiltro({
    required this.etiqueta,
    required this.seleccionado,
    required this.alPresionar,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: alPresionar,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: seleccionado ? const Color(0xFF1565C0) : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: seleccionado ? const Color(0xFF1565C0) : const Color(0xFFE2E8F0),
          ),
        ),
        child: Text(
          etiqueta,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: seleccionado ? Colors.white : const Color(0xFF64748B),
          ),
        ),
      ),
    );
  }
}

class _EncabezadoGrupoFecha extends StatelessWidget {
  final String titulo;

  const _EncabezadoGrupoFecha({required this.titulo});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12.0, bottom: 8.0, left: 4.0),
      child: Text(
        titulo,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: Color(0xFF0F172A),
        ),
      ),
    );
  }
}

class _TarjetaRegistroItem extends StatelessWidget {
  final RegistroEcg registro;
  final VoidCallback alPresionar;

  const _TarjetaRegistroItem({
    required this.registro,
    required this.alPresionar,
  });

  @override
  Widget build(BuildContext context) {
    final lower = registro.clasificacionTinyMl.toLowerCase();
    final esArritmia = !lower.startsWith('sin ') &&
        (lower.contains('arritmia') || registro.clasificacionTinyMl.contains('(V)'));
    final esNormal = lower.contains('normal (n)');

    final Color bgBadge = esArritmia
        ? const Color(0xFFFFEBEE)
        : (esNormal ? const Color(0xFFE8F5E9) : const Color(0xFFE3F2FD));
    final Color fgBadge = esArritmia
        ? const Color(0xFFEF4444)
        : (esNormal ? const Color(0xFF10B981) : const Color(0xFF1565C0));

    final horaMin =
        '${registro.fechaHora.hour.toString().padLeft(2, '0')}:${registro.fechaHora.minute.toString().padLeft(2, '0')}';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: InkWell(
        onTap: alPresionar,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              // Miniatura de pulso ECG
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: const Icon(
                  Icons.show_chart_rounded,
                  color: Color(0xFF1565C0),
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              // Hora, duración y clasificación
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      registro.esFragmentoRecortado
                          ? '$horaMin • ${registro.duracion.inSeconds} s (trazado ${registro.duracionFragmentoEfectivaSeg.toStringAsFixed(0)} s)'
                          : '$horaMin • ${registro.duracion.inSeconds} s',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: bgBadge,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        registro.clasificacionTinyMl,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: fgBadge,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // BPM prominente y flecha chevron
              Row(
                children: [
                  Text(
                    registro.bpmPromedio > 0 ? '${registro.bpmPromedio} BPM' : '-- BPM',
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: Color(0xFF64748B),
                    size: 20,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
