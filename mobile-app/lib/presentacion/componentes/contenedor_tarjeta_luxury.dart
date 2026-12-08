import 'package:flutter/material.dart';
import '../../nucleo/tema/tema_luxury_extension.dart';

/// Tarjeta base del sistema Luxury Health.
///
/// Proporciona superficies de aspecto cerámico / cristal pulido, bordes ultra-finos,
/// sombras suaves multicapa y soporte para variantes planas o destacadas.
class ContenedorTarjetaLuxury extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final VoidCallback? onTap;
  final bool destacada;
  final Color? colorFondo;
  final Border? bordeCustom;

  const ContenedorTarjetaLuxury({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20.0),
    this.margin = const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
    this.onTap,
    this.destacada = false,
    this.colorFondo,
    this.bordeCustom,
  });

  @override
  Widget build(BuildContext context) {
    final luxury = context.luxury;

    final baseColor = colorFondo ??
        (destacada ? luxury.superficieElevada : luxury.superficie);

    Widget contenido = Container(
      margin: margin,
      decoration: BoxDecoration(
        color: baseColor,
        borderRadius: BorderRadius.circular(TokensLuxuryHealth.radioTarjeta),
        border: bordeCustom ?? Border.all(
          color: destacada ? luxury.acentoCoral.withValues(alpha: 0.4) : luxury.borde,
          width: destacada ? 1.5 : 1.0,
        ),
        boxShadow: luxury.sombraSuave,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(TokensLuxuryHealth.radioTarjeta),
        child: Padding(
          padding: padding,
          child: child,
        ),
      ),
    );

    if (onTap != null) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(TokensLuxuryHealth.radioTarjeta),
          child: contenido,
        ),
      );
    }

    return contenido;
  }
}
