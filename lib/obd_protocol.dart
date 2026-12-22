import 'models.dart';
import 'obd_pid_catalog.dart';

class MilStatus {
  const MilStatus({
    required this.milOn,
    required this.dtcCount,
    this.readiness = const <MilReadinessTest>[],
    this.readinessReported = false,
    this.compressionIgnition,
  });

  final bool milOn;

  final int dtcCount;

  /// مراقبات الجاهزية التي تعلن ECU دعمها فقط (مع حالة الاكتمال).
  final List<MilReadinessTest> readiness;

  /// هل وصلت بايتات B/C/D أصلاً؟ false = "لم تُقرأ" وليست "لا مراقبات".
  final bool readinessReported;

  /// محرك ديزل (اشتعال بالضغط) حسب البت 3 في B؛ null إن لم يُقرأ.
  final bool? compressionIgnition;

  List<MilReadinessTest> get incompleteTests =>
      readiness.where((t) => t.incomplete).toList(growable: false);
}

class MilReadinessTest {
  const MilReadinessTest({required this.name, required this.incomplete});

  final String name;

  final bool incomplete;
}

class ObdCommands {
  static const String readVin = '0902\r';
  static const String battery = 'BATT\r';
  static const String disableEcho = 'ATE0\r';
  static const String readRpm = '010C\r';
  static const String readCoolantTemperature = '0105\r';
  static const String readSpeed = '010D\r';
  static const String readThrottle = '0111\r';
  static const String readDtc = '03\r';

  
  static const String readFreezeFrame = '02\r';

 
  static const String clearDtc = 'DTCCLR\r';

  
  static const String readStft = '0106\r';
  static const String readLtft = '0107\r';

  static const String readMil = '0101\r';

  
  static const String readDtcCached = 'DTCS?\r';

  
  static const String vin = 'VIN\r';
  static const String firmwareOn = 'ON\r';
  static const String uptime = 'UPTIME\r';
  static const String rssi = 'RSSI\r';

  static String readPid(int pid) {
    final hexPid = pid.toRadixString(16).padLeft(2, '0').toUpperCase();

    return '01$hexPid\r';
  }
}

/// تصنيف الأخطاء حسب المواصفة (§19): يفصل بين فشل Bluetooth وفشل
/// الجهاز وفشل الاتصال بالمركبة/ECU وعدم الدعم والمهلة وأخطاء الخادم.
enum ObdErrorKind {
  bluetoothUnavailable,
  bluetoothPermission,
  bluetoothConnection,
  deviceCommunication,
  obdConnection,
  ecuCommunication,
  unsupportedCommand,
  unsupportedPid,
  invalidResponse,
  timeout,
  busy,
  firmwareCompatibility,
  backendApi,
  internetConnection,
  insufficientData,
  safetyBlocked,
}

extension ObdErrorKindX on ObdErrorKind {
  /// رسالة مفهومة للمستخدم بدل الخطأ التقني الخام.
  String get userMessage {
    switch (this) {
      case ObdErrorKind.bluetoothUnavailable:
        return 'البلوتوث غير مشغّل أو غير متاح على هذا الهاتف.';
      case ObdErrorKind.bluetoothPermission:
        return 'لم تُمنح صلاحيات البلوتوث المطلوبة.';
      case ObdErrorKind.bluetoothConnection:
        return 'انقطع اتصال البلوتوث بجهاز التشخيص أو لم يكتمل.';
      case ObdErrorKind.deviceCommunication:
        return 'تعذر التواصل مع جهاز التشخيص (Freematics).';
      case ObdErrorKind.obdConnection:
        return 'الجهاز متصل لكنه لا يتواصل مع المركبة الآن '
            '(قد يكون مفتاح التشغيل مطفأً أو الجهاز في وضع الاستعداد).';
      case ObdErrorKind.ecuCommunication:
        return 'لم تستجب وحدة التحكم (ECU) لهذا الطلب.';
      case ObdErrorKind.unsupportedCommand:
        return 'الأمر غير مدعوم في فيرموير الجهاز الحالي.';
      case ObdErrorKind.unsupportedPid:
        return 'هذه القراءة غير مدعومة في هذه المركبة.';
      case ObdErrorKind.invalidResponse:
        return 'وصل رد غير صالح أو غير مكتمل من الجهاز.';
      case ObdErrorKind.timeout:
        return 'انتهت مهلة انتظار الرد.';
      case ObdErrorKind.busy:
        return 'الجهاز مشغول بطلبات أخرى؛ أعد المحاولة بعد قليل.';
      case ObdErrorKind.firmwareCompatibility:
        return 'هذه الميزة تتطلب فيرموير أحدث على الجهاز.';
      case ObdErrorKind.backendApi:
        return 'تعذر الحصول على رد صالح من الخادم.';
      case ObdErrorKind.internetConnection:
        return 'لا يوجد اتصال بالإنترنت.';
      case ObdErrorKind.insufficientData:
        return 'البيانات المتاحة غير كافية.';
      case ObdErrorKind.safetyBlocked:
        return 'العملية مُنعت لأسباب أمان (مثلاً المركبة تتحرك).';
    }
  }
}

class ObdProtocolException implements Exception {
  const ObdProtocolException(
    this.message, {
    this.kind = ObdErrorKind.deviceCommunication,
  });
  final String message;
  final ObdErrorKind kind;
  @override
  String toString() => message;
}

/// تصنيف ردود الجهاز النصية إلى [ObdErrorKind] (أو null إن لم تكن خطأ).
///
/// يغطي ردود ELM327 القياسية وردود فيرموير Freematics (v1: "ERROR"/"N/A"،
/// v2: "ERR:<code>" — انظر BLUETOOTH_PROTOCOL_SPECIFICATION.md).
class ObdResponseClassifier {
  static ObdErrorKind? classify(String response) {
    final upper = response.toUpperCase().trim();
    if (upper.isEmpty) return ObdErrorKind.invalidResponse;
    if (upper.startsWith('ERR:')) {
      final code = upper.substring(4).split(RegExp(r'[\s;]')).first;
      switch (code) {
        case 'NO_OBD':
          return ObdErrorKind.obdConnection;
        case 'DENIED':
          return ObdErrorKind.safetyBlocked;
        case 'MOVING':
          return ObdErrorKind.safetyBlocked;
        case 'TIMEOUT':
          return ObdErrorKind.ecuCommunication;
        case 'BUSY':
          return ObdErrorKind.busy;
        case 'PROTOCOL':
          return ObdErrorKind.unsupportedCommand;
        case 'FORMAT':
        case 'EMPTY':
          return ObdErrorKind.invalidResponse;
        default:
          return ObdErrorKind.deviceCommunication;
      }
    }
    if (upper == 'ERROR' || upper == '?') {
      return ObdErrorKind.unsupportedCommand;
    }
    if (upper == 'N/A') return ObdErrorKind.unsupportedPid;
    if (upper.contains('NO DATA')) return ObdErrorKind.unsupportedPid;
    if (upper.contains('UNABLE TO CONNECT') ||
        upper.contains('BUS ERROR') ||
        upper.contains('CAN ERROR') ||
        upper.contains('BUS INIT') && upper.contains('ERROR')) {
      return ObdErrorKind.ecuCommunication;
    }
    if (upper.contains('STOPPED')) return ObdErrorKind.ecuCommunication;
    if (upper.contains('TIMEOUT')) return ObdErrorKind.timeout;
    return null;
  }
}

class ObdParser {
  static final RegExp _hexToken = RegExp(
    r'(?<![0-9A-Fa-f])[0-9A-Fa-f]{2}(?![0-9A-Fa-f])',
  );

  static final RegExp _directNumber = RegExp(
    
    r'^-?\d+(?:\.\d+)?$',
  );

  static String _cleanResponse(String response) {
    return response.replaceAll(RegExp(r'[\r\n>]'), '').trim();
  }

  static List<int> hexBytes(String response) {
    return _hexToken
        .allMatches(response)
        .map(
          (match) => int.parse(
            match.group(0)!,
            radix: 16,
          ),
        )
        .toList();
  }

  static bool isError(String response) {
    final upper = response.toUpperCase().trim();

   
    return upper.isEmpty ||
        upper == 'N/A' ||
        // أخطاء فيرموير v2 المهيكلة ("ERR:NO_OBD"، "ERR:TIMEOUT"...)
        upper.startsWith('ERR:') ||
        upper.contains('NO DATA') ||
        upper.contains('UNABLE') ||
        upper.contains('ERROR') ||
        upper.contains('TIMEOUT') ||
        upper.contains('STOPPED') ||
        upper.contains('SEARCHING') ||
        upper.contains('BUS INIT') ||
        upper.contains('BUSINIT') ||
        upper.contains('?');
  }

 

  /// أوامر 01xx تُفك عبر [parsePid] حصرياً (انظر AppController).
  static String? describeCommandResult(String command, String response) {
    final cmd = command.trim().toUpperCase();
    final resp = response.trim();

    if (cmd == 'BATT' && RegExp(r'^-?\d+(?:\.\d+)?$').hasMatch(resp)) {
      return 'جهد وحدة التحكم: $resp V';
    }

    return null;
  }



  static (String, String) pidMetadata(int pid) {
    // الكتالوج هو المصدر الوحيد لأسماء/وحدات PIDs الرقمية.
    final definition = PidCatalog.of(pid);
    if (definition != null) return (definition.label, definition.unit);
    switch (pid) {
      case 0x00:
        return ('الأوامر المدعومة (01–20)', '');
      case 0x01:
        return ('مصباح العطل (MIL) وعدد الأكواد', 'كود');
      case 0x02:
        return ('كود العطل في إطار التجميد', '');
      case 0x03:
        return ('حالة نظام الوقود', '');
      case 0x13:
        return ('حساسات الأكسجين الملاحَظة', 'حساس');
      default:
        return ('PID ${pid.toRadixString(16).toUpperCase()}', '');
    }
  }

  /// تحليل PID مع دعم تنسيق Freematics المباشر
  /// وتنسيق OBD-II القياسي.
  static PidReading parsePid({
    required int pid,
    required String response,
  }) {
    final cleaned = _cleanResponse(response);

    // الأسطر الوسيطة من جسر ELM (SEARCHING.../BUS INIT...) تُتجاهل
    // قبل فحص الخطأ — نفس منهجية [parseDtc]. فحص isError على الرد
    // كاملاً كان يرفض ردوداً صحيحة يحملها سطر البانر بعده.
    //
    // التقسيم إلى أسطر يجري على الرد الخام لا على [cleaned]: [cleaned]
    // بلا فواصل أسطر، فكان سطر البانر يلتصق بالقيمة فيُحذفان معاً، وكانت
    // ردود وحدتين (ECM وTCM) تلتصق فتُقرأ قيمة خاطئة (تقرير التدقيق:
    // DS-03).
    final payloadLines = _mergeFrames(response)
        .where((line) => !_isBannerLine(line))
        .toList();
    final payload = _selectPidPayload(payloadLines, pid);

    if (isError(payload)) {
      throw ObdProtocolException(
        'تعذر قراءة PID '
        '${pid.toRadixString(16).toUpperCase()}: $payload',
      );
    }

    late final num value;
    var detail = '';

    // اسم القراءة ووحدتها من كتالوج أوامر Mode-01 (انظر [pidMetadata]).
    final (label, unit) = pidMetadata(pid);

    
    if (_directNumber.hasMatch(payload)) {
      final number = num.parse(payload);
      switch (pid) {
        case 0x00:
     
          final supported =
              _decodeSupportedPids(<int>[number.toInt() & 0xFF], 1);
          value = supported.length;
          detail = supported.isEmpty
              ? 'لا أوامر مدعومة في البايت الأول (PIDs 01–08)'
              : '${_supportedPidsText(supported, 0x01, 0x08)} '
                  '(رد الفيرموير الرقمي يغطي البايت الأول فقط)';
          break;

        case 0x01:
         
          final rawByte = number.toInt() & 0xFF;
          final mil = (rawByte & 0x80) != 0;
          final faults = rawByte & 0x7F;
          value = faults;
          detail = 'MIL: ${mil ? 'مضاء' : 'مطفأ'} • عدد الأكواد: $faults';
          break;

        default:
          value = number;
      }
    } else {
      final bytes = hexBytes(payload);
      final markerIndex = _indexOf(
        bytes,
        [0x41, pid],
      );

      
      if (markerIndex < 0 && pid == 0x00 && bytes.length >= 4) {
        final supported = _decodeSupportedPids(bytes.sublist(0, 4), 1);
        if (supported.isEmpty) {
          throw ObdProtocolException('خريطة أوامر فارغة: $payload');
        }
        return PidReading(
          pid: pid,
          label: label,
          value: supported.length,
          unit: unit,
          raw: cleaned,
          detail: _supportedPidsText(supported, 0x01, 0x20),
        );
      }

      if (markerIndex < 0 || markerIndex + 2 >= bytes.length) {
        throw ObdProtocolException(
          'رد PID غير معروف أو غير مكتمل: $payload',
        );
      }

      final a = bytes[markerIndex + 2];

      final b = markerIndex + 3 < bytes.length ? bytes[markerIndex + 3] : 0;

      switch (pid) {
        case 0x00:
          // فك خريطة الأوامر المدعومة: بايتات A،B،C،D هي بتات
          // ترتيبها (MSB أولاً) يمثل PIDs من 0x01 إلى 0x20.
          final bitmap = <int>[a];
          var index = markerIndex + 3;
          while (bitmap.length < 4 && index < bytes.length) {
            bitmap.add(bytes[index]);
            index++;
          }
          final supported = _decodeSupportedPids(bitmap, 1);
          if (supported.isEmpty) {
            throw ObdProtocolException('رد 0100 بلا أوامر مدعومة: $payload');
          }
          value = supported.length;
          detail = _supportedPidsText(supported, 0x01, 0x20);
          break;

        case 0x01:
          // البت الأعلى في A = حالة مصباح العطل، والبقية = عدد الأكواد.
          final mil = (a & 0x80) != 0;
          final faults = a & 0x7F;
          value = faults;
          detail = 'MIL: ${mil ? 'مضاء' : 'مطفأ'} • عدد الأكواد: $faults';
          break;

        case 0x02:
          // كود العطل في إطار التجميد بنفس صيغة أكواد mode-03.
          final high = a;
          final low = b;
          final first = ['P', 'C', 'B', 'U'][(high >> 6) & 0x03];
          final second = ((high >> 4) & 0x03).toRadixString(16).toUpperCase();
          final suffix = '${(high & 0x0F).toRadixString(16).toUpperCase()}'
              '${low.toRadixString(16).padLeft(2, '0').toUpperCase()}';
          value = a * 256 + b;
          detail = 'كود في إطار التجميد: $first$second$suffix';
          break;

        case 0x03:
          // كل قيمة معروفة للحالة لها معنى قياسي (Open/Closed Loop).
          value = a;
          switch (a) {
            case 0x01:
              detail = 'حلقة مفتوحة (لم تكتمل الظروف بعد)';
              break;
            case 0x02:
              detail = 'حلقة مغلقة (استخدام تقييم حساس O2)';
              break;
            case 0x04:
              detail = 'حلقة مفتوحة بسبب خلل نظام الوقود';
              break;
            case 0x08:
              detail = 'حلقة مفتوحة بسبب خلل خارجي';
              break;
            case 0x10:
              detail = 'حلقة مغلقة، تقييم حساسات الأكسجين مكتمل';
              break;
            default:
              detail = 'قيمة حالة غير معروفة: $a';
          }
          break;

        case 0x13:
          // كل بت مضبوط في A يمثل حساس O2 موجوداً.
          value = _bitCount(a);
          detail = 'عدد الحساسات الملاحَظة: ${_bitCount(a)} من 8';
          break;

        default:
          // كل PID رقمي قياسي يُفك من الكتالوج مع التحقق من عدد البايتات
          // والمجال الفيزيائي — لا تُفترض بايتات ناقصة صفراً.
          final definition = PidCatalog.of(pid);
          if (definition == null) {
            value = a;
            break;
          }
          final decoded = definition.tryDecode(bytes.sublist(markerIndex + 2));
          if (decoded == null) {
            throw ObdProtocolException(
              'رد PID ${definition.hex} غير مكتمل أو خارج المجال الفيزيائي: '
              '$payload',
              kind: ObdErrorKind.invalidResponse,
            );
          }
          value = decoded;
      }
    }

    final normalizedValue = value.toDouble() == value.toDouble().roundToDouble()
        ? value.toInt()
        : value;

    return PidReading(
      pid: pid,
      label: label,
      value: normalizedValue,
      unit: unit,
      raw: cleaned,
      detail: detail,
    );
  }

  /// تجميع الإطارات المرقّمة (0: 1: 2:) في نص واحد لكل مجموعة إطارات.
  /// واجهات عامة لأدوات الفك المشتركة (تستخدمها [ObdFrameParser]) —
  /// نفس التنفيذ، بلا نسخة ثانية.
  static List<String> mergedLines(String response) => _mergeFrames(response)
      .where((line) => !_isBannerLine(line))
      .toList(growable: false);
  static bool dtcCountByteValidates(List<int> rest) =>
      _countByteValidates(rest);
  static List<int> decodeSupportedPidBitmap(List<int> bitmap, int firstPid) =>
      _decodeSupportedPids(bitmap, firstPid);

  /// يختار سطر الرد الخاص بـ [pid] حين يحمل الرد عدة أسطر (عدة وحدات
  /// تحكم تجيب على الطلب نفسه، مثل ECM وTCM): أول سطر فيه العلامة
  /// `41 <pid>` — أول من يجيب عادةً وحدة المحرك. إن لم يوجد سطر كهذا
  /// تُضم الأسطر كما كانت (رد رقمي من الفيرموير، أو رسالة خطأ، أو خريطة
  /// خام)، فيبقى سلوك الرد ذي السطر الواحد كما هو.
  static String _selectPidPayload(List<String> lines, int pid) {
    if (lines.length > 1) {
      for (final line in lines) {
        if (_indexOf(hexBytes(line), <int>[0x41, pid]) >= 0) {
          return line.trim();
        }
      }
    }
    return lines.join(' ').trim();
  }

  static List<String> _mergeFrames(String response) =>
      [for (final line in _mergeFrameRecords(response)) line.text];

  /// مثل [mergedLines] مع علامة لكل سطر: هل جاء من إطارات مرقّمة
  /// ("0:" "1:" ...)؟ هذه الأرقام لا يطبعها جسر ELM إلا لرسائل CAN
  /// متعددة الإطارات (ISO 15765-2)، فيكون بايت عدد الأكواد بعد 43/47/4A
  /// موجوداً حتماً — حتى لو كان عدد البايتات زوجياً بسبب بطانة الإطار
  /// الأخير (تقرير التدقيق: DS-04).
  static List<({String text, bool framed})> mergedFrameLines(
          String response) =>
      _mergeFrameRecords(response)
          .where((line) => !_isBannerLine(line.text))
          .toList(growable: false);

  static List<({String text, bool framed})> _mergeFrameRecords(
      String response) {
    final lines = response
        .split(RegExp(r'[\r\n]+'))
        .map((l) => l.replaceAll('>', '').trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final merged = <({String text, bool framed})>[];
    final frameBuffer = StringBuffer();
    for (final line in lines) {
      final m = RegExp(r'^\d+:\s*(.*)$').firstMatch(line);
      if (m != null) {
        frameBuffer.write(' ${m.group(1)}');
      } else {
        if (frameBuffer.isNotEmpty) {
          merged.add((text: frameBuffer.toString(), framed: true));
          frameBuffer.clear();
        }
        merged.add((text: line, framed: false));
      }
    }
    if (frameBuffer.isNotEmpty) {
      merged.add((text: frameBuffer.toString(), framed: true));
    }
    return merged;
  }

  
  static bool _isBannerLine(String line) {
    final upper = line.toUpperCase();
    return upper.contains('SEARCHING') ||
        upper.contains('BUS INIT') ||
        upper.contains('BUSINIT') ||
        upper.contains('WAIT');
  }

  
  static final RegExp _textDtcPattern = RegExp(
    r'(?<![0-9A-Za-z])[PCBU][0-3][0-9A-Fa-f]{3}(?![0-9A-Za-z])',
    caseSensitive: false,
  );

  static List<String> parseDtc(String response) {
    // Banner filtering first: a real bridge response may arrive like
    // "SEARCHING...\r\n43 03 30 00 ..." — a full mode-03 reply embedded
    // after an intermediary line. isError() used to throw away these
    // valid codes entirely and make the vehicle appear fault-free.
    final records = mergedFrameLines(response);

    final joined = records.map((line) => line.text).join(' ');
    if (isError(joined)) return const []; // a genuine error (ERROR/NO DATA...)

    final codes = <String>[];

    for (final (:text, :framed) in records) {
      // الصيغة النصية: الأجهزة التي ترسل الأكواد حرفياً (مثل
      // "P0128, P0420, P0430") لا تحمل بايت وضع "43" إطلاقاً —
      // نلتقطها نصياً من كل سطر قبل فحص الصيغ البايتية.
      for (final match in _textDtcPattern.allMatches(text)) {
        final code = match.group(0)!.toUpperCase();
        if (!codes.contains(code)) codes.add(code);
      }

      final bytes = hexBytes(text);
      // بايت وضع الرد: "43" لوضع 03، و"42" لوضع 02 (إطار التجميد)
      // — الرد يكرّر رقم الوضع المطلوب + 0x40. يُبحث عن 43 أولاً
      // ثم 42، لأن رد وضع 02 يصل بصيغة مطابقة لوضع 03 تماماً.
      var marker = _indexOf(bytes, const [0x43]);
      if (marker < 0) marker = _indexOf(bytes, const [0x42]);
      if (marker < 0) continue;

      // البايتات التالية لبايت وضع الطلب (0x43 لوضع 03 أو 0x42
      // لوضع 02) — يكون دائماً أولاً في رد إيجابي.
      final rest = bytes.sublist(marker + 1);
      if (rest.isEmpty) continue;

      var index = 0;
      var limit = rest.length;
      if (framed) {
        // رسالة CAN متعددة الإطارات: بايت العدد موجود حتماً، وما بعد
        // الأكواد المعلنة بطانة (قد لا تكون أصفاراً) فلا تُقرأ أكواداً.
        index = 1;
        limit = (1 + rest[0] * 2).clamp(1, rest.length);
      } else if (rest.length.isOdd && _countByteValidates(rest)) {
        index = 1; // تخطّ بايت عدد الأكواد في الصيغة القياسية CAN.
      }

      for (var i = index; i + 1 < limit; i += 2) {
        final high = rest[i];
        final low = rest[i + 1];
        if (high == 0 && low == 0) break;

        final first = ['P', 'C', 'B', 'U'][(high >> 6) & 0x03];
        final second = ((high >> 4) & 0x03).toRadixString(16).toUpperCase();
        final suffix = '${(high & 0x0F).toRadixString(16).toUpperCase()}'
            '${low.toRadixString(16).padLeft(2, '0').toUpperCase()}';

        final code = '$first$second$suffix';
        if (!codes.contains(code)) codes.add(code);
      }
    }
    return codes;
  }

  /// التحقق من صلاحية بايت عدد الأكواد في الصيغة القياسية CAN:
  /// يجب أن تساوي قيمته عدد أزواج الأكواد غير الصفرية التي تليه،
  /// وأن تُتبع هذه الأزواج بايتات بطانة صفرية كاملة — وإلا يُرفض
  /// العدد وتُفك الصيغة بلا عدد (كما يفهمها فيرموير Freematics).
  static bool _countByteValidates(List<int> rest) {
    final count = rest[0];
    if (count <= 0 || count > 127) return false;

    var nonZeroPairs = 0;
    var endOfPairs = 1; // النهاية الشرعية للأكواد حسب العدد المعلن.
    for (var i = 1; i + 1 < rest.length; i += 2) {
      if (rest[i] == 0 && rest[i + 1] == 0) break;
      nonZeroPairs++;
      endOfPairs = i + 2;
    }
    if (nonZeroPairs != count) return false;

    for (var i = endOfPairs; i < rest.length; i++) {
      if (rest[i] != 0) return false;
    }
    return true;
  }

  /// فك رد أمر "0101" إلى حالة MIL وجاهزية فحص الانبعاثات.
  ///
  /// يدعم الصيغتين:
  /// 1. القياسية "41 01 A B C D": A (البت الأعلى MIL + 7 بتات عدد
  ///    الأكواد) وB/C/D (أعلام جاهزية I/M منذ آخر مسح للأكواد).
  /// 2. رد الفيرموير الرقمي المباشر: بايت A فقط (بلا جاهزية).
  ///
  /// يعيد null إذا كان الرد خطأ أو بلا بايتات قابلة للفك.
  static MilStatus? parseMilStatus(String response) {
    final cleaned = _cleanResponse(response);
    if (isError(cleaned)) return null;

    // رد رقمي مباشر (فيرموير Freematics): بايت A وحده.
    if (_directNumber.hasMatch(cleaned)) {
      final a = int.tryParse(cleaned);
      if (a == null || a < 0 || a > 255) return null;
      return MilStatus(
        milOn: (a & 0x80) != 0,
        dtcCount: a & 0x7F,
      );
    }

    for (final line in _mergeFrames(response)) {
      if (_isBannerLine(line)) continue;
      final bytes = hexBytes(line);
      final marker = _indexOf(bytes, const [0x41, 0x01]);
      if (marker < 0) continue;

      final rest = bytes.sublist(marker + 2);
      if (rest.isEmpty) continue;
      final a = rest[0];
      final b = rest.length > 1 ? rest[1] : 0;
      final c = rest.length > 2 ? rest[2] : 0;
      final d = rest.length > 3 ? rest[3] : 0;

      return MilStatus(
        milOn: (a & 0x80) != 0,
        dtcCount: a & 0x7F,
        readiness: _decodeReadiness(b, c, d),
        readinessReported: rest.length > 3,
        compressionIgnition: rest.length > 1 ? (b & 0x08) != 0 : null,
      );
    }
    return null;
  }

  /// فك مراقبات الجاهزية I/M من بايتات B/C/D في رد "0101" وفق SAE J1979:
  /// - B: البتات 0–2 = المراقبة مدعومة (misfire/fuel/components)،
  ///   البتات 4–6 = نفس المراقبات غير مكتملة، البت 3 = نوع الاشتعال.
  /// - C: البت n = المراقبة n مدعومة؛ D: البت n = المراقبة n غير مكتملة.
  /// تُدرج فقط المراقبات المدعومة. (النسخة السابقة كانت تعامل بتات
  /// "مدعومة" كأنها "غير مكتملة" وبإزاحة بت في بايت C.)
  static const List<String> _readinessCommon = <String>[
    'أخطاء الاشتعال (Misfire)',
    'نظام الوقود',
    'المكونات الرئيسية',
  ];

  /// المراقبات المستمرة (بايت B) — لا تنتظر دورة قيادة كالبقية.
  static List<String> get continuousReadinessTests => _readinessCommon;

  static const List<String> _readinessSpark = <String>[
    'المحفّز (Catalyst)',
    'المحفّز المسخّن',
    'نظام التبخير (EVAP)',
    'نظام الهواء الثانوي',
    'غاز التكييف (A/C)',
    'حسّاسات الأكسجين (O2)',
    'مسخّنات حسّاسات O2',
    'نظام EGR/VVT',
  ];

  static const List<String?> _readinessCompression = <String?>[
    'محفّز الهيدروكربونات غير الميثانية (NMHC)',
    'اختزال أكاسيد النيتروجين (NOx/SCR)',
    null,
    'ضغط الشحن (Boost)',
    null,
    'حسّاسات غاز العادم',
    'مرشّح الجسيمات (PM/DPF)',
    'نظام EGR/VVT',
  ];

  static List<MilReadinessTest> _decodeReadiness(int b, int c, int d) {
    final tests = <MilReadinessTest>[];
    for (var bit = 0; bit < 3; bit++) {
      if (b & (1 << bit) == 0) continue;
      tests.add(MilReadinessTest(
        name: _readinessCommon[bit],
        incomplete: b & (1 << (bit + 4)) != 0,
      ));
    }
    final compression = b & 0x08 != 0;
    for (var bit = 0; bit < 8; bit++) {
      if (c & (1 << bit) == 0) continue;
      final name =
          compression ? _readinessCompression[bit] : _readinessSpark[bit];
      if (name == null) continue;
      tests.add(MilReadinessTest(
        name: name,
        incomplete: d & (1 << bit) != 0,
      ));
    }
    return tests;
  }

  static bool isValidVin(String vin) {
    final value = vin.trim().toUpperCase();

    if (value.length != 17) return false;

    if (!RegExp(r'^[A-HJ-NPR-Z0-9]{17}$').hasMatch(value)) {
      return false;
    }

    // رفض النتائج الوهمية مثل UUUUUUUUUUUUUUUUU
    if (value.split('').toSet().length < 5) {
      return false;
    }

    return true;
  }

  /// تحليل VIN من رد OBD-II القياسي.
  // static String parseVin(String response) {
  //   // تجميع الإطارات المرقّمة أولاً؛ إزالة \n بشكل مباشر تدمج آخر بايت
  //   // من إطار مع رقم الإطار التالي (مثال: "5A 5A" + "1: 38" → "5A5A1").
  //   final merged = _mergeFrames(response).join(' ');

  //   if (isError(merged)) {
  //     throw const ObdProtocolException(
  //       'تعذر قراءة رقم الهيكل VIN.',
  //     );
  //   }

  //   final bytes = hexBytes(merged);

  //   // رد VIN القياسي يبدأ بـ 49 02 01.
  //   final markerIndex = _indexOf(
  //     bytes,
  //     const [0x49, 0x02, 0x01],
  //   );

  //   if (markerIndex < 0) {
  //     throw const ObdProtocolException(
  //       'رد VIN غير مكتمل أو لا يستخدم التنسيق القياسي.',
  //     );
  //   }

  //   final vinBytes = bytes.sublist(markerIndex + 3);

  //   final vin = ascii.decode(
  //     vinBytes
  //         .where((byte) => byte >= 0x20 && byte <= 0x7E)
  //         .toList(),
  //     allowInvalid: true,
  //   );

  //   final cleanedVin = vin.replaceAll(
  //     RegExp(r'[^A-Za-z0-9]'),
  //     '',
  //   );

  //   // قد تحتوي الإطارات على بايتات حشو بعد بايتات الـVIN السبعة عشر،
  //   // لذا نقبل نتيجة أطول ثم نقتطع أول 1/17 محرفاً.
  //   if (cleanedVin.length < 17) {
  //     throw const ObdProtocolException(
  //       'لم يتم العثور على رقم VIN كامل وصالح.',
  //     );
  //   }

  //   return cleanedVin.length == 17 ? cleanedVin : cleanedVin.substring(0, 17);
  // }
  static String parseVin(String response) {
    final merged = _mergeFrames(response).join(' ');

    if (isError(merged)) {
      throw const ObdProtocolException(
        'تعذر قراءة رقم الهيكل VIN.',
      );
    }

    final bytes = hexBytes(merged);

    final markerIndex = _indexOf(
      bytes,
      const [0x49, 0x02, 0x01],
    );

    if (markerIndex < 0) {
      throw const ObdProtocolException(
        'رد VIN غير مكتمل أو لا يستخدم التنسيق القياسي.',
      );
    }

    final start = markerIndex + 3;

    if (bytes.length < start + 17) {
      throw const ObdProtocolException(
        'لم يتم العثور على رقم VIN كامل.',
      );
    }

    final vinBytes = bytes.sublist(start, start + 17);

    final vin = String.fromCharCodes(vinBytes);

    if (!isValidVin(vin)) {
      throw const ObdProtocolException(
        'رقم VIN المستخرج غير صالح.',
      );
    }

    return vin;
  }

  /// تحليل نصي مباشر لرد أمر "VIN" في فيرموير Freematics.
  ///
  /// فيرموير telelogger يرد بنص VIN مباشرة (17 محرفاً) أو "N/A"،
  /// وليس بصيغة OBD-II القياسية "49 02 01". يعيد null عند الفشل.
  // static String? parsePlainVin(String response) {
  //   final cleaned = _cleanResponse(response);

  //   if (isError(cleaned)) {
  //     return null;
  //   }

  //   // استخراج أول تسلسل من 17 محرفاً صالحاً كـVIN
  //   // (حروف وأرقام دون I/O/Q حسب معيار VIN).
  //   final match = RegExp(r'[A-HJ-NPR-Z0-9]{17}')
  //       .firstMatch(cleaned.toUpperCase());
  //   return match?.group(0);
  // }
  static String? parsePlainVin(String response) {
    final cleaned = _cleanResponse(response);

    if (isError(cleaned)) {
      return null;
    }

    final matches = RegExp(
      r'[A-HJ-NPR-Z0-9]{17}',
    ).allMatches(cleaned.toUpperCase());

    for (final match in matches) {
      final vin = match.group(0)!;

      // رفض النتائج المتكررة والوهمية
      if (vin.split('').toSet().length < 5) {
        continue;
      }

      return vin;
    }

    return null;
  }

  /// فك خريطة "الأوامر المدعومة": كل بايت يحمل 8 بتات (MSB أولاً)،
  /// البت الأول في أول بايت = PID (01)، الأخير في البايت الرابع =
  /// PID (0x20). يعيد قائمة أرقام PIDs المميزة بالبتات المجابوبة.
  static List<int> _decodeSupportedPids(
    List<int> bitmap,
    int firstPid,
  ) {
    if (bitmap.isEmpty) return const [];

    final supported = <int>[];
    for (var i = 0; i < bitmap.length; i++) {
      for (var bit = 0; bit < 8; bit++) {
        if ((bitmap[i] & (0x80 >> bit)) != 0) {
          supported.add(firstPid + i * 8 + bit);
        }
      }
    }
    return supported;
  }

  /// صياغة قائمة الأوامر المدعومة كنص عربي مقروء: كل رقم بصيغته
  /// الست عشرية القياسية (مثل "0C" يعني 010C).
  static String _supportedPidsText(
    List<int> supported,
    int from,
    int to,
  ) {
    final pids = supported.where((p) => p >= from && p <= to).toList();
    final items = pids
        .map((p) => p.toRadixString(16).padLeft(2, '0').toUpperCase())
        .join('، ');
    final hexFrom = from.toRadixString(16).padLeft(2, '0').toUpperCase();
    final hexTo = to.toRadixString(16).padLeft(2, '0').toUpperCase();
    return 'مدعوم (${pids.length} أمراً في النطاق $hexFrom–$hexTo): $items';
  }

  /// عدّاد البتات المجابوبة في بايت واحد.
  static int _bitCount(int byte) {
    var count = 0;
    var working = byte & 0xFF;
    while (working != 0) {
      count += working & 0x01;
      working >>= 1;
    }
    return count;
  }

  /// البحث عن تسلسل بايتات داخل قائمة.
  static int _indexOf(
    List<int> source,
    List<int> pattern,
  ) {
    if (pattern.isEmpty || pattern.length > source.length) {
      return -1;
    }

    for (var i = 0; i <= source.length - pattern.length; i++) {
      var found = true;

      for (var j = 0; j < pattern.length; j++) {
        if (source[i + j] != pattern[j]) {
          found = false;
          break;
        }
      }

      if (found) {
        return i;
      }
    }

    return -1;
  }

  /// تحويل الرد القادم من Freematics إلى صيغة OBD الخام المطلوبة
  /// من الـ Backend حصراً ("41 0C 1A F8" مثلاً).
  /// أي رد لا يمكن ترميزه بهذه الصيغة يعيد "" (لا يُرسَل للـ API إطلاقاً).
  ///
  /// قواعد الترميز القياسية (JE1979 / ELM327):
  /// - RPM  (0x0C): (A*256+B)/4
  /// - حرارة السائل/الهواء (0x05/0x0F): A-40
  /// - تعديل الوقود قصير/طويل المدى (0x06/0x07): (A-128)*100/128
  /// - السرعة (0x0D)، ضغط السحب (0x0B)، البارومتر (0x33): A
  /// - الخانق/الحمل/مستوى الوقود (0x04/0x11/0x2F): A*100/255
  /// - الجهد (0x42): (A*256+B)/1000
  ///   "BATT" من فيرموير (فولت مباشرة) يُرمز بصيغة 0x42 نفسها.
  static String toRawObdResponse(String command, String response) {
    final cmd = command.trim().toUpperCase();
    final resp = response.trim();

    String hex(int v) =>
        v.clamp(0, 255).toInt().toRadixString(16).padLeft(2, '0').toUpperCase();

    // التوافق: الرد الخام أصلاً (41 0C ...) يُمرر كما هو
    final compact = resp.toUpperCase().replaceAll(RegExp(r'\s'), '');

    final pidMatch = RegExp(r'^01([0-9A-F]{2})$').firstMatch(cmd);

    if (pidMatch == null) {
      // "BATT" يُرمّز كـ PID 0x42: جهد وحدة التحكم (A*256+B)/1000 فولت
      // مثال: 12.34V -> 12340 = 0x3034 -> "41 42 30 34"
      if (cmd == 'BATT' && RegExp(r'^\d+(?:\.\d+)?$').hasMatch(resp)) {
        final mv = (double.parse(resp) * 1000).round().clamp(0, 65535).toInt();
        return '41 42 ${hex(mv >> 8)} ${hex(mv & 0xFF)}';
      }

      return '';
    }

    final pidHex = cmd.substring(2);
    final pid = int.parse(pidHex, radix: 16);

    if (compact.startsWith('41$pidHex')) return resp;

    if (!RegExp(r'^-?\d+(?:\.\d+)?$').hasMatch(resp)) return '';

    final value = num.parse(resp);

    switch (pid) {
      case 0x0C: // RPM = (A*256+B)/4
        final raw = (value * 4).round().clamp(0, 65535).toInt();
        return '41 $pidHex ${hex(raw >> 8)} ${hex(raw & 0xFF)}';

      case 0x0D: // السرعة = A
        return '41 $pidHex ${hex(value.round())}';

      case 0x05: // حرارة السائل = A - 40
      case 0x0F: // حرارة الهواء = A - 40
        return '41 $pidHex ${hex(value.round() + 40)}';

      case 0x06: // STFT = (A-128)*100/128
      case 0x07: // LTFT = (A-128)*100/128
        return '41 $pidHex ${hex((value * 128 / 100).round() + 128)}';

      case 0x04: // الحمل = A*100/255
      case 0x11: // الخانق = A*100/255
      case 0x2F: // مستوى الوقود = A*100/255
        return '41 $pidHex ${hex((value * 255 / 100).round())}';

      case 0x0B: // ضغط السحب المطلق = A
      case 0x33: // ضغط البارومتر = A
        return '41 $pidHex ${hex(value.round())}';

      case 0x42: // جهد الوحدة = (A*256+B)/1000
        final mv = (value * 1000).round().clamp(0, 65535).toInt();
        return '41 $pidHex ${hex(mv >> 8)} ${hex(mv & 0xFF)}';

      default:
        // // القديم كان يرسل الرقم كما هو لـ PID غير معروف
        // return resp;
        // PID بلا صيغة ترميز معروفة: لا نرسل شيئاً بدل تخمين خاطئ
        return '';
    }
  }
}
