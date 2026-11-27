import 'package:flutter/material.dart';

import 'nucleo/tema/tema_aplicacion.dart';
import 'aplicacion/controladores/controlador_interfaz.dart';
import 'aplicacion/controladores/controlador_tema.dart';
import 'aplicacion/navegacion/andamiaje_navegacion_principal.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const CardioAlertApp());
}

/// Aplicación raíz de CardioAlert ESP32.
class CardioAlertApp extends StatefulWidget {
  const CardioAlertApp({super.key});

  @override
  State<CardioAlertApp> createState() => _CardioAlertAppState();
}

class _CardioAlertAppState extends State<CardioAlertApp> {
  late final ThemeController _themeController;
  late final AppUiController _appController;

  @override
  void initState() {
    super.initState();
    _themeController = ThemeController();
    _appController = AppUiController();
  }

  @override
  void dispose() {
    _themeController.dispose();
    _appController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _themeController,
      builder: (context, _) {
        return MaterialApp(
          title: 'CardioAlert ESP32',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: _themeController.themeMode,
          home: AndamiajeNavegacionPrincipal(
            controlador: _appController,
            controladorTema: _themeController,
          ),
        );
      },
    );
  }
}
