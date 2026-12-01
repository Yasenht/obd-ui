/// لقطة واحدة من دورة القراءة الحية.
///
/// [values] تحمل فقط القيم التي ردّ بها ECU/الجسر فعلاً في هذه الدورة،
/// مفهرسة بمفاتيح [HealthSensorKeys] (مثل `speed_kph`، `rpm`).
/// غياب المفتاح يعني "لم يُقرأ في هذه الدورة" — لا يجوز ملؤه بقيمة مفترضة.
library;

class LiveSample {
  const LiveSample({required this.at, required this.values});

  final DateTime at;
  final Map<String, num> values;

  num? operator [](String key) => values[key];

  bool has(String key) => values.containsKey(key);

  Map<String, dynamic> toJson() => <String, dynamic>{
        'at': at.toUtc().toIso8601String(),
        'values': values,
      };

  static LiveSample? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final at = DateTime.tryParse('${raw['at']}');
    final values = raw['values'];
    if (at == null || values is! Map) return null;
    return LiveSample(
      at: at.toUtc(),
      values: <String, num>{
        for (final entry in values.entries)
          if (entry.value is num) '${entry.key}': entry.value as num,
      },
    );
  }
}
