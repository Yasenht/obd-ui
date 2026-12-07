/// إبقاء المراقبة تعمل حين يكون التطبيق في الخلفية أو الشاشة مقفلة.
///
/// ## ما تسمح به المنصات فعلاً
/// - **Android**: خدمة أمامية من نوع `connectedDevice` بإشعار دائم وقفل
///   تشغيل جزئي (partial wake lock) تُبقي عملية التطبيق — ومعها اتصال
///   البلوتوث الحالي ومؤقتات المراقبة في الـ isolate الرئيسي — حيّة. لا
///   isolate ثانٍ ولا اتصال بلوتوث ثانٍ: نفس الخدمات تعمل كما هي.
///   الخدمة تتوقف إن أغلق المستخدم التطبيق من قائمة التطبيقات الأخيرة
///   (`stopWithTask`) أو أوقفها النظام.
/// - **iOS**: لا يسمح بتنفيذ دوري حرّ في الخلفية؛ التطبيق يُعلَّق بعد ثوانٍ.
///   [supported] = false، وتُعرض الحالة "المراقبة في الخلفية غير متاحة"
///   بدل ادعاء أنها تعمل.
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

abstract class BackgroundMonitorHost {
  /// المنصة تدعم الإبقاء على المراقبة في الخلفية.
  bool get supported;

  /// الخدمة تعمل الآن (حسب آخر تأكيد).
  bool get running;

  Future<bool> start({required String title, required String text});
  Future<void> update({required String title, required String text});
  Future<void> stop();

  /// null = غير معروف/غير منطبق.
  Future<bool?> isIgnoringBatteryOptimizations();

  /// يفتح إعدادات تحسين البطارية (بطلب المستخدم فقط).
  Future<void> openBatteryOptimizationSettings();
}

class NoopBackgroundMonitorHost implements BackgroundMonitorHost {
  NoopBackgroundMonitorHost({this.supported = false});

  @override
  final bool supported;
  bool _running = false;
  final List<String> texts = <String>[];

  @override
  bool get running => _running;

  @override
  Future<bool> start({required String title, required String text}) async {
    if (!supported) return false;
    _running = true;
    texts.add(text);
    return true;
  }

  @override
  Future<void> update({required String title, required String text}) async {
    if (_running) texts.add(text);
  }

  @override
  Future<void> stop() async => _running = false;

  @override
  Future<bool?> isIgnoringBatteryOptimizations() async => null;

  @override
  Future<void> openBatteryOptimizationSettings() async {}
}

class ForegroundServiceMonitorHost implements BackgroundMonitorHost {
  ForegroundServiceMonitorHost();

  static const int serviceId = 4711;
  bool _initialized = false;
  bool _running = false;

  @override
  bool get supported => !kIsWeb && Platform.isAndroid;

  @override
  bool get running => _running;

  void _ensureInit() {
    if (_initialized) return;
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'ds_monitoring_v1',
        channelName: 'مراقبة المركبة',
        channelDescription: 'إشعار دائم أثناء مراقبة المركبة في الخلفية.',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: false,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        // لا مهمة في isolate منفصل: المؤقتات في الـ isolate الرئيسي تكفي
        // ما دامت العملية حيّة.
        eventAction: ForegroundTaskEventAction.nothing(),
        allowWakeLock: true,
        allowWifiLock: false,
        autoRunOnBoot: false,
        autoRunOnMyPackageReplaced: false,
        allowAutoRestart: false,
        stopWithTask: true,
      ),
    );
    _initialized = true;
  }

  @override
  Future<bool> start({required String title, required String text}) async {
    if (!supported) return false;
    try {
      _ensureInit();
      if (await FlutterForegroundTask.isRunningService) {
        _running = true;
        await update(title: title, text: text);
        return true;
      }
      final result = await FlutterForegroundTask.startService(
        serviceId: serviceId,
        serviceTypes: const <ForegroundServiceTypes>[
          ForegroundServiceTypes.connectedDevice,
        ],
        notificationTitle: title,
        notificationText: text,
      );
      // الحالة الفعلية لا نتيجة الطلب: "بدأت مسبقاً" تعني أنها تعمل.
      _running = result is ServiceRequestSuccess ||
          await FlutterForegroundTask.isRunningService;
      if (result is ServiceRequestFailure && !_running) {
        debugPrint('BackgroundMonitorHost: start failed: ${result.error}');
      }
    } catch (error) {
      debugPrint('BackgroundMonitorHost: start failed: $error');
      _running = false;
    }
    return _running;
  }

  @override
  Future<void> update({required String title, required String text}) async {
    if (!_running) return;
    try {
      await FlutterForegroundTask.updateService(
        notificationTitle: title,
        notificationText: text,
      );
    } catch (error) {
      debugPrint('BackgroundMonitorHost: update failed: $error');
    }
  }

  @override
  Future<void> stop() async {
    if (!supported || !_initialized) return;
    try {
      // يُتحقق من الخدمة نفسها لا من العلم المحلي وحده.
      if (_running || await FlutterForegroundTask.isRunningService) {
        await FlutterForegroundTask.stopService();
      }
    } catch (error) {
      debugPrint('BackgroundMonitorHost: stop failed: $error');
    }
    _running = false;
  }

  @override
  Future<bool?> isIgnoringBatteryOptimizations() async {
    if (!supported) return null;
    try {
      return await FlutterForegroundTask.isIgnoringBatteryOptimizations;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> openBatteryOptimizationSettings() async {
    if (!supported) return;
    try {
      await FlutterForegroundTask.openIgnoreBatteryOptimizationSettings();
    } catch (error) {
      debugPrint('BackgroundMonitorHost: settings unavailable: $error');
    }
  }
}
