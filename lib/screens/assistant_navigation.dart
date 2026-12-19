/// تحويل إجراءات المساعد ومصادره إلى ميزات التطبيق الموجودة (§9.1، §12).
///
/// - الإجراءات من قائمة سماح ثابتة ([AssistantActionType]) فقط؛ أي نوع آخر
///   يُرفض. لا إجراء يمسح أكواداً أو يعدّل صيانة/مركبة أو يرسل أمراً لـ ECU.
/// - كل معامل يُتحقق منه (الشكل + الانتماء لهذه المركبة) قبل التنفيذ.
/// - ما يبدأ عملية أو ينشئ بيانات يطلب تأكيداً، ثم يفتح الشاشة الموجودة
///   ليكمل المستخدم بنفسه — لا تنفيذ تلقائي.
/// - التنقل يعيد استخدام `openNotificationLink` والشاشات الحالية.
library;

import 'package:flutter/material.dart';

import '../controllers/app_controller.dart';
import '../controllers/app_controller_assistant.dart';
import '../controllers/app_scope.dart';
import '../models/backend_analysis.dart';
import '../models/vehicle_health.dart';
import '../models/vehicle_notification.dart';
import '../theme/app_colors.dart';
import '../widgets/assistant_components.dart';
import '../widgets/health_chart.dart';
import 'ai_analysis_screen.dart';
import 'diagnostic_common.dart';
import 'diagnostic_scanner_screen.dart';
import 'fault_details_screen.dart';
import 'home_widgets/vehicle_overview.dart';
import 'live_data_screen.dart';
import 'reports_center_screen.dart';
import 'trips_screen.dart';
import 'vehicle_diagnostic_history_screen.dart';

final RegExp assistantDtcPattern = RegExp(r'^[PCBU][0-3][0-9A-F]{3}$');
final RegExp _safeId = RegExp(r'^[A-Za-z0-9._:@\-]{1,128}$');
final RegExp _sensorKey = RegExp(r'^[a-z0-9_]{1,40}$');

/// نتيجة التحقق من إجراء مقترح.
class AssistantActionCheck {
  const AssistantActionCheck.allowed({this.confirmation}) : reason = null;
  const AssistantActionCheck.denied(String this.reason) : confirmation = null;

  /// سبب الرفض (null = مسموح).
  final String? reason;

  /// نص التأكيد المطلوب قبل التنفيذ (null = لا تأكيد).
  final String? confirmation;

  bool get allowed => reason == null;
}

String _t(bool en, String ar, String english) => en ? english : ar;

/// يتحقق من نوع الإجراء ومعاملاته وانتمائها للمركبة النشطة.
AssistantActionCheck checkAssistantAction(
    AppController controller, AssistantAction action,
    {bool en = false}) {
  final vehicleId = controller.assistantVehicleId;
  if (vehicleId == null) {
    return AssistantActionCheck.denied(
        _t(en, 'لا مركبة مسجّلة مختارة.', 'No registered vehicle selected.'));
  }
  final type = action.type;
  if (type == null) {
    return AssistantActionCheck.denied(_t(
        en,
        'إجراء غير مدعوم في التطبيق (${action.rawType}) — لم يُنفَّذ.',
        'Unsupported action (${action.rawType}) — not executed.'));
  }
  final sensor = action.params['sensorKey'];
  if (sensor != null && !_sensorKey.hasMatch(sensor)) {
    return AssistantActionCheck.denied(
        _t(en, 'معامل حساس غير صالح.', 'Invalid sensor parameter.'));
  }
  switch (type) {
    case AssistantActionType.viewDtcDetails:
      final code =
          (action.targetId ?? action.params['code'] ?? '').trim().toUpperCase();
      if (!assistantDtcPattern.hasMatch(code)) {
        return AssistantActionCheck.denied(
            _t(en, 'كود العطل غير صالح.', 'Invalid fault code.'));
      }
      if (!controller.assistantKnowsDtc(code)) {
        return AssistantActionCheck.denied(_t(
            en,
            'الكود $code غير موجود في سجلات هذه المركبة على الجهاز.',
            '$code is not in this vehicle\'s records on this device.'));
      }
      return const AssistantActionCheck.allowed();
    case AssistantActionType.openDiagnosticSession:
      final id = action.targetId?.trim() ?? '';
      if (!_safeId.hasMatch(id)) {
        return AssistantActionCheck.denied(
            _t(en, 'معرّف جلسة غير صالح.', 'Invalid session id.'));
      }
      final local =
          controller.healthScans.where((scan) => scan.id == id).firstOrNull;
      if (local != null && local.vehicleId != vehicleId) {
        return AssistantActionCheck.denied(_t(en, 'الجلسة تخص مركبة أخرى.',
            'The session belongs to another vehicle.'));
      }
      return const AssistantActionCheck.allowed();
    case AssistantActionType.compareDiagnosticSessions:
      final ids = _ids(action);
      if (ids.length < 2 || ids.any((id) => !_safeId.hasMatch(id))) {
        return AssistantActionCheck.denied(_t(
            en,
            'المقارنة تحتاج جلستين صالحتين على الأقل.',
            'Comparison needs at least two valid sessions.'));
      }
      final foreign = controller.healthScans
          .any((scan) => ids.contains(scan.id) && scan.vehicleId != vehicleId);
      if (foreign) {
        return AssistantActionCheck.denied(_t(
            en,
            'إحدى الجلسات تخص مركبة أخرى.',
            'A session belongs to another vehicle.'));
      }
      return const AssistantActionCheck.allowed();
    case AssistantActionType.openNotification:
      final id = action.targetId?.trim() ?? '';
      if (id.isNotEmpty && !controller.assistantKnowsNotification(id)) {
        return AssistantActionCheck.denied(_t(
            en,
            'التنبيه غير موجود لهذه المركبة.',
            'Notification not found for this vehicle.'));
      }
      return const AssistantActionCheck.allowed();
    case AssistantActionType.startDiagnosticScan:
      final blocked = controller.diagnoseBlockReason;
      if (blocked != null) return AssistantActionCheck.denied(blocked);
      return AssistantActionCheck.allowed(
          confirmation: _t(
              en,
              'ستُفتح شاشة الفحص الشامل (قراءة فقط). يبدأ الفحص فقط عندما تضغط زر البدء فيها.',
              'The comprehensive (read-only) scan screen will open. The scan starts only when you press Start there.'));
    case AssistantActionType.recordSensorData:
      return AssistantActionCheck.allowed(
          confirmation: _t(
              en,
              'ستُفتح شاشة البيانات الحية لتبدأ التسجيل بنفسك.',
              'Live Data will open so you can start the recording yourself.'));
    case AssistantActionType.addMaintenanceRecord:
      return AssistantActionCheck.allowed(
          confirmation: _t(
              en,
              'ستُفتح صفحة الصيانة لتضيف السجل بنفسك. لن يُعدَّل أي شيء تلقائياً.',
              'The maintenance page will open for you to add the record. Nothing is changed automatically.'));
    case AssistantActionType.openLiveData:
    case AssistantActionType.viewSensorHistory:
    case AssistantActionType.viewHealthBaseline:
    case AssistantActionType.openMaintenanceSchedule:
    case AssistantActionType.generatePdfReport:
    case AssistantActionType.viewHealthScore:
    case AssistantActionType.viewTrips:
      return const AssistantActionCheck.allowed();
  }
}

List<String> _ids(AssistantAction action) => <String>{
      ...action.targetIds.map((id) => id.trim()),
      ...?action.params['sessionIds']?.split(',').map((id) => id.trim()),
    }.where((id) => id.isNotEmpty).toList();

/// يتحقق ثم يطلب التأكيد (عند الحاجة) ثم يفتح الشاشة الموجودة.
Future<void> runAssistantAction(
    BuildContext context, AssistantAction action) async {
  final controller = context.controller;
  final s = AssistantStrings.of(context);
  final check = checkAssistantAction(controller, action, en: s.en);
  final messenger = ScaffoldMessenger.of(context);
  if (!check.allowed) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(check.reason!)));
    return;
  }
  if (check.confirmation != null) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.confirmActionTitle),
        content: Text(check.confirmation!),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(s.cancel)),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(s.confirm)),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
  }
  final navigator = Navigator.of(context);
  void push(Widget screen) =>
      navigator.push(MaterialPageRoute<void>(builder: (_) => screen));
  switch (action.type!) {
    case AssistantActionType.viewDtcDetails:
      push(FaultDetailsScreen(
          code: (action.targetId ?? action.params['code']!)
              .trim()
              .toUpperCase()));
    case AssistantActionType.openDiagnosticSession:
      push(DiagnosticRecordDetailsScreen(
        vehicleId: controller.assistantVehicleId!,
        scanId: action.targetId!.trim(),
        repository: controller.remoteHealthRepository,
      ));
    case AssistantActionType.compareDiagnosticSessions:
      push(AiAnalysisScreen(initialSelection: _ids(action)));
    case AssistantActionType.openLiveData:
    case AssistantActionType.recordSensorData:
    case AssistantActionType.viewSensorHistory:
      final key = action.params['sensorKey'];
      if (action.type == AssistantActionType.viewSensorHistory &&
          key != null &&
          controller.assistantSensorReadings(key).isNotEmpty) {
        await showAssistantSensorChart(context, key);
      } else {
        push(const LiveDataScreen());
      }
    case AssistantActionType.viewHealthBaseline:
      openNotificationLink(context,
          const NotificationLink(kind: NotificationLinkKind.baseline, ref: ''));
    case AssistantActionType.openMaintenanceSchedule:
    case AssistantActionType.addMaintenanceRecord:
      openNotificationLink(
          context,
          const NotificationLink(
              kind: NotificationLinkKind.maintenance, ref: ''));
    case AssistantActionType.generatePdfReport:
      push(const ReportsCenterScreen());
    case AssistantActionType.openNotification:
      push(buildNotificationsScreen(controller));
    case AssistantActionType.viewHealthScore:
      openNotificationLink(
          context,
          const NotificationLink(
              kind: NotificationLinkKind.healthScore, ref: ''));
    case AssistantActionType.viewTrips:
      push(TripsScreen(
          controller: controller.tripLog,
          vehicleLabel: controller.vehicleDetails?.name));
    case AssistantActionType.startDiagnosticScan:
      push(const DiagnosticScannerScreen());
  }
}

// ============================================================
// المصادر
// ============================================================

/// سبب تعذّر فتح المصدر، أو null إن كان قابلاً للفتح.
String? assistantSourceBlockReason(
    AppController controller, AssistantSource source,
    {bool en = false}) {
  // مصادر محادثة الأسطول: الكود لسيارة بعينها، وقد لا تكون المعروضة الآن.
  if (source.vehicleId?.startsWith('fleet:') ?? false) {
    return _t(en, 'افتح السيارة من قائمة الأسطول',
        'Open the vehicle from the fleet list');
  }
  final vehicleId = controller.assistantVehicleId;
  if (vehicleId == null) {
    return _t(en, 'لا مركبة مختارة.', 'No vehicle selected.');
  }
  if (source.vehicleId != null && source.vehicleId != vehicleId) {
    return _t(en, 'يخص مركبة أخرى — لن يُفتح',
        'Belongs to another vehicle — not opened');
  }
  switch (source.type) {
    case AssistantSourceType.dtc:
      return assistantDtcPattern.hasMatch(source.code ?? source.id ?? '')
          ? null
          : _t(en, 'كود غير صالح', 'Invalid code');
    case AssistantSourceType.diagnosticSession:
      final id = source.id ?? '';
      if (!_safeId.hasMatch(id)) {
        return _t(en, 'معرّف جلسة غير صالح', 'Invalid session id');
      }
      final local =
          controller.healthScans.where((scan) => scan.id == id).firstOrNull;
      if (local != null && local.vehicleId != vehicleId) {
        return _t(en, 'يخص مركبة أخرى — لن يُفتح',
            'Belongs to another vehicle — not opened');
      }
      return null;
    case AssistantSourceType.notification:
      final id = source.id ?? '';
      return id.isEmpty || controller.assistantKnowsNotification(id)
          ? null
          : _t(en, 'غير موجود على هذا الجهاز', 'Not found on this device');
    case AssistantSourceType.vehicleProfile:
    case null:
      return _t(en, 'غير متاح على هذا الجهاز', 'Not available on this device');
    default:
      return null;
  }
}

Future<void> openAssistantSource(
    BuildContext context, AssistantSource source) async {
  final controller = context.controller;
  final s = AssistantStrings.of(context);
  final blocked = assistantSourceBlockReason(controller, source, en: s.en);
  if (blocked != null) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(blocked)));
    return;
  }
  final navigator = Navigator.of(context);
  void push(Widget screen) =>
      navigator.push(MaterialPageRoute<void>(builder: (_) => screen));
  switch (source.type!) {
    case AssistantSourceType.dtc:
      push(FaultDetailsScreen(
          code: (source.code ?? source.id!).trim().toUpperCase()));
    case AssistantSourceType.freezeFrame:
      final code = source.code;
      if (code != null && assistantDtcPattern.hasMatch(code)) {
        push(FaultDetailsScreen(code: code));
      } else {
        push(const DiagnosticScannerScreen());
      }
    case AssistantSourceType.diagnosticSession:
      push(DiagnosticRecordDetailsScreen(
        vehicleId: controller.assistantVehicleId!,
        scanId: source.id!,
        repository: controller.remoteHealthRepository,
      ));
    case AssistantSourceType.sensorReading:
      final key = source.sensorKey;
      if (key != null && _sensorKey.hasMatch(key)) {
        await showAssistantSensorChart(context, key);
      } else {
        push(const LiveDataScreen());
      }
    case AssistantSourceType.liveSnapshot:
    case AssistantSourceType.liveRecording:
      push(const LiveDataScreen());
    case AssistantSourceType.maintenanceRecord:
    case AssistantSourceType.maintenancePlanItem:
      openNotificationLink(
          context,
          NotificationLink(
              kind: NotificationLinkKind.maintenance, ref: source.id ?? ''));
    case AssistantSourceType.baseline:
      openNotificationLink(context,
          const NotificationLink(kind: NotificationLinkKind.baseline, ref: ''));
    case AssistantSourceType.healthScore:
      openNotificationLink(
          context,
          const NotificationLink(
              kind: NotificationLinkKind.healthScore, ref: ''));
    case AssistantSourceType.trip:
      push(TripsScreen(
          controller: controller.tripLog,
          vehicleLabel: controller.vehicleDetails?.name));
    case AssistantSourceType.aiReport:
      push(const AiAnalysisScreen(showResultsFirst: true));
    case AssistantSourceType.notification:
      push(buildNotificationsScreen(controller));
    case AssistantSourceType.diagnosticReport:
      push(const ReportsCenterScreen());
    case AssistantSourceType.vehicleProfile:
      break;
  }
}

/// مخطط قراءات حساس مسجّلة لهذه المركبة (§9.1 "Opening Relevant Sensor
/// Charts") — من السجل المحلي فقط، مع آخر قيمة حية إن كانت حديثة.
Future<void> showAssistantSensorChart(BuildContext context, String key) {
  final controller = context.controller;
  final s = AssistantStrings.of(context);
  final readings = controller.assistantSensorReadings(key);
  final live = controller.liveValue(key);
  final fresh = live != null &&
      !live.isStaleAt(DateTime.now(), AppController.liveStaleAfter);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) {
      final palette = Palette.of(context);
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                readings.isEmpty
                    ? HealthSensorKeys.label(key)
                    : readings.last.label,
                style: TextStyle(
                    fontSize: AppFontSize.title,
                    fontWeight: FontWeight.w800,
                    color: palette.text),
              ),
              const SizedBox(height: 10),
              if (readings.isEmpty)
                Text(s.notOpenable, style: TextStyle(color: palette.textMuted))
              else ...[
                SensorSparkline(
                  values: [
                    for (final reading in readings) reading.value.toDouble()
                  ],
                  height: 90,
                ),
                const SizedBox(height: 6),
                DiagInfoRow(
                  label: s.historical,
                  value:
                      '${readings.length} • ${assistantTime(readings.first.recordedAt)} → ${assistantTime(readings.last.recordedAt)}',
                ),
              ],
              if (fresh)
                DiagInfoRow(
                  label: s.live,
                  value: '${live.formatted} ${live.unit}',
                  valueColor: AppColors.success,
                ),
            ],
          ),
        ),
      );
    },
  );
}
