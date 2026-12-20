// منصة WebView وهمية لالتقاط «وضع القيادة» في flutter_test.
//
// محرّك التطبيق الحقيقي (WebGarageEngine) يعمل كما هو؛ لكن الصفحة هنا لا ترسم
// شيئاً: مكانها لون مفتاح أخضر صافٍ، وكل أمر يرسله التطبيق إلى المحرّك يُسجَّل
// حرفياً. بعد الالتقاط يعيد compositor/garage_replay.mjs تشغيل الأوامر نفسها
// في engine.html الحقيقي داخل Chrome، ويضع المجسّم مكان اللون الأخضر.
//
// تردّ الصفحة الوهمية كما تردّ الحقيقية: ready عند التحميل، وloaded بقدرات
// النموذج (مقيسة من المحرّك الحقيقي)، وstats عند السؤال عن الأداء.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import 'harness.dart';

/// لون المفتاح: لا يظهر في واجهة التطبيق.
const Color garageKeyColor = Color(0xFF00FF00);
final GlobalKey garageViewKey = GlobalKey(debugLabel: 'garage-view');

/// قدرات كل نموذج كما قاسها المحرّك الحقيقي (garage_replay.mjs probe).
Map<String, Object?> garageCapabilities = const {};

class GarageRecorder {
  GarageRecorder(this.chapter);
  final String chapter;
  final commands = <Map<String, Object?>>[];
  final shots = <Map<String, Object?>>[];
  DateTime? _start;

  void command(String cmd, Map<String, Object?> data) => commands.add({'cmd': cmd, 'data': data});

  void onShot(WidgetTester tester, String name) {
    final now = tester.binding.clock.now();
    _start ??= now;
    final view = find.byKey(garageViewKey);
    var rect = Rect.zero;
    if (view.evaluate().isNotEmpty) {
      final box = tester.renderObject(view) as RenderBox;
      if (box.attached && box.hasSize) rect = box.localToGlobal(Offset.zero) & box.size;
    }
    shots.add({
      'name': name,
      't': now.difference(_start!).inMicroseconds / 1000,
      'upTo': commands.length,
      'x': rect.left, 'y': rect.top, 'w': rect.width.round(), 'h': rect.height.round(),
    });
  }

  void save() {
    final file = File('$outDir/engine_$chapter.json')..createSync(recursive: true);
    file.writeAsStringSync(jsonEncode({'dpr': capturePixelRatio, 'commands': commands, 'shots': shots}));
  }
}

GarageRecorder? garageRecorder;

final RegExp _call = RegExp(r'^garageCommand\(("(?:[^"\\]|\\.)*"), (.*)\)$', dotAll: true);

class RecordingWebViewPlatform extends WebViewPlatform {
  @override
  PlatformWebViewController createPlatformWebViewController(PlatformWebViewControllerCreationParams params) =>
      _Controller(params);

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(PlatformNavigationDelegateCreationParams params) =>
      _Delegate(params);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(PlatformWebViewWidgetCreationParams params) => _Widget(params);

  @override
  PlatformWebViewCookieManager createPlatformCookieManager(PlatformWebViewCookieManagerCreationParams params) =>
      throw UnimplementedError();
}

class _Controller extends PlatformWebViewController {
  _Controller(super.params) : super.implementation();

  final Map<String, void Function(JavaScriptMessage)> _channels = {};

  void _post(Map<String, Object?> message) {
    final json = jsonEncode(message);
    // الصفحة الحقيقية ترد بعد أن يعود الأمر: رد غير متزامن.
    Future<void>.delayed(Duration.zero, () {
      for (final c in _channels.values) {
        c(JavaScriptMessage(message: json));
      }
    });
  }

  @override
  Future<void> loadHtmlString(String html, {String? baseUrl}) async {
    _post({'type': 'ready', 'renderer': 'webgl2'});
  }

  @override
  Future<void> runJavaScript(String javaScript) async {
    final m = _call.firstMatch(javaScript.trim());
    if (m == null) return;
    final cmd = jsonDecode(m.group(1)!) as String;
    final data = Map<String, Object?>.from(jsonDecode(m.group(2)!) as Map);
    garageRecorder?.command(cmd, data);
    switch (cmd) {
      case 'endLoad':
        _post({'type': 'loaded', 'token': data['token'], 'capabilities': garageCapabilities});
      case 'requestStats':
        _post({'type': 'stats', 'id': data['id'], 'stats': {'fps': 60, 'drawCalls': 120}});
    }
  }

  @override
  Future<void> addJavaScriptChannel(JavaScriptChannelParams javaScriptChannelParams) async {
    _channels[javaScriptChannelParams.name] = javaScriptChannelParams.onMessageReceived;
  }

  @override
  Future<void> removeJavaScriptChannel(String javaScriptChannelName) async => _channels.remove(javaScriptChannelName);
  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async {}
  @override
  Future<void> setPlatformNavigationDelegate(PlatformNavigationDelegate handler) async {}
  @override
  Future<void> enableZoom(bool enabled) async {}
  @override
  Future<void> setBackgroundColor(Color color) async {}
  @override
  Future<void> setOnPlatformPermissionRequest(void Function(PlatformWebViewPermissionRequest request) onPermissionRequest) async {}
  @override
  Future<void> setOnConsoleMessage(void Function(JavaScriptConsoleMessage consoleMessage) onConsoleMessage) async {}
  @override
  Future<void> setVerticalScrollBarEnabled(bool enabled) async {}
  @override
  Future<void> setHorizontalScrollBarEnabled(bool enabled) async {}
  @override
  Future<void> setUserAgent(String? userAgent) async {}
}

class _Delegate extends PlatformNavigationDelegate {
  _Delegate(super.params) : super.implementation();
  @override
  Future<void> setOnNavigationRequest(NavigationRequestCallback onNavigationRequest) async {}
  @override
  Future<void> setOnPageStarted(PageEventCallback onPageStarted) async {}
  @override
  Future<void> setOnPageFinished(PageEventCallback onPageFinished) async {}
  @override
  Future<void> setOnProgress(ProgressCallback onProgress) async {}
  @override
  Future<void> setOnWebResourceError(WebResourceErrorCallback onWebResourceError) async {}
  @override
  Future<void> setOnUrlChange(UrlChangeCallback onUrlChange) async {}
  @override
  Future<void> setOnHttpAuthRequest(HttpAuthRequestCallback onHttpAuthRequest) async {}
  @override
  Future<void> setOnHttpError(HttpResponseErrorCallback onHttpError) async {}
  @override
  Future<void> setOnSSlAuthError(SslAuthErrorCallback onSslAuthError) async {}
}

class _Widget extends PlatformWebViewWidget {
  _Widget(super.params) : super.implementation();
  @override
  Widget build(BuildContext context) => ColoredBox(key: garageViewKey, color: garageKeyColor, child: const SizedBox.expand());
}
