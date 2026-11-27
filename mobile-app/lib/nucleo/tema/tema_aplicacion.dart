import 'package:flutter/material.dart';
import 'tema_luxury_extension.dart';

/// Configuración de temas institucional y Luxury Health para CardioAlert ESP32.
abstract final class AppTheme {
  static const double radiusSmall = 8.0;
  static const double radiusMedium = 12.0;
  static const double radiusLarge = 20.0;

  static const EdgeInsets paddingScreen = EdgeInsets.symmetric(
    horizontal: 16.0,
    vertical: 12.0,
  );

  static const String monospaceFont = 'monospace';

  /// Tema PEARL LUXURY (Claro)
  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: TokensLuxuryHealth.pearlFondo,
      primaryColor: TokensLuxuryHealth.coralNaranja,
      colorScheme: const ColorScheme(
        brightness: Brightness.light,
        primary: TokensLuxuryHealth.coralNaranja,
        onPrimary: Colors.white,
        primaryContainer: TokensLuxuryHealth.coralAtenuado,
        onPrimaryContainer: TokensLuxuryHealth.coralBrillante,
        secondary: TokensLuxuryHealth.pearlTextoPrincipal,
        onSecondary: Colors.white,
        secondaryContainer: TokensLuxuryHealth.pearlSuperficieElevada,
        onSecondaryContainer: TokensLuxuryHealth.pearlTextoPrincipal,
        surface: TokensLuxuryHealth.pearlSuperficie,
        onSurface: TokensLuxuryHealth.pearlTextoPrincipal,
        surfaceContainerHighest: TokensLuxuryHealth.pearlSuperficieElevada,
        onSurfaceVariant: TokensLuxuryHealth.pearlTextoSecundario,
        outline: TokensLuxuryHealth.pearlBorde,
        error: TokensLuxuryHealth.estadoCritico,
        onError: Colors.white,
      ),
      extensions: const [
        TemaLuxuryExtension.pearl,
      ],
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: TokensLuxuryHealth.pearlTextoPrincipal,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: TokensLuxuryHealth.pearlTextoPrincipal,
          letterSpacing: -0.5,
        ),
      ),
      cardTheme: CardThemeData(
        color: TokensLuxuryHealth.pearlSuperficie,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(TokensLuxuryHealth.radioTarjeta),
          side: const BorderSide(color: TokensLuxuryHealth.pearlBorde),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: TokensLuxuryHealth.pearlSuperficie,
        indicatorColor: TokensLuxuryHealth.coralAtenuado,
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: TokensLuxuryHealth.coralNaranja,
            );
          }
          return const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: TokensLuxuryHealth.pearlTextoSecundario,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: TokensLuxuryHealth.coralNaranja, size: 24);
          }
          return const IconThemeData(color: TokensLuxuryHealth.pearlTextoSecundario, size: 24);
        }),
      ),
    );
  }

  /// Tema OBSIDIAN LUXURY (Oscuro)
  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: TokensLuxuryHealth.obsidianFondo,
      primaryColor: TokensLuxuryHealth.coralNaranja,
      colorScheme: const ColorScheme(
        brightness: Brightness.dark,
        primary: TokensLuxuryHealth.coralNaranja,
        onPrimary: Colors.white,
        primaryContainer: Color(0x33FF5E3A),
        onPrimaryContainer: Colors.white,
        secondary: TokensLuxuryHealth.obsidianTextoPrincipal,
        onSecondary: TokensLuxuryHealth.obsidianFondo,
        secondaryContainer: TokensLuxuryHealth.obsidianSuperficieElevada,
        onSecondaryContainer: TokensLuxuryHealth.obsidianTextoPrincipal,
        surface: TokensLuxuryHealth.obsidianSuperficie,
        onSurface: TokensLuxuryHealth.obsidianTextoPrincipal,
        surfaceContainerHighest: TokensLuxuryHealth.obsidianSuperficieElevada,
        onSurfaceVariant: TokensLuxuryHealth.obsidianTextoSecundario,
        outline: TokensLuxuryHealth.obsidianBorde,
        error: TokensLuxuryHealth.estadoCritico,
        onError: Colors.white,
      ),
      extensions: const [
        TemaLuxuryExtension.obsidian,
      ],
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: TokensLuxuryHealth.obsidianTextoPrincipal,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: TokensLuxuryHealth.obsidianTextoPrincipal,
          letterSpacing: -0.5,
        ),
      ),
      cardTheme: CardThemeData(
        color: TokensLuxuryHealth.obsidianSuperficie,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(TokensLuxuryHealth.radioTarjeta),
          side: const BorderSide(color: TokensLuxuryHealth.obsidianBorde),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: TokensLuxuryHealth.obsidianSuperficie,
        indicatorColor: const Color(0x33FF5E3A),
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: TokensLuxuryHealth.coralNaranja,
            );
          }
          return const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: TokensLuxuryHealth.obsidianTextoSecundario,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: TokensLuxuryHealth.coralNaranja, size: 24);
          }
          return const IconThemeData(color: TokensLuxuryHealth.obsidianTextoSecundario, size: 24);
        }),
      ),
    );
  }
}
