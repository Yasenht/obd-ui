/// فك الإطارات متعددة وحدات التحكم (ECU) والخدمات التشخيصية المتقدمة.
///
/// يعمل على الردود الخام لأوامر فيرموير v2 `OBD`/`OBDH`/`UDS`:
/// - `OBDH` (رؤوس مفعّلة ATH1) يسمح بنسب كل رد إلى ECU محدد، مع تجميع
///   إطارات ISO-TP المتعددة (ISO 15765-2) لكل ECU.
/// - `OBD` (بلا رؤوس) يُفك كرسالة واحدة بلا هوية ECU.
///
/// لا تحليل هنا لأي شيء غير مُبلَّغ عنه من ECU — كل نتيجة مشتقة من البايتات.
library;

import 'obd_protocol.dart';

/// رسالة تشخيصية كاملة من ECU واحد.
class EcuPayload {
  const EcuPayload({
    required this.ecuId,
    required this.data,
    required this.canFormat,
  });

  /// معرّف المرسل كما يظهر في الرأس: "7E8"، أو "18DAF110" (29-bit)،
  /// أو بايت المصدر في بروتوكولات K-Line ("10"). فارغ بلا رؤوس.
  final String ecuId;

  /// البايتات بدءاً من بايت الخدمة (0x41، 0x43...).
  final List<int> data;

  /// هل الرسالة بصيغة CAN (تحمل بايت عدد DTC في الأوضاع 03/07/0A)؟
  /// null عندما لا يمكن الجزم (رد بلا رؤوس).
  final bool? canFormat;

  int? get service => data.isEmpty ? null : data.first;
}

class ObdFrameParser {
  static final RegExp _hex2 = RegExp(r'^[0-9A-Fa-f]{2}$');
  static final RegExp _hex3 = RegExp(r'^[0-9A-Fa-f]{3}$');

  /// فك رد خام إلى رسائل لكل ECU.
  static List<EcuPayload> parse(String response, {required bool headers}) {
    if (!headers) {
      final out = <EcuPayload>[];
      for (final (:text, :framed) in ObdParser.mergedFrameLines(response)) {
        if (ObdParser.isError(text)) continue;
        final bytes = ObdParser.hexBytes(text);
        if (bytes.isEmpty) continue;
        // الإطارات المرقّمة لا تظهر إلا في CAN متعدد الإطارات، فالصيغة
        // معروفة (بايت عدد الأكواد موجود). غير ذلك: لا يمكن الجزم.
        out.add(EcuPayload(
          ecuId: '',
          data: bytes,
          canFormat: framed ? true : null,
        ));
      }
      return out;
    }

    final messages = <EcuPayload>[];
    final pending = <String, _IsoTpBuffer>{};
    // mergedLines يدمج أسطر "0:" — مع الرؤوس لا تظهر تلك الأسطر، لذا
    // نفصل على الأسطر الأصلية.
    final rawLines = response
        .split(RegExp(r'[\r\n]+'))
        .map((line) => line.replaceAll('>', '').trim())
        .where((line) => line.isNotEmpty);
    for (final line in rawLines) {
      final tokens = line.split(RegExp(r'\s+'));
      if (tokens.isEmpty || ObdParser.isError(line)) continue;

      if (_hex3.hasMatch(tokens.first)) {
        // CAN 11-bit: "7E8 06 41 00 BE 3F A8 13"
        final bytes = _bytes(tokens.skip(1));
        if (bytes == null || bytes.isEmpty) continue;
        _feedIsoTp(tokens.first.toUpperCase(), bytes, pending, messages);
      } else if (tokens.length >= 6 &&
          tokens.every(_hex2.hasMatch) &&
          tokens[0].toUpperCase() == '18' &&
          (tokens[1].toUpperCase() == 'DA' || tokens[1].toUpperCase() == 'DB')) {
        // CAN 29-bit: "18 DA F1 10 06 41 00 ..."
        final id = tokens.take(4).join().toUpperCase();
        final bytes = _bytes(tokens.skip(4));
        if (bytes == null || bytes.isEmpty) continue;
        _feedIsoTp(id, bytes, pending, messages);
      } else if (tokens.length >= 5 && tokens.every(_hex2.hasMatch)) {
        // K-Line/J1850: 3 بايتات رأس + بيانات + بايت تدقيق.
        final bytes = _bytes(tokens)!;
        messages.add(EcuPayload(
          ecuId: tokens[2].toUpperCase(),
          data: bytes.sublist(3, bytes.length - 1),
          canFormat: false,
        ));
      }
    }
    return messages;
  }

  static List<int>? _bytes(Iterable<String> tokens) {
    final out = <int>[];
    for (final token in tokens) {
      if (!_hex2.hasMatch(token)) return out.isEmpty ? null : out;
      out.add(int.parse(token, radix: 16));
    }
    return out;
  }

  static void _feedIsoTp(
    String id,
    List<int> frame,
    Map<String, _IsoTpBuffer> pending,
    List<EcuPayload> messages,
  ) {
    final pci = frame.first;
    switch (pci >> 4) {
      case 0x0:
        final length = pci & 0x0F;
        if (length == 0 || frame.length < 1 + length) return;
        messages.add(EcuPayload(
          ecuId: id,
          data: frame.sublist(1, 1 + length),
          canFormat: true,
        ));
        break;
      case 0x1:
        if (frame.length < 2) return;
        final total = ((pci & 0x0F) << 8) | frame[1];
        pending[id] = _IsoTpBuffer(total)..data.addAll(frame.sublist(2));
        break;
      case 0x2:
        final buffer = pending[id];
        if (buffer == null) return;
        buffer.data.addAll(frame.sublist(1));
        if (buffer.data.length >= buffer.total) {
          messages.add(EcuPayload(
            ecuId: id,
            data: buffer.data.sublist(0, buffer.total),
            canFormat: true,
          ));
          pending.remove(id);
        }
        break;
      default:
        // 0x3 = Flow Control (يرسله المحوّل نفسه) — يُتجاهل.
        break;
    }
  }

  /// "7E8" → "7E0" (طلب فيزيائي لنفس ECU). null لغير معرفات 7E8–7EF.
  static String? physicalRequestId(String ecuId) {
    final id = ecuId.toUpperCase();
    if (!RegExp(r'^7E[89A-F]$').hasMatch(id)) return null;
    final value = int.parse(id, radix: 16) - 8;
    return value.toRadixString(16).toUpperCase();
  }

  /// الدور المعتاد (وليس المضمون) لعناوين OBD القياسية.
  static String typicalRole(String ecuId) {
    switch (ecuId.toUpperCase()) {
      case '7E8':
        return 'وحدة المحرك/نظام الدفع (ECM/PCM) — عادةً';
      case '7E9':
        return 'وحدة ناقل الحركة (TCM) — عادةً';
      case '7EA':
        return 'وحدة تحكم إضافية (غالباً هجين/ABS) — غير مضمون';
      default:
        return 'وحدة تحكم مرتبطة بالانبعاثات';
    }
  }
}

class _IsoTpBuffer {
  _IsoTpBuffer(this.total);
  final int total;
  final List<int> data = <int>[];
}

/// ترميز/فك أكواد DTC القياسية (بايتان → "P0301").
class DtcCodec {
  static String decode(int high, int low) {
    final first = const ['P', 'C', 'B', 'U'][(high >> 6) & 0x03];
    final second = ((high >> 4) & 0x03).toRadixString(16).toUpperCase();
    final third = (high & 0x0F).toRadixString(16).toUpperCase();
    final rest = low.toRadixString(16).padLeft(2, '0').toUpperCase();
    return '$first$second$third$rest';
  }

  /// أكواد رسالة من الأوضاع 03/07/0A (بايت الخدمة 0x43/0x47/0x4A).
  static List<String> decodeServicePayload(EcuPayload message) {
    final data = message.data;
    if (data.isEmpty) return const <String>[];
    final service = data.first;
    if (service != 0x43 && service != 0x47 && service != 0x4A) {
      return const <String>[];
    }
    final rest = data.sublist(1);
    var start = 0;
    var limit = rest.length;
    final can = message.canFormat ??
        (rest.length.isOdd && ObdParser.dtcCountByteValidates(rest));
    if (can && rest.isNotEmpty) {
      start = 1;
      limit = (1 + rest[0] * 2).clamp(1, rest.length);
    }
    final codes = <String>[];
    for (var i = start; i + 1 < limit && i + 1 < rest.length; i += 2) {
      final high = rest[i];
      final low = rest[i + 1];
      if (high == 0 && low == 0) continue;
      final code = decode(high, low);
      if (!codes.contains(code)) codes.add(code);
    }
    return codes;
  }
}

/// حالة DTC في UDS (ISO 14229 — بايت الحالة).
class UdsDtc {
  const UdsDtc({
    required this.code,
    required this.failureType,
    required this.status,
  });

  final String code;
  final int failureType;
  final int status;

  bool get testFailed => status & 0x01 != 0;
  bool get testFailedThisCycle => status & 0x02 != 0;
  bool get pending => status & 0x04 != 0;
  bool get confirmed => status & 0x08 != 0;
  bool get testFailedSinceClear => status & 0x20 != 0;
  bool get warningIndicator => status & 0x80 != 0;

  String get displayCode =>
      '$code-${failureType.toRadixString(16).padLeft(2, '0').toUpperCase()}';

  String get statusSummary {
    final parts = <String>[
      if (testFailed) 'فشل حالي',
      if (confirmed) 'مؤكد',
      if (pending) 'معلّق',
      if (!testFailed && testFailedSinceClear) 'فشل سابق منذ آخر مسح',
      if (warningIndicator) 'يطلب إضاءة مصباح التحذير',
    ];
    return parts.isEmpty ? 'لا أعلام فشل' : parts.join('، ');
  }
}

class UdsResponse {
  const UdsResponse({
    required this.positive,
    this.negativeCode,
    this.dtcs = const <UdsDtc>[],
    this.data = const <int>[],
  });

  final bool positive;
  final int? negativeCode;
  final List<UdsDtc> dtcs;
  final List<int> data;

  String get negativeMeaning {
    switch (negativeCode) {
      case 0x11:
        return 'الخدمة غير مدعومة';
      case 0x12:
        return 'الوظيفة الفرعية غير مدعومة';
      case 0x13:
        return 'طول/صيغة غير صحيحة';
      case 0x22:
        return 'الشروط غير مستوفاة';
      case 0x31:
        return 'خارج النطاق';
      case 0x33:
        return 'يتطلب وصولاً أمنياً (لن يُنفَّذ)';
      case 0x7E:
      case 0x7F:
        return 'غير مدعومة في الجلسة الحالية';
      default:
        return 'رد سلبي';
    }
  }
}

class UdsParser {
  /// فك رد 0x19 0x02 (DTCs حسب قناع الحالة) أو أي رد UDS عام.
  static UdsResponse parse(String raw) {
    final bytes = ObdFrameParser.parse(raw, headers: false)
        .expand((message) => message.data)
        .toList(growable: false);
    if (bytes.isEmpty) return const UdsResponse(positive: false);
    if (bytes.first == 0x7F) {
      return UdsResponse(
        positive: false,
        negativeCode: bytes.length > 2 ? bytes[2] : null,
      );
    }
    if (bytes.length >= 3 && bytes[0] == 0x59 && bytes[1] == 0x02) {
      final dtcs = <UdsDtc>[];
      for (var i = 3; i + 3 < bytes.length; i += 4) {
        final high = bytes[i];
        final mid = bytes[i + 1];
        if (high == 0 && mid == 0 && bytes[i + 2] == 0) continue;
        dtcs.add(UdsDtc(
          code: DtcCodec.decode(high, mid),
          failureType: bytes[i + 2],
          status: bytes[i + 3],
        ));
      }
      return UdsResponse(positive: true, dtcs: dtcs, data: bytes);
    }
    return UdsResponse(positive: bytes.first >= 0x40, data: bytes);
  }
}

/// نتيجة اختبار مراقبة على اللوحة (Mode 06، صيغة CAN).
class MonitorTestResult {
  const MonitorTestResult({
    required this.ecuId,
    required this.mid,
    required this.tid,
    required this.unitScalingId,
    required this.value,
    required this.min,
    required this.max,
  });

  final String ecuId;
  final int mid;
  final int tid;
  final int unitScalingId;
  final int value;
  final int min;
  final int max;

  /// المقارنة لا تحتاج تحويل الوحدة لأن القيم الثلاث بنفس الترميز.
  bool get passed => value >= min && value <= max;

  String get midLabel => monitorName(mid);

  static String monitorName(int mid) {
    if (mid >= 0x01 && mid <= 0x10) return 'حساس الأكسجين (MID ${_h(mid)})';
    if (mid >= 0x21 && mid <= 0x24) return 'المحفّز (MID ${_h(mid)})';
    if (mid >= 0x31 && mid <= 0x38) return 'نظام EGR/VVT (MID ${_h(mid)})';
    if (mid >= 0x39 && mid <= 0x3D) return 'نظام التبخير EVAP (MID ${_h(mid)})';
    if (mid >= 0x41 && mid <= 0x50) return 'مسخّن حساس الأكسجين (MID ${_h(mid)})';
    if (mid >= 0x61 && mid <= 0x66) return 'مسخّن المحفّز (MID ${_h(mid)})';
    if (mid >= 0x71 && mid <= 0x72) return 'نظام الهواء الثانوي (MID ${_h(mid)})';
    if (mid >= 0x81 && mid <= 0x85) return 'نظام الوقود (MID ${_h(mid)})';
    if (mid >= 0xA1 && mid <= 0xAD) {
      return mid == 0xA1
          ? 'أخطاء الاشتعال — عام (MID A1)'
          : 'أخطاء الاشتعال — الأسطوانة ${mid - 0xA1} (MID ${_h(mid)})';
    }
    if (mid >= 0xB0 && mid <= 0xB4) return 'مرشّح الجسيمات PM (MID ${_h(mid)})';
    return 'مراقب MID ${_h(mid)}';
  }

  static String _h(int v) => v.toRadixString(16).padLeft(2, '0').toUpperCase();

  Map<String, dynamic> toJson() => <String, dynamic>{
        'ecuId': ecuId,
        'mid': mid,
        'tid': tid,
        'unitScalingId': unitScalingId,
        'value': value,
        'min': min,
        'max': max,
        'passed': passed,
      };

  /// فك رسالة 0x46 (CAN): سجلات من 9 بايتات.
  static List<MonitorTestResult> decode(EcuPayload message) {
    final data = message.data;
    if (data.isEmpty || data.first != 0x46) return const <MonitorTestResult>[];
    final out = <MonitorTestResult>[];
    for (var i = 1; i + 8 < data.length; i += 9) {
      final uas = data[i + 2];
      int read(int offset) {
        final raw = (data[offset] << 8) | data[offset + 1];
        // معرّفات الوحدات 0x80–0xFE ذات قيم موقّعة.
        return uas >= 0x80 ? raw.toSigned(16) : raw;
      }

      out.add(MonitorTestResult(
        ecuId: message.ecuId,
        mid: data[i],
        tid: data[i + 1],
        unitScalingId: uas,
        value: read(i + 3),
        min: read(i + 5),
        max: read(i + 7),
      ));
    }
    return out;
  }
}
