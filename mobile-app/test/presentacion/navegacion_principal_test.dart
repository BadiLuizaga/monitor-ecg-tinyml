// Pruebas de widgets y flujo de navegación para CardioAlert ESP32 (Fase 2).

// ignore_for_file: depend_on_referenced_packages, deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import 'package:ecg_monitor/nucleo/constantes/constantes_protocolo_ble.dart';
import 'package:ecg_monitor/aplicacion/controladores/controlador_interfaz.dart';
import 'package:ecg_monitor/aplicacion/controladores/controlador_tema.dart';
import 'package:ecg_monitor/aplicacion/navegacion/andamiaje_navegacion_principal.dart';
import 'package:ecg_monitor/presentacion/componentes/componente_lienzo_trazado_ecg.dart';
import 'package:ecg_monitor/presentacion/componentes/componente_aviso_desconexion_electrodos.dart';
import 'package:ecg_monitor/presentacion/componentes/componente_aviso_responsabilidad_medica.dart';
import 'package:ecg_monitor/presentacion/componentes/componente_insignia_simulacion.dart';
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
  // Registrar plataforma WebView mock antes de todos los tests
  setUpAll(() {
    WebViewPlatform.instance = MockWebViewPlatform();
  });

  group('Fase 2 UI/UX - Navegación y Pantallas Principales', () {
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

    testWidgets('Navegación completa entre las 4 secciones y acceso a Dispositivos BLE', (WidgetTester tester) async {
      await tester.pumpWidget(createTestApp(
        appController: appController,
        themeController: themeController,
      ));
      await tester.pumpAndSettle();

      // 1. Dashboard inicial
      expect(find.text('CardioAlert ESP32'), findsOneWidget);
      expect(find.byType(MedicalDisclaimerBanner), findsOneWidget);
      expect(find.text('Estado del Dispositivo'), findsOneWidget);

      // 2. Navegar a Monitor ECG desde el botón central o métricas
      await tester.tap(find.bySemanticsLabel('Monitor ECG'));
      await tester.pumpAndSettle();

      expect(find.text('Monitor ECG en Tiempo Real'), findsOneWidget);
      expect(find.byType(EcgPlotCanvas), findsOneWidget);

      // 3. Navegar a Historial / Alertas desde la barra de navegación
      await tester.tap(find.bySemanticsLabel('Historial'));
      await tester.pumpAndSettle();

      expect(find.text('Historial de Alertas'), findsOneWidget);
      expect(find.textContaining('Eventos Detectados'), findsOneWidget);

      // 4. Navegar a Perfil (Ajustes) desde la barra de navegación
      await tester.tap(find.bySemanticsLabel('Perfil'));
      await tester.pumpAndSettle();

      expect(find.text('Ajustes y Configuración'), findsOneWidget);
      expect(find.text('Tema de la Aplicación'), findsOneWidget);
      expect(find.textContaining('Versión 0.1.0-dev'), findsOneWidget);

      // 5. Navegar a Dispositivos BLE desde el chip de estado de conexión
      await tester.tap(find.bySemanticsLabel('Inicio'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Desconectado'));
      await tester.pumpAndSettle();

      expect(find.text('Dispositivos BLE'), findsOneWidget);
      expect(find.text('Filtro de Escaneo Normativo'), findsOneWidget);
      expect(find.text(BleProtocolConstants.serviceUuid), findsOneWidget);
    });

    testWidgets('Simulación de conexión y flujo ECG en Monitor', (WidgetTester tester) async {
      await tester.pumpWidget(createTestApp(
        appController: appController,
        themeController: themeController,
      ));
      await tester.pumpAndSettle();

      // Navegar a Monitor ECG
      await tester.tap(find.bySemanticsLabel('Monitor ECG'));
      await tester.pumpAndSettle();

      // Iniciar flujo demo
      await tester.tap(find.text('Iniciar flujo (Demostración local)'));
      await tester.pumpAndSettle();

      expect(appController.isConnected, isTrue);
      expect(appController.isStreaming, isTrue);
      expect(find.text('Pausar trazado (Demostración local)'), findsOneWidget);

      // Probar simulación de LEAD_OFF (electrodo desconectado)
      await tester.tap(find.byTooltip('Simular evento local LEAD_OFF (Demostración)'));
      await tester.pumpAndSettle();

      expect(appController.isLeadOff, isTrue);
      expect(find.byType(LeadOffWarningBanner), findsOneWidget);
      expect(find.textContaining('ELECTRODOS DESCONECTADOS (LEAD_OFF)'), findsOneWidget);

      // Quitar LEAD_OFF
      await tester.tap(find.byTooltip('Simular evento local LEAD_OFF (Demostración)'));
      await tester.pumpAndSettle();

      expect(appController.isLeadOff, isFalse);
      expect(find.byType(LeadOffWarningBanner), findsNothing);
    });

    testWidgets('Confirmación de alerta no modal (ack_alert)', (WidgetTester tester) async {
      await tester.pumpWidget(createTestApp(
        appController: appController,
        themeController: themeController,
      ));
      await tester.pumpAndSettle();

      // Navegar a Historial / Alertas
      await tester.tap(find.bySemanticsLabel('Historial'));
      await tester.pumpAndSettle();

      expect(appController.alerts.length, equals(2));
      expect(find.textContaining('Confirmar localmente (ack_alert demo)'), findsNWidgets(2));

      // Confirmar primera alerta
      await tester.tap(find.textContaining('Confirmar localmente (ack_alert demo)').first);      await tester.pumpAndSettle();

      expect(appController.alerts.length, equals(1));
    });

    testWidgets('Conmutación de temas (Claro / Oscuro)', (WidgetTester tester) async {
      await tester.pumpWidget(createTestApp(
        appController: appController,
        themeController: themeController,
      ));
      await tester.pumpAndSettle();

      // Navegar a Perfil (Ajustes)
      await tester.tap(find.bySemanticsLabel('Perfil'));
      await tester.pumpAndSettle();

      // Cambiar a modo oscuro
      themeController.setThemeMode(ThemeMode.dark);
      await tester.pumpAndSettle();

      expect(themeController.themeMode, equals(ThemeMode.dark));

      // Cambiar a modo claro
      themeController.setThemeMode(ThemeMode.light);
      await tester.pumpAndSettle();

      expect(themeController.themeMode, equals(ThemeMode.light));
    });

    testWidgets('Presencia de insignias de simulación y aviso regulatorio', (WidgetTester tester) async {
      await tester.pumpWidget(createTestApp(
        appController: appController,
        themeController: themeController,
      ));
      await tester.pumpAndSettle();

      expect(find.byType(SimulationBadge), findsWidgets);
      expect(find.text('DATOS SIMULADOS / DEMO'), findsWidgets);
    });
  });
}
