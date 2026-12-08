// ignore_for_file: depend_on_referenced_packages
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import 'package:ecg_monitor/main.dart';
import 'mocks/mock_webview_platform.dart';

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
    WebViewPlatform.instance = MockWebViewPlatform();
  });

  testWidgets('CardioAlertApp smoke test - Carga inicial con 4 pestañas Material 3', (WidgetTester tester) async {
    await tester.pumpWidget(const CardioAlertApp());
    await tester.pumpAndSettle();

    // Comprueba presencia del título de la aplicación
    expect(find.text('CardioAlert'), findsWidgets);

    // Comprueba las 4 pestañas de navegación: Inicio, Monitor, Registros, Ajustes
    expect(find.text('Inicio'), findsOneWidget);
    expect(find.text('Monitor'), findsOneWidget);
    expect(find.text('Registros'), findsOneWidget);
    expect(find.text('Ajustes'), findsOneWidget);
  });
}
