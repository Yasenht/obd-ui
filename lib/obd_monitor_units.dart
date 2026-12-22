/// أسماء ووحدات نتائج Mode 06 (اختبارات السيارة الذاتية على CAN).
///
/// المقاييس من SAE J1979 كما تنشرها وثيقتا GM الرسميتان لبيانات Mode 06
/// (`gsi.ext.gm.com`)، ومقارَنة بجدول python-OBD: تطابقا في كل وحدة مشتركة.
/// الموسوم «مصدر واحد» لم يرد في وثيقتي GM. ما لا نعرفه يُعرض خاماً مع رقم
/// وحدته، ولا يُخمَّن.
library;

/// مقياس وحدة واحد: القيمة = الخام × [scale] + [offset].
class MonitorUnit {
  const MonitorUnit(this.scale, this.symbol, {this.offset = 0});

  final double scale;
  final double offset;

  /// فارغ للأعداد والنسب بلا وحدة.
  final String symbol;

  double convert(int raw) => raw * scale + offset;

  /// خانات تكفي لإظهار خطوة المقياس، بحد أقصى 4.
  int get _decimals {
    var digits = 0;
    for (var step = scale;
        digits < 4 && (step < 0.999 || (step - step.round()).abs() > 0.001);
        step *= 10) {
      digits++;
    }
    return digits;
  }

  String format(int raw) {
    var text = convert(raw).toStringAsFixed(_decimals);
    if (text.contains('.')) {
      text = text.replaceFirst(RegExp(r'\.?0+$'), '');
    }
    if (text == '-0') text = '0';
    return symbol.isEmpty ? text : '$text $symbol';
  }

  static MonitorUnit? of(int id) => _units[id];

  /// 0x2E: نعم/لا، لا مقياس له.
  static const int booleanId = 0x2E;

  static const Map<int, MonitorUnit> _units = <int, MonitorUnit>{
    // بلا إشارة
    0x01: MonitorUnit(1, ''),
    0x02: MonitorUnit(0.1, ''),
    0x03: MonitorUnit(0.01, ''),
    0x04: MonitorUnit(0.001, ''),
    0x05: MonitorUnit(0.0000305, ''),
    0x06: MonitorUnit(0.000305, ''),
    0x07: MonitorUnit(0.25, 'rpm'), // مصدر واحد
    0x08: MonitorUnit(0.01, 'km/h'), // مصدر واحد
    0x09: MonitorUnit(1, 'km/h'), // مصدر واحد
    0x0A: MonitorUnit(0.000122, 'V'),
    0x0B: MonitorUnit(0.001, 'V'), // مصدر واحد
    0x0C: MonitorUnit(0.01, 'V'),
    0x0D: MonitorUnit(0.00390625, 'mA'), // مصدر واحد
    0x0E: MonitorUnit(0.001, 'A'), // مصدر واحد
    0x0F: MonitorUnit(0.01, 'A'),
    0x10: MonitorUnit(1, 'ms'),
    0x11: MonitorUnit(0.1, 's'),
    0x12: MonitorUnit(1, 's'), // مصدر واحد
    0x13: MonitorUnit(1, 'mΩ'),
    0x14: MonitorUnit(1, 'Ω'),
    0x15: MonitorUnit(1, 'kΩ'), // مصدر واحد
    0x16: MonitorUnit(0.1, '°C', offset: -40),
    0x17: MonitorUnit(0.01, 'kPa'),
    0x1A: MonitorUnit(1, 'kPa'), // مصدر واحد
    0x1B: MonitorUnit(10, 'kPa'), // مصدر واحد
    0x1C: MonitorUnit(0.01, '°'), // مصدر واحد
    0x1D: MonitorUnit(0.5, '°'), // مصدر واحد
    0x1E: MonitorUnit(0.0000305, 'λ'),
    0x20: MonitorUnit(0.00390625, ''),
    0x24: MonitorUnit(1, ''),
    0x25: MonitorUnit(1, 'km'), // مصدر واحد
    0x27: MonitorUnit(0.01, 'g/s'), // مصدر واحد
    0x28: MonitorUnit(1, 'g/s'), // مصدر واحد
    0x2B: MonitorUnit(1, ''),
    0x2F: MonitorUnit(0.01, '%'),
    0x30: MonitorUnit(0.001526, '%'),
    0x31: MonitorUnit(0.001, 'L'),
    0x32: MonitorUnit(0.0000305, 'in'),
    0x34: MonitorUnit(1, 'min'), // مصدر واحد
    0x35: MonitorUnit(0.01, 's'),
    0x36: MonitorUnit(0.01, 'g'),
    0x39: MonitorUnit(0.01, '%', offset: -327.68),
    0x3C: MonitorUnit(0.1, 'µs'),
    0x3F: MonitorUnit(0.01, 'L'),
    0x41: MonitorUnit(0.01, 'µA'),
    // بإشارة
    0x81: MonitorUnit(1, ''),
    0x82: MonitorUnit(0.1, ''),
    0x83: MonitorUnit(0.01, ''),
    0x84: MonitorUnit(0.001, ''),
    0x85: MonitorUnit(0.0000305, ''),
    0x86: MonitorUnit(0.000305, ''),
    0x8A: MonitorUnit(0.000122, 'V'), // مصدر واحد
    0x8B: MonitorUnit(0.001, 'V'), // مصدر واحد
    0x8C: MonitorUnit(0.01, 'V'), // مصدر واحد
    0x8D: MonitorUnit(0.00390625, 'mA'), // مصدر واحد
    0x8E: MonitorUnit(0.001, 'A'), // مصدر واحد
    0x8F: MonitorUnit(1, 'µs'),
    0x90: MonitorUnit(1, 'ms'),
    0x96: MonitorUnit(0.1, '°C'),
    0x9C: MonitorUnit(0.01, '°'),
    0x9D: MonitorUnit(0.5, '°'), // مصدر واحد
    0xAF: MonitorUnit(0.01, '%'),
    0xB0: MonitorUnit(0.003052, '%'),
    0xB1: MonitorUnit(2, 'mV/s'),
    0xFB: MonitorUnit(10, 'kPa'),
    0xFC: MonitorUnit(0.01, 'kPa'),
    0xFD: MonitorUnit(0.001, 'kPa'),
    0xFE: MonitorUnit(0.25, 'Pa'),
  };
}

/// عرض نتيجة اختبار واحد كما حُفظت في سجل الفحص (قيم خام).
class MonitorTestText {
  const MonitorTestText({
    required this.unitId,
    required this.value,
    required this.min,
    required this.max,
  });

  final int unitId;
  final int value;
  final int min;
  final int max;

  bool get _signed => unitId >= 0x80;

  /// السيارة ترسل أصفاراً للقيمة والحدين إلى أن يكتمل الاختبار بعد مسح
  /// الأكواد: ليست نتيجة ناجحة.
  bool get notCompleted => value == 0 && min == 0 && max == 0;

  bool get hasUnit =>
      unitId == MonitorUnit.booleanId || MonitorUnit.of(unitId) != null;

  String _one(int raw) {
    if (unitId == MonitorUnit.booleanId) return raw == 0 ? 'لا' : 'نعم';
    // عزل الاتجاه: الرقم ثم وحدته، ولو وسط سطر عربي.
    return '\u2066${MonitorUnit.of(unitId)?.format(raw) ?? raw}\u2069';
  }

  String get valueText => _one(value);

  /// أقصى قيمة للترميز (أو أدناها) تعني أن السيارة لا تضع هذا الحد.
  String get limitsText {
    final hasMin = min != (_signed ? -0x8000 : 0);
    final hasMax = max != (_signed ? 0x7FFF : 0xFFFF);
    if (hasMin && hasMax) return 'من ${_one(min)} إلى ${_one(max)}';
    if (hasMin) return '${_one(min)} أو أكثر';
    if (hasMax) return '${_one(max)} أو أقل';
    return 'بلا حدود';
  }
}

/// اسم الاختبار القياسي، أو null لاختبار تعرّفه الشركة المصنّعة وحدها.
///
/// الأرقام 01–0A معرّفة لحساسات الأكسجين، و0B–0C لأخطاء الاشتعال.
String? monitorTestName(int mid, int tid) {
  if (mid >= 0x01 && mid <= 0x10) {
    return const <int, String>{
      0x01: 'جهد التحول من غني إلى فقير',
      0x02: 'جهد التحول من فقير إلى غني',
      0x03: 'الجهد المنخفض لحساب زمن التحول',
      0x04: 'الجهد المرتفع لحساب زمن التحول',
      0x05: 'زمن التحول من غني إلى فقير',
      0x06: 'زمن التحول من فقير إلى غني',
      0x07: 'أدنى جهد للحساس',
      0x08: 'أعلى جهد للحساس',
      0x09: 'الزمن بين التحولات',
      0x0A: 'زمن دورة الحساس',
    }[tid];
  }
  if (mid >= 0xA1 && mid <= 0xAD) {
    return const <int, String>{
      0x0B: 'متوسط أخطاء الاشتعال في آخر 10 رحلات',
      0x0C: 'أخطاء الاشتعال في الرحلة الحالية أو الأخيرة',
    }[tid];
  }
  return null;
}
