/// جواب «هل أقود السيارة؟» من نتيجة الفحص الشامل — محلي وبلا شبكة.
///
/// درجة كل عطل هي الأشد بين [DtcAlertClassifier] المحلي وما تعرضه بطاقة
/// العطل من تحليل الخادم إن وصل، فلا يخالف الجواب شاشة الأعطال. الخادم يرفع
/// الجواب ولا يخفّضه. حدود الحرارة من [AlertThresholds] كالتنبيهات.
///
/// لا يوجد جواب «السيارة آمنة»: الفحص لا يرى المكابح ولا الإطارات.
library;

import '../models/diagnostic_scan.dart';
import '../models/dtc_analysis.dart';
import '../models/fault_insight.dart';
import '../models/vehicle_health.dart';
import '../models/vehicle_notification.dart';
import 'dtc_analysis_response_mapper.dart';
import 'dtc_classifier.dart';
import 'local_alert_rules.dart';

enum DriveAnswer {
  /// توقف، ولا تكمل القيادة.
  stop,

  /// قُد بحذر، وافحصها قريباً.
  caution,

  /// لم يجد الفحص ما يمنع القيادة.
  nothingFound,

  /// لا يمكن الحكم من هذا الفحص.
  unknown,
}

/// لماذا لا يمكن الحكم.
enum DriveUnknownReason {
  faultsNotRead,
  cancelled,
  lampWithoutCode,
  codesChanged,
  expired,
}

enum DriveTemperature { coolant, oil }

class DriveVerdict {
  const DriveVerdict({
    required this.answer,
    this.unknownReason,
    this.faults = const <LocalDtcAssessment>[],
    this.ecuId = '',
    this.temperature,
    this.temperatureValue,
    this.coolant,
    this.notChecked = const <String>[],
  });

  final DriveAnswer answer;
  final DriveUnknownReason? unknownReason;

  /// أعطال الفحص بلا تكرار، والأخطر أولاً.
  final List<LocalDtcAssessment> faults;

  /// الوحدة التي أبلغت بأخطر عطل.
  final String ecuId;

  /// الحرارة التي بلغت حدها، إن وُجدت.
  final DriveTemperature? temperature;
  final double? temperatureValue;

  /// حرارة المحرك المقروءة، للعرض عند سلامتها.
  final double? coolant;

  /// ما لا يراه هذا الفحص.
  final List<String> notChecked;

  LocalDtcAssessment? get mainFault => faults.firstOrNull;

  static const Duration validity = Duration(hours: 24);

  /// ساعة الهاتف قد ترجع قليلاً بعد مزامنة الوقت.
  static const Duration _clockSlack = Duration(minutes: 5);

  /// تغيّرت قائمة الأكواد بعد الفحص (مسح أو قراءة أحدث). ما أُبقي لأن وضعه
  /// لم يُقرأ ليس تغيّراً، والفحص الفاشل لم يحدّث القائمة أصلاً.
  static bool codesChangedSince(
    ComprehensiveScanResult result,
    Iterable<ScannedDtc> currentDtcs,
  ) {
    if (result.completeness == ScanCompleteness.failed) return false;
    final unread = result.unreadStates;
    Set<String> readKeys(Iterable<ScannedDtc> dtcs) => <String>{
          for (final item in dtcs)
            if (!unread.contains(item.state)) item.key,
        };
    final current = readKeys(currentDtcs);
    final scanned = readKeys(result.dtcs);
    return current.length != scanned.length || !current.containsAll(scanned);
  }

  /// [currentDtcs] الأكواد المعروفة الآن، لا أكواد الفحص وحدها: كود حرج أُبقي
  /// من قراءة سابقة أو ظهر بعد الفحص يجب ألا يختفي من الجواب.
  ///
  /// [analysis] تحليل الخادم للأكواد نفسها، أو null قبل وصوله وبلا شبكة.
  static DriveVerdict evaluate({
    required ComprehensiveScanResult result,
    required Iterable<ScannedDtc> currentDtcs,
    DtcAnalysisResult? analysis,
    required AlertThresholds thresholds,
    required DateTime now,
  }) {
    final age = now.difference(result.completedAt);
    final expired = age > validity || age < -_clockSlack;

    // الكود نفسه قد يأتي بأكثر من حالة أو وحدة: يبقى الأخطر.
    final worst = <String, (LocalDtcAssessment, String)>{};
    var confirmedCritical = false;
    for (final observation in FaultObservation.group(currentDtcs)) {
      final fault = _assess(observation, analysis);
      if (fault.isCritical) confirmedCritical = true;
      final known = worst[fault.code];
      if (known == null || fault.severity.index < known.$1.severity.index) {
        worst[fault.code] = (fault, observation.ecuId);
      }
    }
    final ordered = worst.values.toList()
      ..sort((a, b) {
        final bySeverity = a.$1.severity.index.compareTo(b.$1.severity.index);
        return bySeverity != 0 ? bySeverity : a.$1.code.compareTo(b.$1.code);
      });
    final faults = [for (final item in ordered) item.$1];

    double? reading(String key) {
      final value = result.liveSnapshot[key]?.toDouble();
      return value == null || !value.isFinite ? null : value;
    }

    final coolant = reading(HealthSensorKeys.coolant);
    final oil = reading(HealthSensorKeys.oilTemperature);
    // حرارة أقدم من مدة الصلاحية لا تصف المحرك الآن.
    (DriveTemperature, double)? reached(double coolantLimit, double oilLimit) {
      if (expired) return null;
      if (coolant != null && coolant >= coolantLimit) {
        return (DriveTemperature.coolant, coolant);
      }
      if (oil != null && oil >= oilLimit) return (DriveTemperature.oil, oil);
      return null;
    }

    DriveVerdict verdict(
      DriveAnswer answer, {
      DriveUnknownReason? reason,
      (DriveTemperature, double)? temperature,
    }) =>
        DriveVerdict(
          answer: answer,
          unknownReason: reason,
          faults: List.unmodifiable(faults),
          ecuId: ordered.firstOrNull?.$2 ?? '',
          temperature: temperature?.$1,
          temperatureValue: temperature?.$2,
          coolant: coolant,
          notChecked: _notChecked(currentDtcs),
        );

    // الأخطر يغلب: فحص ناقص أو قديم لا يخفي عطلاً حرجاً.
    final critical =
        reached(thresholds.coolantCriticalC, thresholds.oilTempCriticalC);
    if (confirmedCritical || critical != null) {
      return verdict(DriveAnswer.stop, temperature: critical);
    }

    if (expired) {
      return verdict(DriveAnswer.unknown, reason: DriveUnknownReason.expired);
    }
    if (codesChangedSince(result, currentDtcs)) {
      return verdict(DriveAnswer.unknown,
          reason: DriveUnknownReason.codesChanged);
    }

    final high = reached(thresholds.coolantHighC, thresholds.oilTempHighC);
    final needsCheck = faults.isNotEmpty &&
        faults.first.severity.index <= NotificationSeverity.medium.index;
    if (needsCheck || high != null) {
      return verdict(DriveAnswer.caution, temperature: high);
    }

    if (!result.faultsRead || result.unreadStates.isNotEmpty) {
      return verdict(DriveAnswer.unknown,
          reason: result.cancelled
              ? DriveUnknownReason.cancelled
              : DriveUnknownReason.faultsNotRead);
    }
    if (faults.isEmpty &&
        (result.milOn == true || (result.milDtcCount ?? 0) > 0)) {
      return verdict(DriveAnswer.unknown,
          reason: DriveUnknownReason.lampWithoutCode);
    }
    return verdict(DriveAnswer.nothingFound);
  }

  /// درجة العطل الواحد: الأشد بين حالاته محلياً وبين درجة بطاقته.
  static LocalDtcAssessment _assess(
      FaultObservation observation, DtcAnalysisResult? analysis) {
    final local = observation.entries
        .map((e) => DtcAlertClassifier.assess(e.code, state: e.state))
        .reduce((a, b) => b.severity.index < a.severity.index ? b : a);
    final card =
        const DTCAnalysisResponseMapper().map(observation, analysis: analysis);
    final shown = switch (card.severity) {
      FaultSeverityLevel.critical => NotificationSeverity.critical,
      FaultSeverityLevel.high => NotificationSeverity.high,
      FaultSeverityLevel.warning => NotificationSeverity.medium,
      FaultSeverityLevel.info => NotificationSeverity.low,
      FaultSeverityLevel.unknown => null,
    };
    if (shown == null || shown.index >= local.severity.index) return local;
    return local.raisedTo(
      shown,
      description: card.title,
      recommendation: shown == NotificationSeverity.critical
          ? DTCAnalysisResponseMapper.criticalNote
          : null,
    );
  }

  /// وحدة أبلغت بعطل قُرئت فعلاً، فلا تُذكر ضمن ما لم يُفحص.
  static List<String> _notChecked(Iterable<ScannedDtc> dtcs) {
    bool reported(String letter) =>
        dtcs.any((item) => item.code.toUpperCase().startsWith(letter));
    return <String>[
      'المكابح',
      'الإطارات',
      if (!reported('C')) 'ABS',
      if (!reported('B')) 'الوسائد الهوائية',
    ];
  }
}
