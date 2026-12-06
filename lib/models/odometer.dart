/// قراءة عداد المسافة مع مصدرها الصريح.
///
/// المواصفة تشترط التمييز بين:
/// - [OdometerSource.ecu]: قيمة أبلغ بها ECU فعلياً (PID 01A6 القياسي).
/// - [OdometerSource.manual]: قيمة أدخلها المستخدم.
/// - [OdometerSource.estimated]: تقدير التطبيق (آخر قيمة معروفة + مسافة
///   رحلات مسجّلة بتكامل السرعة).
///
/// لا تُعرض أبداً "المسافة منذ مسح الأكواد" (PID 0131) كقراءة عداد.
library;

enum OdometerSource { ecu, manual, estimated }

extension OdometerSourceX on OdometerSource {
  String get label {
    switch (this) {
      case OdometerSource.ecu:
        return 'من وحدة التحكم (ECU)';
      case OdometerSource.manual:
        return 'إدخال يدوي';
      case OdometerSource.estimated:
        return 'تقدير التطبيق';
    }
  }

  /// قيمة ECU أوثق من اليدوي، واليدوي أوثق من التقدير.
  int get trustRank {
    switch (this) {
      case OdometerSource.ecu:
        return 3;
      case OdometerSource.manual:
        return 2;
      case OdometerSource.estimated:
        return 1;
    }
  }
}

class OdometerReading {
  const OdometerReading({
    required this.km,
    required this.source,
    required this.recordedAt,
    this.note = '',
  });

  final double km;
  final OdometerSource source;
  final DateTime recordedAt;
  final String note;

  bool get isEstimated => source == OdometerSource.estimated;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'km': km,
        'source': source.name,
        'recordedAt': recordedAt.toUtc().toIso8601String(),
        if (note.isNotEmpty) 'note': note,
      };

  static OdometerReading? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final km = raw['km'];
    final at = DateTime.tryParse('${raw['recordedAt']}');
    if (km is! num || at == null || km < 0) return null;
    final sourceName = '${raw['source']}';
    final source = OdometerSource.values.firstWhere(
      (item) => item.name == sourceName,
      orElse: () => OdometerSource.manual,
    );
    return OdometerReading(
      km: km.toDouble(),
      source: source,
      recordedAt: at.toUtc(),
      note: raw['note']?.toString() ?? '',
    );
  }
}

/// يحوّل نص رقم أدخله المستخدم إلى [double]، أو null إن لم يكن رقماً.
///
/// يقبل الأرقام العربية-الهندية (٠-٩) والفارسية (۰-۹) والفاصلة العشرية
/// العربية (٫)، ويتجاهل فواصل الآلاف (، و٬) والمسافات.
double? parseLocalizedNumber(String input) {
  final buffer = StringBuffer();
  for (final rune in input.trim().runes) {
    if (rune >= 0x0660 && rune <= 0x0669) {
      buffer.writeCharCode(0x30 + rune - 0x0660);
    } else if (rune >= 0x06F0 && rune <= 0x06F9) {
      buffer.writeCharCode(0x30 + rune - 0x06F0);
    } else if (rune == 0x066B) {
      buffer.write('.');
    } else if (rune == 0x066C || rune == 0x2C || rune == 0x20) {
      continue;
    } else {
      buffer.writeCharCode(rune);
    }
  }
  final text = buffer.toString();
  if (text.isEmpty) return null;
  final value = double.tryParse(text);
  if (value == null || !value.isFinite) return null;
  return value;
}
