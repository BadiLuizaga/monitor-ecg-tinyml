import 'package:flutter/material.dart';

/// Controlador reactivo del modo de tema visual (Claro, Oscuro o Sistema).
/// Alias en español para compatibilidad con la nueva arquitectura
typedef ControladorTema = ThemeController;

class ThemeController extends ChangeNotifier {
  ThemeMode _themeMode = ThemeMode.light;

  ThemeMode get themeMode => _themeMode;

  bool get isDarkMode => _themeMode == ThemeMode.dark;
  bool get esModoOscuro => _themeMode == ThemeMode.dark;

  void setThemeMode(ThemeMode mode) {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
  }

  void toggleTheme() {
    if (_themeMode == ThemeMode.dark) {
      setThemeMode(ThemeMode.light);
    } else {
      setThemeMode(ThemeMode.dark);
    }
  }

  void alternarTema() => toggleTheme();
}
