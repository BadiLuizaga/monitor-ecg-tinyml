import 'package:flutter/material.dart';
import 'tema_luxury_extension.dart';

/// Configuración de temas Android Material Design 3 exclusivo TEMA CLARO para CardioAlert ESP32.
/// Dirección visual Movesense minimalista:
/// - Fondo: Blanco puro (#FFFFFF) y gris muy claro (#F8FAFC)
/// - Superficies: Blanco (#FFFFFF) y gris neutro (#F1F5F9)
/// - Bordes: Gris claro suave (#E2E8F0)
/// - Azul de identidad: Azul intenso (#0D47A1 / #1565C0 / #1976D2)
/// - Azul claro secundario: (#42A5F5 / #E3F2FD)
/// - Texto principal: Casi negro (#0F172A)
/// - Texto secundario: Gris neutro (#64748B)
/// - Señal ECG: Negro puro (#000000)
/// - Cuadrícula ECG: Gris muy claro (#E2E8F0)
/// - Estados clínicos: Verde (#10B981), Ámbar (#F59E0B), Rojo (#EF4444)
abstract final class AppTheme {
  static const Color fondoBlanco = Color(0xFFFFFFFF);
  static const Color fondoGrisClaro = Color(0xFFF8FAFC);
  static const Color superficieBlanca = Color(0xFFFFFFFF);
  static const Color superficieGris = Color(0xFFF1F5F9);
  static const Color bordeGris = Color(0xFFE2E8F0);

  static const Color azulIntenso = Color(0xFF1565C0);
  static const Color azulPrincipal = Color(0xFF1976D2);
  static const Color azulClaro = Color(0xFF42A5F5);
  static const Color azulContenedor = Color(0xFFE3F2FD);

  static const Color textoPrincipal = Color(0xFF0F172A);
  static const Color textoSecundario = Color(0xFF64748B);
  static const Color textoTerciario = Color(0xFF94A3B8);

  static const Color ecgTrazoNegro = Color(0xFF000000);
  static const Color ecgCuadricula = Color(0xFFE2E8F0);

  static const Color estadoNormal = Color(0xFF10B981);
  static const Color estadoAdvertencia = Color(0xFFF59E0B);
  static const Color estadoCritico = Color(0xFFEF4444);

  static const double radiusSmall = 8.0;
  static const double radiusMedium = 12.0;
  static const double radiusLarge = 16.0;

  static const EdgeInsets paddingScreen = EdgeInsets.symmetric(
    horizontal: 16.0,
    vertical: 12.0,
  );

  static const String monospaceFont = 'monospace';

  /// Tema Android Material Design 3 (Claro exclusivo)
  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: fondoBlanco,
      primaryColor: azulIntenso,
      colorScheme: const ColorScheme(
        brightness: Brightness.light,
        primary: azulIntenso,
        onPrimary: Colors.white,
        primaryContainer: azulContenedor,
        onPrimaryContainer: azulIntenso,
        secondary: azulClaro,
        onSecondary: Colors.white,
        secondaryContainer: azulContenedor,
        onSecondaryContainer: azulIntenso,
        surface: superficieBlanca,
        onSurface: textoPrincipal,
        surfaceContainerHighest: superficieGris,
        onSurfaceVariant: textoSecundario,
        outline: bordeGris,
        error: estadoCritico,
        onError: Colors.white,
      ),
      extensions: const [TemaLuxuryExtension.pearl],
      appBarTheme: const AppBarTheme(
        backgroundColor: fondoBlanco,
        foregroundColor: textoPrincipal,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: textoPrincipal,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: superficieBlanca,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusLarge),
          side: const BorderSide(color: bordeGris, width: 1.0),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: fondoBlanco,
        indicatorColor: azulContenedor,
        elevation: 0,
        height: 68,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: azulIntenso,
              letterSpacing: 0.2,
            );
          }
          return const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: textoSecundario,
            letterSpacing: 0.2,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: azulIntenso, size: 24);
          }
          return const IconThemeData(color: textoSecundario, size: 24);
        }),
      ),
    );
  }

  /// Para cumplir la regla "exclusivamente tema claro", darkTheme delega al tema claro
  static ThemeData get darkTheme => lightTheme;
}
