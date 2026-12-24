/// حدود الذكاء الاصطناعي اليومية لهذا الحساب، كما يعيدها `GET /api/ai/usage`.
///
/// الأرقام كلها من الخادم: لا حد مكتوب في التطبيق.
library;

/// ما يُحسب له حد مستقل.
enum AiUse { analyses, assistant, fleetAssistant }

/// لماذا رفض الخادم طلباً يحتاج الذكاء الاصطناعي.
enum AiRefusal {
  /// `429`: حد المستخدم، اليومي أو القصير.
  limit,

  /// `5xx`: الخدمة نفسها لا ترد، وقد يكون سقف الخادم اليومي.
  service,
}

class AiMeter {
  const AiMeter({
    required this.limit,
    required this.used,
    required this.remaining,
    required this.resetsAt,
  });

  final int limit;
  final int used;
  final int remaining;
  final DateTime resetsAt;

  bool get exhausted => remaining <= 0;

  /// بقي 10% أو أقل.
  bool get low => remaining * 10 <= limit;

  double get fraction => limit <= 0 ? 1 : (used / limit).clamp(0, 1).toDouble();

  static AiMeter? fromJson(Object? json) {
    if (json is! Map) return null;
    final limit = json['limit'];
    final used = json['used'];
    final resetsAt = DateTime.tryParse('${json['resetsAt']}');
    if (limit is! num ||
        used is! num ||
        !limit.isFinite ||
        !used.isFinite ||
        limit < 0 ||
        resetsAt == null) {
      return null;
    }
    final max = limit.toInt();
    final count = used.toInt().clamp(0, max);
    final left = json['remaining'];
    return AiMeter(
      limit: max,
      used: count,
      remaining: left is num && left.isFinite
          ? left.toInt().clamp(0, max - count)
          : max - count,
      resetsAt: resetsAt.toUtc(),
    );
  }
}

class AiUsage {
  const AiUsage({
    this.analyses,
    this.assistant,
    this.fleetAssistant,
    this.available = true,
  });

  final AiMeter? analyses;
  final AiMeter? assistant;
  final AiMeter? fleetAssistant;

  /// false = بلغ الخادم كله سقفه اليومي، ورصيد المستخدم لم يُمس.
  final bool available;

  /// رسائل الأسطول تُحسب من الحدين معاً. حين يكون الحد العام أضيق فهو ما يوقف
  /// المستخدم، فتُعرض أرقامه هو.
  AiMeter? meter(AiUse use) => switch (use) {
        AiUse.analyses => analyses,
        AiUse.assistant => assistant,
        AiUse.fleetAssistant => switch ((fleetAssistant, assistant)) {
            (final fleet?, final own?)
                when own.remaining < fleet.limit - fleet.used =>
              own,
            (final fleet, _) => fleet,
          },
      };

  /// null = الرد لا يحمل أي حد مفهوم.
  static AiUsage? fromJson(Object? json) {
    if (json is! Map) return null;
    final usage = AiUsage(
      analyses: AiMeter.fromJson(json['analyses']),
      assistant: AiMeter.fromJson(json['assistant']),
      fleetAssistant: AiMeter.fromJson(json['fleetAssistant']),
      available: json['available'] != false,
    );
    return usage.analyses == null && usage.assistant == null ? null : usage;
  }

  /// مرّ موعد التجدد: الأرقام تخص يوماً انتهى.
  bool expiredAt(DateTime now) =>
      [analyses, assistant, fleetAssistant].nonNulls.any(
            (meter) => !meter.resetsAt.isAfter(now),
          );
}
