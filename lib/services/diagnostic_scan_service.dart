/// فحص تشخيصي شامل للقراءة فقط.
///
/// يُنسّق كل الأوضاع التشخيصية المتاحة فعلاً حسب الفيرموير والمركبة:
/// اكتشاف ECU، PIDs المدعومة، MIL/الجاهزية، الأكواد المخزّنة (03) والمعلّقة
/// (07) والدائمة (0A)، إطارات التجميد الحقيقية (02)، VIN، أسماء ECU (090A)،
/// نسخة برنامجها (0904/0906)،
/// العدّاد والمسافات، نتائج مراقبات Mode 06، قراءة UDS محسّنة اختيارية،
/// ولقطة حساسات. لا يرسل أي أمر كتابة أو مسح أو تحكم.
///
/// على فيرموير v1 (بلا VER?) يُنفَّذ مسار محدود مع وسم الأجزاء غير المتاحة
/// صراحة كـ "غير مدعومة في الفيرموير" — لا تُعرض كسليمة.
library;

import 'dart:async';

import '../ble_obd_service.dart';
import '../models/diagnostic_scan.dart';
import '../models/odometer.dart';
import '../models/protocol_detection.dart' show sessionBusFromProtoFields;
import '../models/vehicle_health.dart';
import '../obd_frames.dart';
import '../obd_pid_catalog.dart';
import '../obd_protocol.dart';

class _Reply {
  const _Reply(this.command, this.response, this.kind, this.error, this.ms);
  final String command;
  final String? response;

  /// null = رد ناجح.
  final ObdErrorKind? kind;
  final String? error;
  final int ms;

  bool get ok => response != null && kind == null;
}

class DiagnosticScanService {
  DiagnosticScanService(this.ble, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final BleObdService ble;
  final DateTime Function() _clock;
  bool _cancelled = false;
  bool? _multiPidSupported;

  static const Duration _dtcTimeout = Duration(seconds: 14);
  static const Duration _obdTimeout = Duration(seconds: 10);
  static const int _maxFreezeFramePids = 12;
  static const int _maxMonitorMids = 30;

  /// الإطار 0 إلزامي؛ ما بعده اختياري حسب الشركة المصنّعة.
  static const int _maxFreezeFrames = 4;

  /// PIDs ذات أولوية في إطار التجميد ولقطة الحساسات.
  static const List<int> priorityPids = <int>[
    0x0C,
    0x0D,
    0x05,
    0x04,
    0x11,
    0x06,
    0x07,
    0x0F,
    0x10,
    0x0B,
    0x0E,
    0x42,
    0x44,
    0x46,
    0x5C,
    0x2F,
    0x5E,
    0x33,
    0x08,
    0x09,
  ];

  void cancel() => _cancelled = true;

  Future<_Reply> _send(
    String command, {
    Duration timeout = _obdTimeout,
    CommandPriority priority = CommandPriority.normal,
  }) async {
    final watch = Stopwatch()..start();
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final response = await ble.sendCommand(
          command,
          timeout: timeout,
          priority: priority,
        );
        final kind = ObdResponseClassifier.classify(response);
        if (kind == ObdErrorKind.busy && attempt == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 600));
          continue;
        }
        return _Reply(command, response, kind, null, watch.elapsedMilliseconds);
      } on TimeoutException catch (error) {
        return _Reply(command, null, ObdErrorKind.timeout, '$error',
            watch.elapsedMilliseconds);
      } on ObdProtocolException catch (error) {
        if (error.kind == ObdErrorKind.busy && attempt == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 600));
          continue;
        }
        return _Reply(command, null, error.kind, error.message,
            watch.elapsedMilliseconds);
      } catch (error) {
        return _Reply(command, null, ObdErrorKind.deviceCommunication, '$error',
            watch.elapsedMilliseconds);
      }
    }
    return _Reply(
        command, null, ObdErrorKind.busy, 'busy', watch.elapsedMilliseconds);
  }

  ScanStepResult _step(
    String id,
    String label,
    _Reply reply, {
    ScanStepStatus? status,
    String detail = '',
  }) {
    final resolved = status ??
        (reply.ok
            ? ScanStepStatus.ok
            : reply.kind == ObdErrorKind.unsupportedPid ||
                    reply.kind == ObdErrorKind.unsupportedCommand
                ? ScanStepStatus.unsupported
                : ScanStepStatus.failed);
    return ScanStepResult(
      id: id,
      label: label,
      status: resolved,
      detail: detail.isNotEmpty
          ? detail
          : reply.ok
              ? ''
              : (reply.kind?.userMessage ?? reply.error ?? ''),
      command: reply.command,
      raw: reply.response ?? reply.error,
      durationMs: reply.ms,
    );
  }

  /// تشغيل الفحص. [enhanced] يجرّب قراءة UDS للقراءة فقط (تجريبي).
  Future<ComprehensiveScanResult> run({
    bool enhanced = false,
    void Function(ScanProgress progress)? onProgress,
  }) async {
    _cancelled = false;
    if (ble.identifying) await ble.identified;
    final firmware = ble.firmwareInfo;
    if (firmware == null || firmware.isLegacy) {
      return _runLegacy(onProgress: onProgress);
    }
    return _runV2(firmware, enhanced: enhanced, onProgress: onProgress);
  }

  // ==========================================================================
  // فيرموير v2
  // ==========================================================================

  Future<ComprehensiveScanResult> _runV2(
    FirmwareInfo firmware, {
    required bool enhanced,
    void Function(ScanProgress progress)? onProgress,
  }) async {
    final startedAt = _clock().toUtc();
    final steps = <ScanStepResult>[];
    const total = 16;
    var index = 0;
    void progress(String label) {
      index++;
      onProgress?.call(ScanProgress(step: index, total: total, label: label));
    }

    // 1) حالة الجهاز: هل يتواصل مع المركبة أصلاً؟
    progress('التحقق من اتصال الجهاز بالمركبة');
    final status = await ble.refreshDeviceStatus();
    if (status != null && status.obdReady == false) {
      steps.add(ScanStepResult(
        id: 'vehicle_link',
        label: 'الاتصال بالمركبة',
        status: ScanStepStatus.failed,
        detail: status.standby == true
            ? 'الجهاز في وضع الاستعداد؛ شغّل المحرك أو مفتاح التشغيل.'
            : ObdErrorKind.obdConnection.userMessage,
        command: 'STAT?',
      ));
      return _abortedResult(startedAt, steps, firmware);
    }
    steps.add(ScanStepResult(
      id: 'vehicle_link',
      label: 'الاتصال بالمركبة',
      status: status == null ? ScanStepStatus.skipped : ScanStepStatus.ok,
      detail: status == null ? 'تعذرت قراءة STAT?؛ متابعة الفحص.' : '',
      command: 'STAT?',
    ));

    // 2) البروتوكول.
    progress('تحديد بروتوكول المركبة');
    final protoReply =
        await _send('PROTO?', timeout: const Duration(seconds: 6));
    String? protocol;
    var isCan = false;
    var isCan11 = false;
    if (protoReply.ok) {
      final fields = FirmwareInfo.parseFields(protoReply.response!);
      final dpn = (fields['DPN'] ?? '').toUpperCase();
      final dp = fields['DP'] ?? '';
      protocol =
          dp.isNotEmpty && dp != '?' ? dp : (dpn.isEmpty ? null : 'DPN $dpn');
      // طول معرّف CAN من BUS/BITS أو نص DP، لا من رقم DPN (8/9 يختلفان بين
      // ELM327 وترقيم Freematics؛ كان '8' يُعدّ 11-bit خطأً).
      final bus = sessionBusFromProtoFields(fields);
      isCan = bus.isCan;
      isCan11 = bus.isCan && bus.canBits == 11;
    }
    steps.add(_step('protocol', 'بروتوكول الاتصال', protoReply,
        detail: protocol ?? ''));

    // 3) اكتشاف ECU وPIDs المدعومة.
    progress('اكتشاف وحدات التحكم وPIDs المدعومة');
    final perEcuPids = <String, Set<int>>{};
    var headersWork = firmware.supportsHeaders;
    _Reply discovery = await _send(headersWork ? 'OBDH 0100' : 'OBD 0100');
    var messages = discovery.ok
        ? ObdFrameParser.parse(discovery.response!, headers: headersWork)
        : const <EcuPayload>[];
    if (headersWork && discovery.ok && messages.isEmpty) {
      // الرؤوس لم تُعرض كما يُتوقع — العودة للوضع بلا رؤوس.
      headersWork = false;
      discovery = await _send('OBD 0100');
      messages = discovery.ok
          ? ObdFrameParser.parse(discovery.response!, headers: false)
          : const <EcuPayload>[];
    }
    for (final message in messages) {
      _mergeBitmap(perEcuPids, message, 0x00);
    }
    for (var base = 0x20; base <= 0xC0; base += 0x20) {
      final needsNext = perEcuPids.values.any((pids) => pids.contains(base));
      if (!needsNext || _cancelled) break;
      final reply =
          await _send('${headersWork ? 'OBDH' : 'OBD'} 01${_hex(base)}');
      if (!reply.ok) break;
      for (final message
          in ObdFrameParser.parse(reply.response!, headers: headersWork)) {
        _mergeBitmap(perEcuPids, message, base);
      }
    }
    final supported = perEcuPids.values.expand((pids) => pids).toSet();
    var ecus = <DiscoveredEcu>[
      for (final entry in perEcuPids.entries)
        DiscoveredEcu(
          id: entry.key,
          requestId: ObdFrameParser.physicalRequestId(entry.key),
          role: entry.key.isEmpty
              ? 'وحدة تحكم (بلا معرّف — الرؤوس غير متاحة)'
              : ObdFrameParser.typicalRole(entry.key),
          supportedPidCount: entry.value.length,
          respondedModes: const {'01'},
        ),
    ]..sort((a, b) => a.id.compareTo(b.id));
    steps.add(_step(
      'ecu_discovery',
      'اكتشاف وحدات التحكم',
      discovery,
      status: ecus.isEmpty ? ScanStepStatus.failed : ScanStepStatus.ok,
      detail: ecus.isEmpty
          ? 'لم تستجب أي وحدة تحكم لطلب PIDs المدعومة.'
          : '${ecus.length} وحدة، ${supported.length} PID مدعوم',
    ));
    if (ecus.isEmpty) {
      return _abortedResult(startedAt, steps, firmware, protocol: protocol);
    }
    final mode = headersWork ? 'OBDH' : 'OBD';

    // 4) MIL والجاهزية.
    progress('قراءة مصباح العطل والجاهزية');
    final milReply = await _send('$mode 0101');
    bool? milOn;
    int? milCount;
    var readinessReported = false;
    var readinessIncomplete = <String>[];
    var readinessComplete = <String>[];
    if (milReply.ok) {
      final statuses = <String, MilStatus>{};
      for (final message
          in ObdFrameParser.parse(milReply.response!, headers: headersWork)) {
        if (message.data.length < 3 ||
            message.data[0] != 0x41 ||
            message.data[1] != 0x01) {
          continue;
        }
        final parsed = ObdParser.parseMilStatus(message.data
            .map((b) => b.toRadixString(16).padLeft(2, '0'))
            .join(' '));
        if (parsed != null) statuses[message.ecuId] = parsed;
      }
      if (statuses.isNotEmpty) {
        milOn = statuses.values.any((item) => item.milOn);
        milCount =
            statuses.values.fold<int>(0, (sum, item) => sum + item.dtcCount);
        final primary = statuses['7E8'] ?? statuses.values.first;
        readinessReported = primary.readinessReported;
        readinessIncomplete =
            primary.incompleteTests.map((test) => test.name).toList();
        readinessComplete = primary.readiness
            .where((test) => !test.incomplete)
            .map((test) => test.name)
            .toList();
      }
    }
    steps.add(_step('mil', 'مصباح العطل والجاهزية', milReply,
        detail: milOn == null
            ? ''
            : 'MIL ${milOn ? 'مضاء' : 'مطفأ'}، أكواد معلنة: $milCount'));

    // 5–7) الأكواد المخزّنة/المعلّقة/الدائمة.
    final dtcs = <ScannedDtc>[];
    var storedReadOk = false;
    var statesRead = 0;
    for (final spec in const <(String, String, DtcState, String)>[
      ('03', 'الأكواد المخزّنة (Mode 03)', DtcState.stored, 'stored'),
      ('07', 'الأكواد المعلّقة (Mode 07)', DtcState.pending, 'pending'),
      ('0A', 'الأكواد الدائمة (Mode 0A)', DtcState.permanent, 'permanent'),
    ]) {
      if (_cancelled) break;
      progress(spec.$2);
      final (:reply, :messages, :outcome) =
          await _readDtcMode(spec.$1, headers: headersWork);
      final stored = spec.$1 == '03';
      final found = _scannedDtcs(messages, spec.$1, spec.$3);
      dtcs.addAll(found);
      for (final message in messages) {
        if (message.service == int.parse(spec.$1, radix: 16) + 0x40) {
          ecus = _markMode(ecus, message.ecuId, spec.$1);
        }
      }
      final read = outcome == DtcReadOutcome.read;
      if (stored) storedReadOk = read;
      if (read || (!stored && outcome == DtcReadOutcome.unsupported)) {
        statesRead++;
      }
      ScanStepStatus? override;
      var detail = '';
      if (read) {
        override = found.isEmpty ? ScanStepStatus.empty : ScanStepStatus.ok;
        detail =
            found.isEmpty ? 'لم تُبلغ أي وحدة بأكواد' : '${found.length} كود';
      } else if (reply.ok) {
        override = !stored && outcome == DtcReadOutcome.unsupported
            ? ScanStepStatus.unsupported
            : ScanStepStatus.failed;
        detail = [
          if (found.isNotEmpty) 'وصل ${found.length} كود فقط.',
          _unreadReason(outcome),
        ].join(' ');
      } else if (stored && reply.kind == ObdErrorKind.unsupportedPid) {
        // ECUs ردّت على 0100 لكن لا رد على 03: لا نعدّه "بلا أعطال".
        override = ScanStepStatus.failed;
        detail = 'لم ترد أي وحدة على طلب الأكواد المخزّنة.';
      }
      steps.add(_step('dtc_${spec.$4}', spec.$2, reply,
          status: override, detail: detail));
    }

    // 8) إطار التجميد الحقيقي.
    progress('قراءة إطار التجميد (Mode 02)');
    final (freezeFrames, ffReply) = await _readFreezeFrames(mode, headersWork);
    for (final frame in freezeFrames) {
      ecus = _markMode(ecus, frame.ecuId, '02');
    }
    steps.add(_step('freeze_frame', 'إطار التجميد', ffReply,
        status: ffReply.ok
            ? (freezeFrames.isEmpty ? ScanStepStatus.empty : ScanStepStatus.ok)
            : null,
        detail: ffReply.ok
            ? (freezeFrames.isEmpty
                ? 'لا يوجد إطار تجميد مخزّن'
                : '${freezeFrames.length} إطار')
            : ''));

    // 9) VIN.
    progress('قراءة رقم الهيكل (VIN)');
    String? vin;
    final vinCached = await _send('VIN', timeout: const Duration(seconds: 6));
    if (vinCached.ok) vin = ObdParser.parsePlainVin(vinCached.response!);
    var vinReply = vinCached;
    if (vin == null) {
      final (ecuVin, ecuReply) = await _readVinFromEcu();
      vin = ecuVin;
      vinReply = ecuReply;
    }
    steps.add(_step('vin', 'رقم الهيكل', vinReply,
        status: vin == null
            ? (vinReply.ok ? ScanStepStatus.empty : null)
            : ScanStepStatus.ok,
        detail: vin ?? ''));

    // 10) أسماء وحدات التحكم (Mode 09 PID 0A).
    progress('قراءة أسماء وحدات التحكم');
    if (headersWork) {
      final nameReply = await _send('OBDH 090A');
      var named = 0;
      if (nameReply.ok) {
        for (final message
            in ObdFrameParser.parse(nameReply.response!, headers: true)) {
          final d = message.data;
          if (d.length < 4 || d[0] != 0x49 || d[1] != 0x0A) continue;
          final name = String.fromCharCodes(
                  d.sublist(3).map((b) => b >= 0x20 && b < 0x7F ? b : 0x20))
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim();
          if (name.isEmpty) continue;
          ecus = [
            for (final ecu in ecus)
              if (ecu.id == message.ecuId) ecu.copyWith(name: name) else ecu,
          ];
          named++;
        }
      }
      steps.add(_step('ecu_names', 'أسماء وحدات التحكم', nameReply,
          status: nameReply.ok
              ? (named == 0 ? ScanStepStatus.empty : ScanStepStatus.ok)
              : null));
    } else {
      steps.add(const ScanStepResult(
        id: 'ecu_names',
        label: 'أسماء وحدات التحكم',
        status: ScanStepStatus.skipped,
        detail: 'يتطلب عرض الرؤوس (OBDH).',
      ));
    }

    // 11) نسخة برنامج وحدات التحكم (Mode 09 PID 04/06).
    progress('قراءة نسخة برنامج وحدات التحكم');
    if (_cancelled) {
      steps.add(const ScanStepResult(
        id: 'calibration',
        label: _calibrationLabel,
        status: ScanStepStatus.skipped,
        detail: 'أُلغي الفحص قبل هذه الخطوة.',
      ));
    } else if (isCan && headersWork) {
      final (updated, step) = await _readCalibration(ecus);
      ecus = updated;
      steps.add(step);
    } else {
      steps.add(const ScanStepResult(
        id: 'calibration',
        label: _calibrationLabel,
        status: ScanStepStatus.skipped,
        detail: 'يتطلب مركبة CAN مع عرض الرؤوس (OBDH).',
      ));
    }

    // 12) العدّاد والمسافات (فقط PIDs المدعومة).
    progress('قراءة العدّاد والمسافات');
    OdometerReading? odometer;
    num? distanceSinceClear;
    num? minutesSinceClear;
    num? warmUps;
    num? distanceWithMil;
    final distanceReplies = <String>[];
    Future<num?> readPid(int pid) async {
      if (!supported.contains(pid)) return null;
      final reply = await _send('OBD 01${_hex(pid)}');
      if (!reply.ok) return null;
      distanceReplies.add('01${_hex(pid)}: ${reply.response!.trim()}');
      try {
        return ObdParser.parsePid(pid: pid, response: reply.response!).value;
      } catch (_) {
        return null;
      }
    }

    final odo = await readPid(0xA6);
    if (odo != null) {
      odometer = OdometerReading(
        km: odo.toDouble(),
        source: OdometerSource.ecu,
        recordedAt: _clock().toUtc(),
        note: 'PID 01A6',
      );
    }
    distanceSinceClear = await readPid(0x31);
    minutesSinceClear = await readPid(0x4E);
    warmUps = await readPid(0x30);
    distanceWithMil = await readPid(0x21);
    steps.add(ScanStepResult(
      id: 'distances',
      label: 'العدّاد والمسافات',
      status: distanceReplies.isEmpty
          ? ScanStepStatus.unsupported
          : ScanStepStatus.ok,
      detail: odometer == null
          ? 'العدّاد (PID A6) غير مدعوم في هذه المركبة — استخدم الإدخال اليدوي.'
          : 'العدّاد ${odometer.km.toStringAsFixed(1)} km من ECU',
      raw: distanceReplies.join('\n'),
    ));

    // 13) Mode 06 (CAN فقط).
    progress('قراءة نتائج مراقبات Mode 06');
    final monitorTests = <MonitorTestResult>[];
    if (isCan) {
      final mids = <int>{};
      var unreadMids = 0;
      _Reply? midReply;
      for (var base = 0x00; base <= 0xC0; base += 0x20) {
        if (_cancelled) break;
        final reply = await _send('OBD 06${_hex(base)}');
        midReply ??= reply;
        if (!reply.ok) break;
        var next = false;
        for (final message
            in ObdFrameParser.parse(reply.response!, headers: false)) {
          final d = message.data;
          if (d.length < 6 || d[0] != 0x46 || d[1] != base) continue;
          final listed =
              ObdParser.decodeSupportedPidBitmap(d.sublist(2, 6), base + 1);
          mids.addAll(listed.where((mid) => mid % 0x20 != 0));
          if (listed.contains(base + 0x20)) next = true;
        }
        if (!next) break;
      }
      unreadMids =
          mids.length > _maxMonitorMids ? mids.length - _maxMonitorMids : 0;
      for (final mid in mids.take(_maxMonitorMids)) {
        if (_cancelled) break;
        final reply = await _send('$mode 06${_hex(mid)}');
        if (!reply.ok) continue;
        for (final message
            in ObdFrameParser.parse(reply.response!, headers: headersWork)) {
          monitorTests.addAll(MonitorTestResult.decode(message));
        }
      }
      if (midReply == null) {
        // أُلغي الفحص قبل أول أمر في هذه الخطوة: لا رد لتقييمه.
        steps.add(const ScanStepResult(
          id: 'mode06',
          label: 'نتائج مراقبات Mode 06',
          status: ScanStepStatus.skipped,
          detail: 'أُلغي الفحص قبل هذه الخطوة.',
        ));
      } else {
        steps.add(_step('mode06', 'نتائج مراقبات Mode 06', midReply,
            status: midReply.ok
                ? (monitorTests.isEmpty
                    ? ScanStepStatus.empty
                    : ScanStepStatus.ok)
                : null,
            detail: monitorTests.isEmpty
                ? ''
                : '${monitorTests.length} اختبار، '
                    '${monitorTests.where((t) => !t.passed).length} خارج الحدود'
                    '${unreadMids > 0 ? '، ولم يُقرأ $unreadMids مراقب' : ''}'));
      }
    } else {
      steps.add(const ScanStepResult(
        id: 'mode06',
        label: 'نتائج مراقبات Mode 06',
        status: ScanStepStatus.unsupported,
        detail: 'فك Mode 06 مدعوم لمركبات CAN فقط في هذه النسخة.',
      ));
    }

    // 14) UDS المحسّن (اختياري وتجريبي).
    progress('القراءة المحسّنة UDS (اختيارية)');
    var enhancedAttempted = false;
    if (enhanced && firmware.supportsUds && isCan11 && headersWork) {
      enhancedAttempted = true;
      var anyPositive = false;
      for (final ecu in List<DiscoveredEcu>.from(ecus)) {
        final request = ecu.requestId;
        if (request == null || _cancelled) continue;
        var reply = await _send('UDS $request 1902FF');
        if (reply.ok &&
            UdsParser.parse(reply.response!).waiting &&
            !_cancelled) {
          await Future<void>.delayed(const Duration(seconds: 1));
          reply = await _send('UDS $request 1902FF');
        }
        String summary;
        if (!reply.ok) {
          summary = reply.kind?.userMessage ?? 'لا رد';
        } else {
          final uds = UdsParser.parse(reply.response!);
          if (!uds.positive) {
            summary = uds.waiting
                ? uds.negativeMeaning
                : 'رد سلبي: ${uds.negativeMeaning}';
          } else {
            anyPositive = true;
            summary = '${uds.dtcs.length} كود بحالة UDS';
            for (final item in uds.dtcs) {
              dtcs.add(ScannedDtc(
                code: item.code,
                state: item.confirmed
                    ? DtcState.confirmed
                    : item.pending
                        ? DtcState.pending
                        : DtcState.historical,
                sourceMode: 'UDS19',
                ecuId: ecu.id,
                udsStatus: item.status,
                failureType: item.failureType,
                detail: item.statusSummary,
              ));
            }
          }
        }
        ecus = [
          for (final current in ecus)
            if (current.id == ecu.id)
              current.copyWith(udsResult: summary)
            else
              current,
        ];
      }
      steps.add(ScanStepResult(
        id: 'uds',
        label: 'قراءة UDS المحسّنة (تجريبي)',
        status: anyPositive ? ScanStepStatus.ok : ScanStepStatus.unsupported,
        detail: anyPositive
            ? 'قراءة حالة الأكواد من الوحدات المكتشفة فقط.'
            : 'لم تقبل أي وحدة طلب 0x19 للقراءة دون جلسة موسّعة.',
      ));
    } else {
      steps.add(ScanStepResult(
        id: 'uds',
        label: 'قراءة UDS المحسّنة (تجريبي)',
        status: ScanStepStatus.skipped,
        detail: !enhanced
            ? 'لم يُطلب الفحص المحسّن.'
            : !firmware.supportsUds
                ? 'الفيرموير لا يدعم UDS.'
                : 'يتطلب CAN 11-bit مع عرض الرؤوس.',
      ));
    }

    // 15) لقطة حساسات.
    progress('لقطة الحساسات');
    final snapshot = await readLiveValues(
      priorityPids.where(supported.contains).toList(),
      canProtocol: isCan,
    );
    steps.add(ScanStepResult(
      id: 'live_snapshot',
      label: 'لقطة الحساسات',
      status: snapshot.isEmpty ? ScanStepStatus.empty : ScanStepStatus.ok,
      detail: '${snapshot.length} قراءة',
    ));

    // 16) جهد الجهاز (مصدر مختلف عن جهد ECU 0142).
    progress('قراءة جهد البطارية من الجهاز');
    final batt = await _send('BATT', timeout: const Duration(seconds: 5));
    final adapterVoltage =
        batt.ok ? double.tryParse(batt.response!.trim()) : null;
    steps.add(_step('adapter_voltage', 'جهد البطارية (مقاس بالجهاز)', batt,
        detail: adapterVoltage == null ? '' : '$adapterVoltage V'));

    final completedAt = _clock().toUtc();
    final systems = classifySystems(
      ecuReachable: storedReadOk,
      allFaultStatesRead: statesRead == 3,
      dtcs: dtcs,
      ecus: ecus,
      readinessIncomplete: readinessIncomplete,
      failedMonitors: monitorTests.where((t) => !t.passed).length,
      enhancedAttempted: enhancedAttempted,
      legacy: false,
    );
    final failedCore = steps.any((step) =>
        (step.id == 'dtc_stored' || step.id == 'ecu_discovery') &&
        step.status == ScanStepStatus.failed);
    final anyFailed = steps.any((step) => step.status == ScanStepStatus.failed);
    return ComprehensiveScanResult(
      startedAt: startedAt,
      completedAt: completedAt,
      completeness: _cancelled || failedCore || anyFailed
          ? ScanCompleteness.partial
          : ScanCompleteness.complete,
      steps: steps,
      systems: systems,
      dtcs: dtcs,
      legacyFirmware: false,
      firmware: firmware.toJson(),
      protocol: protocol,
      vin: vin,
      ecus: ecus,
      supportedPids: supported,
      milOn: milOn,
      milDtcCount: milCount,
      readinessReported: readinessReported,
      readinessIncomplete: readinessIncomplete,
      readinessComplete: readinessComplete,
      freezeFrames: freezeFrames,
      monitorTests: monitorTests.map((t) => t.toJson()).toList(),
      odometer: odometer,
      distanceSinceClearKm: distanceSinceClear,
      minutesSinceClear: minutesSinceClear,
      warmUpsSinceClear: warmUps,
      distanceWithMilKm: distanceWithMil,
      liveSnapshot: snapshot,
      adapterVoltage: adapterVoltage,
      enhancedAttempted: enhancedAttempted,
      cancelled: _cancelled,
    );
  }

  Future<(List<FreezeFrameRecord>, _Reply)> _readFreezeFrames(
      String mode, bool headers) async {
    final freezeFrames = <FreezeFrameRecord>[];
    final ffReply = await _send('$mode 020200');
    if (!ffReply.ok) return (freezeFrames, ffReply);
    final triggers = <String, String?>{};
    final pidsByEcu = <String, Set<int>>{};
    for (final message
        in ObdFrameParser.parse(ffReply.response!, headers: headers)) {
      final d = message.data;
      if (d.length >= 5 && d[0] == 0x42 && d[1] == 0x02) {
        triggers[message.ecuId] =
            d[3] == 0 && d[4] == 0 ? null : DtcCodec.decode(d[3], d[4]);
      }
    }
    for (final entry in triggers.entries) {
      if (entry.value == null || _cancelled) continue;
      final ffPids = await _freezeFramePids(mode, headers, entry.key);
      pidsByEcu[entry.key] = ffPids;
      freezeFrames.add(FreezeFrameRecord(
        frame: 0,
        ecuId: entry.key,
        triggerDtc: entry.value,
        values:
            await _readFreezeValues(mode, headers, entry.key, ffPids, frame: 0),
      ));
    }
    // بعض السيارات تحفظ إطاراً لكل كود. يتوقف عند أول رقم لا ترد عليه.
    for (var frame = 1;
        freezeFrames.isNotEmpty && frame < _maxFreezeFrames && !_cancelled;
        frame++) {
      final reply = await _send('$mode 0202${_hex(frame)}');
      if (!reply.ok) break;
      var found = false;
      for (final message
          in ObdFrameParser.parse(reply.response!, headers: headers)) {
        final d = message.data;
        final pids = pidsByEcu[message.ecuId];
        // رد برقم إطار آخر ليس الإطار المطلوب.
        if (pids == null ||
            d.length < 5 ||
            d[0] != 0x42 ||
            d[1] != 0x02 ||
            d[2] != frame ||
            (d[3] == 0 && d[4] == 0)) {
          continue;
        }
        final record = FreezeFrameRecord(
          frame: frame,
          ecuId: message.ecuId,
          triggerDtc: DtcCodec.decode(d[3], d[4]),
          values: await _readFreezeValues(mode, headers, message.ecuId, pids,
              frame: frame),
        );
        // وحدة تتجاهل رقم الإطار تعيد الإطار نفسه: ليس إطاراً جديداً.
        if (freezeFrames.any((old) => _sameFreezeData(old, record))) continue;
        found = true;
        freezeFrames.add(record);
      }
      if (!found) break;
    }
    return (freezeFrames, ffReply);
  }

  static bool _sameFreezeData(FreezeFrameRecord a, FreezeFrameRecord b) =>
      a.ecuId == b.ecuId &&
      a.triggerDtc == b.triggerDtc &&
      a.values.length == b.values.length &&
      [
        for (var i = 0; i < a.values.length; i++)
          a.values[i].pid == b.values[i].pid &&
              a.values[i].value == b.values[i].value,
      ].every((same) => same);

  Future<List<FreezeFrameValue>> _readFreezeValues(
      String mode, bool headers, String ecuId, Set<int> pids,
      {required int frame}) async {
    final values = <FreezeFrameValue>[];
    for (final pid
        in priorityPids.where(pids.contains).take(_maxFreezeFramePids)) {
      if (_cancelled) break;
      final reply = await _send('$mode 02${_hex(pid)}${_hex(frame)}');
      if (!reply.ok) continue;
      final value =
          _decodeFreezeValue(reply.response!, pid, headers, ecuId, frame);
      if (value != null) values.add(value);
    }
    return values;
  }

  static const String _calibrationLabel = 'نسخة برنامج وحدات التحكم';

  /// CAL-ID وCVN لكل وحدة. معلومة إضافية: تعذرها لا يجعل الفحص جزئياً.
  Future<(List<DiscoveredEcu>, ScanStepResult)> _readCalibration(
      List<DiscoveredEcu> ecus) async {
    final idReply = await _send('OBDH 0904');
    final ids = <String, List<String>>{};
    if (idReply.ok) {
      for (final message
          in ObdFrameParser.parse(idReply.response!, headers: true)) {
        final found = EcuCalibration.decodeIds(message);
        if (found.isNotEmpty) ids[message.ecuId] = found;
      }
    }
    final cvns = <String, List<String>>{};
    // بعض الوحدات تحسب CVN عند الطلب وترد أولاً «انتظر» (7F 09 78).
    for (var attempt = 0; attempt < 2 && ids.isNotEmpty; attempt++) {
      if (_cancelled) break;
      final reply = await _send('OBDH 0906');
      if (!reply.ok) break;
      var waiting = false;
      for (final message
          in ObdFrameParser.parse(reply.response!, headers: true)) {
        final d = message.data;
        if (d.length >= 3 && d[0] == 0x7F && d[1] == 0x09 && d[2] == 0x78) {
          waiting = true;
        }
        final found = EcuCalibration.decodeCvns(message);
        if (found.isNotEmpty) cvns[message.ecuId] = found;
      }
      if (cvns.isNotEmpty || !waiting) break;
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    return (
      [
        for (final ecu in ecus)
          ecu.copyWith(calibrationIds: ids[ecu.id], cvns: cvns[ecu.id]),
      ],
      _step(
        'calibration',
        _calibrationLabel,
        idReply,
        status: ids.isNotEmpty
            ? ScanStepStatus.ok
            : idReply.ok
                ? ScanStepStatus.empty
                : idReply.kind == ObdErrorKind.unsupportedPid ||
                        idReply.kind == ObdErrorKind.unsupportedCommand
                    ? ScanStepStatus.unsupported
                    : ScanStepStatus.skipped,
        detail: [
          for (final entry in ids.entries)
            '${entry.key}: ${entry.value.join('، ')}'
                '${cvns[entry.key] == null ? '' : ' (CVN ${cvns[entry.key]!.join('، ')})'}',
        ].join(' • '),
      ),
    );
  }

  /// قراءة إطارات التجميد فقط (فيرموير v2). يرمي عند الفيرموير v1.
  Future<List<FreezeFrameRecord>> readFreezeFrames() async {
    final firmware = ble.firmwareInfo;
    if (firmware == null || !firmware.supportsObdPassthrough) {
      throw const ObdProtocolException(
        'إطار التجميد الحقيقي (Mode 02) يتطلب فيرموير v2 على الجهاز.',
        kind: ObdErrorKind.firmwareCompatibility,
      );
    }
    _cancelled = false;
    final headers = firmware.supportsHeaders;
    final (frames, reply) =
        await _readFreezeFrames(headers ? 'OBDH' : 'OBD', headers);
    if (!reply.ok) {
      throw ObdProtocolException(
        reply.kind?.userMessage ?? reply.error ?? 'تعذرت قراءة إطار التجميد.',
        kind: reply.kind ?? ObdErrorKind.deviceCommunication,
      );
    }
    return frames;
  }

  /// طلب وضع أكواد واحد مع الحكم على رده. الانشغال والرد الناقص عابران في
  /// الغالب، فتُعاد المحاولة مرة واحدة.
  Future<
      ({
        _Reply reply,
        List<EcuPayload> messages,
        DtcReadOutcome outcome,
      })> _readDtcMode(
    String mode, {
    required bool headers,
    CommandPriority priority = CommandPriority.normal,
  }) async {
    for (var attempt = 0;; attempt++) {
      final reply = await _send('${headers ? 'OBDH' : 'OBD'} $mode',
          timeout: _dtcTimeout, priority: priority);
      if (!reply.ok) {
        return (
          reply: reply,
          messages: const <EcuPayload>[],
          outcome: reply.kind == ObdErrorKind.unsupportedPid ||
                  reply.kind == ObdErrorKind.unsupportedCommand
              ? DtcReadOutcome.unsupported
              : DtcReadOutcome.noAnswer,
        );
      }
      final (:messages, :complete) =
          ObdFrameParser.parseReply(reply.response!, headers: headers);
      final outcome = DtcCodec.outcome(messages,
          mode: int.parse(mode, radix: 16), complete: complete);
      final transient = outcome == DtcReadOutcome.busy ||
          outcome == DtcReadOutcome.incomplete;
      if (!transient || attempt > 0 || _cancelled) {
        return (reply: reply, messages: messages, outcome: outcome);
      }
      await Future<void>.delayed(const Duration(milliseconds: 600));
    }
  }

  static List<ScannedDtc> _scannedDtcs(
          List<EcuPayload> messages, String mode, DtcState state) =>
      <ScannedDtc>[
        for (final message in messages)
          for (final code in DtcCodec.decodeServicePayload(message))
            ScannedDtc(
              code: code,
              state: state,
              sourceMode: mode,
              ecuId: message.ecuId,
            ),
      ];

  static String _unreadReason(DtcReadOutcome outcome) => switch (outcome) {
        DtcReadOutcome.busy =>
          'وحدة تحكم مشغولة ولم ترسل أكوادها. أعد الفحص بعد قليل.',
        DtcReadOutcome.refused =>
          'رفضت وحدة تحكم إرسال أكوادها. شغّل مفتاح السيارة ثم أعد الفحص.',
        DtcReadOutcome.incomplete =>
          'وصل رد ناقص من المركبة على طلب الأكواد. أعد الفحص.',
        DtcReadOutcome.unsupported => 'المركبة لا تدعم قراءة هذه الأكواد.',
        DtcReadOutcome.read ||
        DtcReadOutcome.noAnswer =>
          'رد غير قابل للفك على طلب الأكواد.',
      };

  /// قراءة سريعة للأكواد المخزّنة/المعلّقة/الدائمة مع نسبتها إلى ECU
  /// (فيرموير v2). [ok] = قُرئت الأكواد المخزّنة، أو وصل بعضها على الأقل؛
  /// وفي الحالة الثانية تكون «مخزّن» ضمن `unread`.
  ///
  /// [priority] أولوية الطلبات في طابور BLE — الفحص التلقائي الدوري يستخدم
  /// [CommandPriority.low] حتى تتقدم عليه أوامر المستخدم.
  ///
  /// `unread` حالات لم يكتمل رد المركبة عن وضعها (مهلة، رفض، انشغال، نقص).
  /// «NO DATA» رد:
  /// لا أكواد من هذا النوع.
  Future<
          ({
            List<ScannedDtc> dtcs,
            String raw,
            bool ok,
            String? error,
            Set<DtcState> unread
          })>
      readDtcsQuick({CommandPriority priority = CommandPriority.normal}) async {
    final firmware = ble.firmwareInfo;
    if (firmware == null || !firmware.supportsObdPassthrough) {
      return (
        dtcs: const <ScannedDtc>[],
        raw: '',
        ok: false,
        error: ObdErrorKind.firmwareCompatibility.userMessage,
        unread: const <DtcState>{},
      );
    }
    _cancelled = false;
    var headers = firmware.supportsHeaders;
    final dtcs = <ScannedDtc>[];
    final raw = <String>[];
    final unread = <DtcState>{};
    var storedOk = false;
    String? error;
    for (final spec in const <(String, DtcState)>[
      ('03', DtcState.stored),
      ('07', DtcState.pending),
      ('0A', DtcState.permanent),
    ]) {
      var (:reply, :messages, :outcome) =
          await _readDtcMode(spec.$1, headers: headers, priority: priority);
      if (headers && reply.ok && messages.isEmpty) {
        headers = false;
        (:reply, :messages, :outcome) =
            await _readDtcMode(spec.$1, headers: false, priority: priority);
      }
      raw.add(
          '${reply.command}: ${reply.response ?? reply.error ?? ''}'.trim());
      final found = _scannedDtcs(messages, spec.$1, spec.$2);
      dtcs.addAll(found);
      if (outcome != DtcReadOutcome.read &&
          (spec.$1 == '03' || outcome != DtcReadOutcome.unsupported)) {
        unread.add(spec.$2);
      }
      if (spec.$1 == '03') {
        // كود وصل من وحدة لا يضيع لأن وحدة أخرى لم تُكمل.
        storedOk = outcome == DtcReadOutcome.read || found.isNotEmpty;
        if (!storedOk) {
          error = reply.ok
              ? _unreadReason(outcome)
              : (reply.kind?.userMessage ?? reply.error);
        }
      }
      if (spec.$1 == '03' && !storedOk) break;
    }
    return (
      dtcs: dtcs,
      raw: raw.join('\n'),
      ok: storedOk,
      error: error,
      unread: unread
    );
  }

  // ==========================================================================
  // قراءات مفردة خارج الفحص الشامل (نموذج إضافة مركبة، تحديث العداد)
  // ==========================================================================

  /// طلب رقم الهيكل من ECU مباشرة (Mode 09 PID 02).
  ///
  /// أمر "VIN" في فيرموير telelogger يعيد نسخة يقرؤها الجهاز مرة واحدة عند
  /// الإقلاع فقط إن اتصل بالمركبة حينها؛ إن شُغّل المفتاح بعد إقلاع الجهاز
  /// يبقى "N/A". هذا الطلب لا يعتمد على تلك النسخة.
  Future<(String?, _Reply)> _readVinFromEcu() async {
    final reply = await _send('OBD 0902');
    String? vin;
    if (reply.ok) {
      try {
        final parsed = ObdParser.parseVin(reply.response!).trim();
        if (parsed.isNotEmpty) vin = parsed;
      } catch (_) {}
    }
    return (vin, reply);
  }

  /// رقم الهيكل من ECU مع سبب الفشل إن لم يُقرأ
  /// (فيرموير v2 فقط: يتطلب أمر OBD المباشر).
  Future<({String? vin, ObdErrorKind? error})> readVinFromEcu() async {
    final firmware = ble.firmwareInfo;
    if (firmware == null || !firmware.supportsObdPassthrough) {
      return (vin: null, error: ObdErrorKind.firmwareCompatibility);
    }
    final (vin, reply) = await _readVinFromEcu();
    if (vin != null) return (vin: vin, error: null);
    return (
      vin: null,
      error: reply.ok
          ? ObdErrorKind.invalidResponse
          : (reply.kind ?? ObdErrorKind.invalidResponse),
    );
  }

  /// عداد المسافة الفعلي كما يبلغ به ECU (Mode 01 PID A6، بالكيلومتر).
  ///
  /// لا بديل تقديري: PID 31 (المسافة منذ مسح الأكواد) ليس عداد المركبة
  /// ولا يُستخدم هنا. كثير من المركبات (خاصة الأقدم) لا تدعم PID A6؛
  /// عندها يُعاد [ObdErrorKind.unsupportedPid] ويُدخل العداد يدوياً.
  Future<({double? km, ObdErrorKind? error})> readOdometer() async {
    final firmware = ble.firmwareInfo;
    if (firmware == null || !firmware.supportsObdPassthrough) {
      return (km: null, error: ObdErrorKind.firmwareCompatibility);
    }
    final reply = await _send('OBD 01A6');
    if (!reply.ok) {
      return (km: null, error: reply.kind ?? ObdErrorKind.invalidResponse);
    }
    final value = decodeMultiPid(reply.response!)[0xA6];
    if (value == null) return (km: null, error: ObdErrorKind.invalidResponse);
    return (km: value.toDouble(), error: null);
  }

  /// ما يلزم للاستطلاع الحي: PIDs المدعومة فعلاً ونوع البروتوكول.
  Future<({Set<int> supportedPids, bool isCan})> probeLiveCapabilities() async {
    final firmware = ble.firmwareInfo;
    if (firmware == null || !firmware.supportsObdPassthrough) {
      return (supportedPids: const <int>{}, isCan: false);
    }
    final proto = await _send('PROTO?', timeout: const Duration(seconds: 6));
    var isCan = false;
    if (proto.ok) {
      isCan =
          sessionBusFromProtoFields(FirmwareInfo.parseFields(proto.response!))
              .isCan;
    }
    final perEcu = <String, Set<int>>{};
    for (var base = 0x00; base <= 0xC0; base += 0x20) {
      if (base > 0 && !perEcu.values.any((pids) => pids.contains(base))) break;
      final reply = await _send('OBD 01${_hex(base)}');
      if (!reply.ok) break;
      for (final message
          in ObdFrameParser.parse(reply.response!, headers: false)) {
        _mergeBitmap(perEcu, message, base);
      }
    }
    return (
      supportedPids: perEcu.values.expand((pids) => pids).toSet(),
      isCan: isCan,
    );
  }

  Future<Set<int>> _freezeFramePids(
      String mode, bool headers, String ecuId) async {
    final pids = <int>{};
    for (var base = 0x00; base <= 0x40; base += 0x20) {
      final reply = await _send('$mode 02${_hex(base)}00');
      if (!reply.ok) break;
      var next = false;
      for (final message
          in ObdFrameParser.parse(reply.response!, headers: headers)) {
        if (headers && message.ecuId != ecuId) continue;
        final d = message.data;
        if (d.length < 7 || d[0] != 0x42 || d[1] != base) continue;
        final listed =
            ObdParser.decodeSupportedPidBitmap(d.sublist(3, 7), base + 1);
        pids.addAll(listed);
        if (listed.contains(base + 0x20)) next = true;
      }
      if (!next) break;
    }
    return pids;
  }

  FreezeFrameValue? _decodeFreezeValue(
      String response, int pid, bool headers, String ecuId, int frame) {
    final definition = PidCatalog.of(pid);
    if (definition == null) return null;
    for (final message in ObdFrameParser.parse(response, headers: headers)) {
      if (headers && message.ecuId != ecuId) continue;
      final d = message.data;
      if (d.length < 4 || d[0] != 0x42 || d[1] != pid) continue;
      if (frame > 0 && d[2] != frame) continue;
      final value = definition.tryDecode(d.sublist(3));
      if (value == null) continue;
      return FreezeFrameValue(
        pid: pid,
        label: definition.label,
        value: value,
        unit: definition.unit,
        key: definition.key,
      );
    }
    return null;
  }

  /// قراءة مجموعة PIDs (Mode 01) بأقل عدد طلبات ممكن.
  ///
  /// على CAN تُجمَّع حتى 5 PIDs في طلب واحد (يسمح المعيار بـ 6؛ حد طول
  /// أمر BLE يسمح بـ 5) — تقليل الضغط على ناقل المركبة. إن لم يدعم الجسر
  /// الطلبات المجمّعة يُعاد للطلبات المفردة تلقائياً.
  Future<Map<String, num>> readLiveValues(
    List<int> pids, {
    required bool canProtocol,
    CommandPriority priority = CommandPriority.normal,
  }) async {
    final values = <String, num>{};
    final remaining = pids.where((pid) => PidCatalog.of(pid) != null).toList();
    if (remaining.isEmpty) return values;

    if (canProtocol && _multiPidSupported != false) {
      final batches = <List<int>>[];
      for (var i = 0; i < remaining.length; i += 5) {
        batches.add(remaining.sublist(i, (i + 5).clamp(0, remaining.length)));
      }
      final unresolved = <int>[];
      for (final batch in batches) {
        if (_cancelled) break;
        final reply =
            await _send('OBD 01${batch.map(_hex).join()}', priority: priority);
        final decoded =
            reply.ok ? decodeMultiPid(reply.response!) : <int, num>{};
        if (batch.length > 1 && _multiPidSupported == null) {
          _multiPidSupported = decoded.length >= (batch.length / 2).ceil();
        }
        for (final pid in batch) {
          final value = decoded[pid];
          if (value == null) {
            unresolved.add(pid);
          } else {
            values[PidCatalog.of(pid)!.seriesKey] = value;
          }
        }
        if (_multiPidSupported == false) {
          unresolved.addAll(
              batches.skip(batches.indexOf(batch) + 1).expand((b) => b));
          break;
        }
      }
      remaining
        ..clear()
        ..addAll(unresolved.toSet());
    }

    for (final pid in remaining) {
      if (_cancelled) break;
      final reply = await _send('OBD 01${_hex(pid)}', priority: priority);
      if (!reply.ok) continue;
      final decoded = decodeMultiPid(reply.response!);
      final value = decoded[pid];
      if (value != null) values[PidCatalog.of(pid)!.seriesKey] = value;
    }
    return values;
  }

  /// فك رد Mode 01 يحمل PID واحداً أو أكثر ("41 0C 1A F8 0D 32 ...").
  static Map<int, num> decodeMultiPid(String response) {
    final values = <int, num>{};
    for (final message in ObdFrameParser.parse(response, headers: false)) {
      final d = message.data;
      if (d.isEmpty || d[0] != 0x41) continue;
      var i = 1;
      while (i < d.length) {
        final pid = d[i];
        final definition = PidCatalog.of(pid);
        if (definition == null || i + 1 + definition.bytes > d.length) break;
        final value =
            definition.tryDecode(d.sublist(i + 1, i + 1 + definition.bytes));
        if (value != null) values.putIfAbsent(pid, () => value);
        i += 1 + definition.bytes;
      }
    }
    return values;
  }

  static void _mergeBitmap(
      Map<String, Set<int>> perEcu, EcuPayload message, int base) {
    final d = message.data;
    if (d.length < 6 || d[0] != 0x41 || d[1] != base) return;
    final listed =
        ObdParser.decodeSupportedPidBitmap(d.sublist(2, 6), base + 1);
    perEcu.putIfAbsent(message.ecuId, () => <int>{}).addAll(listed);
  }

  static List<DiscoveredEcu> _markMode(
      List<DiscoveredEcu> ecus, String ecuId, String mode) {
    return [
      for (final ecu in ecus)
        if (ecu.id == ecuId)
          ecu.copyWith(respondedModes: {...ecu.respondedModes, mode})
        else
          ecu,
    ];
  }

  static String _hex(int value) =>
      value.toRadixString(16).padLeft(2, '0').toUpperCase();

  ComprehensiveScanResult _abortedResult(
    DateTime startedAt,
    List<ScanStepResult> steps,
    FirmwareInfo firmware, {
    String? protocol,
  }) {
    return ComprehensiveScanResult(
      startedAt: startedAt,
      completedAt: _clock().toUtc(),
      completeness: ScanCompleteness.failed,
      steps: steps,
      systems: classifySystems(
        ecuReachable: false,
        dtcs: const <ScannedDtc>[],
        ecus: const <DiscoveredEcu>[],
        readinessIncomplete: const <String>[],
        failedMonitors: 0,
        enhancedAttempted: false,
        legacy: firmware.isLegacy,
        communicationFailed: true,
      ),
      dtcs: const <ScannedDtc>[],
      legacyFirmware: firmware.isLegacy,
      firmware: firmware.toJson(),
      protocol: protocol,
    );
  }

  // ==========================================================================
  // فيرموير v1 (مسار محدود)
  // ==========================================================================

  Future<ComprehensiveScanResult> _runLegacy({
    void Function(ScanProgress progress)? onProgress,
  }) async {
    final startedAt = _clock().toUtc();
    final steps = <ScanStepResult>[];
    const total = 5;
    var index = 0;
    void progress(String label) {
      index++;
      onProgress?.call(ScanProgress(step: index, total: total, label: label));
    }

    progress('قراءة رقم الهيكل (VIN)');
    final vinReply = await _send('VIN', timeout: const Duration(seconds: 8));
    final vin =
        vinReply.ok ? ObdParser.parsePlainVin(vinReply.response!) : null;
    steps.add(_step('vin', 'رقم الهيكل', vinReply,
        status: vin == null && vinReply.ok ? ScanStepStatus.empty : null,
        detail: vin ?? ''));

    progress('قراءة مصباح العطل');
    final milReply = await _send('0101');
    final mil =
        milReply.ok ? ObdParser.parseMilStatus(milReply.response!) : null;
    steps.add(_step('mil', 'مصباح العطل (بلا جاهزية في v1)', milReply));

    progress('قراءة الأكواد المخزّنة');
    var dtcReply = await _send('03', timeout: _dtcTimeout);
    if (!dtcReply.ok) dtcReply = await _send('DTCS?', timeout: _dtcTimeout);
    final codes =
        dtcReply.ok ? ObdParser.parseDtc(dtcReply.response!) : const <String>[];
    final dtcs = <ScannedDtc>[
      for (final code in codes)
        ScannedDtc(code: code, state: DtcState.stored, sourceMode: '03'),
    ];
    steps.add(_step(
        'dtc_stored', 'الأكواد المخزّنة (من ذاكرة الجهاز)', dtcReply,
        status: dtcReply.ok
            ? (codes.isEmpty ? ScanStepStatus.empty : ScanStepStatus.ok)
            : null,
        detail: dtcReply.ok
            ? 'قائمة من ذاكرة الجهاز (حتى 6 أكواد) وقد تسبق آخر قراءة حية.'
            : ''));
    for (final unsupported in const <(String, String)>[
      ('dtc_pending', 'الأكواد المعلّقة (Mode 07)'),
      ('dtc_permanent', 'الأكواد الدائمة (Mode 0A)'),
      ('freeze_frame', 'إطار التجميد (Mode 02)'),
      ('ecu_discovery', 'اكتشاف وحدات التحكم'),
      ('mode06', 'نتائج مراقبات Mode 06'),
    ]) {
      steps.add(ScanStepResult(
        id: unsupported.$1,
        label: unsupported.$2,
        status: ScanStepStatus.unsupported,
        detail: ObdErrorKind.firmwareCompatibility.userMessage,
      ));
    }

    progress('لقطة الحساسات');
    final snapshot = <String, num>{};
    for (final pid in const <int>[0x0C, 0x0D, 0x05, 0x04, 0x11]) {
      final reply =
          await _send('01${_hex(pid)}', timeout: const Duration(seconds: 6));
      if (!reply.ok) continue;
      try {
        snapshot[PidCatalog.of(pid)!.seriesKey] =
            ObdParser.parsePid(pid: pid, response: reply.response!).value;
      } catch (_) {}
    }
    steps.add(ScanStepResult(
      id: 'live_snapshot',
      label: 'لقطة الحساسات',
      status: snapshot.isEmpty ? ScanStepStatus.empty : ScanStepStatus.ok,
      detail: '${snapshot.length} قراءة (قيم مُطبّعة من الفيرموير v1)',
    ));

    progress('قراءة جهد البطارية من الجهاز');
    final batt = await _send('BATT', timeout: const Duration(seconds: 5));
    final adapterVoltage =
        batt.ok ? double.tryParse(batt.response!.trim()) : null;
    steps.add(_step('adapter_voltage', 'جهد البطارية (مقاس بالجهاز)', batt));

    final reachable = dtcReply.ok;
    return ComprehensiveScanResult(
      startedAt: startedAt,
      completedAt: _clock().toUtc(),
      completeness:
          reachable ? ScanCompleteness.partial : ScanCompleteness.failed,
      steps: steps,
      systems: classifySystems(
        ecuReachable: reachable,
        dtcs: dtcs,
        ecus: const <DiscoveredEcu>[],
        readinessIncomplete: const <String>[],
        failedMonitors: 0,
        enhancedAttempted: false,
        legacy: true,
      ),
      dtcs: dtcs,
      legacyFirmware: true,
      firmware: (ble.firmwareInfo ?? const FirmwareInfo.legacy()).toJson(),
      vin: vin,
      milOn: mil?.milOn,
      milDtcCount: mil?.dtcCount,
      liveSnapshot: snapshot,
      adapterVoltage: adapterVoltage,
    );
  }

  // ==========================================================================
  // تصنيف الأنظمة (§16.7) — لا يُعلن نظام سليماً إلا إن فُحص فعلاً.
  // ==========================================================================

  static VehicleSystemId systemForCode(String code) {
    final upper = code.toUpperCase();
    if (upper.length < 5) return VehicleSystemId.engine;
    final family = upper[0];
    final digits = upper.substring(1, 5);
    final n = int.tryParse(digits, radix: 16) ?? 0;
    switch (family) {
      case 'P':
        if ((n >= 0x0115 && n <= 0x0119) ||
            n == 0x0125 ||
            n == 0x0128 ||
            n == 0x0217 ||
            (n >= 0x0480 && n <= 0x0485) ||
            (n >= 0x2181 && n <= 0x2185)) {
          return VehicleSystemId.cooling;
        }
        if ((n >= 0x0560 && n <= 0x0563) ||
            (n >= 0x0620 && n <= 0x0625) ||
            (n >= 0x0A00 && n <= 0x0AFF)) {
          return n >= 0x0A00
              ? VehicleSystemId.hybrid
              : VehicleSystemId.electrical;
        }
        if (n >= 0x0700 && n <= 0x09FF) return VehicleSystemId.transmission;
        if (n >= 0x0300 && n <= 0x03FF) return VehicleSystemId.ignition;
        if ((n >= 0x0100 && n <= 0x02FF) || (n >= 0x0087 && n <= 0x0099)) {
          return VehicleSystemId.fuel;
        }
        if (n >= 0x0400 && n <= 0x04FF) return VehicleSystemId.emissions;
        return VehicleSystemId.engine;
      case 'C':
        if (n >= 0x0750 && n <= 0x077F) return VehicleSystemId.tpms;
        if (n >= 0x0450 && n <= 0x047F) return VehicleSystemId.steering;
        return VehicleSystemId.abs;
      case 'B':
        if (n <= 0x00FF) return VehicleSystemId.srs;
        return VehicleSystemId.body;
      case 'U':
        return VehicleSystemId.network;
    }
    return VehicleSystemId.engine;
  }

  /// الأنظمة التي تغطيها ذاكرة أكواد OBD-II العامة (وحدات الانبعاثات).
  static const Set<VehicleSystemId> obdCovered = <VehicleSystemId>{
    VehicleSystemId.engine,
    VehicleSystemId.fuel,
    VehicleSystemId.ignition,
    VehicleSystemId.emissions,
    VehicleSystemId.cooling,
    VehicleSystemId.electrical,
  };

  static List<SystemScanStatus> classifySystems({
    required bool ecuReachable,
    required List<ScannedDtc> dtcs,
    required List<DiscoveredEcu> ecus,
    required List<String> readinessIncomplete,
    required int failedMonitors,
    required bool enhancedAttempted,
    required bool legacy,
    bool communicationFailed = false,
    bool allFaultStatesRead = true,
  }) {
    final bySystem = <VehicleSystemId, List<ScannedDtc>>{};
    for (final dtc in dtcs) {
      bySystem.putIfAbsent(systemForCode(dtc.code), () => []).add(dtc);
    }
    final hasTcm = ecus.any((ecu) =>
        ecu.id.toUpperCase() == '7E9' ||
        (ecu.name ?? '').toUpperCase().contains('TCM') ||
        (ecu.name ?? '').toUpperCase().contains('TRANS'));
    final udsEcus = ecus.where((ecu) => ecu.udsResult != null).length;

    SystemScanStatus fromCodes(
        VehicleSystemId system, List<ScannedDtc> found, String reasonIfClean,
        {bool covered = true}) {
      final confirmed = found.where((item) =>
          item.state == DtcState.stored ||
          item.state == DtcState.confirmed ||
          item.state == DtcState.permanent);
      final codes = found.map((item) => item.code).toSet().toList();
      if (confirmed.isNotEmpty) {
        return SystemScanStatus(
          system: system,
          state: SystemScanState.faultDetected,
          codes: codes,
          reason: 'أكواد أبلغت بها وحدة التحكم.',
        );
      }
      if (found.isNotEmpty) {
        return SystemScanStatus(
          system: system,
          state: SystemScanState.inspectionRequired,
          codes: codes,
          reason: 'أكواد معلّقة/تاريخية فقط — لم تتأكد بعد.',
        );
      }
      if (!covered) {
        return SystemScanStatus(
          system: system,
          state: SystemScanState.unsupported,
          reason: reasonIfClean,
        );
      }
      if (!allFaultStatesRead) {
        return SystemScanStatus(
          system: system,
          state: SystemScanState.notScanned,
          reason: 'لم تكتمل قراءة الأكواد المعلّقة أو الدائمة. أعد الفحص.',
        );
      }
      return SystemScanStatus(
        system: system,
        state: SystemScanState.noFaults,
        reason: reasonIfClean,
      );
    }

    final results = <SystemScanStatus>[];
    for (final system in VehicleSystemId.values) {
      final found = bySystem[system] ?? const <ScannedDtc>[];
      if (communicationFailed || (!ecuReachable && found.isEmpty)) {
        results.add(SystemScanStatus(
          system: system,
          state: obdCovered.contains(system) ||
                  system == VehicleSystemId.transmission
              ? SystemScanState.communicationFailed
              : SystemScanState.notScanned,
          reason: communicationFailed
              ? 'تعذر التواصل مع المركبة أثناء الفحص.'
              : 'لم تكتمل قراءة الأكواد من وحدة التحكم.',
        ));
        continue;
      }
      if (obdCovered.contains(system)) {
        var status = fromCodes(system, found,
            'فُحص عبر OBD-II العام: لا أكواد مخزّنة/معلّقة/دائمة.');
        if (status.state == SystemScanState.noFaults &&
            system == VehicleSystemId.emissions &&
            (readinessIncomplete.isNotEmpty || failedMonitors > 0)) {
          status = SystemScanStatus(
            system: system,
            state: SystemScanState.inspectionRequired,
            reason: [
              if (readinessIncomplete.isNotEmpty)
                'مراقبات غير مكتملة: ${readinessIncomplete.join('، ')}',
              if (failedMonitors > 0)
                '$failedMonitors اختبار Mode 06 خارج الحدود',
            ].join(' • '),
          );
        }
        if (legacy && status.state == SystemScanState.noFaults) {
          status = SystemScanStatus(
            system: system,
            state: SystemScanState.inspectionRequired,
            reason: 'فيرموير v1: قائمة أكواد محدودة من ذاكرة الجهاز بلا '
                'أكواد معلّقة/دائمة — لا يمكن تأكيد السلامة.',
          );
        }
        results.add(status);
      } else if (system == VehicleSystemId.transmission) {
        results.add(fromCodes(
          system,
          found,
          hasTcm
              ? 'استجابت وحدة ناقل حركة عبر OBD-II بلا أكواد.'
              : 'لم تستجب وحدة ناقل حركة مستقلة؛ أكواد P07xx–P09xx تظهر فقط '
                  'إن أبلغت بها وحدة المحرك.',
          covered: hasTcm,
        ));
      } else {
        // ABS/SRS/ESC/EPS/TPMS/BCM/الشبكة/الهجين: خارج نطاق OBD-II العام.
        results.add(fromCodes(
          system,
          found,
          enhancedAttempted && udsEcus > 0
              ? 'غير متاح: الوحدات المكتشفة عبر عناوين OBD القياسية فقط، '
                  'ووحدة هذا النظام لم تُكتشف.'
              : 'غير متاح عبر OBD-II العام بهذا الجهاز؛ يتطلب عناوين/بيانات '
                  'خاصة بالشركة المصنّعة.',
          covered: false,
        ));
      }
    }
    return results;
  }
}
