import 'dart:async';

import 'package:flutter/material.dart';

import '../ble_obd_service.dart';
import '../controllers/app_controller.dart';
import '../controllers/app_controller_assistant.dart';
import '../controllers/app_scope.dart';
import '../models/sensor_anomaly.dart';
import '../models/vehicle_notification.dart';
import '../models/backend_analysis.dart' show AssistantLiveSnapshotMode;
import '../models/live_value.dart';
import '../models/vehicle_health.dart';
import '../models/vehicle_management.dart';
import '../obd_pid_catalog.dart';
import '../theme/app_colors.dart';
import '../widgets/app_motion.dart';
import '../widgets/common.dart';
import '../widgets/health_chart.dart';
import '../widgets/live_gauge.dart';
import 'home_widgets/vehicle_overview.dart'
    show buildNotificationsScreen, openMonitoringSettings;
import 'notifications_screen.dart'
    show MonitoringStatusStrip, notificationSeverityColor;
import 'vehicle_assistant_screen.dart';

/// لوحة البيانات الحية الكاملة (المواصفة §9 و§16.3).
///
/// تعرض فقط ما قرأه المتحكم فعلاً ([AppController.liveValues]) — لا قيم
/// مصطنعة ولا "مجالات طبيعية" عامة. القيمة تُعلَّم:
/// - "قديمة" إذا لم تُحدَّث خلال [AppController.liveStaleAfter].
/// - "خارج المجال الفيزيائي" إذا خرجت عن حدود ترميز الـ PID في الكتالوج.
///
/// قسم "البيانات الحية" في الرئيسية يبقى ملخصاً؛ هذه الشاشة هي اللوحة الكاملة.
class LiveDataScreen extends StatefulWidget {
  const LiveDataScreen({super.key, this.clock});

  /// مصدر الوقت الحالي (للاختبارات). الافتراضي [DateTime.now].
  final DateTime Function()? clock;

  /// أقصى عدد للمقاييس المفضلة المعروضة في الصف العلوي.
  static const int maxFavorites = 6;

  /// أقل عدد قراءات محفوظة لعرض مقارنة "المتوسط التاريخي مقابل الحالي".
  static const int minHistorySamples = 5;

  /// مفاتيح المفضلة بترتيب ثابت: حسب ترتيب القراءات الحالية ثم المفاتيح
  /// غير المقروءة أبجدياً، حتى [maxFavorites]. مشترك بين صف المفضلة هنا
  /// وصفحة المقاييس المفضلة في الرئيسية (نفس الترتيب في المكانين).
  static List<String> orderedFavorites(AppController controller) {
    final favorites = controller.favoriteLiveKeys;
    final values = controller.liveValues;
    final read = {for (final v in values) v.key};
    return <String>[
      ...values.map((v) => v.key).where(favorites.contains),
      ...(favorites.where((k) => !read.contains(k)).toList()..sort()),
    ].take(maxFavorites).toList();
  }

  @override
  State<LiveDataScreen> createState() => _LiveDataScreenState();
}

const String _allFilter = 'all';
const String _otherFilter = 'other';

/// المفاتيح المتاحة مع فيرموير v1 (المسار القديم في المتحكم).
const Set<String> _legacyKeys = <String>{
  HealthSensorKeys.rpm,
  HealthSensorKeys.speed,
  HealthSensorKeys.coolant,
  HealthSensorKeys.battery,
};

class _LiveDataScreenState extends State<LiveDataScreen> {
  Timer? _ticker;
  String _filter = _allFilter;
  String? _recordingsVehicleId;
  bool _recordingsRequested = false;
  bool _stopping = false;

  DateTime _now() => (widget.clock ?? DateTime.now)();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = context.controller;
    final vehicleId = controller.healthVehicleId;
    if (!_recordingsRequested || vehicleId != _recordingsVehicleId) {
      _recordingsRequested = true;
      _recordingsVehicleId = vehicleId;
      unawaited(controller.loadLiveRecordings());
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  /// مؤقّت ثانية واحدة لتحديث "منذ Xث" وعلامات القِدم ومدة التسجيل —
  /// يعمل فقط أثناء القراءة الحية أو التسجيل.
  void _syncTicker(bool active) {
    if (active && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!active && _ticker != null) {
      _ticker!.cancel();
      _ticker = null;
    }
  }

  Future<void> _stopRecording(AppController controller) async {
    if (_stopping) return;
    setState(() => _stopping = true);
    final summary = await controller.stopLiveRecording();
    if (!mounted) return;
    setState(() => _stopping = false);
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      content: Text(summary == null
          ? 'انتهى التسجيل دون حفظ: لا توجد عينات أو لم تُحدَّد مركبة.'
          : 'حُفظ التسجيل على هذا الجهاز '
              '(${summary['sampleCount'] ?? 0} عينة).'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    _syncTicker(controller.liveEnabled ||
        controller.liveRecording ||
        controller.liveValues.isNotEmpty);
    final now = _now();

    return Scaffold(
      appBar: AppBar(
        title: const Text('البيانات الحية'),
        actions: [
          // §11: لوحة البيانات الحية ← المساعد مع لقطة القراءات الحالية
          // (من القيم المقروءة أصلاً — لا أوامر OBD إضافية).
          AskAssistantButton(
            source: 'live_data_dashboard',
            compact: true,
            attachments: (c, language) => [c.assistantLiveSnapshot(language)],
            promptAr: 'حلّل قراءاتي الحالية وقارنها بالمعتاد لمركبتي.',
            promptEn:
                "Analyse my current readings and compare them with my vehicle's normal.",
          ),
          Tooltip(
            message: controller.autoLiveCollection
                ? 'إيقاف الجمع التلقائي للبيانات الحية'
                : 'تشغيل الجمع التلقائي للبيانات الحية',
            child: Switch(
              value: controller.autoLiveCollection,
              // قبل الاتصال يبقى معطّلاً كما كان؛ التفضيل متاح في إعدادات
              // المراقبة.
              onChanged: controller.connected
                  ? (value) =>
                      unawaited(controller.setAutoLiveCollection(value))
                  : null,
            ),
          ),
          const SizedBox(width: 6),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(50),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: _CommunicationChip(controller: controller),
                  ),
                ),
                const SizedBox(width: 8),
                _RecordButton(
                  controller: controller,
                  now: now,
                  stopping: _stopping,
                  onStop: () => _stopRecording(controller),
                ),
              ],
            ),
          ),
        ),
      ),
      body: _buildBody(context, controller, now),
    );
  }

  Widget _buildBody(
    BuildContext context,
    AppController controller,
    DateTime now,
  ) {
    final values = controller.liveValues;
    final children = <Widget>[];

    void add(Widget child) {
      if (children.isNotEmpty) children.add(const SizedBox(height: 12));
      children.add(MotionEntrance(
        index: children.length ~/ 2,
        child: child,
      ));
    }

    add(MonitoringStatusStrip(
      status: controller.monitoringStatus,
      onTap: () => openMonitoringSettings(context),
    ));
    final stateCard = _stateCard(controller, values.isNotEmpty);
    if (stateCard != null) add(stateCard);
    if (controller.connected &&
        controller.liveEnabled &&
        controller.ecuCommunicating == false) {
      add(const _NoteCard(
        icon: Icons.portable_wifi_off_rounded,
        color: AppColors.warning,
        text: 'جهاز OBD متصل بالبلوتوث لكن وحدة التحكم (ECU) لا ترد على طلبات '
            'البيانات الحية — غالباً المفتاح أو المحرك متوقف. تُعاد المحاولة '
            'تلقائياً، والقيم المعروضة تُعلَّم "قديمة" حتى يعود التواصل.',
      ));
    }

    if (controller.liveError != null && controller.liveEnabled) {
      add(ErrorBanner(message: controller.liveError!));
    }
    final firmwareNote = _firmwareNote(controller);
    if (firmwareNote != null) add(firmwareNote);
    if (controller.connected &&
        controller.liveEnabled &&
        (controller.vehicleLink == VehicleLinkState.noResponse ||
            controller.vehicleLink == VehicleLinkState.standby)) {
      add(_NoteCard(
        icon: Icons.link_off_rounded,
        color: AppColors.warning,
        text: 'الجهاز متصل عبر Bluetooth لكن ${controller.vehicleLink.label}؛ '
            'ستتوقف القيم عن التحديث وتُعلَّم "قديمة" حتى يعود التواصل.',
      ));
    }

    if (values.isNotEmpty) {
      final history = _HistoryIndex(controller.healthReadings);
      add(_StatusStrip(controller: controller, values: values, now: now));
      add(_FavoritesSection(
        controller: controller,
        values: values,
        now: now,
        onOpen: (key) => _openDetails(context, key),
        onToggleFavorite: (key) => _toggleFavorite(context, controller, key),
      ));
      add(_SensorsSection(
        controller: controller,
        values: values,
        now: now,
        history: history,
        filter: _filter,
        onFilter: (value) => setState(() => _filter = value),
        onOpen: (key) => _openDetails(context, key),
        onToggleFavorite: (key) => _toggleFavorite(context, controller, key),
      ));
    }

    if (controller.connected &&
        controller.firmwareV2 &&
        controller.liveSupportedPids.isNotEmpty) {
      add(_SupportedPidsSection(controller: controller, values: values));
    }
    if (controller.connected && controller.firmwareV2) {
      final paused = controller.livePausedPids.toList()..sort();
      add(_NoteCard(
        icon: Icons.info_outline_rounded,
        color: Palette.of(context).textMuted,
        text: 'تُقرأ فقط القيم التي تعلن المركبة دعمها. ضغط زيت المحرك وحرارة '
            'ناقل الحركة وضغط الإطارات ليست ضمن قراءات OBD-II القياسية، '
            'فتُغطّى بأكواد الأعطال المرتبطة بها.'
            '${paused.isEmpty ? '' : '\nمؤجلة مؤقتاً لعدم الرد رغم إعلان دعمها: '
                '${paused.map((p) => '0x${p.toRadixString(16).padLeft(2, '0').toUpperCase()}').join('، ')}.'}',
      ));
    }

    add(_RecordingsSection(
      controller: controller,
      now: now,
      stopping: _stopping,
      onStop: () => _stopRecording(controller),
    ));

    return ListView(padding: kScreenPadding, children: children);
  }

  // ---------------------------------------------------------------- الحالات

  Widget? _stateCard(AppController controller, bool hasValues) {
    final previous = hasValues
        ? '\nالقيم المعروضة أدناه آخر ما قُرئ في هذه الجلسة وهي قديمة.'
        : '';
    if (!controller.connected) {
      return _StateCard(
        icon: Icons.bluetooth_disabled_rounded,
        title: 'غير متصل بجهاز التشخيص',
        message: 'اتصل بجهاز Freematics ONE+ عبر Bluetooth من الشاشة '
            'الرئيسية لبدء القراءة الحية.$previous',
      );
    }
    if (!controller.canDiagnose) {
      final (title, message) = _blockReason(controller);
      return _StateCard(
        icon: Icons.directions_car_filled_outlined,
        title: title,
        message: '$message$previous',
      );
    }
    if (!controller.autoLiveCollection) {
      // إيقاف صريح من المستخدم فقط — الجمع لا يحتاج أي زر في الحالة العادية.
      return _StateCard(
        icon: Icons.pause_circle_outline_rounded,
        title: 'الجمع التلقائي متوقف بطلبك',
        message: 'أوقفت جمع البيانات الحية التلقائي؛ تنبيهات الحساسات لا تعمل '
            'حتى تعيد تشغيله.$previous',
        action: SizedBox(
          height: 44,
          child: ElevatedButton.icon(
            onPressed: () => unawaited(controller.setAutoLiveCollection(true)),
            icon: const Icon(Icons.play_arrow_rounded, size: 20),
            label: const Text('تشغيل الجمع التلقائي'),
          ),
        ),
      );
    }
    if (!controller.liveEnabled) {
      return _StateCard(
        icon: Icons.sync_rounded,
        title: 'يبدأ الجمع تلقائياً',
        message: 'يبدأ جمع البيانات الحية تلقائياً فور تأكيد التواصل مع '
            'وحدة التحكم في المركبة — لا حاجة لأي إجراء.$previous',
      );
    }
    if (!hasValues) {
      return _StateCard(
        icon: Icons.hourglass_top_rounded,
        title: 'بانتظار أول القيم',
        message: controller.liveFetching
            ? 'جارٍ الاستطلاع من المركبة...'
            : 'ستظهر القيم بعد أول رد من وحدة التحكم (ECU).',
        footer: controller.liveFetching
            ? const Padding(
                padding: EdgeInsets.only(top: 4),
                child: MotionSkeleton(height: 56),
              )
            : null,
      );
    }
    return null;
  }

  (String, String) _blockReason(AppController controller) {
    final details = controller.vehicleDetails;
    final registered = details != null &&
        details.id.trim().isNotEmpty &&
        VehicleVin.isValid(details.vin);
    if (!registered) {
      return (
        'لا توجد مركبة مسجّلة مختارة',
        'اختر مركبة مسجّلة أو سجّل مركبة بالاسم ورقم الهيكل (VIN) حتى '
            'تُربط القراءات الحية بها.',
      );
    }
    if (controller.vinMismatch) {
      return (
        'رقم الهيكل لا يطابق المركبة المختارة',
        'رقم الهيكل المقروء من المركبة يختلف عن المركبة المختارة. اختر '
            'المركبة الصحيحة قبل بدء القراءة.',
      );
    }
    if (controller.vehicleUnsupported) {
      return (
        'المركبة غير مدعومة',
        'القراءة الحية متاحة لمركبات سنة ${AppController.minObdYear} '
            'فأحدث فقط.',
      );
    }
    return (
      'لا يمكن بدء القراءة الآن',
      'تحقق من الاتصال بالجهاز ومن المركبة المختارة.',
    );
  }

  Widget? _firmwareNote(AppController controller) {
    if (!controller.connected || controller.firmwareV2) return null;
    final info = controller.firmwareInfo;
    final text = info == null
        ? 'لم يُعرف إصدار فيرموير الجهاز بعد؛ تُستخدم القراءة الأساسية '
            '(4 قيم، كل 5 ثوانٍ) إلى أن يُعرف.'
        : 'فيرموير الجهاز لا يدعم بروتوكول v2 '
            '(${info.isLegacy ? 'BLE v1' : 'بلا تمرير OBD'})؛ القراءة الحية '
            'تقتصر على 4 قيم: دوران المحرك، السرعة، حرارة سائل التبريد، '
            'وجهد البطارية المقاس بالجهاز — كل 5 ثوانٍ. حدّث الفيرموير '
            'لعرض كل PIDs التي تدعمها المركبة.';
    return _NoteCard(
      icon: Icons.memory_rounded,
      color: Palette.of(context).onPrimary,
      text: text,
    );
  }

  // ---------------------------------------------------------- الإجراءات

  void _toggleFavorite(
    BuildContext context,
    AppController controller,
    String key,
  ) {
    final favorites = controller.favoriteLiveKeys;
    if (!favorites.contains(key) &&
        favorites.length >= LiveDataScreen.maxFavorites) {
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(const SnackBar(
        content: Text('المفضلة ممتلئة (6 مقاييس). أزل نجمة أحدها أولاً.'),
      ));
      return;
    }
    unawaited(controller.toggleFavoriteLive(key));
  }

  void _openDetails(BuildContext context, String key) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => _LiveValueSheet(
        valueKey: key,
        clock: _now,
        onToggleFavorite: (key) =>
            _toggleFavorite(context, context.controller, key),
      ),
    );
  }
}

// ============================================================
// أدوات تنسيق مشتركة
// ============================================================

String _clock(DateTime time) => LiveLineChartPainter.clock(time);

String _ago(DateTime at, DateTime now) {
  final seconds = now.difference(at).inSeconds;
  if (seconds < 1) return 'الآن';
  if (seconds < 60) return 'منذ $secondsث';
  if (seconds < 3600) return 'منذ ${seconds ~/ 60} د';
  return 'عند ${_clock(at)}';
}

String _fmtNum(num value) {
  final v = value.toDouble();
  if (!v.isFinite) return '—';
  if (v == v.roundToDouble()) return v.round().toString();
  if (v.abs() >= 100) return v.toStringAsFixed(0);
  if (v.abs() >= 10) return v.toStringAsFixed(1);
  return v.toStringAsFixed(2);
}

String _elapsed(Duration duration) {
  final d = duration.isNegative ? Duration.zero : duration;
  String two(int n) => n.toString().padLeft(2, '0');
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  final s = d.inSeconds.remainder(60);
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
}

PidDefinition? _definitionOf(LiveValue value) =>
    (value.pid != null ? PidCatalog.of(value.pid!) : null) ??
    PidCatalog.byKey(value.key);

/// المجال الفيزيائي للـ PID (null إن لم يُعرّف في الكتالوج).
({double min, double max})? _physicalRange(PidDefinition? definition) {
  final min = definition?.min;
  final max = definition?.max;
  if (min == null || max == null || !(max > min)) return null;
  return (min: min, max: max);
}

/// قيمة خارج حدود الترميز الفيزيائية = غير صالحة (وليست "غير طبيعية").
bool _isInvalid(LiveValue value) {
  final range = _physicalRange(_definitionOf(value));
  if (range == null) return false;
  return value.value < range.min || value.value > range.max;
}

bool _isStale(LiveValue value, DateTime now) =>
    value.isStaleAt(now, AppController.liveStaleAfter);

String _filterKeyOf(LiveValue value) => value.category?.name ?? _otherFilter;

String _filterLabel(String filter) {
  if (filter == _allFilter) return 'الكل';
  if (filter == _otherFilter) return 'أخرى';
  return PidCategory.values.firstWhere((c) => c.name == filter).label;
}

/// نص القيمة مع وحدتها؛ الأرقام LTR دائماً.
class _ValueText extends StatelessWidget {
  const _ValueText({
    required this.value,
    required this.unit,
    this.size = 20,
    this.color,
  });

  final String value;
  final String unit;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Text.rich(
      TextSpan(children: [
        TextSpan(
          text: value,
          style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.w800,
            color: color ?? palette.text,
          ),
        ),
        if (unit.isNotEmpty)
          TextSpan(
            text: ' $unit',
            style: TextStyle(
              fontSize: size * 0.6,
              fontWeight: FontWeight.w600,
              color: palette.textMuted,
            ),
          ),
      ]),
      textDirection: LiveGauge.unitDirection(unit),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(
      {super.key, required this.label, required this.color, this.icon});

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: color),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: AppFontSize.micro,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// شارة المصدر: ECU (PID من وحدة التحكم) أو الجهاز (مقاس بـ Freematics).
class _SourceBadge extends StatelessWidget {
  const _SourceBadge({required this.source});
  final String source;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    if (source == 'calculated') {
      return _Badge(
        label: 'محسوب',
        icon: Icons.functions_rounded,
        color: palette.textMuted,
      );
    }
    return source == 'adapter'
        ? _Badge(
            label: 'الجهاز',
            icon: Icons.developer_board_rounded,
            color: palette.textMuted,
          )
        : _Badge(
            label: 'ECU',
            icon: Icons.memory_rounded,
            color: palette.onPrimary,
          );
  }
}

List<Widget> _conditionBadges(LiveValue value, DateTime now) => [
      if (_isInvalid(value))
        const _Badge(
          label: 'خارج المجال الفيزيائي',
          icon: Icons.error_outline_rounded,
          color: AppColors.error,
        ),
      if (_isStale(value, now))
        const _Badge(
          label: 'قديمة',
          icon: Icons.history_toggle_off_rounded,
          color: AppColors.warning,
        ),
    ];

/// ملاحظة توضيحية لمفتاحَي الجهد حتى لا يُفهم أنهما القياس نفسه.
String? _voltageNote(String key) {
  if (key == HealthSensorKeys.battery) {
    return 'يقيسه جهاز Freematics من منفذ OBD مباشرة — ليس قراءة من ECU.';
  }
  if (key == HealthSensorKeys.controlVoltage) {
    return 'جهد تُبلغ عنه وحدة التحكم (ECU) عبر PID 0x42 — قد يختلف عن جهد '
        'البطارية الذي يقيسه الجهاز.';
  }
  return null;
}

BoxDecoration _cardDecoration(Palette palette, {Color? borderColor}) =>
    BoxDecoration(
      color: palette.card,
      borderRadius: BorderRadius.circular(kRadiusSmall),
      border: Border.all(color: borderColor ?? palette.border),
    );

// ============================================================
// المقارنة التاريخية
// ============================================================

class _HistoricalStats {
  const _HistoricalStats({
    required this.count,
    required this.mean,
    required this.min,
    required this.max,
    this.from,
    this.to,
  });

  final int count;
  final double mean;
  final double min;
  final double max;
  final DateTime? from;
  final DateTime? to;

  bool get sufficient => count >= LiveDataScreen.minHistorySamples;
}

/// فهرسة القراءات المحفوظة حسب المفتاح مرة واحدة لكل بناء.
class _HistoryIndex {
  _HistoryIndex(List<SensorReading> readings) {
    for (final reading in readings) {
      _byKey.putIfAbsent(reading.key, () => <SensorReading>[]).add(reading);
    }
  }

  final Map<String, List<SensorReading>> _byKey =
      <String, List<SensorReading>>{};

  /// قراءات محفوظة قبل أقدم نقطة معروفة من الجلسة الحالية، حتى لا تُقارَن
  /// القيمة الحالية بنفسها.
  _HistoricalStats statsFor(LiveValue value) {
    final history = value.history;
    final cutoff = history.isEmpty ? value.updatedAt : history.first.at;
    var count = 0;
    var sum = 0.0;
    var min = double.infinity;
    var max = double.negativeInfinity;
    DateTime? from;
    DateTime? to;
    for (final reading in _byKey[value.key] ?? const <SensorReading>[]) {
      if (!reading.recordedAt.isBefore(cutoff)) continue;
      final v = reading.value.toDouble();
      count++;
      sum += v;
      if (v < min) min = v;
      if (v > max) max = v;
      if (from == null || reading.recordedAt.isBefore(from)) {
        from = reading.recordedAt;
      }
      if (to == null || reading.recordedAt.isAfter(to)) to = reading.recordedAt;
    }
    return _HistoricalStats(
      count: count,
      mean: count == 0 ? 0 : sum / count,
      min: min,
      max: max,
      from: from,
      to: to,
    );
  }
}

// ============================================================
// شريط التطبيق: التواصل مع المركبة + زر التسجيل
// ============================================================

class _CommunicationChip extends StatelessWidget {
  const _CommunicationChip({required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    if (!controller.connected) {
      return StatusPill(status: controller.status, compact: true);
    }
    final palette = Palette.of(context);
    final link = controller.vehicleLink;
    final (color, icon) = switch (link) {
      VehicleLinkState.active => (
          palette.isDark ? AppColors.oliveLight : AppColors.success,
          Icons.link_rounded,
        ),
      VehicleLinkState.noResponse => (
          AppColors.warning,
          Icons.link_off_rounded
        ),
      VehicleLinkState.standby => (AppColors.warning, Icons.bedtime_outlined),
      VehicleLinkState.unknown => (
          palette.textMuted,
          Icons.help_outline_rounded,
        ),
    };
    return Semantics(
      label: 'التواصل مع المركبة: ${link.label}',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: color.withValues(alpha: 0.30)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                link.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: AppFontSize.micro,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecordButton extends StatelessWidget {
  const _RecordButton({
    required this.controller,
    required this.now,
    required this.stopping,
    required this.onStop,
  });

  final AppController controller;
  final DateTime now;
  final bool stopping;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    if (!controller.liveRecording) {
      return OutlinedButton.icon(
        style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
        onPressed: controller.canDiagnose && !stopping
            ? controller.startLiveRecording
            : null,
        icon: Icon(
          Icons.fiber_manual_record_rounded,
          size: 14,
          color: controller.canDiagnose ? AppColors.error : null,
        ),
        label: const Text('تسجيل'),
      );
    }
    final started = controller.liveRecordingStartedAt;
    final elapsed =
        started == null ? '--:--' : _elapsed(now.difference(started));
    return Semantics(
      label: 'إيقاف التسجيل: $elapsed، '
          '${controller.liveRecordedSampleCount} عينة',
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          visualDensity: VisualDensity.compact,
          backgroundColor: AppColors.error,
          foregroundColor: Colors.white,
        ),
        onPressed: stopping ? null : onStop,
        icon: const Icon(Icons.stop_rounded, size: 16),
        label: Text(
          '$elapsed • ${controller.liveRecordedSampleCount}',
          textDirection: TextDirection.ltr,
        ),
      ),
    );
  }
}

// ============================================================
// بطاقات الحالة والملاحظات
// ============================================================

class _StateCard extends StatelessWidget {
  const _StateCard({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
    this.footer,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            EmptyState(
              icon: icon,
              title: title,
              message: message,
              action: action,
              compact: true,
            ),
            if (footer != null) footer!,
          ],
        ),
      ),
    );
  }
}

class _NoteCard extends StatelessWidget {
  const _NoteCard({
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(kRadiusSmall),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                  fontSize: AppFontSize.caption,
                  height: 1.5,
                  color: palette.text),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// شريط الحالة: آخر تحديث + أعداد
// ============================================================

class _StatusStrip extends StatelessWidget {
  const _StatusStrip({
    required this.controller,
    required this.values,
    required this.now,
  });

  final AppController controller;
  final List<LiveValue> values;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final stale = values.where((v) => _isStale(v, now)).length;
    final supported = controller.liveSupportedPids.length;
    final last = controller.liveLastUpdate;
    final status = !controller.liveEnabled
        ? 'الجمع متوقف'
        : controller.liveFetching
            ? 'جارٍ القراءة...'
            : 'جمع تلقائي كل ~${controller.liveRefreshInterval.inSeconds} ث';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _MiniStat(
              label: 'قيم مقروءة',
              value: '${values.length}',
              icon: Icons.sensors_rounded,
            ),
            const SizedBox(width: 8),
            _MiniStat(
              label: 'PIDs مدعومة',
              value:
                  controller.firmwareV2 && supported > 0 ? '$supported' : '—',
              icon: Icons.checklist_rounded,
            ),
            const SizedBox(width: 8),
            _MiniStat(
              label: 'قيم قديمة',
              value: '$stale',
              icon: Icons.history_toggle_off_rounded,
              color: stale > 0 ? AppColors.warning : null,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(
              Icons.update_rounded,
              size: 13,
              color: controller.liveFetching
                  ? AppColors.warning
                  : palette.textMuted,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                last == null
                    ? status
                    : 'آخر تحديث ${_clock(last)} (${_ago(last, now)}) • $status',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: AppFontSize.micro, color: palette.textMuted),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    required this.icon,
    this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(kRadiusSmall),
          border: Border.all(color: palette.border),
        ),
        child: Column(
          children: [
            Icon(icon, size: 18, color: color ?? palette.onPrimary),
            const SizedBox(height: 4),
            Text(
              value,
              textDirection: TextDirection.ltr,
              style: TextStyle(
                fontSize: AppFontSize.title,
                fontWeight: FontWeight.w800,
                color: palette.text,
              ),
            ),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: AppFontSize.tick, color: palette.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// المفضلة: مقاييس دائرية
// ============================================================

class _FavoritesSection extends StatelessWidget {
  const _FavoritesSection({
    required this.controller,
    required this.values,
    required this.now,
    required this.onOpen,
    required this.onToggleFavorite,
  });

  final AppController controller;
  final List<LiveValue> values;
  final DateTime now;
  final ValueChanged<String> onOpen;
  final ValueChanged<String> onToggleFavorite;

  @override
  Widget build(BuildContext context) {
    final byKey = {for (final v in values) v.key: v};
    // ترتيب ثابت مشترك مع الرئيسية: حسب ترتيب القراءات ثم غير المقروءة.
    final ordered = LiveDataScreen.orderedFavorites(controller);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'المفضلة',
          subtitle: 'حتى ${LiveDataScreen.maxFavorites} مقاييس — اضغط النجمة '
              'على أي حساس لإضافته',
          icon: Icons.star_rounded,
        ),
        const SizedBox(height: 10),
        if (ordered.isEmpty)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: _cardDecoration(Palette.of(context)),
            child: Text(
              'لا توجد مقاييس مفضلة بعد. المفضلة تُستطلع بأولوية أعلى.',
              style: TextStyle(
                fontSize: AppFontSize.caption,
                color: Palette.of(context).textMuted,
              ),
            ),
          )
        else
          LayoutBuilder(builder: (context, constraints) {
            const spacing = 8.0;
            final columns =
                (constraints.maxWidth / 160).floor().clamp(2, 6).toInt();
            final width =
                (constraints.maxWidth - spacing * (columns - 1)) / columns;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (final key in ordered)
                  SizedBox(
                    width: width,
                    child: byKey[key] == null
                        ? _MissingGaugeTile(
                            controller: controller,
                            valueKey: key,
                            onToggleFavorite: onToggleFavorite,
                          )
                        : _GaugeTile(
                            value: byKey[key]!,
                            now: now,
                            onOpen: onOpen,
                            onToggleFavorite: onToggleFavorite,
                          ),
                  ),
              ],
            );
          }),
      ],
    );
  }
}

class _GaugeTile extends StatelessWidget {
  const _GaugeTile({
    required this.value,
    required this.now,
    required this.onOpen,
    required this.onToggleFavorite,
    this.compact = false,
    this.historical = false,
  });

  final LiveValue value;
  final DateTime now;
  final ValueChanged<String> onOpen;
  final ValueChanged<String> onToggleFavorite;

  /// نسخة مدمجة (دوّار الرئيسية): مقياس أصغر بلا سطر الإحصاءات.
  final bool compact;

  /// قراءة من جلسة سابقة أو بعد توقف الجمع: تُعلَّم «آخر قراءة» ولا تُعرض
  /// كقراءة حية أبداً.
  final bool historical;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final stale = historical || _isStale(value, now);
    final invalid = _isInvalid(value);
    final physical = _physicalRange(_definitionOf(value));
    final range = physical ?? _autoRange(value);
    final statStyle =
        TextStyle(fontSize: AppFontSize.tick, color: palette.textMuted);

    return MotionPress(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(kRadiusSmall),
          onTap: () => onOpen(value.key),
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 4, 4, 10),
            decoration: _cardDecoration(
              palette,
              borderColor:
                  stale ? AppColors.warning.withValues(alpha: 0.5) : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        value.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: AppFontSize.caption,
                          fontWeight: FontWeight.w700,
                          color: palette.text,
                        ),
                      ),
                    ),
                    _StarButton(
                      favorite: true,
                      compact: true,
                      onPressed: () => onToggleFavorite(value.key),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: LiveGauge(
                    value: value.value,
                    min: range.min,
                    max: range.max,
                    valueText: value.formatted,
                    unit: value.unit,
                    sessionMin: value.min,
                    sessionMax: value.max,
                    stale: stale,
                    invalid: invalid,
                    height: compact ? 78 : 92,
                    semanticsLabel: value.label,
                  ),
                ),
                if (!compact) ...[
                  const SizedBox(height: 4),
                  Text(
                    'أدنى ${value.format(value.min)} • متوسط '
                    '${value.format(value.average)} • أعلى ${value.format(value.max)}',
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: statStyle,
                  ),
                  if (physical == null)
                    Text(
                      'مقياس تلقائي (لا مجال فيزيائي معرّف)',
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      style: statStyle,
                    ),
                ],
                const SizedBox(height: 4),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    Text(_ago(value.updatedAt, now), style: statStyle),
                    if (!compact) _SourceBadge(source: value.source),
                    if (historical)
                      _Badge(
                        label: 'آخر قراءة',
                        icon: Icons.history_rounded,
                        color: palette.textMuted,
                      )
                    else
                      ..._conditionBadges(value, now),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// للمفاتيح بلا مجال في الكتالوج (مثل جهد البطارية المقاس بالجهاز):
  /// مقياس من أدنى/أعلى الجلسة الفعلية مع هامش، ويُعلَن ذلك صراحة.
  static ({double min, double max}) _autoRange(LiveValue value) {
    final lo = value.min.toDouble();
    final hi = value.max.toDouble();
    final span = hi - lo;
    final pad =
        span == 0 ? (hi.abs() * 0.1 < 1 ? 1.0 : hi.abs() * 0.1) : span * 0.15;
    return (min: lo - pad, max: hi + pad);
  }
}

class _MissingGaugeTile extends StatelessWidget {
  const _MissingGaugeTile({
    required this.controller,
    required this.valueKey,
    required this.onToggleFavorite,
    this.compact = false,
  });

  final AppController controller;
  final String valueKey;
  final ValueChanged<String> onToggleFavorite;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final definition = PidCatalog.byKey(valueKey);
    final range = _physicalRange(definition);
    final supported = controller.liveSupportedPids;
    final String reason;
    if (!controller.firmwareV2 &&
        controller.connected &&
        !_legacyKeys.contains(valueKey)) {
      reason = 'غير متاح مع فيرموير v1';
    } else if (definition != null &&
        supported.isNotEmpty &&
        !supported.contains(definition.pid)) {
      reason = 'غير مدعوم في هذه المركبة';
    } else if (!controller.liveEnabled) {
      // لا جمع الآن (غير متصل/لا تواصل مع ECU): القراءة غير متاحة، لا «قديمة».
      reason = 'غير متاحة — لا جمع حي الآن';
    } else {
      reason = 'لم يُقرأ بعد';
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 4, 4, 10),
      decoration: _cardDecoration(palette),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  definition?.label ?? HealthSensorKeys.label(valueKey),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: AppFontSize.caption,
                    fontWeight: FontWeight.w700,
                    color: palette.text,
                  ),
                ),
              ),
              _StarButton(
                favorite: true,
                compact: true,
                onPressed: () => onToggleFavorite(valueKey),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 6),
            child: LiveGauge(
              value: null,
              min: range?.min ?? 0,
              max: range?.max ?? 1,
              valueText: '—',
              unit: definition?.unit ?? HealthSensorKeys.unit(valueKey),
              height: compact ? 78 : 92,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            reason,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: AppFontSize.micro,
              fontWeight: FontWeight.w700,
              color: palette.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

/// FavoriteSensorGaugeCard — مقياس مفضّل واحد بتصميم صف «المفضلة» في هذه
/// الشاشة نفسه ([_GaugeTile]/[_MissingGaugeTile])، ويُستخدم في الصفحة الأولى
/// من دوّار الرئيسية (FavoriteLiveGaugesPage). يقرأ من [AppController] فقط —
/// لا استطلاع ولا اشتراك إضافي.
///
/// الحالات: حية (ضمن [AppController.liveStaleAfter])، «قديمة» (الجمع يعمل
/// لكن القراءة لم تتحدث)، «آخر قراءة» (من جلسة سابقة أو بعد توقف الجمع)،
/// و«غير متاحة» (لا قراءة). لا تُعرض قراءة قديمة كأنها حية.
class FavoriteSensorGaugeCard extends StatelessWidget {
  const FavoriteSensorGaugeCard({
    super.key,
    required this.valueKey,
    required this.now,
    required this.onOpen,
    this.compact = true,
  });

  final String valueKey;
  final DateTime now;
  final VoidCallback onOpen;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    final value = controller.liveValue(valueKey);
    void toggle(String key) => unawaited(controller.toggleFavoriteLive(key));
    if (value == null) {
      return _MissingGaugeTile(
        controller: controller,
        valueKey: valueKey,
        onToggleFavorite: toggle,
        compact: compact,
      );
    }
    final sessionStart = controller.liveSessionStartedAt;
    final historical = !controller.liveEnabled ||
        (sessionStart != null && value.updatedAt.isBefore(sessionStart));
    return _GaugeTile(
      value: value,
      now: now,
      onOpen: (_) => onOpen(),
      onToggleFavorite: toggle,
      compact: compact,
      historical: historical,
    );
  }
}

class _StarButton extends StatelessWidget {
  const _StarButton({
    required this.favorite,
    required this.onPressed,
    this.compact = false,
  });

  final bool favorite;
  final VoidCallback onPressed;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    // مساحة لمس ≥ 44 مع أيقونة صغيرة، وارتداد خفيف عند التبديل.
    return IconButton(
      tooltip: favorite ? 'إزالة من المفضلة' : 'إضافة إلى المفضلة',
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 44, height: 44),
      style: IconButton.styleFrom(minimumSize: const Size.square(44)),
      iconSize: compact ? 20 : 24,
      onPressed: () {
        AppHaptics.selection(context);
        onPressed();
      },
      icon: AnimatedSwitcher(
        duration: AppMotion.duration(context, AppMotion.card),
        transitionBuilder: (child, animation) => ScaleTransition(
          scale: CurvedAnimation(parent: animation, curve: AppMotion.spring),
          child: child,
        ),
        child: Icon(
          favorite ? Icons.star_rounded : Icons.star_outline_rounded,
          key: ValueKey(favorite),
          color: favorite ? palette.warning : palette.textMuted,
        ),
      ),
    );
  }
}

// ============================================================
// كل القراءات: فئات + بطاقات
// ============================================================

class _SensorsSection extends StatelessWidget {
  const _SensorsSection({
    required this.controller,
    required this.values,
    required this.now,
    required this.history,
    required this.filter,
    required this.onFilter,
    required this.onOpen,
    required this.onToggleFavorite,
  });

  final AppController controller;
  final List<LiveValue> values;
  final DateTime now;
  final _HistoryIndex history;
  final String filter;
  final ValueChanged<String> onFilter;
  final ValueChanged<String> onOpen;
  final ValueChanged<String> onToggleFavorite;

  @override
  Widget build(BuildContext context) {
    final counts = <String, int>{};
    for (final value in values) {
      counts.update(_filterKeyOf(value), (n) => n + 1, ifAbsent: () => 1);
    }
    final filters = <String>[
      _allFilter,
      for (final category in PidCategory.values)
        if (counts.containsKey(category.name)) category.name,
      if (counts.containsKey(_otherFilter)) _otherFilter,
    ];
    final active = filters.contains(filter) ? filter : _allFilter;
    final shown = active == _allFilter
        ? values
        : values.where((v) => _filterKeyOf(v) == active).toList();
    final favorites = controller.favoriteLiveKeys;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(
          title: 'كل القراءات',
          subtitle: 'اضغط أي حساس لعرض المخطط والتفاصيل',
          icon: Icons.sensors_rounded,
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final item in filters)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(
                    label: Text(
                      '${_filterLabel(item)} '
                      '(${item == _allFilter ? values.length : counts[item]})',
                    ),
                    selected: item == active,
                    onSelected: (_) => onFilter(item),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        for (final value in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _SensorTile(
              value: value,
              now: now,
              favorite: favorites.contains(value.key),
              history: history.statsFor(value),
              onOpen: onOpen,
              onToggleFavorite: onToggleFavorite,
            ),
          ),
      ],
    );
  }
}

class _SensorTile extends StatelessWidget {
  const _SensorTile({
    required this.value,
    required this.now,
    required this.favorite,
    required this.history,
    required this.onOpen,
    required this.onToggleFavorite,
  });

  final LiveValue value;
  final DateTime now;
  final bool favorite;
  final _HistoricalStats history;
  final ValueChanged<String> onOpen;
  final ValueChanged<String> onToggleFavorite;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final stale = _isStale(value, now);
    final invalid = _isInvalid(value);
    final statStyle =
        TextStyle(fontSize: AppFontSize.micro, color: palette.textMuted);
    final note = _voltageNote(value.key);
    final points = value.history.map((p) => p.value.toDouble()).toList();
    final status = context.controller.sensorStatus(value.key, now);
    final statusColor = sensorStatusColor(status, palette);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(kRadiusSmall),
        onTap: () => onOpen(value.key),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 6, 6, 10),
          decoration: _cardDecoration(
            palette,
            borderColor: invalid
                ? AppColors.error.withValues(alpha: 0.5)
                : stale
                    ? AppColors.warning.withValues(alpha: 0.5)
                    : status.abnormal
                        ? statusColor.withValues(alpha: 0.6)
                        : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      value.label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: AppFontSize.bodySmall,
                        fontWeight: FontWeight.w700,
                        color: palette.text,
                      ),
                    ),
                  ),
                  _StarButton(
                    favorite: favorite,
                    onPressed: () => onToggleFavorite(value.key),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _ValueText(
                      value: value.formatted,
                      unit: value.unit,
                      color: invalid
                          ? AppColors.error
                          : stale
                              ? palette.textMuted
                              : null,
                    ),
                    _SourceBadge(source: value.source),
                    ..._conditionBadges(value, now),
                    if (status != SensorStatus.stale)
                      SensorStatusChip(status: status),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: SensorSparkline(
                  values: points,
                  height: 40,
                  color: stale ? palette.textMuted : null,
                ),
              ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 2,
                  children: [
                    Text('أدنى ${value.format(value.min)}', style: statStyle),
                    Text('متوسط ${value.format(value.average)}',
                        style: statStyle),
                    Text('أعلى ${value.format(value.max)}', style: statStyle),
                    Text('${value.count} قراءة', style: statStyle),
                    Text(_ago(value.updatedAt, now), style: statStyle),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              Text(
                history.sufficient
                    ? 'المتوسط التاريخي ${_fmtNum(history.mean)} '
                        '(${history.count} قراءة محفوظة)'
                    : 'بيانات تاريخية غير كافية',
                style: statStyle,
              ),
              if (note != null) ...[
                const SizedBox(height: 2),
                Text(note, style: statStyle),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// ورقة التفاصيل
// ============================================================

class _LiveValueSheet extends StatelessWidget {
  const _LiveValueSheet({
    required this.valueKey,
    required this.clock,
    required this.onToggleFavorite,
  });

  final String valueKey;
  final DateTime Function() clock;
  final ValueChanged<String> onToggleFavorite;

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    final palette = Palette.of(context);
    final value = controller.liveValue(valueKey);
    final now = clock();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, scrollController) {
        if (value == null) {
          return ListView(
            controller: scrollController,
            padding: const EdgeInsets.all(20),
            children: const [
              EmptyState(
                icon: Icons.sensors_off_rounded,
                title: 'القراءة غير متاحة',
                message: 'لم تعد هذه القراءة موجودة في الجلسة الحالية.',
              ),
            ],
          );
        }
        final definition = _definitionOf(value);
        final range = _physicalRange(definition);
        final stale = _isStale(value, now);
        final invalid = _isInvalid(value);
        final history =
            _HistoryIndex(controller.healthReadings).statsFor(value);
        final points = value.history;
        final span = points.length < 2
            ? null
            : points.last.at.difference(points.first.at);
        final note = _voltageNote(value.key);
        final favorite = controller.favoriteLiveKeys.contains(value.key);
        final labelStyle =
            TextStyle(fontSize: AppFontSize.caption, color: palette.textMuted);

        return ListView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    value.label,
                    style: TextStyle(
                      fontSize: AppFontSize.title,
                      fontWeight: FontWeight.w800,
                      color: palette.text,
                    ),
                  ),
                ),
                // §11: تفاصيل الحساس ← المساعد مع قراءته الحالية وتاريخه.
                AskAssistantButton(
                  source: 'sensor_details',
                  compact: true,
                  attachments: (c, language) => [
                    c.assistantLiveSnapshot(language,
                        keys: {value.key},
                        mode: AssistantLiveSnapshotMode.session),
                    ...c
                        .assistantSensorHistoryAttachments(language)
                        .where((item) => item.id == value.key),
                  ],
                  promptAr: 'حلّل هذا الحساس وقارن قراءاته الحالية بقراءاته '
                      'السابقة.',
                  promptEn: 'Analyse this sensor and compare its current '
                      'readings with historical readings.',
                ),
                _StarButton(
                  favorite: favorite,
                  onPressed: () => onToggleFavorite(value.key),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _ValueText(
                  value: value.formatted,
                  unit: value.unit,
                  size: 26,
                  color: invalid
                      ? AppColors.error
                      : stale
                          ? palette.textMuted
                          : null,
                ),
                _SourceBadge(source: value.source),
                if (value.category != null)
                  _Badge(
                      label: value.category!.label, color: palette.textMuted),
                ..._conditionBadges(value, now),
                if (controller.sensorStatus(value.key, now) !=
                    SensorStatus.stale)
                  SensorStatusChip(
                      status: controller.sensorStatus(value.key, now)),
              ],
            ),
            const SizedBox(height: 12),
            _SensorAnomalySection(sensorKey: value.key, now: now),
            const SizedBox(height: 14),
            LiveLineChart(
              points: points,
              format: (v) => value.format(v),
              color: stale ? palette.textMuted : null,
              unit: value.unit,
            ),
            const SizedBox(height: 4),
            Text(
              span == null
                  ? 'نقطة واحدة فقط حتى الآن'
                  : 'آخر ${points.length} نقطة خلال ${_elapsed(span)} '
                      '(المحور الرأسي: أدنى/أعلى النقاط المعروضة)',
              style: labelStyle,
            ),
            const SizedBox(height: 14),
            _StatsGrid(items: [
              ('الحالية', value.formatted),
              ('أدنى', value.format(value.min)),
              ('متوسط', value.format(value.average)),
              ('أعلى', value.format(value.max)),
              ('عدد القراءات', '${value.count}'),
              ('آخر تحديث', _clock(value.updatedAt)),
            ]),
            const SizedBox(height: 6),
            Text(
              'الإحصاءات منذ بدء جلسة القراءة الحية الحالية • '
              '${_ago(value.updatedAt, now)}',
              style: labelStyle,
            ),
            const SizedBox(height: 14),
            _DetailRow(
              label: 'PID',
              value: value.pid == null
                  ? 'لا يوجد'
                  : '0x${definition?.hex ?? value.pid!.toRadixString(16).toUpperCase()}',
              ltr: value.pid != null,
            ),
            _DetailRow(
              label: 'المصدر',
              value: value.source == 'adapter'
                  ? 'مقاس بجهاز Freematics'
                  : value.source == 'calculated'
                      ? 'محسوب من قيم مقاسة (ضغط المشعب − الضغط الجوي)'
                      : 'وحدة التحكم في المركبة (ECU)',
            ),
            _DetailRow(
              label: 'المجال الفيزيائي',
              value: range == null
                  ? 'غير معرّف في الكتالوج'
                  : '${_fmtNum(range.min)} – ${_fmtNum(range.max)} ${value.unit}',
              ltr: range != null,
            ),
            Text(
              'المجال الفيزيائي هو حدود ترميز الـ PID للتحقق من صحة الرد، '
              'وليس مجالاً "طبيعياً" لهذه المركبة.',
              style: labelStyle,
            ),
            if (note != null) ...[
              const SizedBox(height: 10),
              _NoteCard(
                icon: Icons.bolt_rounded,
                color: palette.onPrimary,
                text: note,
              ),
            ],
            const SizedBox(height: 16),
            _ReferenceRangesCard(sensorKey: value.key, unit: value.unit),
            const SizedBox(height: 16),
            _HistoricalCard(value: value, stats: history),
          ],
        );
      },
    );
  }
}

class _StatsGrid extends StatelessWidget {
  const _StatsGrid({required this.items});
  final List<(String, String)> items;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return LayoutBuilder(builder: (context, constraints) {
      const spacing = 8.0;
      final width = (constraints.maxWidth - spacing * 2) / 3;
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: [
          for (final (label, value) in items)
            Container(
              width: width,
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(kRadiusSmall),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      value,
                      textDirection: TextDirection.ltr,
                      style: TextStyle(
                        fontSize: AppFontSize.body,
                        fontWeight: FontWeight.w800,
                        color: palette.text,
                      ),
                    ),
                  ),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: AppFontSize.micro, color: palette.textMuted),
                  ),
                ],
              ),
            ),
        ],
      );
    });
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.ltr = false,
  });

  final String label;
  final String value;
  final bool ltr;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: TextStyle(
                  fontSize: AppFontSize.caption, color: palette.textMuted),
            ),
          ),
          Expanded(
            // الأرقام LTR لكن تبقى ملاصقة للتسمية (بداية السطر في RTL).
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: Text(
                value,
                textDirection: ltr ? TextDirection.ltr : null,
                style: TextStyle(
                  fontSize: AppFontSize.bodySmall,
                  fontWeight: FontWeight.w700,
                  color: palette.text,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoricalCard extends StatelessWidget {
  const _HistoricalCard({required this.value, required this.stats});

  final LiveValue value;
  final _HistoricalStats stats;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final textStyle = TextStyle(
        fontSize: AppFontSize.caption, height: 1.5, color: palette.text);
    final mutedStyle =
        TextStyle(fontSize: AppFontSize.micro, color: palette.textMuted);

    final List<Widget> body;
    if (!stats.sufficient) {
      body = [
        Text('بيانات تاريخية غير كافية', style: textStyle),
        Text(
          'يلزم ${LiveDataScreen.minHistorySamples} قراءات محفوظة على الأقل '
          'لهذه المركبة قبل الجلسة الحالية (المتوفر: ${stats.count}).',
          style: mutedStyle,
        ),
      ];
    } else {
      final diff = value.value.toDouble() - stats.mean;
      final relation = diff.abs() < 1e-9
          ? 'القيمة الحالية مساوية للمتوسط التاريخي.'
          : 'القيمة الحالية ${diff > 0 ? 'أعلى' : 'أقل'} من المتوسط التاريخي '
              'بـ ${_fmtNum(diff.abs())} ${value.unit}.';
      body = [
        Row(
          children: [
            Expanded(
              child: _ComparisonBox(
                label: 'الحالية',
                value: value.formatted,
                unit: value.unit,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _ComparisonBox(
                label: 'المتوسط التاريخي',
                value: _fmtNum(stats.mean),
                unit: value.unit,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(relation, style: textStyle),
        Text(
          'من ${stats.count} قراءة محفوظة '
          '(أدنى ${_fmtNum(stats.min)} • أعلى ${_fmtNum(stats.max)})'
          '${stats.from != null && stats.to != null ? '\n${formatRecordTime(stats.from!.toLocal())} ← ${formatRecordTime(stats.to!.toLocal())}' : ''}',
          style: mutedStyle,
        ),
        Text(
          'مقارنة وصفية فقط — الفرق وحده لا يعني عطلاً.',
          style: mutedStyle,
        ),
      ];
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: _cardDecoration(palette),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.timeline_rounded, size: 18, color: palette.onPrimary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'المقارنة التاريخية',
                  style: TextStyle(
                    fontSize: AppFontSize.bodySmall,
                    fontWeight: FontWeight.w800,
                    color: palette.text,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...body,
        ],
      ),
    );
  }
}

class _ComparisonBox extends StatelessWidget {
  const _ComparisonBox({
    required this.label,
    required this.value,
    required this.unit,
  });

  final String label;
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(kRadiusSmall),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        children: [
          _ValueText(value: value, unit: unit, size: 16),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: AppFontSize.micro, color: palette.textMuted),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// PIDs مدعومة لم تُقرأ بعد
// ============================================================

class _SupportedPidsSection extends StatelessWidget {
  const _SupportedPidsSection({required this.controller, required this.values});

  final AppController controller;
  final List<LiveValue> values;

  static String _tierLabel(PidTier tier) => switch (tier) {
        PidTier.fast => 'أولوية سريعة',
        PidTier.medium => 'أولوية متوسطة',
        PidTier.slow => 'أولوية بطيئة',
        PidTier.once => 'مرة واحدة لكل جلسة',
      };

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final supported = controller.liveSupportedPids;
    final present = values.map((v) => v.key).toSet();
    final known = supported
        .map(PidCatalog.of)
        .whereType<PidDefinition>()
        .toList()
      ..sort((a, b) => a.pid.compareTo(b.pid));
    final notRead = known.where((d) => !present.contains(d.seriesKey)).toList();
    final outsideCatalog = supported.length - known.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'PIDs مدعومة لم تُقرأ بعد',
          subtitle: 'تُعلن المركبة دعم ${supported.length} PID — '
              '${known.length} منها في كتالوج التطبيق',
          icon: Icons.playlist_add_check_rounded,
        ),
        const SizedBox(height: 10),
        Card(
          child: notRead.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    'كل PIDs المدعومة المعروفة قُرئت مرة واحدة على الأقل.',
                    style: TextStyle(
                        fontSize: AppFontSize.caption,
                        color: palette.textMuted),
                  ),
                )
              : ExpansionTile(
                  shape: const Border(),
                  collapsedShape: const Border(),
                  title: Text(
                    '${notRead.length} PID لم يُقرأ بعد',
                    style: TextStyle(
                      fontSize: AppFontSize.bodySmall,
                      fontWeight: FontWeight.w700,
                      color: palette.text,
                    ),
                  ),
                  subtitle: outsideCatalog > 0
                      ? Text(
                          '$outsideCatalog PID مدعوم خارج الكتالوج لا يُعرض',
                          style: TextStyle(
                              fontSize: AppFontSize.micro,
                              color: palette.textMuted),
                        )
                      : null,
                  childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                  children: [
                    for (final definition in notRead)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Text(
                              '0x${definition.hex}',
                              textDirection: TextDirection.ltr,
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: AppFontSize.caption,
                                fontWeight: FontWeight.w700,
                                color: palette.onPrimary,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    definition.label,
                                    style: TextStyle(
                                      fontSize: AppFontSize.caption,
                                      color: palette.text,
                                    ),
                                  ),
                                  Text(
                                    'لم يُقرأ بعد • '
                                    '${_tierLabel(definition.tier)} • '
                                    '${definition.category.label}',
                                    style: TextStyle(
                                      fontSize: AppFontSize.micro,
                                      color: palette.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

// ============================================================
// التسجيلات
// ============================================================

class _RecordingsSection extends StatelessWidget {
  const _RecordingsSection({
    required this.controller,
    required this.now,
    required this.stopping,
    required this.onStop,
  });

  final AppController controller;
  final DateTime now;
  final bool stopping;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final recordings = controller.liveRecordings;
    final started = controller.liveRecordingStartedAt;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'التسجيلات',
          subtitle: 'محفوظة على هذا الجهاز (آخر 20 تسجيلاً لهذه المركبة)',
          icon: Icons.fiber_smart_record_outlined,
        ),
        const SizedBox(height: 10),
        if (controller.liveRecording)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            decoration: BoxDecoration(
              color: AppColors.error.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(kRadiusSmall),
              border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                const Icon(Icons.fiber_manual_record_rounded,
                    size: 14, color: AppColors.error),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'جارٍ التسجيل • '
                    '${started == null ? '--:--' : _elapsed(now.difference(started))}'
                    ' • ${controller.liveRecordedSampleCount} عينة',
                    style: TextStyle(
                      fontSize: AppFontSize.bodySmall,
                      fontWeight: FontWeight.w700,
                      color: palette.text,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: stopping ? null : onStop,
                  child: const Text('إيقاف وحفظ'),
                ),
              ],
            ),
          ),
        if (recordings.isEmpty)
          Container(
            decoration: _cardDecoration(palette),
            child: const EmptyState(
              icon: Icons.fiber_smart_record_outlined,
              title: 'لا توجد تسجيلات بعد',
              message: 'اضغط "تسجيل" أثناء القراءة الحية لحفظ عينات الجلسة '
                  'وملخصها على هذا الجهاز.',
              compact: true,
            ),
          )
        else
          for (final recording in recordings)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _RecordingCard(recording: recording),
            ),
        const SizedBox(height: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.cloud_upload_outlined,
                size: 15, color: palette.textMuted),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'إرسال التسجيلات إلى الخادم يتم عبر طابور المزامنة عندما تتوفر '
                'نقطة الاستقبال؛ هذه الشاشة لا ترسل شيئاً مباشرة.',
                style: TextStyle(
                  fontSize: AppFontSize.micro,
                  height: 1.5,
                  color: palette.textMuted,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _RecordingCard extends StatelessWidget {
  const _RecordingCard({required this.recording});
  final Map<String, dynamic> recording;

  static DateTime? _date(Object? raw) =>
      raw is String ? DateTime.tryParse(raw) : null;

  static num? _num(Object? raw) => raw is num ? raw : null;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final startedAt = _date(recording['startedAt']);
    final endedAt = _date(recording['endedAt']);
    final samples = _num(recording['sampleCount'])?.toInt() ?? 0;
    final rawSummary = recording['summary'];
    final summary = <String, Map<String, dynamic>>{
      if (rawSummary is Map)
        for (final entry in rawSummary.entries)
          if (entry.value is Map)
            '${entry.key}': Map<String, dynamic>.from(entry.value as Map),
    };
    final duration = startedAt != null && endedAt != null
        ? endedAt.difference(startedAt)
        : null;
    final title = startedAt == null
        ? 'تسجيل بلا وقت بدء'
        : '${formatRecordTime(startedAt.toLocal())}'
            '${endedAt == null ? '' : ' ← ${_clock(endedAt)}'}';

    return Container(
      decoration: _cardDecoration(palette),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: ExpansionTile(
          shape: const Border(),
          collapsedShape: const Border(),
          tilePadding: const EdgeInsets.symmetric(horizontal: 12),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          leading:
              Icon(Icons.fiber_smart_record_outlined, color: palette.onPrimary),
          title: Text(
            title,
            style: TextStyle(
              fontSize: AppFontSize.bodySmall,
              fontWeight: FontWeight.w700,
              color: palette.text,
            ),
          ),
          subtitle: Text(
            '${duration == null ? '' : 'المدة ${_elapsed(duration)} • '}'
            '$samples عينة • ${summary.length} قيمة',
            style: TextStyle(
                fontSize: AppFontSize.micro, color: palette.textMuted),
          ),
          children: [
            if (summary.isEmpty)
              Text(
                'لا يوجد ملخص لهذا التسجيل.',
                style: TextStyle(
                    fontSize: AppFontSize.caption, color: palette.textMuted),
              ),
            for (final entry in summary.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        '${entry.value['label'] ?? entry.key}',
                        style: TextStyle(
                            fontSize: AppFontSize.caption, color: palette.text),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        _statsLine(entry.value),
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: AppFontSize.micro,
                          color: palette.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  static String _statsLine(Map<String, dynamic> item) {
    final unit = '${item['unit'] ?? ''}';
    String fmt(Object? raw) => raw is num ? _fmtNum(raw) : '—';
    return 'أدنى ${fmt(item['min'])} • متوسط ${fmt(item['avg'])} • '
        'أعلى ${fmt(item['max'])} $unit • ${fmt(item['count'])} عينة';
  }
}

// ============================================================
// حالة الحساس وشذوذه ونطاقه المرجعي
// ============================================================

/// لون حالة الحساس (لا يُعتمد عليه وحده: الشريحة تحمل أيقونة ونصاً).
Color sensorStatusColor(SensorStatus status, Palette palette) =>
    switch (status) {
      SensorStatus.normal =>
        palette.isDark ? AppColors.successOnDark : AppColors.success,
      SensorStatus.monitoring => AppColors.info,
      SensorStatus.abnormalFluctuation ||
      SensorStatus.belowExpected ||
      SensorStatus.aboveExpected ||
      SensorStatus.warning =>
        AppColors.warning,
      SensorStatus.critical => AppColors.error,
      SensorStatus.insufficientData ||
      SensorStatus.unavailable ||
      SensorStatus.stale =>
        palette.textMuted,
    };

IconData sensorStatusIcon(SensorStatus status) => switch (status) {
      SensorStatus.normal => Icons.check_circle_outline_rounded,
      SensorStatus.monitoring => Icons.visibility_outlined,
      SensorStatus.abnormalFluctuation => Icons.ssid_chart_rounded,
      SensorStatus.belowExpected => Icons.south_rounded,
      SensorStatus.aboveExpected => Icons.north_rounded,
      SensorStatus.warning => Icons.warning_amber_rounded,
      SensorStatus.critical => Icons.report_rounded,
      SensorStatus.insufficientData => Icons.hourglass_empty_rounded,
      SensorStatus.unavailable => Icons.block_rounded,
      SensorStatus.stale => Icons.history_toggle_off_rounded,
    };

/// شريحة حالة الحساس: أيقونة + نص + لون، وتلاشٍ خفيف عند تغيّر الحالة.
class SensorStatusChip extends StatelessWidget {
  const SensorStatusChip({super.key, required this.status});

  final SensorStatus status;

  @override
  Widget build(BuildContext context) {
    final color = sensorStatusColor(status, Palette.of(context));
    return Semantics(
      label: 'حالة الحساس: ${status.label}',
      child: MotionSwitcher(
        child: _Badge(
          key: ValueKey(status),
          label: status.label,
          icon: sensorStatusIcon(status),
          color: color,
        ),
      ),
    );
  }
}

String _durationLabel(Duration d) {
  if (d.inHours >= 1) return '${d.inHours} س ${d.inMinutes % 60} د';
  if (d.inMinutes >= 1) return '${d.inMinutes} د ${d.inSeconds % 60} ث';
  return '${d.inSeconds} ث';
}

/// حلقات شذوذ الحساس: المفتوحة بالتفصيل، والمتعافية مؤخراً باختصار.
class _SensorAnomalySection extends StatelessWidget {
  const _SensorAnomalySection({required this.sensorKey, required this.now});

  final String sensorKey;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    final palette = Palette.of(context);
    final records = controller.sensorAnomalies(sensorKey);
    if (records.isEmpty) return const SizedBox.shrink();
    final open = records.where((r) => r.status.open).toList();
    final closed = records.where((r) => !r.status.open).take(3).toList();
    final labelStyle =
        TextStyle(fontSize: AppFontSize.caption, color: palette.textMuted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final record in open) ...[
          _OpenAnomalyCard(record: record, now: now),
          const SizedBox(height: 10),
        ],
        if (closed.isNotEmpty) ...[
          Text('حالات سابقة لهذا الحساس', style: labelStyle),
          const SizedBox(height: 4),
          for (final record in closed)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  const Icon(Icons.check_circle_outline_rounded,
                      size: 14, color: AppColors.success),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${record.type.label} • ${_clock(record.firstDetectedAt.toLocal())} '
                      '• مدة ${_durationLabel(record.durationAt(now.toUtc()))}'
                      '${record.maxValue == null ? '' : ' • أقصى ${_fmtNum(record.maxValue!)} ${record.unit ?? ''}'}',
                      style: labelStyle,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

class _OpenAnomalyCard extends StatelessWidget {
  const _OpenAnomalyCard({required this.record, required this.now});

  final SensorAnomalyRecord record;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    final palette = Palette.of(context);
    final color = notificationSeverityColor(record.severity, palette);
    final notification = controller.notificationForAnomaly(record);
    final details = notification?.anomaly;
    final unit = record.unit ?? '';
    final expected = details == null ||
            (details.expectedMin == null && details.expectedMax == null)
        ? null
        : '${details.expectedMin == null ? '—' : _fmtNum(details.expectedMin!)} '
            '– ${details.expectedMax == null ? '—' : _fmtNum(details.expectedMax!)} $unit';
    final rows = <(String, String)>[
      ('النوع', record.type.label),
      ('الحالة', record.status.label),
      ('الخطورة', (record.maxSeverity ?? record.severity).label),
      (
        'منذ',
        '${_clock(record.firstDetectedAt.toLocal())} '
            '(${_durationLabel(record.durationAt(now.toUtc()))})'
      ),
      if (expected != null) ('النطاق المتوقع', expected),
      if (record.maxDeviation != null)
        (
          'أقصى انحراف',
          details?.type == SensorAnomalyType.baselineDeviation ||
                  details?.type == SensorAnomalyType.gradualChange
              ? '${_fmtNum(record.maxDeviation!)} انحراف معياري'
              : '${_fmtNum(record.maxDeviation!)} $unit'
        ),
      if (record.minValue != null)
        (
          'القيم خلال الحالة',
          'أدنى ${_fmtNum(record.minValue!)} • متوسط '
              '${_fmtNum(record.averageValue!)} • أعلى ${_fmtNum(record.maxValue!)}'
        ),
      if (details?.previousValue != null)
        ('القيمة السابقة', '${_fmtNum(details!.previousValue!)} $unit'),
      if (details?.baselineValue != null)
        ('مرجع خط الأساس', '${_fmtNum(details!.baselineValue!)} $unit'),
      if (record.operatingCondition != null)
        ('ظرف التشغيل', record.operatingCondition!),
      ('المرات المسجلة', '${record.occurrences}'),
    ];
    return Semantics(
      container: true,
      label: '${record.title ?? record.type.label}: ${record.status.label}',
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(kRadiusSmall),
          border: Border.all(color: color.withValues(alpha: 0.45)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: color, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    record.title ?? record.type.label,
                    style: TextStyle(
                      fontSize: AppFontSize.body,
                      fontWeight: FontWeight.w800,
                      color: palette.text,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final row in rows) _DetailRow(label: row.$1, value: row.$2),
            if (notification != null && notification.body.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                notification.body,
                style: TextStyle(
                    fontSize: AppFontSize.caption,
                    height: 1.55,
                    color: palette.textMuted),
              ),
            ],
            if (notification?.recommendation != null) ...[
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.lightbulb_outline_rounded, size: 15, color: color),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      notification!.recommendation!,
                      style: TextStyle(
                          fontSize: AppFontSize.caption,
                          height: 1.5,
                          color: palette.text),
                    ),
                  ),
                ],
              ),
            ],
            if (record.relatedDtcs.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final code in record.relatedDtcs)
                    _Badge(
                      label: code,
                      icon: Icons.qr_code_2_rounded,
                      color: palette.text,
                    ),
                ],
              ),
            ],
            const SizedBox(height: 6),
            Text(
              'قراءة غير طبيعية لا تعني بالضرورة عطلاً في الحساس نفسه: قد يكون '
              'السبب نظاماً آخر أو ظروف التشغيل أو الاتصال.',
              style: TextStyle(
                  fontSize: AppFontSize.micro, color: palette.textMuted),
            ),
            if (notification != null)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton.icon(
                  onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) =>
                              buildNotificationsScreen(controller))),
                  icon:
                      const Icon(Icons.notifications_active_outlined, size: 18),
                  label: const Text('عرض التنبيه'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// النطاقات المرجعية المتاحة مع مصدر كل منها — بلا "نطاق طبيعي" مختلق.
class _ReferenceRangesCard extends StatelessWidget {
  const _ReferenceRangesCard({required this.sensorKey, required this.unit});

  final String sensorKey;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final ranges = context.controller.sensorReferenceRanges(sensorKey);
    final labelStyle =
        TextStyle(fontSize: AppFontSize.caption, color: palette.textMuted);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: _cardDecoration(palette),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'النطاق المتوقع',
            style: TextStyle(
              fontSize: AppFontSize.body,
              fontWeight: FontWeight.w800,
              color: palette.text,
            ),
          ),
          const SizedBox(height: 6),
          if (ranges.isEmpty)
            Text(
              'لا يوجد نطاق مرجعي موثوق لهذا الحساس لمركبتك بعد. تُقارن '
              'القراءات بسلوك مركبتك نفسها حين يتوفر خط أساس كافٍ.',
              style: labelStyle,
            )
          else
            for (final range in ranges)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${range.normalMin == null ? '≤' : _fmtNum(range.normalMin!)}'
                      '${range.normalMin != null && range.normalMax != null ? ' – ' : ' '}'
                      '${range.normalMax == null ? (range.normalMin == null ? '' : '≤') : _fmtNum(range.normalMax!)}'
                      ' ${range.unit ?? unit}'
                      '${range.condition == null ? '' : ' • ${range.condition}'}',
                      textDirection: TextDirection.rtl,
                      style: TextStyle(
                        fontSize: AppFontSize.bodySmall,
                        fontWeight: FontWeight.w700,
                        color: palette.text,
                      ),
                    ),
                    Text(range.sourceLabel, style: labelStyle),
                    if (range.note != null)
                      Text(range.note!, style: labelStyle),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
