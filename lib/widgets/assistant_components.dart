/// مكوّنات عرض ردود المساعد الذكي + نصوص الواجهة بالعربية والإنجليزية.
///
/// تعيد استخدام عناصر التصميم الحالية (DiagTag، DiagNotice، DtcCodeBadge،
/// SensorSparkline، Palette) — عرض فقط: كل القيم تأتي من رد الخادم كما هي.
library;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../models/backend_analysis.dart';
import '../models/maintenance_plan.dart';
import '../models/vehicle_health.dart';
import '../screens/diagnostic_common.dart';
import '../services/vehicle_assistant_controller.dart';
import '../theme/app_colors.dart';
import 'app_motion.dart';
import 'assistant_markdown.dart';
import 'common.dart';
import 'health_chart.dart';

// ============================================================
// النصوص (نفس نمط التطبيق: اختيار حسب لغة الواجهة)
// ============================================================

class AssistantStrings {
  const AssistantStrings._(this.en);

  final bool en;

  static AssistantStrings of(BuildContext context) => AssistantStrings._(
      Localizations.maybeLocaleOf(context)?.languageCode == 'en');

  String get language => en ? 'en' : 'ar';
  String _t(String ar, String english) => en ? english : ar;

  /// الاسم الموحّد لكل مداخل المساعد: التبويب، البطاقة، الأزرار، والعنوان.
  static const String askAiAr = 'اسأل AI';
  static const String askAiEn = 'Ask AI';
  String get askAi => _t(askAiAr, askAiEn);
  String get title => askAi;

  /// أسئلة الأسطول المقترحة.
  List<String> get fleetQuestions => en
      ? const [
          'Which vehicles need urgent maintenance?',
          'Which vehicles have critical faults now?',
          'Which vehicles have not sent data recently?',
          'What are the most repeated faults across the fleet?',
          'Summarize the health of my fleet.',
        ]
      : const [
          'أي السيارات تحتاج صيانة عاجلة؟',
          'أي السيارات فيها أعطال حرجة الآن؟',
          'أي السيارات لم ترسل بيانات مؤخراً؟',
          'ما أكثر الأعطال تكراراً في الأسطول؟',
          'لخّص لي صحة الأسطول.',
        ];
  String get reportTitle =>
      _t('إجابة مساعد المركبة', 'Vehicle assistant answer');
  String get assistantName => _t('مساعد DriveScope', 'DriveScope Assistant');
  String get subtitle => _t('إجابات مبنية على بيانات مركبتك الفعلية وسجلها',
      'Answers grounded in your vehicle\'s actual data and history');
  String get newConversation => _t('محادثة جديدة', 'New conversation');
  String get previousConversations =>
      _t('المحادثات السابقة', 'Previous conversations');
  String get searchHint => _t('ابحث في المحادثات', 'Search conversations');
  String get searchLocalOnly => _t(
      'البحث يشمل المحادثات المحمّلة فقط (الخادم لا يدعم البحث بعد).',
      'Search covers loaded conversations only (the server does not support search yet).');
  String get noConversations =>
      _t('لا توجد محادثات بعد', 'No conversations yet');
  String get noConversationsHint => _t(
      'ابدأ محادثة جديدة أو اختر أحد الأسئلة المقترحة.',
      'Start a new conversation or pick a suggested question.');
  String get loadMore => _t('عرض المزيد', 'Load more');
  String get suggestedQuestions => _t('أسئلة مقترحة', 'Suggested questions');
  String get suggestionsServer => _t('مقترحة من الخادم حسب حالة مركبتك',
      'From the server, based on your vehicle');
  String get suggestionsLocal => _t('مقترحة من بيانات مركبتك على هذا الجهاز',
      'Based on your vehicle data on this device');
  String get vehicleNotSelectedTitle =>
      _t('لم تُختر مركبة', 'No vehicle selected');
  String get vehicleNotSelectedMessage => _t(
      'المساعد خاص بكل مركبة مسجّلة. اختر مركبتك أو سجّلها من الصفحة الرئيسية أولاً.',
      'The assistant is per registered vehicle. Select or register your vehicle on the home screen first.');
  String get healthScore => _t('درجة الصحة', 'Health score');
  String get serverScore => _t('من الخادم', 'server');
  String get localScore => _t('تقييم محلي', 'local');
  String get notAvailable => _t('غير متاح', 'Not available');
  String get activeFaults => _t('الأعطال الحالية', 'Current faults');
  String get faultsNotRead => _t('لم تُقرأ', 'Not read');
  String get obdDevice => _t('جهاز OBD', 'OBD device');
  String get connected => _t('متصل', 'Connected');
  String get disconnected => _t('غير متصل', 'Disconnected');
  String get ecuResponding => _t('ECU يستجيب', 'ECU responding');
  String get ecuNotResponding => _t('لا رد من ECU', 'No ECU response');
  String get liveData => _t('البيانات الحية', 'Live data');
  String get available => _t('متاحة', 'Available');
  String get unavailable => _t('غير متاحة', 'Unavailable');
  String get lastScan => _t('آخر فحص', 'Last scan');
  String get never => _t('لم يُجرَ', 'Never');
  String get composerHint => _t('اسأل عن مركبتك…', 'Ask about your vehicle…');
  String get send => _t('إرسال', 'Send');
  String get cancel => _t('إلغاء', 'Cancel');
  String get stop => _t('إيقاف', 'Stop');
  String get attach => _t('إرفاق سياق', 'Attach context');
  String get attachTitle =>
      _t('إرفاق معلومات من مركبتك', 'Attach vehicle information');
  String get attachHint => _t(
      'تُرسل المعرّفات (وملخص مختصر لما لم يُرفع للخادم بعد) — لا السجل الكامل.',
      'IDs are sent (plus a short summary for data not yet on the server) — never the full history.');
  String get nothingToAttach => _t('لا توجد سجلات من هذا النوع لهذه المركبة.',
      'No records of this type for this vehicle.');
  String get disclaimer => _t(
      'المساعد لا يضمن سلامة المركبة. عند وجود مشكلة خطيرة أو أدلة غير كافية راجع فنياً مختصاً للفحص الفعلي.',
      'The assistant cannot guarantee vehicle safety. For serious problems or weak evidence, have a qualified technician inspect the vehicle.');
  String get emptyConversationTitle =>
      _t('اسأل عن حالة مركبتك', 'Ask about your vehicle');
  String get emptyConversationMessage => _t(
      'كل محادثة مرتبطة بهذه المركبة فقط. يمكنك إرفاق جلسات فحص أو أعطال أو قراءات حية لتحسين الإجابة.',
      'Each conversation belongs to this vehicle only. Attach scans, faults or live readings for a better answer.');
  String get conversationNotFound =>
      _t('المحادثة غير موجودة', 'Conversation not found');
  String get conversationNotFoundMessage => _t(
      'ربما حُذفت أو لا تخص هذه المركبة.',
      'It may have been deleted or belongs to another vehicle.');
  String get liveUnavailableTitle =>
      _t('البيانات الحية غير متاحة', 'Live data unavailable');
  String get showMore => _t('إظهار المزيد', 'Show more');
  String get showLess => _t('إظهار أقل', 'Show less');
  String get moreDetails => _t('التفاصيل والأدلة', 'Details and evidence');
  String get askDetail => _t('اشرح أكثر', 'Explain more');
  String get askDetailPrompt => _t('اشرح إجابتك السابقة بالتفصيل.',
      'Explain your previous answer in detail.');
  String get likelyCause => _t('السبب المرجّح', 'Likely cause');
  String get suspectedComponent =>
      _t('المكوّن المشتبه به', 'Suspected component');
  String get nextStep => _t('الخطوة التالية', 'Next step');
  String get retry => _t('إعادة المحاولة', 'Retry');
  String get regenerate => _t('إعادة التوليد', 'Regenerate');
  String get copy => _t('نسخ', 'Copy');
  String get copied => _t('تم نسخ الرد', 'Response copied');
  String get share => _t('مشاركة PDF', 'Share PDF');
  String get sending => _t('جارٍ الإرسال…', 'Sending…');
  String get failedToSend => _t('تعذّر الإرسال', 'Failed to send');
  String get incomplete => _t('الرد غير مكتمل (انقطع الاتصال)',
      'Incomplete response (connection lost)');
  String get cancelled => _t('أُلغي الطلب', 'Request cancelled');
  String get failedAnswer =>
      _t('تعذّر إكمال الرد', 'The answer could not be completed');
  String get rename => _t('إعادة تسمية', 'Rename');
  String get delete => _t('حذف', 'Delete');
  String get save => _t('حفظ', 'Save');
  String get renameTitle => _t('اسم المحادثة', 'Conversation name');
  String get deleteTitle => _t('حذف المحادثة؟', 'Delete conversation?');
  String get deleteBody => _t(
      'ستُحذف المحادثة ورسائلها نهائياً من الخادم ولا يمكن استرجاعها.',
      'The conversation and its messages will be permanently deleted from the server. This cannot be undone.');
  String get sources =>
      _t('المصادر المستخدمة في الإجابة', 'Sources used in this answer');
  String get open => _t('فتح', 'Open');
  String get notOpenable =>
      _t('غير متاح على هذا الجهاز', 'Not available on this device');
  String get otherVehicle => _t(
      'يخص مركبة أخرى — لن يُفتح', 'Belongs to another vehicle — not opened');
  String get limitations => _t('حدود الإجابة', 'Limitations');
  String get recommendedTests => _t('فحوصات مقترحة قبل استبدال القطع',
      'Recommended tests before replacing parts');
  String get followUps => _t('أسئلة متابعة', 'Follow-up questions');
  String get actions => _t('إجراءات مقترحة', 'Suggested actions');
  String get unsupportedAction =>
      _t('إجراء غير مدعوم — لم يُنفَّذ', 'Unsupported action — not executed');
  String get confirmActionTitle => _t('تأكيد الإجراء', 'Confirm action');
  String get confirm => _t('متابعة', 'Continue');
  String get dataAsOf => _t('البيانات حتى', 'Data as of');
  String get severity => _t('الخطورة', 'Severity');
  String get confidence => _t('الثقة', 'Confidence');
  String get evidence => _t('كفاية الأدلة', 'Evidence');
  String get live => _t('حي', 'Live');
  String get historical => _t('تاريخي', 'Historical');
  String get feedbackHelpful => _t('مفيد', 'Helpful');
  String get feedbackNotHelpful => _t('غير مفيد', 'Not helpful');
  String get feedbackIncorrect =>
      _t('معلومة غير صحيحة', 'Incorrect information');
  String get feedbackMissing => _t('معلومة ناقصة', 'Missing information');
  String get feedbackTitle =>
      _t('ما المشكلة في الرد؟', 'What was wrong with this answer?');
  String get feedbackComment => _t('ملاحظة اختيارية (بدون بيانات شخصية)',
      'Optional comment (no personal data)');
  String get feedbackSend => _t('إرسال التقييم', 'Send feedback');
  String get feedbackThanks =>
      _t('شكراً، أُرسل التقييم', 'Thanks — feedback sent');
  String get unknownSource => _t('مصدر غير معروف', 'Unknown source');

  String phase(AssistantRequestPhase phase) => switch (phase) {
        AssistantRequestPhase.creatingConversation =>
          _t('إنشاء المحادثة…', 'Creating conversation…'),
        AssistantRequestPhase.connecting =>
          _t('الاتصال بالخادم…', 'Connecting…'),
        AssistantRequestPhase.retrievingContext =>
          _t('استرجاع بيانات مركبتك…', 'Retrieving your vehicle data…'),
        AssistantRequestPhase.analyzing => _t('تحليل البيانات…', 'Analyzing…'),
        AssistantRequestPhase.generating =>
          _t('كتابة الإجابة…', 'Writing the answer…'),
        AssistantRequestPhase.recovering =>
          _t('انقطع البث — استرجاع الرد…', 'Stream interrupted — recovering…'),
        AssistantRequestPhase.cancelling => _t('جارٍ الإلغاء…', 'Cancelling…'),
      };

  String issueTitle(AssistantIssueKind kind) => switch (kind) {
        AssistantIssueKind.vehicleNotSelected => vehicleNotSelectedTitle,
        AssistantIssueKind.offline => _t('لا اتصال بالخادم', 'Offline'),
        AssistantIssueKind.timeout => _t('انتهت المهلة', 'Request timed out'),
        AssistantIssueKind.backendUnavailable => _t(
            'خدمة المساعد غير متاحة على الخادم بعد',
            'Assistant service not available on the server yet'),
        AssistantIssueKind.unauthorized => _t('غير مصرّح', 'Not authorized'),
        AssistantIssueKind.rateLimited =>
          _t('طلبات كثيرة', 'Too many requests'),
        AssistantIssueKind.server => _t('خطأ في الخادم', 'Server error'),
        AssistantIssueKind.invalidResponse =>
          _t('رد غير صالح من الخادم', 'Invalid server response'),
        AssistantIssueKind.validation => _t('طلب غير صالح', 'Invalid request'),
        AssistantIssueKind.notFound => conversationNotFound,
      };

  // صياغة للمستخدم: لا رموز HTTP ولا أسماء ملفات (التفاصيل للمطوّر في
  // AI_VEHICLE_ASSISTANT_BACKEND_REQUIREMENTS.md).
  String backendUnavailableHint() => _t(
      'المساعد جاهز على هذا الجهاز وسيعمل تلقائياً عند تفعيل خدمته على الخادم. بقية ميزات التطبيق تعمل كالمعتاد.',
      'The assistant is ready on this device and will work automatically once its server service is enabled. All other app features work as usual.');

  String infoKind(AssistantInfoKind kind) => switch (kind) {
        AssistantInfoKind.vehicleSpecific =>
          _t('بيانات هذه المركبة', 'This vehicle\'s data'),
        AssistantInfoKind.confirmedDiagnostic =>
          _t('بيانات تشخيص مؤكدة', 'Confirmed diagnostic data'),
        AssistantInfoKind.historical =>
          _t('من سجل المركبة', 'From the vehicle history'),
        AssistantInfoKind.interpretation =>
          _t('تفسير الذكاء الاصطناعي', 'AI interpretation'),
        AssistantInfoKind.possibleCause =>
          _t('سبب محتمل — غير مؤكد', 'Possible cause — not confirmed'),
        AssistantInfoKind.assumption =>
          _t('افتراض غير متحقق منه', 'Unverified assumption'),
        AssistantInfoKind.generalKnowledge => _t(
            'معرفة عامة (ليست من بيانات مركبتك)',
            'General knowledge (not your vehicle data)'),
        AssistantInfoKind.unavailable =>
          _t('معلومة غير متاحة', 'Unavailable information'),
      };

  String sufficiency(AssistantDataSufficiency value) => switch (value) {
        AssistantDataSufficiency.sufficient => _t('كافية', 'Sufficient'),
        AssistantDataSufficiency.partial => _t('جزئية', 'Partial'),
        AssistantDataSufficiency.insufficient =>
          _t('غير كافية', 'Insufficient'),
        AssistantDataSufficiency.none => _t('لا بيانات', 'No data'),
      };

  String confidenceLevel(AssistantConfidence value) => switch (value) {
        AssistantConfidence.low => _t('منخفضة', 'Low'),
        AssistantConfidence.moderate => _t('متوسطة', 'Moderate'),
        AssistantConfidence.high => _t('مرتفعة', 'High'),
      };

  String severityLabel(FindingSeverity value) => en
      ? switch (value) {
          FindingSeverity.info => 'Info',
          FindingSeverity.low => 'Low',
          FindingSeverity.medium => 'Medium',
          FindingSeverity.high => 'High',
          FindingSeverity.critical => 'Critical',
        }
      : value.label;

  String dtcState(DtcState value) => en
      ? switch (value) {
          DtcState.stored => 'Stored',
          DtcState.pending => 'Pending',
          DtcState.confirmed => 'Confirmed',
          DtcState.permanent => 'Permanent',
          DtcState.intermittent => 'Intermittent',
          DtcState.historical => 'Historical',
          DtcState.unknown => 'Unknown',
        }
      : value.label;

  String sourceType(AssistantSourceType? type) => switch (type) {
        AssistantSourceType.diagnosticSession => _t('جلسة فحص', 'Scan session'),
        AssistantSourceType.dtc => _t('كود عطل', 'Fault code'),
        AssistantSourceType.sensorReading => _t('قراءة حساس', 'Sensor reading'),
        AssistantSourceType.freezeFrame => _t('إطار تجميد', 'Freeze frame'),
        AssistantSourceType.maintenanceRecord =>
          _t('سجل صيانة', 'Maintenance record'),
        AssistantSourceType.maintenancePlanItem =>
          _t('بند صيانة', 'Maintenance item'),
        AssistantSourceType.baseline => _t('خط الأساس', 'Health baseline'),
        AssistantSourceType.aiReport =>
          _t('تحليل ذكي سابق', 'Previous AI analysis'),
        AssistantSourceType.healthScore => _t('درجة الصحة', 'Health score'),
        AssistantSourceType.trip => _t('رحلة', 'Trip'),
        AssistantSourceType.liveSnapshot => _t('لقطة حية', 'Live snapshot'),
        AssistantSourceType.liveRecording => _t('تسجيل حي', 'Live recording'),
        AssistantSourceType.notification => _t('تنبيه', 'Notification'),
        AssistantSourceType.diagnosticReport =>
          _t('تقرير تشخيص', 'Diagnostic report'),
        AssistantSourceType.vehicleProfile =>
          _t('ملف المركبة', 'Vehicle profile'),
        null => unknownSource,
      };

  String attachmentType(AssistantAttachmentType type) => switch (type) {
        AssistantAttachmentType.diagnosticSession =>
          _t('جلسات الفحص', 'Scan sessions'),
        AssistantAttachmentType.dtc => _t('أكواد الأعطال', 'Fault codes'),
        AssistantAttachmentType.freezeFrame =>
          _t('إطارات التجميد', 'Freeze frames'),
        AssistantAttachmentType.sensor =>
          _t('قراءات حساسات مسجّلة', 'Recorded sensor readings'),
        AssistantAttachmentType.liveSnapshot =>
          _t('لقطة بيانات حية', 'Live data snapshot'),
        AssistantAttachmentType.liveRecording =>
          _t('تسجيلات البيانات الحية', 'Live data recordings'),
        AssistantAttachmentType.maintenanceRecord =>
          _t('سجل الصيانة', 'Maintenance records'),
        AssistantAttachmentType.maintenancePlanItem =>
          _t('خطة الصيانة', 'Maintenance schedule'),
        AssistantAttachmentType.baselineReport =>
          _t('خط الأساس', 'Health baseline'),
        AssistantAttachmentType.aiAnalysis =>
          _t('تحليلات ذكية سابقة', 'Previous AI analyses'),
        AssistantAttachmentType.trip => _t('الرحلات', 'Trips'),
        AssistantAttachmentType.diagnosticReport =>
          _t('تقرير التشخيص الحالي', 'Current diagnostic report'),
        AssistantAttachmentType.healthScore => _t('درجة الصحة', 'Health score'),
        AssistantAttachmentType.notification =>
          _t('التنبيهات', 'Notifications'),
      };

  String syncStatus(AssistantSyncStatus status) => switch (status) {
        AssistantSyncStatus.synced => _t('على الخادم', 'On server'),
        AssistantSyncStatus.pending => _t('بانتظار الرفع', 'Upload pending'),
        AssistantSyncStatus.localOnly => _t('على الجهاز فقط', 'Device only'),
        AssistantSyncStatus.unknown =>
          _t('مزامنة غير مؤكدة', 'Sync unconfirmed'),
      };

  String get liveSnapshotNow =>
      _t('لقطة القراءات الحالية', 'Current readings snapshot');
  String get liveSessionSummary => _t('ملخص الجلسة الحية (أدنى/أعلى/متوسط)',
      'Live session summary (min/max/avg)');
}

// ============================================================
// ألوان وأيقونات
// ============================================================

Color assistantSeverityColor(FindingSeverity? severity, Palette palette) =>
    switch (severity) {
      FindingSeverity.critical => AppColors.error,
      FindingSeverity.high => AppColors.error,
      FindingSeverity.medium => AppColors.warning,
      FindingSeverity.low => AppColors.success,
      FindingSeverity.info => palette.onPrimary,
      null => palette.textMuted,
    };

(Color, IconData) assistantInfoKindStyle(
        AssistantInfoKind kind, Palette palette) =>
    switch (kind) {
      AssistantInfoKind.vehicleSpecific => (
          palette.onPrimary,
          Icons.directions_car_rounded
        ),
      AssistantInfoKind.confirmedDiagnostic => (
          AppColors.success,
          Icons.verified_rounded
        ),
      AssistantInfoKind.historical => (
          palette.onPrimary,
          Icons.history_rounded
        ),
      AssistantInfoKind.interpretation => (
          palette.onPrimary,
          Icons.psychology_alt_rounded
        ),
      AssistantInfoKind.possibleCause => (
          AppColors.warning,
          Icons.help_outline_rounded
        ),
      AssistantInfoKind.assumption => (
          AppColors.warning,
          Icons.report_gmailerrorred_rounded
        ),
      AssistantInfoKind.generalKnowledge => (
          palette.textMuted,
          Icons.menu_book_rounded
        ),
      AssistantInfoKind.unavailable => (AppColors.error, Icons.block_rounded),
    };

IconData assistantSourceIcon(AssistantSourceType? type) => switch (type) {
      AssistantSourceType.diagnosticSession => Icons.manage_search_rounded,
      AssistantSourceType.dtc => Icons.warning_amber_rounded,
      AssistantSourceType.sensorReading => Icons.show_chart_rounded,
      AssistantSourceType.freezeFrame => Icons.ac_unit_rounded,
      AssistantSourceType.maintenanceRecord => Icons.build_rounded,
      AssistantSourceType.maintenancePlanItem => Icons.event_note_rounded,
      AssistantSourceType.baseline => Icons.timeline_rounded,
      AssistantSourceType.aiReport => Icons.psychology_alt_rounded,
      AssistantSourceType.healthScore => Icons.health_and_safety_rounded,
      AssistantSourceType.trip => Icons.route_rounded,
      AssistantSourceType.liveSnapshot => Icons.speed_rounded,
      AssistantSourceType.liveRecording => Icons.fiber_manual_record_rounded,
      AssistantSourceType.notification => Icons.notifications_rounded,
      AssistantSourceType.diagnosticReport => Icons.picture_as_pdf_rounded,
      AssistantSourceType.vehicleProfile => Icons.directions_car_rounded,
      null => Icons.description_outlined,
    };

IconData assistantAttachmentIcon(AssistantAttachmentType type) =>
    switch (type) {
      AssistantAttachmentType.diagnosticSession => Icons.manage_search_rounded,
      AssistantAttachmentType.dtc => Icons.warning_amber_rounded,
      AssistantAttachmentType.freezeFrame => Icons.ac_unit_rounded,
      AssistantAttachmentType.sensor => Icons.show_chart_rounded,
      AssistantAttachmentType.liveSnapshot => Icons.speed_rounded,
      AssistantAttachmentType.liveRecording =>
        Icons.fiber_manual_record_rounded,
      AssistantAttachmentType.maintenanceRecord => Icons.build_rounded,
      AssistantAttachmentType.maintenancePlanItem => Icons.event_note_rounded,
      AssistantAttachmentType.baselineReport => Icons.timeline_rounded,
      AssistantAttachmentType.aiAnalysis => Icons.psychology_alt_rounded,
      AssistantAttachmentType.trip => Icons.route_rounded,
      AssistantAttachmentType.diagnosticReport => Icons.picture_as_pdf_rounded,
      AssistantAttachmentType.healthScore => Icons.health_and_safety_rounded,
      AssistantAttachmentType.notification => Icons.notifications_rounded,
    };

String assistantTime(DateTime time) => formatRecordTime(time.toLocal());

// ============================================================
// شرائح المعلومات الوصفية
// ============================================================

/// الخطورة، الثقة، كفاية الأدلة، وعمر البيانات (§9.1، §17).
class AssistantMetaChips extends StatelessWidget {
  const AssistantMetaChips({super.key, required this.message});

  final AssistantMessage message;

  @override
  Widget build(BuildContext context) {
    final s = AssistantStrings.of(context);
    final palette = Palette.of(context);
    final chips = <Widget>[
      if (message.severity != null)
        DiagTag(
          label: '${s.severity}: ${s.severityLabel(message.severity!)}',
          color: assistantSeverityColor(message.severity, palette),
          icon: Icons.priority_high_rounded,
        ),
      if (message.confidenceLevel != null || message.confidence != null)
        DiagTag(
          label: '${s.confidence}: '
              '${message.confidenceLevel != null ? s.confidenceLevel(message.confidenceLevel!) : ''}'
              '${message.confidence != null ? ' (${(message.confidence! * 100).round()}%)' : ''}',
          color: palette.onPrimary,
          icon: Icons.insights_rounded,
        ),
      if (message.dataSufficiency != null)
        DiagTag(
          label: '${s.evidence}: ${s.sufficiency(message.dataSufficiency!)}',
          color: switch (message.dataSufficiency!) {
            AssistantDataSufficiency.sufficient => AppColors.success,
            AssistantDataSufficiency.partial => AppColors.warning,
            _ => AppColors.error,
          },
          icon: Icons.fact_check_rounded,
        ),
      if (message.dataAsOf != null)
        DiagTag(
          label: '${s.dataAsOf}: ${assistantTime(message.dataAsOf!)}',
          color: palette.textMuted,
          icon: Icons.schedule_rounded,
        ),
    ];
    if (chips.isEmpty) return const SizedBox.shrink();
    return Wrap(spacing: 6, runSpacing: 6, children: chips);
  }
}

// ============================================================
// أقسام الرد المصنّفة
// ============================================================

class AssistantSectionView extends StatelessWidget {
  const AssistantSectionView({super.key, required this.section});

  final AssistantAnswerSection section;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final s = AssistantStrings.of(context);
    final (color, icon) = assistantInfoKindStyle(section.kind, palette);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(kRadiusSmall),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  section.title == null
                      ? s.infoKind(section.kind)
                      : '${s.infoKind(section.kind)} — ${section.title}',
                  style: TextStyle(
                      fontSize: AppFontSize.caption,
                      fontWeight: FontWeight.w800,
                      color: color),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          AssistantMarkdown(section.text, fontSize: AppFontSize.bodySmall),
        ],
      ),
    );
  }
}

// ============================================================
// المصادر (الأدلة)
// ============================================================

class AssistantSourceTile extends StatelessWidget {
  const AssistantSourceTile({
    super.key,
    required this.source,
    this.onOpen,
    this.blockedReason,
  });

  final AssistantSource source;

  /// null = لا يمكن فتحه هنا.
  final VoidCallback? onOpen;
  final String? blockedReason;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final s = AssistantStrings.of(context);
    final title = source.label ??
        source.code ??
        (source.sensorKey == null
            ? s.sourceType(source.type)
            : HealthSensorKeys.label(source.sensorKey!));
    final details = <String>[
      s.sourceType(source.type),
      if (source.type == null && source.rawType.isNotEmpty) source.rawType,
      if (source.value != null)
        '${formatDiagNumber(source.value!)}${source.unit == null ? '' : ' ${source.unit}'}',
      if (source.collectedAt != null) assistantTime(source.collectedAt!),
      if (source.kind != null) s.infoKind(source.kind!),
    ];
    return InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(assistantSourceIcon(source.type),
                size: 17, color: palette.onPrimary),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                        fontSize: AppFontSize.bodySmall,
                        fontWeight: FontWeight.w700,
                        color: palette.text),
                  ),
                  Text(
                    details.join(' • '),
                    style: TextStyle(
                        fontSize: AppFontSize.micro, color: palette.textMuted),
                  ),
                  if (source.note != null)
                    Text(source.note!,
                        style: TextStyle(
                            fontSize: AppFontSize.micro,
                            color: palette.textMuted)),
                  if (onOpen == null)
                    Text(
                      blockedReason ?? s.notOpenable,
                      style: const TextStyle(
                          fontSize: AppFontSize.micro,
                          color: AppColors.warning),
                    ),
                ],
              ),
            ),
            if (onOpen != null)
              Icon(Icons.chevron_right_rounded,
                  size: 18, color: palette.textMuted),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// بطاقات منظّمة
// ============================================================

class AssistantDtcCardView extends StatelessWidget {
  const AssistantDtcCardView({super.key, required this.card, this.onOpen});

  final AssistantDtcCard card;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final s = AssistantStrings.of(context);
    return _CardFrame(
      onTap: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              DtcCodeBadge(code: card.code, compact: true),
              if (card.severity != null)
                DiagTag(
                  label: s.severityLabel(card.severity!),
                  color: assistantSeverityColor(card.severity, palette),
                ),
              if (card.state != null)
                DiagTag(
                    label: s.dtcState(card.state!), color: palette.onPrimary),
            ],
          ),
          if (card.title != null || card.description != null) ...[
            const SizedBox(height: 6),
            Text(
              card.title ?? card.description!,
              style: TextStyle(
                  fontSize: AppFontSize.bodySmall,
                  fontWeight: FontWeight.w700,
                  color: palette.text),
            ),
          ],
          if (card.title != null && card.description != null)
            Text(card.description!,
                style: TextStyle(
                    fontSize: AppFontSize.caption, color: palette.textMuted)),
          for (final (label, value) in <(String, String?)>[
            (s.likelyCause, card.likelyCause),
            (s.suspectedComponent, card.suspectedComponent),
            (s.nextStep, card.nextAction),
          ])
            if (value != null)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(
                        text: '$label: ',
                        style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: palette.textMuted)),
                    TextSpan(text: value),
                  ]),
                  style: TextStyle(
                      fontSize: AppFontSize.caption,
                      color: palette.text,
                      height: 1.45),
                ),
              ),
          if (card.ecu != null ||
              card.occurrences != null ||
              card.lastSeen != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                <String>[
                  if (card.ecu != null) 'ECU ${card.ecu}',
                  if (card.occurrences != null) '× ${card.occurrences}',
                  if (card.firstSeen != null) assistantTime(card.firstSeen!),
                  if (card.lastSeen != null) assistantTime(card.lastSeen!),
                ].join(' • '),
                style: TextStyle(
                    fontSize: AppFontSize.micro, color: palette.textMuted),
              ),
            ),
        ],
      ),
    );
  }
}

class AssistantSensorCardView extends StatelessWidget {
  const AssistantSensorCardView({super.key, required this.card, this.onOpen});

  final AssistantSensorCard card;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final s = AssistantStrings.of(context);
    final color = switch (card.status) {
      AssistantReadingStatus.normal => AppColors.success,
      AssistantReadingStatus.attention => AppColors.warning,
      AssistantReadingStatus.abnormal => AppColors.error,
      null => palette.onPrimary,
    };
    String number(double? value) =>
        value == null ? '—' : formatDiagNumber(value);
    final unit = card.unit == null ? '' : ' ${card.unit}';
    return _CardFrame(
      onTap: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.show_chart_rounded, size: 16, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  card.label ?? HealthSensorKeys.label(card.key),
                  style: TextStyle(
                      fontSize: AppFontSize.bodySmall,
                      fontWeight: FontWeight.w700,
                      color: palette.text),
                ),
              ),
              if (card.isLive != null)
                DiagTag(
                  label: card.isLive! ? s.live : s.historical,
                  color: card.isLive! ? AppColors.success : palette.textMuted,
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${number(card.value)}$unit',
            textDirection: TextDirection.ltr,
            style: TextStyle(
                fontSize: AppFontSize.titleLarge,
                fontWeight: FontWeight.w800,
                color: color),
          ),
          if (card.min != null || card.max != null || card.average != null)
            Text(
              'min ${number(card.min)} • max ${number(card.max)} • avg ${number(card.average)}$unit',
              textDirection: TextDirection.ltr,
              style: TextStyle(
                  fontSize: AppFontSize.micro, color: palette.textMuted),
            ),
          if (card.referenceRange != null)
            Text(card.referenceRange!,
                style: TextStyle(
                    fontSize: AppFontSize.micro, color: palette.textMuted)),
          if (card.sampledAt != null ||
              (card.periodStart != null && card.periodEnd != null))
            Text(
              card.sampledAt != null
                  ? assistantTime(card.sampledAt!)
                  : '${assistantTime(card.periodStart!)} → ${assistantTime(card.periodEnd!)}',
              style: TextStyle(
                  fontSize: AppFontSize.micro, color: palette.textMuted),
            ),
        ],
      ),
    );
  }
}

/// نص بطاقة الصيانة بلغة الواجهة.
///
/// الخادم يرسل مفاتيح (`brakeFluid`، `dueNow`) وأرقاماً بإشارة سالبة؛ هنا
/// تصبح أسماء بنود مركز الصيانة نفسها وعبارات مثل «متأخر 9,006 كم». العنوان
/// الذي ليس مفتاحاً معروفاً (بند مخصّص) يُعرض كما وصل.
class AssistantMaintenanceText {
  AssistantMaintenanceText(this.card, {required this.english, DateTime? now})
      : _now = now ?? DateTime.now();

  final AssistantMaintenanceCard card;
  final bool english;
  final DateTime _now;

  String _t(String ar, String en) => english ? en : ar;

  static String _key(String value) =>
      value.replaceAll(RegExp(r'[\s_\-]'), '').toLowerCase();

  late final MaintenanceDueState? state = () {
    final raw = card.state;
    if (raw == null) return null;
    return MaintenanceDueState.values
        .where((value) => _key(value.name) == _key(raw))
        .firstOrNull;
  }();

  bool get _urgent =>
      state == MaintenanceDueState.overdue ||
      state == MaintenanceDueState.dueNow;

  String get title {
    final category = MaintenanceCategory.defaultSet
        .where((value) => _key(value.name) == _key(card.title))
        .firstOrNull;
    if (category == null) return card.title;
    if (!english) return category.label;
    final words = category.name.replaceAllMapped(
        RegExp('[A-Z]'), (match) => ' ${match[0]!.toLowerCase()}');
    return words[0].toUpperCase() + words.substring(1);
  }

  String _km(double value) =>
      '${formatMaintenanceKm(value.abs())} ${_t('كم', 'km')}';

  String? get _stateLabel => switch (state) {
        null => card.state,
        final value when !english => value.label,
        MaintenanceDueState.ok => 'On schedule',
        MaintenanceDueState.upcoming => 'Coming up',
        MaintenanceDueState.dueNow => 'Due now',
        MaintenanceDueState.overdue => 'Overdue',
        MaintenanceDueState.unknown => 'Not enough data',
      };

  /// الحالة والمسافة، مثل «مستحق الآن • متبقٍ 390 كم».
  String? get status {
    final label = _stateLabel;
    final remaining = card.remainingKm;
    String? distance;
    if (remaining == null) {
      if (card.nextDueKm case final double due) {
        distance = _t('عند ${_km(due)}', 'at ${_km(due)}');
      }
    } else if (remaining.round() < 0) {
      if (state == MaintenanceDueState.overdue) {
        return _t('متأخر ${_km(remaining)}', 'Overdue by ${_km(remaining)}');
      }
      distance = _t('متأخر ${_km(remaining)}', '${_km(remaining)} overdue');
    } else if (remaining.round() > 0 && state != MaintenanceDueState.overdue) {
      // متأخر بالزمن وما زالت له مسافة: المسافة هنا تُربك.
      distance = _t('متبقٍ ${_km(remaining)}', '${_km(remaining)} left');
    }
    final parts = <String>[
      if (label != null) label,
      if (distance != null) distance,
    ];
    return parts.isEmpty ? null : parts.join(' • ');
  }

  /// موعد قادم بالتاريخ. بند مستحق بالمسافة الآن وتاريخه بعيد (سنة مثلاً) لا
  /// يُعرض تاريخه: يناقض الحالة.
  String? get due {
    final date = card.nextDueDate;
    if (date == null) return null;
    if (_urgent && date.difference(_now) > const Duration(days: 30)) {
      return null;
    }
    // اليوم نفسه ليس متأخراً.
    return date.add(const Duration(days: 1)).isBefore(_now)
        ? _t('كان موعده: ${_day(date)}', 'Was due: ${_day(date)}')
        : _t('موعده: ${_day(date)}', 'Due: ${_day(date)}');
  }

  String? get lastDone {
    final parts = <String>[
      if (card.lastDoneAt case final DateTime at) _day(at),
      if (card.lastDoneKm case final double km)
        _t('عند ${_km(km)}', 'at ${_km(km)}'),
    ];
    return parts.isEmpty
        ? null
        : '${_t('آخر صيانة', 'Last service')}: ${parts.join(' • ')}';
  }

  /// مواعيد الصيانة أيام تقويمية محفوظة كمنتصف ليل UTC: لا ساعة لها، ولا
  /// ينزاح يومها مع المنطقة الزمنية.
  String _day(DateTime value) {
    final utc = value.toUtc();
    final day = utc == maintenanceCalendarDate(utc) ? utc : value.toLocal();
    return DateFormat('d MMMM yyyy', english ? 'en' : 'ar').format(day);
  }
}

class AssistantMaintenanceCardView extends StatelessWidget {
  const AssistantMaintenanceCardView(
      {super.key, required this.card, this.onOpen});

  final AssistantMaintenanceCard card;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final text = AssistantMaintenanceText(card,
        english: AssistantStrings.of(context).en);
    // نفس دلالة الألوان في مركز الصيانة.
    final color = switch (text.state) {
      MaintenanceDueState.overdue ||
      MaintenanceDueState.dueNow =>
        palette.error,
      MaintenanceDueState.upcoming => palette.warning,
      _ => palette.textMuted,
    };
    final muted =
        TextStyle(fontSize: AppFontSize.micro, color: palette.textMuted);
    return _CardFrame(
      onTap: onOpen,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.build_rounded, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text.title,
                    style: TextStyle(
                        fontSize: AppFontSize.bodySmall,
                        fontWeight: FontWeight.w700,
                        color: palette.text)),
                if (text.status case final String status)
                  Text(status,
                      style: TextStyle(
                          fontSize: AppFontSize.caption,
                          fontWeight: FontWeight.w700,
                          color: color)),
                if (text.due case final String due) Text(due, style: muted),
                if (text.lastDone case final String last)
                  Text(last, style: muted),
                if (card.note != null)
                  Text(card.note!,
                      style: TextStyle(
                          fontSize: AppFontSize.micro, color: palette.text)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class AssistantChartView extends StatelessWidget {
  const AssistantChartView({super.key, required this.chart});

  final AssistantChart chart;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final last = chart.points.last;
    return _CardFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${chart.label ?? HealthSensorKeys.label(chart.key)}'
            ' — ${formatDiagNumber(last.value)}${chart.unit == null ? '' : ' ${chart.unit}'}',
            style: TextStyle(
                fontSize: AppFontSize.caption,
                fontWeight: FontWeight.w700,
                color: palette.text),
          ),
          const SizedBox(height: 6),
          SensorSparkline(
              values: [for (final point in chart.points) point.value]),
          if (chart.points.first.at != null && last.at != null)
            Text(
              '${assistantTime(chart.points.first.at!)} → ${assistantTime(last.at!)}',
              style: TextStyle(
                  fontSize: AppFontSize.micro, color: palette.textMuted),
            ),
        ],
      ),
    );
  }
}

class AssistantHealthSummaryView extends StatelessWidget {
  const AssistantHealthSummaryView(
      {super.key, required this.summary, this.onOpen});

  final AssistantHealthSummary summary;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final s = AssistantStrings.of(context);
    return _CardFrame(
      onTap: onOpen,
      child: Row(
        children: [
          Icon(Icons.health_and_safety_rounded, color: palette.onPrimary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              <String>[
                if (summary.score != null)
                  '${s.healthScore}: ${summary.score!.round()}/100',
                if (summary.status != null) summary.status!,
                if (summary.activeFaults != null)
                  '${s.activeFaults}: ${summary.activeFaults}',
                if (summary.note != null) summary.note!,
              ].join(' • '),
              style:
                  TextStyle(fontSize: AppFontSize.caption, color: palette.text),
            ),
          ),
        ],
      ),
    );
  }
}

/// AssistantSendButton — زر مربع الكتابة في المحادثة، بثلاث حالات:
/// - جاهز: سهم إرسال.
/// - الرسالة في طريقها إلى الخادم: يتّسع ويعرض «جارٍ الإرسال…» مع حلقة.
/// - المساعد يجيب: الحلقة وحدها (مرحلة الإجابة مكتوبة فوق مربع الكتابة).
///
/// الضغط أثناء الإرسال أو الإجابة يوقف الطلب.
class AssistantSendButton extends StatelessWidget {
  const AssistantSendButton({
    super.key,
    required this.sending,
    required this.phase,
    required this.onSend,
    required this.onStop,
  });

  final bool sending;
  final AssistantRequestPhase? phase;
  final VoidCallback onSend;
  final VoidCallback onStop;

  /// الرسالة لم يستلمها الخادم بعد.
  static bool isDelivering(AssistantRequestPhase? phase) =>
      phase == AssistantRequestPhase.creatingConversation ||
      phase == AssistantRequestPhase.connecting;

  @override
  Widget build(BuildContext context) {
    final s = AssistantStrings.of(context);
    final accent = AppAccentColor.of(context);
    final delivering = sending && isDelivering(phase);
    final cancelling = phase == AssistantRequestPhase.cancelling;
    final onPressed = !sending
        ? onSend
        : cancelling
            ? null
            : onStop;
    final foreground = accent.onAccentColor;
    return Semantics(
      container: true,
      button: true,
      enabled: onPressed != null,
      liveRegion: delivering,
      label: delivering ? s.sending : null,
      child: MotionPress(
        child: Tooltip(
          message: sending ? s.stop : s.send,
          child: Material(
            key: const ValueKey('assistant-send-button'),
            color: accent.accentColor,
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
              child: SizedBox(
                height: AppSizes.minTouchTarget,
                child: AnimatedSize(
                  duration: AppMotion.sizeDuration(context, AppMotion.short),
                  curve: AppMotion.standard,
                  alignment: AlignmentDirectional.centerEnd,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (delivering)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(
                              start: AppSpace.lg),
                          // الزر يشارك الصف مع حقل الكتابة: تكبير الخط لا
                          // يبتلع الحقل.
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 110),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: ExcludeSemantics(
                                child: Text(
                                  s.sending,
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: AppFontSize.caption,
                                    fontWeight: FontWeight.w700,
                                    color: foreground,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      SizedBox.square(
                        dimension: AppSizes.minTouchTarget,
                        child: sending
                            ? Stack(
                                alignment: Alignment.center,
                                children: [
                                  SizedBox.square(
                                    dimension: 26,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: foreground,
                                    ),
                                  ),
                                  Icon(Icons.stop_rounded,
                                      size: 16, color: foreground),
                                ],
                              )
                            : Icon(Icons.send_rounded,
                                size: AppSizes.iconMd, color: foreground),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// شريحة مرفق قابلة للحذف قبل الإرسال.
class AssistantAttachmentChip extends StatelessWidget {
  const AssistantAttachmentChip({
    super.key,
    required this.attachment,
    this.onRemove,
  });

  final AssistantAttachment attachment;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return InputChip(
      avatar: Icon(assistantAttachmentIcon(attachment.type),
          size: 16, color: palette.onPrimary),
      label: Text(
        attachment.label,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: AppFontSize.caption, color: palette.text),
      ),
      onDeleted: onRemove,
      deleteIcon: const Icon(Icons.close_rounded, size: 16),
      visualDensity: VisualDensity.compact,
    );
  }
}

class _CardFrame extends StatelessWidget {
  const _CardFrame({required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(kRadiusSmall),
        child: InkWell(
          borderRadius: BorderRadius.circular(kRadiusSmall),
          onTap: onTap,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(kRadiusSmall),
              border: Border.all(color: palette.border),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
