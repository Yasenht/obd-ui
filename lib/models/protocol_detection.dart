// نماذج كشف بروتوكول المركبة (فيرموير 5.2.0، أوامر DET?/PROTOS?/DETLOG?).
//
// تفصل هذه النماذج بين اتصال Bluetooth بالجهاز وبين التواصل الفعلي مع
// وحدة تحكم المركبة (ECU): اتصال Bluetooth وحده لا يعني أن المركبة متصلة.
// انظر BLUETOOTH_PROTOCOL_SPECIFICATION.md (§ كشف البروتوكول).

import '../ble_obd_service.dart' show FirmwareInfo;

/// بروتوكول يستطيع الفيرموير استخدامه (سطر من رد PROTOS?).
class ObdProtocolOption {
  const ObdProtocolOption({
    required this.id,
    required this.code,
    required this.bus,
    required this.baud,
    required this.init,
    required this.autoCandidate,
    required this.manual,
    required this.experimental,
  });

  /// القيمة المرسلة مع ATSP (ترقيم Freematics).
  final int id;
  final String code;

  /// CAN أو K أو '-' (تلقائي).
  final String bus;
  final int baud;
  final String init;
  final bool autoCandidate;
  final bool manual;
  final bool experimental;

  bool get isAutomatic => id == 0;
  bool get isKLine => bus == 'K';
  bool get isCan => bus == 'CAN';

  String get hexId => id.toRadixString(16).toUpperCase();

  /// الاسم المعروض (عربي مع المصطلح الفني).
  String get label => protocolLabel(code, fallbackId: id);

  /// وصف طريقة التهيئة.
  String get initLabel => switch (init) {
        'AUTO' => 'بحث تلقائي في المعالج المساعد',
        'CAN' => 'CAN (ISO 15765-4)',
        'FAST' => 'تهيئة سريعة 25/25 ms',
        '5BAUD' => 'تهيئة 5-baud على العنوان 0x33',
        '5BAUD@01' => 'تهيئة 5-baud على العنوان 0x01 (VAG)',
        _ => init,
      };

  String get baudLabel {
    if (baud <= 0) return isAutomatic ? '—' : 'يحددها ECU';
    if (baud >= 1000 && baud % 1000 == 0) return '${baud ~/ 1000} kbps';
    if (baud >= 1000) return '${(baud / 1000).toStringAsFixed(1)} kbps';
    return '$baud bps';
  }

  /// "6:CAN11_500:CAN:500000:CAN:AM"
  static ObdProtocolOption? parse(String item) {
    final parts = item.trim().split(':');
    if (parts.length < 6) return null;
    final id = int.tryParse(parts[0], radix: 16);
    if (id == null) return null;
    final flags = parts[5].toUpperCase();
    return ObdProtocolOption(
      id: id,
      code: parts[1],
      bus: parts[2],
      baud: int.tryParse(parts[3]) ?? 0,
      init: parts[4],
      autoCandidate: flags.contains('A'),
      manual: flags.contains('M'),
      experimental: flags.contains('X'),
    );
  }
}

/// قائمة البروتوكولات المدعومة وغير المدعومة (رد PROTOS?).
class ObdProtocolCatalog {
  const ObdProtocolCatalog({
    required this.protocols,
    required this.notSupported,
  });

  final List<ObdProtocolOption> protocols;
  final List<String> notSupported;

  List<ObdProtocolOption> get selectable =>
      protocols.where((p) => p.manual).toList(growable: false);

  ObdProtocolOption? byId(int? id) {
    if (id == null) return null;
    for (final p in protocols) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// "PROTOS=0:AUTO:-:0:AUTO:M,6:...;NOTSUP=J1850_PWM,J1850_VPW"
  static ObdProtocolCatalog? parse(String response) {
    final fields = FirmwareInfo.parseFields(response);
    final list = fields['PROTOS'];
    if (list == null) return null;
    final protocols = <ObdProtocolOption>[];
    for (final item in list.split(',')) {
      final option = ObdProtocolOption.parse(item);
      if (option != null) protocols.add(option);
    }
    if (protocols.isEmpty) return null;
    final notSupported = (fields['NOTSUP'] ?? '')
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
    return ObdProtocolCatalog(
        protocols: protocols, notSupported: notSupported);
  }
}

/// اسم البروتوكول من رمزه الثابت (PROTOS?/DETLOG?).
String protocolLabel(String code, {int? fallbackId}) => switch (code) {
      'AUTO' => 'كشف تلقائي',
      'CAN11_500' => 'CAN معرّف 11-bit • 500 kbps (ISO 15765-4)',
      'CAN29_500' => 'CAN معرّف 29-bit • 500 kbps (ISO 15765-4)',
      'CAN11_250' => 'CAN معرّف 11-bit • 250 kbps (ISO 15765-4)',
      'CAN29_250' => 'CAN معرّف 29-bit • 250 kbps (ISO 15765-4)',
      'KWP_FAST' => 'KWP2000 تهيئة سريعة (ISO 14230-4)',
      'KWP_5BAUD' => 'KWP2000 تهيئة 5-baud (ISO 14230-4)',
      'ISO9141' => 'ISO 9141-2 (K-Line)',
      'KW1281' => 'VAG KW1281 (تجريبي)',
      'J1850_PWM' => 'SAE J1850 PWM',
      'J1850_VPW' => 'SAE J1850 VPW',
      _ => fallbackId == null
          ? code
          : 'بروتوكول 0x${fallbackId.toRadixString(16).toUpperCase()}',
    };

/// الرمز الثابت لرقم بروتوكول Freematics (حين لا تتوفر قائمة PROTOS?).
String protocolCodeForId(int id) => switch (id) {
      0 => 'AUTO',
      3 => 'ISO9141',
      4 => 'KWP_5BAUD',
      5 => 'KWP_FAST',
      6 => 'CAN11_500',
      7 => 'CAN29_500',
      8 => 'CAN29_250',
      9 => 'CAN11_250',
      0x10 => 'KW1281',
      _ => 'P${id.toRadixString(16).toUpperCase()}',
    };

/// نتيجة محاولة تهيئة (OBD_INIT_RESULT في الفيرموير).
enum InitResultKind {
  ok,
  noLink,
  noAdapter,
  protocolRejected,
  timeout,
  noData,
  unableToConnect,
  busInit,
  busError,
  dataError,
  invalid,
  stopped,
  rejectedCommand,
  unknown,
}

InitResultKind initResultFromName(String? name) =>
    switch ((name ?? '').toUpperCase()) {
      'OK' => InitResultKind.ok,
      'NO_LINK' => InitResultKind.noLink,
      'NO_ADAPTER' => InitResultKind.noAdapter,
      'PROTO_REJECTED' => InitResultKind.protocolRejected,
      'TIMEOUT' => InitResultKind.timeout,
      'NO_DATA' => InitResultKind.noData,
      'UNABLE' => InitResultKind.unableToConnect,
      'BUS_INIT' => InitResultKind.busInit,
      'BUS_ERROR' => InitResultKind.busError,
      'DATA_ERROR' => InitResultKind.dataError,
      'INVALID' => InitResultKind.invalid,
      'STOPPED' => InitResultKind.stopped,
      'REJECTED_CMD' => InitResultKind.rejectedCommand,
      _ => InitResultKind.unknown,
    };

extension InitResultKindX on InitResultKind {
  /// وصف قصير للنتيجة.
  String get label => switch (this) {
        InitResultKind.ok => 'نجحت',
        InitResultKind.noLink => 'لا رابط مع المعالج المساعد',
        InitResultKind.noAdapter => 'المعالج المساعد OBD لا يستجيب',
        InitResultKind.protocolRejected => 'البروتوكول غير مقبول في المعالج المساعد',
        InitResultKind.timeout => 'انتهت المهلة دون رد من ECU',
        InitResultKind.noData => 'لا بيانات (NO DATA)',
        InitResultKind.unableToConnect => 'تعذر الاتصال (UNABLE TO CONNECT)',
        InitResultKind.busInit => 'فشلت تهيئة ناقل K-Line',
        InitResultKind.busError => 'خطأ في الناقل',
        InitResultKind.dataError => 'خطأ بيانات / مجموع تحقق',
        InitResultKind.invalid => 'رد غير صالح أو ناقص',
        InitResultKind.stopped => 'أُوقفت العملية (STOPPED)',
        InitResultKind.rejectedCommand => 'أمر غير مقبول',
        InitResultKind.unknown => 'غير معروف',
      };

  /// تفسير وما يمكن فعله.
  String get advice => switch (this) {
        InitResultKind.ok => 'تم التحقق من رد صالح من وحدة التحكم.',
        InitResultKind.noLink || InitResultKind.noAdapter =>
          'الجهاز لا يتلقى رداً من معالج OBD الداخلي. افصل الجهاز عن المنفذ '
              'وأعد توصيله، أو أعد تشغيله.',
        InitResultKind.protocolRejected || InitResultKind.rejectedCommand =>
          'هذا البروتوكول غير مدعوم في عتاد/فيرموير الجهاز. اختر «كشف تلقائي».',
        InitResultKind.timeout ||
        InitResultKind.noData ||
        InitResultKind.unableToConnect =>
          'تأكد أن المفتاح على وضع التشغيل (ON)، وأن الجهاز مثبت جيداً في '
              'منفذ OBD. قد تكون المركبة تستخدم بروتوكولاً آخر.',
        InitResultKind.busInit =>
          'استُخدم خط K-Line دون رد صحيح. شغّل المفتاح وانتظر، وتحقق من سلك '
              'K-Line (الطرف 7)؛ بعض أسلاك الراديو تقطعه في مركبات VAG القديمة.',
        InitResultKind.busError || InitResultKind.dataError =>
          'وصلت إشارة لكنها تالفة. تحقق من تثبيت الجهاز والتوصيلات، ثم أعد '
              'المحاولة.',
        InitResultKind.invalid =>
          'رد غير مكتمل؛ أعد المحاولة. إن تكرر فقد تكون وحدة التحكم بطيئة.',
        InitResultKind.stopped =>
          'قُطعت المحاولة قبل اكتمالها؛ أعد المحاولة.',
        InitResultKind.unknown => 'راجع سجل الكشف للتفاصيل.',
      };

  bool get isSilence =>
      this == InitResultKind.timeout ||
      this == InitResultKind.noData ||
      this == InitResultKind.unableToConnect;

  bool get isUnsupported =>
      this == InitResultKind.protocolRejected ||
      this == InitResultKind.rejectedCommand;
}

enum DetectionState { idle, running, ok, failed, aborted, unknown }

DetectionState _detectionStateFrom(String? value) =>
    switch ((value ?? '').toUpperCase()) {
      'IDLE' => DetectionState.idle,
      'RUNNING' => DetectionState.running,
      'OK' => DetectionState.ok,
      'FAILED' => DetectionState.failed,
      'ABORTED' => DetectionState.aborted,
      _ => DetectionState.unknown,
    };

/// ما بدأ جولة الكشف (MODE في DET?).
String detectionModeLabel(String mode) => switch (mode.toUpperCase()) {
      'BOOT' => 'عند تشغيل الجهاز',
      'SHORT' => 'إعادة محاولة قصيرة',
      'FULL' => 'جولة كاملة',
      'MANUAL' => 'البروتوكول المختار يدوياً',
      'RECOVER' => 'استعادة الجلسة',
      'USER' => 'بطلب المستخدم',
      'USER_FULL' => 'جولة كاملة بطلب المستخدم',
      'IGNITION' => 'بعد تشغيل المحرك',
      _ => '—',
    };

/// مرحلة المحاولة (PASS / PS).
String detectionPassLabel(String pass) => switch (pass.toUpperCase()) {
      'STD' => 'قياسية',
      'CACHED' => 'آخر بروتوكول ناجح',
      'KCOMPAT' => 'توافق K-Line (ATKW0)',
      'MANUAL' => 'اختيار يدوي',
      'RECOVER' => 'استعادة',
      'AUTO' => 'بحث تلقائي',
      _ => pass,
    };

/// حالة الكشف كما يبلغ بها الفيرموير (رد DET?).
class DetectionStatus {
  const DetectionStatus({
    required this.receivedAt,
    required this.state,
    this.mode = '-',
    this.round = 0,
    this.step = 0,
    this.steps = 0,
    this.tryingProtocol,
    this.pass = '-',
    this.elapsedMs = 0,
    this.lastAttemptResult,
    this.ecuConnected = false,
    this.activeProtocol,
    this.activeAuto = false,
    this.canBits = 0,
    this.selectedProtocol,
    this.cachedProtocol,
    this.hintProtocol,
    this.lastResult = InitResultKind.unknown,
    this.lastDurationMs = 0,
    this.failedRounds = 0,
    this.nextRoundMs,
    this.pid00,
    this.voltage,
    this.description,
    this.raw = '',
  });

  final DateTime receivedAt;
  final DetectionState state;
  final String mode;
  final int round;
  final int step;
  final int steps;
  final int? tryingProtocol;
  final String pass;
  final int elapsedMs;
  final InitResultKind? lastAttemptResult;
  final bool ecuConnected;
  final int? activeProtocol;
  final bool activeAuto;
  final int canBits;

  /// null = كشف تلقائي.
  final int? selectedProtocol;
  final int? cachedProtocol;
  final int? hintProtocol;
  final InitResultKind lastResult;
  final int lastDurationMs;
  final int failedRounds;

  /// null = لا جولة مجدولة (متصل أو في وضع الاستعداد).
  final int? nextRoundMs;
  final String? pid00;
  final double? voltage;
  final String? description;
  final String raw;

  bool get running => state == DetectionState.running;

  /// عدد أوامر PID المدعومة 01-20 من بتات 0100.
  int? get supportedPidsInFirstRange {
    final value = pid00;
    if (value == null || value.length != 8) return null;
    final bits = int.tryParse(value, radix: 16);
    if (bits == null) return null;
    var count = 0;
    for (var v = bits; v != 0; v &= v - 1) {
      count++;
    }
    return count;
  }

  static int? _proto(String? value) {
    if (value == null || value.isEmpty || value == '-' || value == 'AUTO') {
      return null;
    }
    return int.tryParse(value, radix: 16);
  }

  static DetectionStatus? parse(String response, DateTime at) {
    final fields = FirmwareInfo.parseFields(response);
    if (!fields.containsKey('DET')) return null;
    final next = int.tryParse(fields['NEXT'] ?? '');
    final pid = fields['PID00'];
    final desc = fields['DESC'];
    final attempt = fields['ARES'];
    return DetectionStatus(
      receivedAt: at,
      state: _detectionStateFrom(fields['DET']),
      mode: fields['MODE'] ?? '-',
      round: int.tryParse(fields['ROUND'] ?? '') ?? 0,
      step: int.tryParse(fields['STEP'] ?? '') ?? 0,
      steps: int.tryParse(fields['STEPS'] ?? '') ?? 0,
      tryingProtocol: _proto(fields['TRY']),
      pass: fields['PASS'] ?? '-',
      elapsedMs: int.tryParse(fields['T'] ?? '') ?? 0,
      lastAttemptResult: attempt == null || attempt == '-'
          ? null
          : initResultFromName(attempt),
      ecuConnected: fields['ECU'] == '1',
      activeProtocol: _proto(fields['ACTIVE']),
      activeAuto: fields['AUTO'] == '1',
      canBits: int.tryParse(fields['BITS'] ?? '') ?? 0,
      selectedProtocol: _proto(fields['SEL']),
      cachedProtocol: _proto(fields['CACHED']),
      hintProtocol: _proto(fields['HINT']),
      lastResult: initResultFromName(fields['LAST']),
      lastDurationMs: int.tryParse(fields['LASTMS'] ?? '') ?? 0,
      failedRounds: int.tryParse(fields['FAILS'] ?? '') ?? 0,
      nextRoundMs: next == null || next < 0 ? null : next,
      pid00: pid == null || pid == '-' ? null : pid,
      voltage: double.tryParse(fields['V'] ?? ''),
      description: desc == null || desc == '-' ? null : desc,
      raw: response.trim(),
    );
  }
}

/// سطر من سجل الكشف (DETLOG?).
class DetectionLogEntry {
  const DetectionLogEntry({
    required this.seq,
    required this.deviceTimeMs,
    required this.round,
    required this.isRoundEnd,
    required this.protocol,
    required this.result,
    required this.resultName,
    required this.durationMs,
    this.pass,
    this.mode,
    this.request,
    this.probes,
    this.responseMs,
    this.attempts,
    this.extraAccepted,
    this.extraRejected,
    this.voltage,
    this.reply,
    this.time,
  });

  final int seq;

  /// millis() في الجهاز عند بدء المحاولة/الجولة.
  final int deviceTimeMs;
  final int round;
  final bool isRoundEnd;

  /// null = لا بروتوكول (فشل الجولة).
  final int? protocol;
  final InitResultKind result;
  final String resultName;
  final int durationMs;
  final String? pass;
  final String? mode;
  final String? request;
  final int? probes;
  final int? responseMs;
  final int? attempts;
  final int? extraAccepted;
  final int? extraRejected;
  final double? voltage;
  final String? reply;

  /// الوقت الفعلي المقدّر (من NOW في رأس DETLOG?).
  final DateTime? time;

  DetectionLogEntry withTime(DateTime? value) => DetectionLogEntry(
        seq: seq,
        deviceTimeMs: deviceTimeMs,
        round: round,
        isRoundEnd: isRoundEnd,
        protocol: protocol,
        result: result,
        resultName: resultName,
        durationMs: durationMs,
        pass: pass,
        mode: mode,
        request: request,
        probes: probes,
        responseMs: responseMs,
        attempts: attempts,
        extraAccepted: extraAccepted,
        extraRejected: extraRejected,
        voltage: voltage,
        reply: reply,
        time: value,
      );

  /// "#3,T=1000,R=1,K=A,P=6,PS=STD,Q=0100,RES=OK,PR=1,RT=85,D=690,X=0/0,RX=41 00 .."
  static DetectionLogEntry? parse(String line) {
    final text = line.trim();
    if (!text.startsWith('#')) return null;
    final parts = text.substring(1).split(',');
    final seq = int.tryParse(parts.first);
    if (seq == null) return null;
    final fields = <String, String>{};
    for (final part in parts.skip(1)) {
      final index = part.indexOf('=');
      if (index <= 0) continue;
      fields[part.substring(0, index)] = part.substring(index + 1);
    }
    final kind = fields['K'];
    if (kind != 'A' && kind != 'E') return null;
    final extra = (fields['X'] ?? '').split('/');
    final rx = fields['RX'];
    return DetectionLogEntry(
      seq: seq,
      deviceTimeMs: int.tryParse(fields['T'] ?? '') ?? 0,
      round: int.tryParse(fields['R'] ?? '') ?? 0,
      isRoundEnd: kind == 'E',
      protocol: DetectionStatus._proto(fields['P']),
      result: initResultFromName(fields['RES']),
      resultName: fields['RES'] ?? '?',
      durationMs: int.tryParse(fields['D'] ?? '') ?? 0,
      pass: fields['PS'],
      mode: fields['M'],
      request: fields['Q'],
      probes: int.tryParse(fields['PR'] ?? ''),
      responseMs: int.tryParse(fields['RT'] ?? ''),
      attempts: int.tryParse(fields['N'] ?? ''),
      extraAccepted:
          extra.length == 2 ? int.tryParse(extra[0], radix: 16) : null,
      extraRejected:
          extra.length == 2 ? int.tryParse(extra[1], radix: 16) : null,
      voltage: double.tryParse(fields['V'] ?? ''),
      reply: rx == null || rx == '-' ? null : rx,
    );
  }
}

/// صفحة من DETLOG?: `DETLOG=<first>-<end>;NEXT=<n>;NOW=<ms>` ثم أسطر `#...`.
class DetectionLogPage {
  const DetectionLogPage({
    required this.first,
    required this.end,
    required this.next,
    required this.deviceNowMs,
    required this.entries,
  });

  final int first;
  final int end;
  final int next;
  final int deviceNowMs;
  final List<DetectionLogEntry> entries;

  bool get complete => next >= end;

  static DetectionLogPage? parse(String response) {
    final lines = response.split('\n');
    final header = FirmwareInfo.parseFields(lines.first);
    final range = header['DETLOG'];
    if (range == null) return null;
    final bounds = range.split('-');
    final first = int.tryParse(bounds.first);
    final end = bounds.length > 1 ? int.tryParse(bounds[1]) : null;
    final next = int.tryParse(header['NEXT'] ?? '');
    final now = int.tryParse(header['NOW'] ?? '');
    if (first == null || end == null || next == null || now == null) {
      return null;
    }
    final entries = <DetectionLogEntry>[];
    for (final line in lines.skip(1)) {
      final entry = DetectionLogEntry.parse(line);
      if (entry != null) entries.add(entry);
    }
    return DetectionLogPage(
      first: first,
      end: end,
      next: next,
      deviceNowMs: now,
      entries: entries,
    );
  }
}

/// حالة الاتصال كما تُعرض للمستخدم (§10 من المواصفة): تفصل Bluetooth عن
/// الجهاز عن الكشف عن التواصل الفعلي مع ECU.
enum VehicleConnectionPhase {
  /// لا اتصال Bluetooth بالجهاز.
  bluetoothDisconnected,

  /// اتصال Bluetooth قائم، ولم يُتعرّف على الجهاز/الفيرموير بعد.
  bluetoothConnected,

  /// واجهة التشخيص تستجيب (الفيرموير معروف)، ولا معلومات كشف بعد.
  interfaceAvailable,

  /// جولة كشف البروتوكول جارية.
  detecting,

  /// كُشف البروتوكول وينتظر تأكيد تبادل بيانات مع ECU.
  protocolDetected,

  /// تواصل مؤكد مع وحدة التحكم.
  ecuConnected,

  /// البروتوكول المطلوب غير مدعوم في الجهاز.
  unsupportedProtocol,

  /// لا رد من وحدة التحكم (المفتاح مطفأ أو بروتوكول آخر).
  noEcuResponse,

  /// وصلت إشارة لكن التهيئة فشلت (K-Line/أخطاء بيانات).
  initializationFailed,

  /// انقطع الاتصال أو أوقفت العملية أو الجهاز في وضع الاستعداد.
  interrupted,
}

extension VehicleConnectionPhaseX on VehicleConnectionPhase {
  String get label => switch (this) {
        VehicleConnectionPhase.bluetoothDisconnected => 'الجهاز غير متصل',
        VehicleConnectionPhase.bluetoothConnected =>
          'متصل عبر Bluetooth — جارٍ التعرف على الجهاز',
        VehicleConnectionPhase.interfaceAvailable =>
          'واجهة التشخيص جاهزة — لم يُكشف البروتوكول بعد',
        VehicleConnectionPhase.detecting => 'جارٍ كشف بروتوكول المركبة',
        VehicleConnectionPhase.protocolDetected =>
          'كُشف البروتوكول — جارٍ تأكيد التواصل',
        VehicleConnectionPhase.ecuConnected => 'متصل بوحدة تحكم المركبة',
        VehicleConnectionPhase.unsupportedProtocol => 'بروتوكول غير مدعوم',
        VehicleConnectionPhase.noEcuResponse => 'لا رد من وحدة التحكم',
        VehicleConnectionPhase.initializationFailed => 'فشلت تهيئة الاتصال',
        VehicleConnectionPhase.interrupted => 'الاتصال متوقف أو منقطع',
      };

  bool get isVehicleConnected => this == VehicleConnectionPhase.ecuConnected;
  bool get isProblem =>
      this == VehicleConnectionPhase.unsupportedProtocol ||
      this == VehicleConnectionPhase.noEcuResponse ||
      this == VehicleConnectionPhase.initializationFailed ||
      this == VehicleConnectionPhase.interrupted;
}

/// اشتقاق مرحلة الاتصال من كل المصادر المتاحة.
///
/// [bluetoothConnected]: رابط BLE قائم. [reconnecting]: انقطاع وإعادة اتصال.
/// [firmwareKnown]: الجهاز أجاب على VER? (أو عومل كـ v1).
/// [ecuActive]: آخر رد OBD أو STAT?/DET? يؤكد التواصل مع ECU.
/// [ecuSilent]: الجهاز يقول إن ECU لا تستجيب (STAT? OBD=0).
VehicleConnectionPhase deriveConnectionPhase({
  required bool bluetoothConnected,
  bool reconnecting = false,
  bool firmwareKnown = false,
  bool standby = false,
  DetectionStatus? detection,
  bool ecuActive = false,
  bool ecuSilent = false,
}) {
  if (reconnecting) return VehicleConnectionPhase.interrupted;
  if (!bluetoothConnected) return VehicleConnectionPhase.bluetoothDisconnected;
  if (!firmwareKnown) return VehicleConnectionPhase.bluetoothConnected;
  if (standby) return VehicleConnectionPhase.interrupted;
  final det = detection;
  if (det == null) {
    // فيرموير بلا DET?: الاعتماد على STAT?/ردود OBD فقط
    if (ecuActive) return VehicleConnectionPhase.ecuConnected;
    if (ecuSilent) return VehicleConnectionPhase.noEcuResponse;
    return VehicleConnectionPhase.interfaceAvailable;
  }
  if (det.running) return VehicleConnectionPhase.detecting;
  if (det.ecuConnected) {
    return ecuActive
        ? VehicleConnectionPhase.ecuConnected
        : VehicleConnectionPhase.protocolDetected;
  }
  switch (det.state) {
    case DetectionState.aborted:
      return VehicleConnectionPhase.interrupted;
    case DetectionState.failed:
      if (det.lastResult.isUnsupported) {
        return VehicleConnectionPhase.unsupportedProtocol;
      }
      if (det.lastResult.isSilence) return VehicleConnectionPhase.noEcuResponse;
      return VehicleConnectionPhase.initializationFailed;
    case DetectionState.ok:
      // نجح الكشف ثم فُقدت الجلسة (الجهاز يعيد المحاولة)
      return VehicleConnectionPhase.noEcuResponse;
    case DetectionState.idle:
    case DetectionState.running:
    case DetectionState.unknown:
      return VehicleConnectionPhase.interfaceAvailable;
  }
}

/// تقرير سجل الكشف للتصدير (نص ASCII، بلا VIN أو بيانات شخصية).
///
/// [deviceId] يُخفى إلا آخر جزأين منه. لا يتضمن التقرير VIN أو موقع GPS أو
/// إعدادات الشبكة (APN/SSID/كلمة المرور).
String buildDetectionReport({
  required DateTime generatedAt,
  required String appVersion,
  String? firmware,
  String? deviceType,
  String? deviceId,
  String bluetoothState = 'unknown',
  int? mtu,
  VehicleConnectionPhase? phase,
  DetectionStatus? status,
  ObdProtocolCatalog? catalog,
  List<DetectionLogEntry> entries = const <DetectionLogEntry>[],
}) {
  String proto(int? id) {
    if (id == null) return '-';
    final option = catalog?.byId(id);
    return '0x${id.toRadixString(16).toUpperCase()} ${option?.code ?? protocolCodeForId(id)}';
  }

  String iso(DateTime? t) => t == null ? '-' : t.toUtc().toIso8601String();
  final b = StringBuffer()
    ..writeln('OBD protocol detection report')
    ..writeln('generated: ${iso(generatedAt)}')
    ..writeln('app: $appVersion')
    ..writeln('firmware: ${firmware ?? 'unknown'}')
    ..writeln('device type: ${deviceType ?? 'unknown'}')
    ..writeln('device id: ${maskDeviceId(deviceId)}')
    ..writeln('bluetooth: $bluetoothState${mtu == null ? '' : ' (MTU $mtu)'}')
    ..writeln('connection phase: ${phase?.name ?? 'unknown'}');
  final s = status;
  if (s != null) {
    b
      ..writeln()
      ..writeln('[status at ${iso(s.receivedAt)}]')
      ..writeln('detection: ${s.state.name} mode=${s.mode} round=${s.round}')
      ..writeln('ecu: ${s.ecuConnected ? 'connected' : 'not connected'}')
      ..writeln('active protocol: ${proto(s.activeProtocol)}'
          '${s.activeAuto ? ' (automatic search)' : ''}'
          '${s.canBits > 0 ? ' CAN ${s.canBits}-bit' : ''}')
      ..writeln('description: ${s.description ?? '-'}')
      ..writeln('selection: ${s.selectedProtocol == null ? 'AUTO' : proto(s.selectedProtocol)}'
          ' cached: ${proto(s.cachedProtocol)} hint: ${proto(s.hintProtocol)}')
      ..writeln('last result: ${s.lastResult.name} in ${s.lastDurationMs} ms,'
          ' failed rounds: ${s.failedRounds}')
      ..writeln('battery voltage: ${s.voltage?.toStringAsFixed(1) ?? '-'} V')
      ..writeln('PIDs 01-20: ${s.pid00 ?? '-'}');
  }
  if (catalog != null) {
    b
      ..writeln()
      ..writeln('[protocols]');
    for (final p in catalog.protocols) {
      b.writeln('0x${p.hexId} ${p.code} bus=${p.bus} baud=${p.baud} '
          'init=${p.init}${p.autoCandidate ? ' auto' : ''}'
          '${p.manual ? ' manual' : ''}${p.experimental ? ' experimental' : ''}');
    }
    if (catalog.notSupported.isNotEmpty) {
      b.writeln('not supported: ${catalog.notSupported.join(', ')}');
    }
  }
  b
    ..writeln()
    ..writeln('[log] ${entries.length} entries');
  for (final e in entries) {
    final time = iso(e.time);
    if (e.isRoundEnd) {
      b.writeln('$time #${e.seq} round ${e.round} END mode=${e.mode ?? '-'} '
          'result=${e.resultName} protocol=${proto(e.protocol)} '
          'attempts=${e.attempts ?? '-'} duration=${e.durationMs}ms '
          'voltage=${e.voltage?.toStringAsFixed(1) ?? '-'}V '
          'reply="${e.reply ?? ''}"');
    } else {
      final option = e.protocol == null ? null : catalog?.byId(e.protocol);
      b.writeln('$time #${e.seq} round ${e.round} TRY protocol=${proto(e.protocol)} '
          'init=${option?.init ?? '-'} baud=${option?.baud ?? '-'} '
          'pass=${e.pass ?? '-'} request=${e.request ?? '-'} '
          'result=${e.resultName} probes=${e.probes ?? '-'} '
          'response=${e.responseMs ?? 0}ms duration=${e.durationMs}ms '
          'adapter-cmds ok/rejected=${e.extraAccepted ?? 0}/${e.extraRejected ?? 0} '
          'reply="${e.reply ?? ''}"');
    }
  }
  return b.toString();
}

/// نوع ناقل الجلسة من حقول رد PROTO?.
///
/// يعتمد BUS/BITS (فيرموير 5.2.0) ثم نص DP (مثل "ISO 15765-4 (CAN 11/500)")،
/// ولا يعتمد رقم DPN وحده لطول المعرّف: القيمتان 8/9 معكوستان بين ELM327
/// (8 = 11/250) وترقيم Freematics (8 = 29/250). من الرقم يُؤخذ فقط أن 6-9
/// CAN وأن 6 = CAN 11-bit 500k (متطابق في الترقيمين).
({bool isCan, int canBits}) sessionBusFromProtoFields(
    Map<String, String> fields) {
  final bus = (fields['BUS'] ?? '').toUpperCase();
  final bits = int.tryParse(fields['BITS'] ?? '') ?? 0;
  if (bus == 'CAN') return (isCan: true, canBits: bits);
  if (bus == 'K') return (isCan: false, canBits: 0);
  final dp = (fields['DP'] ?? '').toUpperCase();
  final textBits = RegExp(r'\b11[/ -]').hasMatch(dp) || dp.contains('11BIT')
      ? 11
      : RegExp(r'\b29[/ -]').hasMatch(dp) || dp.contains('29BIT')
          ? 29
          : 0;
  if (dp.contains('15765') || dp.contains('CAN')) {
    return (isCan: true, canBits: textBits);
  }
  if (dp.contains('9141') || dp.contains('14230') || dp.contains('KWP')) {
    return (isCan: false, canBits: 0);
  }
  final digits = RegExp(r'[0-9A-F]')
      .allMatches((fields['DPN'] ?? '').toUpperCase())
      .map((m) => m.group(0)!)
      .toList();
  final last = digits.isEmpty ? '' : digits.last;
  final isCan = const {'6', '7', '8', '9'}.contains(last);
  return (isCan: isCan, canBits: last == '6' ? 11 : 0);
}

/// "AA:BB:CC:DD:EE:FF" → "**:**:**:**:EE:FF"
String maskDeviceId(String? id) {
  if (id == null || id.isEmpty) return '-';
  final parts = id.split(':');
  if (parts.length >= 3) {
    return [
      for (var i = 0; i < parts.length; i++)
        i < parts.length - 2 ? '**' : parts[i],
    ].join(':');
  }
  if (id.length <= 4) return '****';
  return '${'*' * (id.length - 4)}${id.substring(id.length - 4)}';
}
