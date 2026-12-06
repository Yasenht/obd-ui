/// إشعارات نظام التشغيل (خارج التطبيق) مع أصوات مختلفة للتحذير والحرج.
///
/// واجهة مجردة [SystemNotifier] حتى يبقى منطق التسليم قابلاً للاختبار؛
/// التنفيذ الفعلي [LocalSystemNotifier] فوق `flutter_local_notifications`،
/// و[NoopSystemNotifier] للاختبارات والمنصات غير المدعومة.
///
/// أي فشل في الإضافة (منصة غير مدعومة، إذن مرفوض، MissingPluginException)
/// لا يرمي: الإشعار داخل التطبيق يبقى المصدر المرجعي دائماً.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:path_provider/path_provider.dart';

import '../models/vehicle_notification.dart';

/// ما يُعرض في إشعار النظام.
class SystemAlert {
  const SystemAlert({
    required this.notificationId,
    required this.title,
    required this.body,
    required this.severity,
    this.sound = true,
    this.vibration = true,
    this.sticky = false,
  });

  /// معرّف التنبيه في `NotificationCenter` (يعود في النقر).
  final String notificationId;
  final String title;
  final String body;
  final NotificationSeverity severity;
  final bool sound;
  final bool vibration;

  /// حرج غير محلول: لا يُزال بالسحب ولا بالنقر حتى يُحل أو يُقرّ به.
  final bool sticky;

  bool get critical => severity == NotificationSeverity.critical;
}

/// نقر المستخدم على إشعار (أو أحد أزراره).
class SystemNotificationTap {
  const SystemNotificationTap(this.notificationId, {this.action});

  final String notificationId;

  /// null = النقر على الإشعار نفسه؛ [actionAcknowledge] = زر "تم".
  final String? action;

  static const String actionOpen = 'open';
  static const String actionAcknowledge = 'ack';
}

abstract class SystemNotifier {
  /// تهيئة القنوات والأصوات. آمن للاستدعاء المتكرر؛ يعيد false إن تعذّر.
  Future<bool> initialize();

  /// طلب إذن الإشعارات (Android 13+/iOS) — بطلب صريح فقط.
  Future<bool> requestPermission();

  /// null = غير معروف.
  Future<bool?> permissionGranted();

  Future<void> show(SystemAlert alert);
  Future<void> cancel(String notificationId);

  /// نقرات المستخدم على الإشعارات أثناء عمل التطبيق.
  Stream<SystemNotificationTap> get taps;

  /// الإشعار الذي فتح التطبيق من حالة الإغلاق (إن وُجد) — يُستهلك مرة.
  Future<SystemNotificationTap?> takeLaunchTap();

  void dispose();
}

class NoopSystemNotifier implements SystemNotifier {
  NoopSystemNotifier();

  final List<SystemAlert> shown = <SystemAlert>[];
  final List<String> cancelled = <String>[];
  final StreamController<SystemNotificationTap> tapController =
      StreamController<SystemNotificationTap>.broadcast();

  @override
  Future<bool> initialize() async => false;
  @override
  Future<bool> requestPermission() async => false;
  @override
  Future<bool?> permissionGranted() async => null;
  @override
  Future<void> show(SystemAlert alert) async => shown.add(alert);
  @override
  Future<void> cancel(String notificationId) async =>
      cancelled.add(notificationId);
  @override
  Stream<SystemNotificationTap> get taps => tapController.stream;
  @override
  Future<SystemNotificationTap?> takeLaunchTap() async => null;
  @override
  void dispose() => unawaited(tapController.close());
}

/// معرّف رقمي ثابت لإشعار النظام من معرّف التنبيه النصي (FNV-1a).
int systemNotificationIdFor(String id) {
  var hash = 0x811c9dc5;
  for (final unit in id.codeUnits) {
    hash ^= unit;
    hash = (hash +
            (hash << 1) +
            (hash << 4) +
            (hash << 7) +
            (hash << 8) +
            (hash << 24)) &
        0xFFFFFFFF;
  }
  // يبقى موجباً ضمن int32 ويُستبعد 4711 (إشعار الخدمة الأمامية).
  final value = hash & 0x7FFFFFFF;
  return value == 4711 ? 4712 : value;
}

class LocalSystemNotifier implements SystemNotifier {
  LocalSystemNotifier({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  final StreamController<SystemNotificationTap> _taps =
      StreamController<SystemNotificationTap>.broadcast();
  Future<bool>? _initializing;
  bool _ready = false;

  static const String criticalSound = 'drivescope_critical';
  static const String warningSound = 'drivescope_warning';

  // القناة تحدد الصوت والاهتزاز على Android 8+ ولا تتغير بعد إنشائها،
  // لذا لكل تركيبة قناتها؛ الإصدار في المعرّف يسمح بتغييرها مستقبلاً.
  static const String channelCritical = 'ds_alert_critical_v1';
  static const String channelWarning = 'ds_alert_warning_v1';
  static const String channelVibrate = 'ds_alert_vibrate_v1';
  static const String channelSilent = 'ds_alert_silent_v1';

  static final Int64List _criticalPattern =
      Int64List.fromList(<int>[0, 700, 250, 700, 250, 1100]);
  static final Int64List _warningPattern =
      Int64List.fromList(<int>[0, 300, 200, 300]);

  @override
  Stream<SystemNotificationTap> get taps => _taps.stream;

  bool get _supported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  @override
  Future<bool> initialize() => _initializing ??= _initialize();

  Future<bool> _initialize() async {
    if (!_supported) return false;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_drivescope'),
          // الإذن يُطلب صراحةً لاحقاً (requestPermission)، لا عند الإقلاع.
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestSoundPermission: false,
            requestBadgePermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: _onResponse,
      );
      if (Platform.isAndroid) await _createChannels();
      if (Platform.isIOS) await _installIosSounds();
      _ready = true;
    } catch (error) {
      debugPrint('SystemNotifier: init failed: $error');
      _ready = false;
    }
    return _ready;
  }

  void _onResponse(NotificationResponse response) {
    final id = response.payload;
    if (id == null || id.isEmpty || _taps.isClosed) return;
    _taps.add(SystemNotificationTap(id, action: response.actionId));
  }

  Future<void> _createChannels() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return;
    await android.createNotificationChannel(AndroidNotificationChannel(
      channelCritical,
      'تنبيهات حرجة',
      description: 'أعطال وحالات حرجة تستدعي التوقف — صوت إنذار مميز.',
      importance: Importance.max,
      sound: const RawResourceAndroidNotificationSound(criticalSound),
      vibrationPattern: _criticalPattern,
    ));
    await android.createNotificationChannel(AndroidNotificationChannel(
      channelWarning,
      'تحذيرات المركبة',
      description: 'أعطال جديدة وقراءات غير طبيعية — صوت تحذير.',
      importance: Importance.high,
      sound: const RawResourceAndroidNotificationSound(warningSound),
      vibrationPattern: _warningPattern,
    ));
    await android.createNotificationChannel(AndroidNotificationChannel(
      channelVibrate,
      'تنبيهات بالاهتزاز فقط',
      description: 'يُستخدم حين تعطّل الصوت وتُبقي الاهتزاز.',
      importance: Importance.high,
      playSound: false,
      vibrationPattern: _warningPattern,
    ));
    await android.createNotificationChannel(const AndroidNotificationChannel(
      channelSilent,
      'تنبيهات صامتة',
      description: 'يُستخدم حين تعطّل الصوت والاهتزاز.',
      importance: Importance.high,
      playSound: false,
      enableVibration: false,
    ));
  }

  /// iOS يقرأ أصوات الإشعارات المحلية من `Library/Sounds` في حاوية
  /// التطبيق أيضاً — نسخها من أصول Flutter يغني عن تعديل مشروع Xcode.
  Future<void> _installIosSounds() async {
    try {
      final library = await getLibraryDirectory();
      final dir = Directory('${library.path}/Sounds');
      if (!dir.existsSync()) dir.createSync(recursive: true);
      for (final name in const <String>[criticalSound, warningSound]) {
        final file = File('${dir.path}/$name.wav');
        if (file.existsSync()) continue;
        final data = await rootBundle.load('assets/sounds/$name.wav');
        await file.writeAsBytes(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
            flush: true);
      }
    } catch (error) {
      debugPrint('SystemNotifier: iOS sounds unavailable: $error');
    }
  }

  @override
  Future<bool> requestPermission() async {
    if (!await initialize()) return false;
    try {
      if (Platform.isAndroid) {
        final android = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        return await android?.requestNotificationsPermission() ?? false;
      }
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      return await ios?.requestPermissions(
              alert: true, sound: true, badge: true) ??
          false;
    } catch (error) {
      debugPrint('SystemNotifier: permission request failed: $error');
      return false;
    }
  }

  @override
  Future<bool?> permissionGranted() async {
    if (!await initialize()) return null;
    try {
      if (Platform.isAndroid) {
        final android = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        return await android?.areNotificationsEnabled();
      }
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      final options = await ios?.checkPermissions();
      return options?.isEnabled;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> show(SystemAlert alert) async {
    if (!await initialize()) return;
    final channel = alert.sound
        ? (alert.critical ? channelCritical : channelWarning)
        : (alert.vibration ? channelVibrate : channelSilent);
    final channelName = switch (channel) {
      channelCritical => 'تنبيهات حرجة',
      channelWarning => 'تحذيرات المركبة',
      channelVibrate => 'تنبيهات بالاهتزاز فقط',
      _ => 'تنبيهات صامتة',
    };
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        channel,
        channelName,
        importance: alert.critical ? Importance.max : Importance.high,
        priority: alert.critical ? Priority.max : Priority.high,
        category: alert.critical ? AndroidNotificationCategory.error : null,
        styleInformation: BigTextStyleInformation(alert.body),
        ongoing: alert.sticky,
        autoCancel: !alert.sticky,
        visibility: NotificationVisibility.public,
        ticker: alert.title,
        actions: <AndroidNotificationAction>[
          const AndroidNotificationAction(
            SystemNotificationTap.actionOpen,
            'عرض التفاصيل',
            showsUserInterface: true,
          ),
          if (alert.sticky)
            const AndroidNotificationAction(
              SystemNotificationTap.actionAcknowledge,
              'تم الاطلاع',
              showsUserInterface: true,
              cancelNotification: false,
            ),
        ],
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBanner: true,
        presentList: true,
        presentSound: alert.sound,
        sound: alert.sound
            ? '${alert.critical ? criticalSound : warningSound}.wav'
            : null,
        // timeSensitive يتطلب استحقاق Time Sensitive Notifications؛ بدونه
        // يعامله iOS كتنبيه عادي (لا يُرفض).
        interruptionLevel: alert.critical
            ? InterruptionLevel.timeSensitive
            : InterruptionLevel.active,
        threadIdentifier: 'vehicle-alerts',
      ),
    );
    try {
      await _plugin.show(
        id: systemNotificationIdFor(alert.notificationId),
        title: alert.title,
        body: alert.body,
        notificationDetails: details,
        payload: alert.notificationId,
      );
    } catch (error) {
      debugPrint('SystemNotifier: show failed: $error');
    }
  }

  @override
  Future<void> cancel(String notificationId) async {
    if (!_ready) return;
    try {
      await _plugin.cancel(id: systemNotificationIdFor(notificationId));
    } catch (error) {
      debugPrint('SystemNotifier: cancel failed: $error');
    }
  }

  @override
  Future<SystemNotificationTap?> takeLaunchTap() async {
    if (!await initialize()) return null;
    try {
      final details = await _plugin.getNotificationAppLaunchDetails();
      final response = details?.notificationResponse;
      final id = response?.payload;
      if (details?.didNotificationLaunchApp != true || id == null) return null;
      return SystemNotificationTap(id, action: response?.actionId);
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() => unawaited(_taps.close());
}
