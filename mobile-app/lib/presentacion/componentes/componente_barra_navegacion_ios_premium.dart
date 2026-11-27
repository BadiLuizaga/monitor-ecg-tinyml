import 'package:flutter/material.dart';
import '../../nucleo/tema/tema_luxury_extension.dart';

/// Barra de navegación inferior minimalista estilo iOS Premium.
///
/// Características exactas según la especificación:
/// - Forma de cápsula horizontal con bordes redondeados completos.
/// - Fondo blanco (#FFFFFF) en Pearl Luxury (o superficie elevada de alta gama en Obsidian).
/// - Sombra exterior suave y refinada.
/// - Cinco posiciones distribuidas uniformemente:
///   1. Inicio: icono de cuadrícula (grid) + etiqueta "Inicio".
///   2. Métricas: icono de gráfico + etiqueta "Métricas".
///   3. Botón central prominente: corazón blanco dentro de círculo azul intenso (#477BFA)
///      con halo/círculo exterior azul muy claro.
///   4. Historial: icono de calendario + etiqueta "Historial".
///   5. Perfil: icono de usuario/persona + etiqueta "Perfil".
/// - Estados:
///   - Inactivos: gris claro elegante (#9E9E9E / #8A8F9B).
///   - Activos: azul intenso (#477BFA).
/// - El botón central mantiene siempre su diseño circular distintivo y resalta
///   ligeramente de la geometría de la barra sin invadir el contenido.
class BarraNavegacionIosPremium extends StatelessWidget {
  /// Índice actualmente activo (0: Inicio, 1: Métricas, 2: Monitor/Corazón, 3: Historial, 4: Perfil).
  final int indiceSeleccionado;
  final ValueChanged<int> alSeleccionar;

  const BarraNavegacionIosPremium({
    super.key,
    required this.indiceSeleccionado,
    required this.alSeleccionar,
  });

  // Azul característico de la referencia oficial
  static const Color azulPrincipal = Color(0xFF477BFA);
  static const Color azulHaloClaro = Color(0xFFE8EFFF);

  @override
  Widget build(BuildContext context) {
    final luxury = context.luxury;
    final esOscuro = luxury.esOscuro;

    // Colores adaptados respetando el diseño blanco/cápsula
    final colorFondo = esOscuro ? const Color(0xFF181B20) : Colors.white;
    final colorBorde = esOscuro ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.05);
    final colorInactivo = esOscuro ? const Color(0xFF7A8291) : const Color(0xFF9E9E9E);
    final colorHalo = esOscuro ? azulPrincipal.withValues(alpha: 0.20) : azulHaloClaro;

    return Container(
      height: 68,
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: colorFondo,
        borderRadius: BorderRadius.circular(36),
        border: Border.all(color: colorBorde, width: 1.0),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: esOscuro ? 0.35 : 0.07),
            blurRadius: 20,
            spreadRadius: 1,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: esOscuro ? 0.15 : 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          // 1. Inicio (casa)
          _ElementoPestana(
            icono: indiceSeleccionado == 0 ? Icons.home_rounded : Icons.home_outlined,
            etiqueta: 'Inicio',
            seleccionado: indiceSeleccionado == 0,
            colorInactivo: colorInactivo,
            colorActivo: azulPrincipal,
            esOscuro: esOscuro,
            alPresionar: () => alSeleccionar(0),
          ),

          // 2. Métricas (gráfico)
          _ElementoPestana(
            icono: Icons.bar_chart_rounded,
            etiqueta: 'Métricas',
            seleccionado: indiceSeleccionado == 1,
            colorInactivo: colorInactivo,
            colorActivo: azulPrincipal,
            esOscuro: esOscuro,
            alPresionar: () => alSeleccionar(1),
          ),

          // 3. Botón Central (Corazón blanco en círculo azul)
          _BotonCentralCorazon(
            seleccionado: indiceSeleccionado == 2,
            colorHalo: colorHalo,
            colorAzul: azulPrincipal,
            alPresionar: () => alSeleccionar(2),
          ),

          // 4. Historial (calendario)
          _ElementoPestana(
            icono: Icons.calendar_today_outlined,
            etiqueta: 'Historial',
            seleccionado: indiceSeleccionado == 3,
            colorInactivo: colorInactivo,
            colorActivo: azulPrincipal,
            esOscuro: esOscuro,
            alPresionar: () => alSeleccionar(3),
          ),

          // 5. Perfil (usuario)
          _ElementoPestana(
            icono: Icons.person_outline_rounded,
            etiqueta: 'Perfil',
            seleccionado: indiceSeleccionado == 4,
            colorInactivo: colorInactivo,
            colorActivo: azulPrincipal,
            esOscuro: esOscuro,
            alPresionar: () => alSeleccionar(4),
          ),
        ],
      ),
    );
  }
}

/// Elemento estándar con icono pequeño y etiqueta pequeña inferior.
class _ElementoPestana extends StatelessWidget {
  final IconData icono;
  final String etiqueta;
  final bool seleccionado;
  final Color colorInactivo;
  final Color colorActivo;
  final bool esOscuro;
  final VoidCallback alPresionar;

  const _ElementoPestana({
    required this.icono,
    required this.etiqueta,
    required this.seleccionado,
    required this.colorInactivo,
    required this.colorActivo,
    required this.esOscuro,
    required this.alPresionar,
  });

  @override
  Widget build(BuildContext context) {
    final color = seleccionado ? colorActivo : colorInactivo;

    return Expanded(
      child: Semantics(
        label: etiqueta,
        selected: seleccionado,
        button: true,
        child: InkWell(
          onTap: alPresionar,
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              padding: EdgeInsets.symmetric(
                horizontal: seleccionado ? 12 : 6,
                vertical: 4,
              ),
              decoration: BoxDecoration(
                color: seleccionado
                    ? (esOscuro
                        ? colorActivo.withValues(alpha: 0.18)
                        : const Color(0xFFEAF1FF))
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icono,
                    size: 21,
                    color: color,
                  ),
                  const SizedBox(height: 2),
                  ExcludeSemantics(
                    child: Text(
                      etiqueta,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: seleccionado ? FontWeight.w700 : FontWeight.w500,
                        color: color,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Botón central prominente: Círculo exterior azul claro + Círculo interior azul intenso + Corazón blanco.
class _BotonCentralCorazon extends StatelessWidget {
  final bool seleccionado;
  final Color colorHalo;
  final Color colorAzul;
  final VoidCallback alPresionar;

  const _BotonCentralCorazon({
    required this.seleccionado,
    required this.colorHalo,
    required this.colorAzul,
    required this.alPresionar,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Monitor ECG',
      selected: seleccionado,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: alPresionar,
        child: Container(
          width: 58,
          height: 58,
          alignment: Alignment.center,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            width: seleccionado ? 54 : 50,
            height: seleccionado ? 54 : 50,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colorHalo,
              boxShadow: [
                BoxShadow(
                  color: colorAzul.withValues(alpha: seleccionado ? 0.35 : 0.20),
                  blurRadius: seleccionado ? 12 : 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Center(
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: colorAzul,
                ),
                child: const Icon(
                  Icons.favorite_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
