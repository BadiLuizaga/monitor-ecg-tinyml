import 'package:flutter/material.dart';

/// Paleta de colores clínicos y semánticos para CardioAlert ESP32.
/// Diseñada con accesibilidad WCAG 2.1 AA (contraste >= 4.5:1).
abstract final class AppColors {
  // Primarios clínicos (Navy / Cyan profesional)
  static const Color primary = Color(0xFF0F52BA); // Sapphire Blue
  static const Color primaryDark = Color(0xFF3B82F6);
  static const Color primaryContainer = Color(0xFFE0E7FF);
  static const Color primaryContainerDark = Color(0xFF1E3A8A);

  // Acentos y secundarios (Medical Teal)
  static const Color secondary = Color(0xFF0D9488);
  static const Color secondaryDark = Color(0xFF14B8A6);
  static const Color secondaryContainer = Color(0xFFCCFBF1);
  static const Color secondaryContainerDark = Color(0xFF134E4A);

  // Estados semánticos del sistema
  static const Color success = Color(0xFF10B981); // Conectado / Normal
  static const Color warning = Color(0xFFF59E0B); // Simulado / Aviso / Calibración
  static const Color warningDark = Color(0xFFFBBF24);
  static const Color error = Color(0xFFEF4444); // Error / Alerta Ventricular (V)
  static const Color leadOff = Color(0xFFDC2626); // Electrodo desconectado

  // Fondos y Superficies Modo Claro
  static const Color backgroundLight = Color(0xFFF8FAFC); // Slate 50
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color surfaceVariantLight = Color(0xFFF1F5F9); // Slate 100
  static const Color borderLight = Color(0xFFE2E8F0); // Slate 200
  static const Color textPrimaryLight = Color(0xFF0F172A); // Slate 900
  static const Color textSecondaryLight = Color(0xFF475569); // Slate 600
  static const Color textTertiaryLight = Color(0xFF94A3B8); // Slate 400

  // Fondos y Superficies Modo Oscuro
  static const Color backgroundDark = Color(0xFF090D16); // Deep Technical Black
  static const Color surfaceDark = Color(0xFF111827); // Gray 900
  static const Color surfaceVariantDark = Color(0xFF1F2937); // Gray 800
  static const Color borderDark = Color(0xFF374151); // Gray 700
  static const Color textPrimaryDark = Color(0xFFF9FAFB); // Gray 50
  static const Color textSecondaryDark = Color(0xFF9CA3AF); // Gray 400
  static const Color textTertiaryDark = Color(0xFF6B7280); // Gray 500

  // Pantalla del Osciloscopio ECG (Canvas Técnico)
  static const Color ecgCanvasBg = Color(0xFF030712); // Negro puro osciloscopio
  static const Color ecgGridMajor = Color(0x2A38BDF8); // Azul cian tenue
  static const Color ecgGridMinor = Color(0x1238BDF8);
  static const Color ecgWaveform = Color(0xFF00F5D4); // Cian fluorescente médico
  static const Color ecgWaveformSimulated = Color(0xFFFBBF24); // Ámbar técnico
  static const Color ecgWaveformCompromised = Color(0xFFEF4444); // Rojo atenuado
}
