// Mock mínimo de WebViewPlatform para pruebas de widget en CardioAlert ESP32.
//
// model_viewer_plus usa webview_flutter internamente. Los tests de widget
// se ejecutan sin plataforma nativa, por lo que se necesita un stub que
// satisfaga la aserción: WebViewPlatform.instance != null.
//
// Compatible con webview_flutter_platform_interface 2.15.1:
// - createPlatformWebViewController
// - createPlatformNavigationDelegate
// - createPlatformWebViewWidget

// ignore_for_file: depend_on_referenced_packages, deprecated_member_use

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

/// Registrar antes de los tests de widgets que involucren WebViews/model_viewer:
///
/// ```dart
/// setUpAll(() {
///   WebViewPlatform.instance = MockWebViewPlatform();
/// });
/// ```
class MockWebViewPlatform extends WebViewPlatform {
  @override
  PlatformWebViewController createPlatformWebViewController(
    PlatformWebViewControllerCreationParams params,
  ) =>
      _MockPlatformWebViewController(params);

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
    PlatformNavigationDelegateCreationParams params,
  ) =>
      _MockPlatformNavigationDelegate(params);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
    PlatformWebViewWidgetCreationParams params,
  ) =>
      _MockPlatformWebViewWidget(params);
}

// ─── Widget mínimo ────────────────────────────────────────────────────────────

class _MockPlatformWebViewWidget extends PlatformWebViewWidget {
  _MockPlatformWebViewWidget(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

// ─── Controlador mínimo ───────────────────────────────────────────────────────

class _MockPlatformWebViewController extends PlatformWebViewController {
  _MockPlatformWebViewController(super.params) : super.implementation();

  @override
  Future<void> addJavaScriptChannel(JavaScriptChannelParams params) async {}
  @override
  Future<bool> canGoBack() async => false;
  @override
  Future<bool> canGoForward() async => false;
  @override
  Future<void> clearCache() async {}
  @override
  Future<void> clearLocalStorage() async {}
  @override
  Future<String?> currentUrl() async => null;
  @override
  Future<void> enableZoom(bool enabled) async {}
  @override
  Future<Offset> getScrollPosition() async => Offset.zero;
  @override
  Future<String?> getTitle() async => null;
  @override
  Future<void> goBack() async {}
  @override
  Future<void> goForward() async {}
  @override
  Future<void> loadFile(String absoluteFilePath) async {}
  @override
  Future<void> loadFlutterAsset(String key) async {}
  @override
  Future<void> loadHtmlString(String html, {String? baseUrl}) async {}
  @override
  Future<void> loadRequest(LoadRequestParams params) async {}
  @override
  Future<void> reload() async {}
  @override
  Future<void> removeJavaScriptChannel(String javaScriptChannelName) async {}
  @override
  Future<void> runJavaScript(String javaScript) async {}
  @override
  Future<Object> runJavaScriptReturningResult(String javaScript) async => '';
  @override
  Future<void> scrollBy(int x, int y) async {}
  @override
  Future<void> scrollTo(int x, int y) async {}
  @override
  Future<void> setBackgroundColor(Color color) async {}
  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async {}
  @override
  Future<void> setPlatformNavigationDelegate(
      PlatformNavigationDelegate handler) async {}
  @override
  Future<void> setOnConsoleMessage(
      void Function(JavaScriptConsoleMessage) onConsoleMessage) async {}
  @override
  Future<void> setOnJavaScriptAlertDialog(
      Future<void> Function(JavaScriptAlertDialogRequest)
          onJavaScriptAlertDialog) async {}
  @override
  Future<void> setOnJavaScriptConfirmDialog(
      Future<bool> Function(JavaScriptConfirmDialogRequest)
          onJavaScriptConfirmDialog) async {}
  @override
  Future<void> setOnJavaScriptTextInputDialog(
      Future<String> Function(JavaScriptTextInputDialogRequest)
          onJavaScriptTextInputDialog) async {}
  @override
  Future<void> setUserAgent(String? userAgent) async {}
}

// ─── Delegate mínimo ─────────────────────────────────────────────────────────

class _MockPlatformNavigationDelegate extends PlatformNavigationDelegate {
  _MockPlatformNavigationDelegate(super.params) : super.implementation();

  @override
  Future<void> setOnHttpError(
      void Function(HttpResponseError) handler) async {}
  @override
  Future<void> setOnNavigationRequest(
      NavigationRequestCallback handler) async {}
  @override
  Future<void> setOnPageFinished(void Function(String) handler) async {}
  @override
  Future<void> setOnPageStarted(void Function(String) handler) async {}
  @override
  Future<void> setOnProgress(void Function(int) handler) async {}
  @override
  Future<void> setOnUrlChange(UrlChangeCallback handler) async {}
  @override
  Future<void> setOnWebResourceError(
      void Function(WebResourceError) handler) async {}
}
