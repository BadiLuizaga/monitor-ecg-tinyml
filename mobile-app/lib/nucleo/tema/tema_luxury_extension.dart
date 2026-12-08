import 'package:flutter/material.dart';

/// Tokens de diseño del sistema Luxury Health.
///
/// Define la paleta cromática, elevaciones, bordes y tipografía
/// inspirados en la alta relojería y dispositivos médicos premium.
class TokensLuxuryHealth {
  // Paleta Común: Naranja Coral característico de la referencia
  static const Color coralNaranja = Color(0xFFFF5E3A);
  static const Color coralSuave = Color(0xFFFF8A65);
  static const Color coralBrillante = Color(0xFFFF3D00);
  static const Color coralAtenuado = Color(0x26FF5E3A); // 15% opacidad

  // Semáforo Clínico Discreto (No estridente)
  static const Color estadoNormal = Color(0xFF10B981);
  static const Color estadoAdvertencia = Color(0xFFF59E0B);
  static const Color estadoCritico = Color(0xFFEF4444);
  static const Color estadoInactivo = Color(0xFF94A3B8);

  // PEARL LUXURY (Modo Claro)
  static const Color pearlFondo = Color(0xFFF9F9FB);
  static const Color pearlSuperficie = Color(0xFFFFFFFF);
  static const Color pearlSuperficieElevada = Color(0xFFF1F2F6);
  static const Color pearlBorde = Color(0xFFE5E7EB);
  static const Color pearlTextoPrincipal = Color(0xFF111827);
  static const Color pearlTextoSecundario = Color(0xFF6B7280);
  static const Color pearlTextoTerciario = Color(0xFF9CA3AF);
  static const Color pearlSombra = Color(0x0A000000); // 4% sombra ultra suave

  // OBSIDIAN LUXURY / DARK HEALTH TECH (Fiel a la referencia)
  // Fondo principal: negro azulado oscuro. Superficies: azul grafito.
  static const Color obsidianFondo = Color(0xFF0B101B); // Negro azulado profundo
  static const Color obsidianSuperficie = Color(0xFF131A29); // Azul grafito
  static const Color obsidianSuperficieElevada = Color(0xFF1B2438); // Azul grafito elevado
  static const Color obsidianBorde = Color(0xFF232E44); // Borde sutil azulado
  static const Color obsidianTextoPrincipal = Color(0xFFFFFFFF); // Blanco puro
  static const Color obsidianTextoSecundario = Color(0xFF8E9BAE); // Gris azulado
  static const Color obsidianTextoTerciario = Color(0xFF5A6679); // Gris azulado atenuado
  static const Color obsidianSombra = Color(0x33000000); // 20% sombra profunda

  // Elementos interactivos azul eléctrico y cian
  static const Color azulElectrico = Color(0xFF2563EB); // Azul eléctrico
  static const Color azulCian = Color(0xFF00D2FF); // Cian brillante
  static const Color azulPillFondo = Color(0xFF162238); // Fondo de botón píldora / chip
  static const Color verdeExito = Color(0xFF10B981); // Estados normales: verde
  static const Color rojoAlerta = Color(0xFFEF4444); // Alertas / desconexión: rojo

  // Radios de curvatura
  static const double radioTarjeta = 20.0;
  static const double radioBoton = 14.0;
  static const double radioInsignia = 8.0;
  static const double radioContenedor = 28.0;

  // Sombras ultra-suaves de lujo
  static List<BoxShadow> sombraPearl = [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.03),
      blurRadius: 16,
      offset: const Offset(0, 4),
    ),
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.01),
      blurRadius: 4,
      offset: const Offset(0, 1),
    ),
  ];

  static List<BoxShadow> sombraObsidian = [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.3),
      blurRadius: 20,
      offset: const Offset(0, 6),
    ),
  ];
}

/// Extensión de tema propia de Flutter para desacoplar completamente la UI
/// de Material Design y consumir tokens directos en cualquier widget.
class TemaLuxuryExtension extends ThemeExtension<TemaLuxuryExtension> {
  final Color fondo;
  final Color superficie;
  final Color superficieElevada;
  final Color borde;
  final Color textoPrincipal;
  final Color textoSecundario;
  final Color textoTerciario;
  final Color acentoCoral;
  final Color acentoCoralFondo;
  final List<BoxShadow> sombraSuave;
  final bool esOscuro;

  const TemaLuxuryExtension({
    required this.fondo,
    required this.superficie,
    required this.superficieElevada,
    required this.borde,
    required this.textoPrincipal,
    required this.textoSecundario,
    required this.textoTerciario,
    required this.acentoCoral,
    required this.acentoCoralFondo,
    required this.sombraSuave,
    required this.esOscuro,
  });

  /// Tema PEARL LUXURY (Claro)
  static const TemaLuxuryExtension pearl = TemaLuxuryExtension(
    fondo: TokensLuxuryHealth.pearlFondo,
    superficie: TokensLuxuryHealth.pearlSuperficie,
    superficieElevada: TokensLuxuryHealth.pearlSuperficieElevada,
    borde: TokensLuxuryHealth.pearlBorde,
    textoPrincipal: TokensLuxuryHealth.pearlTextoPrincipal,
    textoSecundario: TokensLuxuryHealth.pearlTextoSecundario,
    textoTerciario: TokensLuxuryHealth.pearlTextoTerciario,
    acentoCoral: TokensLuxuryHealth.coralNaranja,
    acentoCoralFondo: TokensLuxuryHealth.coralAtenuado,
    sombraSuave: [
      BoxShadow(
        color: Color(0x0A000000),
        blurRadius: 18,
        offset: Offset(0, 4),
      ),
    ],
    esOscuro: false,
  );

  /// Tema OBSIDIAN LUXURY (Oscuro)
  static const TemaLuxuryExtension obsidian = TemaLuxuryExtension(
    fondo: TokensLuxuryHealth.obsidianFondo,
    superficie: TokensLuxuryHealth.obsidianSuperficie,
    superficieElevada: TokensLuxuryHealth.obsidianSuperficieElevada,
    borde: TokensLuxuryHealth.obsidianBorde,
    textoPrincipal: TokensLuxuryHealth.obsidianTextoPrincipal,
    textoSecundario: TokensLuxuryHealth.obsidianTextoSecundario,
    textoTerciario: TokensLuxuryHealth.obsidianTextoTerciario,
    acentoCoral: TokensLuxuryHealth.coralNaranja,
    acentoCoralFondo: Color(0x33FF5E3A),
    sombraSuave: [
      BoxShadow(
        color: Color(0x33000000),
        blurRadius: 20,
        offset: Offset(0, 6),
      ),
    ],
    esOscuro: true,
  );

  @override
  TemaLuxuryExtension copyWith({
    Color? fondo,
    Color? superficie,
    Color? superficieElevada,
    Color? borde,
    Color? textoPrincipal,
    Color? textoSecundario,
    Color? textoTerciario,
    Color? acentoCoral,
    Color? acentoCoralFondo,
    List<BoxShadow>? sombraSuave,
    bool? esOscuro,
  }) {
    return TemaLuxuryExtension(
      fondo: fondo ?? this.fondo,
      superficie: superficie ?? this.superficie,
      superficieElevada: superficieElevada ?? this.superficieElevada,
      borde: borde ?? this.borde,
      textoPrincipal: textoPrincipal ?? this.textoPrincipal,
      textoSecundario: textoSecundario ?? this.textoSecundario,
      textoTerciario: textoTerciario ?? this.textoTerciario,
      acentoCoral: acentoCoral ?? this.acentoCoral,
      acentoCoralFondo: acentoCoralFondo ?? this.acentoCoralFondo,
      sombraSuave: sombraSuave ?? this.sombraSuave,
      esOscuro: esOscuro ?? this.esOscuro,
    );
  }

  @override
  TemaLuxuryExtension lerp(ThemeExtension<TemaLuxuryExtension>? other, double t) {
    if (other is! TemaLuxuryExtension) return this;
    return TemaLuxuryExtension(
      fondo: Color.lerp(fondo, other.fondo, t) ?? fondo,
      superficie: Color.lerp(superficie, other.superficie, t) ?? superficie,
      superficieElevada: Color.lerp(superficieElevada, other.superficieElevada, t) ?? superficieElevada,
      borde: Color.lerp(borde, other.borde, t) ?? borde,
      textoPrincipal: Color.lerp(textoPrincipal, other.textoPrincipal, t) ?? textoPrincipal,
      textoSecundario: Color.lerp(textoSecundario, other.textoSecundario, t) ?? textoSecundario,
      textoTerciario: Color.lerp(textoTerciario, other.textoTerciario, t) ?? textoTerciario,
      acentoCoral: Color.lerp(acentoCoral, other.acentoCoral, t) ?? acentoCoral,
      acentoCoralFondo: Color.lerp(acentoCoralFondo, other.acentoCoralFondo, t) ?? acentoCoralFondo,
      sombraSuave: other.sombraSuave,
      esOscuro: other.esOscuro,
    );
  }
}

/// Acceso de conveniencia por contexto: `context.luxury`
extension LuxuryThemeContext on BuildContext {
  TemaLuxuryExtension get luxury =>
      Theme.of(this).extension<TemaLuxuryExtension>() ?? TemaLuxuryExtension.pearl;
}
