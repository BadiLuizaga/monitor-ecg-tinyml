// ignore_for_file: depend_on_referenced_packages
// Pruebas de widgets y flujo de navegación para CardioAlert ESP32 (Material 3).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import 'package:ecg_monitor/aplicacion/controladores/controlador_interfaz.dart';
import 'package:ecg_monitor/aplicacion/controladores/controlador_tema.dart';
import 'package:ecg_monitor/aplicacion/navegacion/andamiaje_navegacion_principal.dart';
import 'package:ecg_monitor/presentacion/componentes/componente_lienzo_trazado_ecg.dart';
import '../mocks/mock_webview_platform.dart';

Widget createTestApp({
  required AppUiController appController,
  required ThemeController themeController,
}) {
  return MaterialApp(
    home: AndamiajeNavegacionPrincipal(
      controlador: appController,
      controladorTema: themeController,
    ),
  );
}

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
    WebViewPlatform.instance = MockWebViewPlatform();
  });

  group('Navegación y Pantallas Principales CardioAlert Material 3', () {
    late AppUiController appController;
    late ThemeController themeController;

    setUp(() {
      appController = AppUiController();
      themeController = ThemeController();
    });

    tearDown(() {
      appController.dispose();
      themeController.dispose();
    });

    testWidgets('Navegación entre las 4 pestañas: Inicio, Monitor, Registros, Ajustes', (WidgetTester tester) async {
      await tester.pumpWidget(createTestApp(
        appController: appController,
        themeController: themeController,
      ));
      await tester.pumpAndSettle();

      // 1. Pantalla Inicio activa por defecto
      expect(find.text('CardioAlert'), findsWidgets);
      expect(find.text('Monitoreo ECG'), findsOneWidget);
      expect(find.text('Iniciar medición'), findsOneWidget);
      expect(find.text('Prototipo académico · No diagnóstico'), findsOneWidget);

      // 2. Navegar a Monitor ECG
      await tester.tap(find.text('Monitor'));
      await tester.pumpAndSettle();
      expect(find.text('Monitor ECG'), findsOneWidget);
      expect(find.byType(ComponenteLienzoTrazadoEcg), findsOneWidget);
      expect(find.text('Resultado del análisis (TinyML)'), findsOneWidget);
      expect(find.text('Prototipo académico · No diagnóstico'), findsOneWidget);

      // 3. Navegar a Registros
      await tester.tap(find.text('Registros'));
      await tester.pumpAndSettle();
      expect(find.text('Todos'), findsOneWidget);
      expect(find.text('Normales'), findsOneWidget);
      expect(find.text('Arritmias'), findsOneWidget);

      // 4. Navegar a Ajustes
      await tester.tap(find.text('Ajustes').last);
      await tester.pumpAndSettle();
      expect(find.text('Ajustes'), findsWidgets);
    });

    testWidgets('Registros activa buscador y Ajustes abre Historial de alertas', (WidgetTester tester) async {
      await tester.pumpWidget(createTestApp(
        appController: appController,
        themeController: themeController,
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Registros'));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.search_rounded));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);

      await tester.tap(find.text('Ajustes').last);
      await tester.pumpAndSettle();
      expect(find.text('Historial de alertas'), findsOneWidget);

      await tester.tap(find.text('Historial de alertas'));
      await tester.pumpAndSettle();
      expect(find.text('Historial'), findsOneWidget);
    });
  });
}
