// Prueba de humo básica para CardioAlertApp.

// ignore_for_file: depend_on_referenced_packages, deprecated_member_use

import 'package:flutter_test/flutter_test.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import 'package:ecg_monitor/main.dart';
import 'package:ecg_monitor/presentacion/componentes/componente_aviso_responsabilidad_medica.dart';
import 'mocks/mock_webview_platform.dart';

void main() {
  setUpAll(() {
    WebViewPlatform.instance = MockWebViewPlatform();
  });

  testWidgets('CardioAlertApp smoke test - Carga inicial y navegación', (WidgetTester tester) async {
    await tester.pumpWidget(const CardioAlertApp());
    await tester.pumpAndSettle();

    // Comprueba presencia del título de la aplicación
    expect(find.text('CardioAlert ESP32'), findsOneWidget);

    // Comprueba presencia del banner de aviso experimental obligatorio
    expect(find.byType(MedicalDisclaimerBanner), findsOneWidget);

    // Comprueba los 5 destinos de la barra de navegación iOS Premium
    expect(find.bySemanticsLabel('Inicio'), findsOneWidget);
    expect(find.bySemanticsLabel('Métricas'), findsOneWidget);
    expect(find.bySemanticsLabel('Monitor ECG'), findsOneWidget);
    expect(find.bySemanticsLabel('Historial'), findsOneWidget);
    expect(find.bySemanticsLabel('Perfil'), findsOneWidget);
  });
}
