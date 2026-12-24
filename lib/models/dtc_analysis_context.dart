/// أدلة المركبة المرفقة بطلب `POST /api/analyze/dtc` (اختيارية).
///
/// تُرسل فقط القيم الموجودة فعلاً: غير المعروف يُحذف ولا يُستبدل بافتراض.
/// لا تتضمن رقم الهيكل (VIN) ولا بيانات شخصية ولا موقعاً.
library;

import 'diagnostic_scan.dart';
import 'fault_insight.dart';

/// قراءة حساس حديثة مرفقة كدليل.
class DtcEvidenceReading {
  const DtcEvidenceReading({
    required this.key,
    required this.label,
    required this.value,
    required this.unit,
    required this.sampledAt,
  });

  final String key;
  final String label;
  final num value;
  final String unit;
  final DateTime sampledAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'parameter': key,
        'label': label,
        'value': value,
        'unit': unit,
        'sampledAt': sampledAt.toUtc().toIso8601String(),
      };
}

/// تاريخ الكود في سجل هذه المركبة على التطبيق.
class DtcEvidenceHistory {
  const DtcEvidenceHistory({
    required this.code,
    required this.firstSeenAt,
    required this.lastSeenAt,
    required this.occurrenceCount,
    this.reappearanceCount = 0,
    this.returnedAfterClear = false,
  });

  final String code;
  final DateTime firstSeenAt;
  final DateTime lastSeenAt;
  final int occurrenceCount;
  final int reappearanceCount;
  final bool returnedAfterClear;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'code': code,
        'firstSeenAt': firstSeenAt.toUtc().toIso8601String(),
        'lastSeenAt': lastSeenAt.toUtc().toIso8601String(),
        'occurrenceCount': occurrenceCount,
        if (reappearanceCount > 0) 'reappearanceCount': reappearanceCount,
        if (returnedAfterClear) 'returnedAfterClear': true,
      };
}

class DtcAnalysisContext {
  const DtcAnalysisContext({
    this.vehicleId,
    this.language = 'ar',
    this.trigger,
    this.vehicle = const <String, dynamic>{},
    this.observations = const <FaultObservation>[],
    this.freezeFrames = const <FreezeFrameRecord>[],
    this.readings = const <DtcEvidenceReading>[],
    this.history = const <DtcEvidenceHistory>[],
  });

  static const int schemaVersion = 2;
  static const int maxReadings = 12;

  final String? vehicleId;
  final String language;

  /// `manual` | `comprehensive_scan` | `automatic_monitoring`.
  final String? trigger;

  /// الصانع/الطراز/السنة/المحرك/الوقود/العداد — الموجود منها فقط.
  final Map<String, dynamic> vehicle;
  final List<FaultObservation> observations;
  final List<FreezeFrameRecord> freezeFrames;
  final List<DtcEvidenceReading> readings;
  final List<DtcEvidenceHistory> history;

  /// بصمة الأدلة: تتغيّر حين تتغيّر الأعطال أو حالاتها أو وحداتها أو إطار
  /// التجميد — وحينها فقط يُعاد التحليل. القراءات الحية لا تدخل فيها (تتغيّر
  /// كل ثانية) كي لا يُكرر الفحص التلقائي الطلب بلا داعٍ.
  String signature(Iterable<String> codes) {
    final parts = <String>[
      for (final code in codes) 'c:${code.trim().toUpperCase()}',
      for (final item in observations)
        for (final entry in item.entries)
          'o:${item.id}:${entry.state.name}:${entry.failureType ?? ''}',
      for (final frame in freezeFrames)
        'f:${frame.triggerDtc}:${frame.ecuId}:${frame.frame}:'
            '${frame.values.map((v) => '${v.pid}=${v.value}').join(',')}',
    ]..sort();
    return '${vehicleId ?? ''}#${parts.toSet().join(';')}';
  }

  Map<String, dynamic> toJson(List<String> codes) {
    final wanted = codes.map((code) => code.toUpperCase()).toSet();
    final items = observations
        .where((item) => wanted.contains(item.code.toUpperCase()))
        .toList();
    final frames = freezeFrames
        .where((frame) =>
            frame.triggerDtc == null ||
            wanted.contains(frame.triggerDtc!.toUpperCase()))
        .toList();
    final past = history
        .where((item) => wanted.contains(item.code.toUpperCase()))
        .toList();
    return <String, dynamic>{
      'schemaVersion': schemaVersion,
      'responseStyle': 'concise',
      'language': language,
      if (vehicleId != null) 'vehicleId': vehicleId,
      if (trigger != null) 'trigger': trigger,
      if (vehicle.isNotEmpty) 'vehicle': vehicle,
      if (items.isNotEmpty)
        'observations': items.map((item) => item.toJson()).toList(),
      if (frames.isNotEmpty)
        'freezeFrames': frames.map((item) => item.toJson()).toList(),
      if (readings.isNotEmpty)
        'liveReadings':
            readings.take(maxReadings).map((item) => item.toJson()).toList(),
      if (past.isNotEmpty)
        'history': past.map((item) => item.toJson()).toList(),
    };
  }
}
