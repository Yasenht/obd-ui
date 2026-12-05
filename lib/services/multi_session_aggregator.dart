/// تجميع عدة جلسات فحص لمركبة واحدة في حمولة طلب التحليل متعدد الجلسات
/// (`POST health/vehicles/{v}/analysis/multi-session`).
///
/// دالة نقية: لا شبكة ولا تخزين ولا ساعة. تنقل الحقائق المسجّلة فقط
/// (أكواد ECU، حالاتها، إطارات التجميد، حالة الأنظمة، لقطات الحساسات،
/// الصيانة، دورة حياة الأكواد) — الاستنتاج من مسؤولية الخادم. لا تُرسل
/// الردود الخام ولا VIN على مستوى الجلسة (VIN في [vehicle] فقط إن مُرِّر).
library;

import '../models/vehicle_health.dart';

/// اسم مخطط الحمولة (يتغير عند أي تغيير كاسر).
const String kMultiSessionPayloadSchema = 'multi_session_analysis_request.v1';

/// الحد الأقصى للجلسات في طلب واحد.
const int kMultiSessionMaxSessions = 20;

/// الحد الأدنى للجلسات الناجحة (غير الفاشلة) في طلب واحد.
const int kMultiSessionMinSessions = 2;

/// يبني حمولة التحليل متعدد الجلسات.
///
/// يرمي [ArgumentError] برسالة عربية إن: غاب [requestId]، أو قلّت الجلسات
/// الناجحة عن 2، أو زادت الجلسات عن 20، أو تكرر معرّف جلسة، أو اختلفت
/// هوية المركبة بين الجلسات (أو عن `vehicle['vehicleId']` إن وُجد).
Map<String, dynamic> buildMultiSessionPayload({
  required String requestId,
  required Map<String, dynamic> vehicle,
  required List<DiagnosticScanSession> sessions,
  List<DtcRecord> dtcHistory = const <DtcRecord>[],
  List<MaintenanceRecord> maintenance = const <MaintenanceRecord>[],
  String language = 'ar',
}) {
  final id = requestId.trim();
  if (id.isEmpty) {
    throw ArgumentError.value(
        requestId, 'requestId', 'معرّف الطلب مطلوب للتحليل متعدد الجلسات.');
  }
  if (sessions.length > kMultiSessionMaxSessions) {
    throw ArgumentError.value(sessions.length, 'sessions',
        'الحد الأقصى $kMultiSessionMaxSessions جلسة فحص في طلب تحليل واحد.');
  }
  final usable = sessions.where((s) => s.status != ScanStatus.failed).length;
  if (usable < kMultiSessionMinSessions) {
    throw ArgumentError.value(usable, 'sessions',
        'يلزم اختيار جلستي فحص ناجحتين على الأقل للتحليل متعدد الجلسات.');
  }
  final vehicleId = sessions.first.vehicleId.trim();
  if (vehicleId.isEmpty ||
      sessions.any((s) => s.vehicleId.trim() != vehicleId)) {
    throw ArgumentError.value(vehicleId, 'sessions',
        'كل الجلسات المختارة يجب أن تخص المركبة نفسها.');
  }
  final declared = vehicle['vehicleId'];
  if (declared != null && '$declared'.trim() != vehicleId) {
    throw ArgumentError.value(declared, 'vehicle',
        'بيانات المركبة لا تطابق هوية الجلسات المختارة.');
  }
  final ids = <String>{};
  for (final session in sessions) {
    if (session.id.trim().isEmpty || !ids.add(session.id)) {
      throw ArgumentError.value(session.id, 'sessions',
          'معرّف جلسة فارغ أو مكرر في الجلسات المختارة.');
    }
  }

  final ordered = List<DiagnosticScanSession>.of(sessions)
    ..sort((a, b) {
      final byTime = a.startedAt.compareTo(b.startedAt);
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });
  final observations = ordered.map(_SessionCodes.of).toList(growable: false);

  final firstAt = ordered.first.startedAt.toUtc();
  final lastSession = ordered.last;
  final lastAt = (lastSession.completedAt ?? lastSession.startedAt).toUtc();

  final maintenanceInWindow = maintenance
      .where((record) =>
          record.vehicleId.trim() == vehicleId &&
          !record.performedAt.toUtc().isBefore(firstAt) &&
          !record.performedAt.toUtc().isAfter(lastAt))
      .toList(growable: false)
    ..sort((a, b) => a.performedAt.compareTo(b.performedAt));

  final timeline = _timeline(ordered, observations, maintenanceInWindow);
  final timelineCodes = <String>{
    for (final entry in timeline) entry['code'] as String,
  };

  final odometers = <double>[
    for (final session in ordered)
      if (_odometer(session).km case final double km) km,
  ];

  return <String, dynamic>{
    'schema': kMultiSessionPayloadSchema,
    'requestId': id,
    'vehicleId': vehicleId,
    'language': language,
    'vehicle': Map<String, dynamic>.from(vehicle),
    'selection': <String, dynamic>{
      'sessionCount': ordered.length,
      'usableSessionCount': usable,
      'sessionIds': ordered.map((s) => s.id).toList(),
      'firstSessionAt': firstAt.toIso8601String(),
      'lastSessionAt': lastAt.toIso8601String(),
      'spanDays':
          double.parse((lastAt.difference(firstAt).inMinutes / 1440)
              .toStringAsFixed(2)),
      'odometerSpanKm': odometers.length < 2
          ? null
          : odometers.reduce((a, b) => a > b ? a : b) -
              odometers.reduce((a, b) => a < b ? a : b),
    },
    'sessions': <Map<String, dynamic>>[
      for (var i = 0; i < ordered.length; i++)
        _sessionPayload(ordered[i], observations[i]),
    ],
    'timeline': timeline,
    'maintenance': maintenanceInWindow.map(_maintenancePayload).toList(),
    'dtcLifecycle': <Map<String, dynamic>>[
      for (final record in dtcHistory)
        if (timelineCodes.contains(record.code.trim().toUpperCase()))
          _lifecyclePayload(record),
    ]..sort((a, b) => (a['code'] as String).compareTo(b['code'] as String)),
  };
}

// ------------------------------------------------------------------
// الجلسة الواحدة
// ------------------------------------------------------------------

/// أكواد جلسة واحدة مع حالاتها ووحدات التحكم المُبلِّغة.
class _SessionCodes {
  _SessionCodes(this.observed);

  /// هل قُرئت الأكواد في هذه الجلسة أصلاً؟ (غياب الكود في جلسة لم تقرأ
  /// الأكواد ليس دليلاً على زواله.)
  final bool observed;
  final Map<String, Set<String>> states = <String, Set<String>>{};
  final Map<String, Set<String>> ecus = <String, Set<String>>{};

  void add(String rawCode, String state, [String ecu = '']) {
    final code = rawCode.trim().toUpperCase();
    if (code.isEmpty) return;
    states.putIfAbsent(code, () => <String>{}).add(state);
    if (ecu.trim().isNotEmpty) {
      ecus.putIfAbsent(code, () => <String>{}).add(ecu.trim());
    }
  }

  static _SessionCodes of(DiagnosticScanSession session) {
    final result = _SessionCodes(session.status != ScanStatus.failed &&
        session.mode != ScanMode.liveSnapshot);
    for (final code in session.dtcCodes) {
      result.add(code, DtcState.stored.name);
    }
    for (final code in session.pendingCodes) {
      result.add(code, DtcState.pending.name);
    }
    for (final code in session.permanentCodes) {
      result.add(code, DtcState.permanent.name);
    }
    final dtcs = session.details?['dtcs'];
    if (dtcs is List) {
      for (final item in dtcs) {
        if (item is! Map || item['code'] == null) continue;
        result.add('${item['code']}', '${item['state'] ?? 'unknown'}',
            '${item['ecuId'] ?? ''}');
      }
    }
    return result;
  }
}

Map<String, dynamic> _sessionPayload(
    DiagnosticScanSession session, _SessionCodes codes) {
  final details = session.details ?? const <String, dynamic>{};
  final odometer = _odometer(session);
  final sinceClear = <String, dynamic>{
    if (details['distanceSinceClearKm'] is num)
      'distanceKm': details['distanceSinceClearKm'],
    if (details['minutesSinceClear'] is num)
      'minutes': details['minutesSinceClear'],
    if (details['warmUpsSinceClear'] is num)
      'warmUps': details['warmUpsSinceClear'],
    if (details['distanceWithMilKm'] is num)
      'distanceWithMilKm': details['distanceWithMilKm'],
  };
  final firmware = details['firmware'];
  final analysis = _analysisSummary(session.dtcAnalysis);

  return <String, dynamic>{
    'id': session.id,
    'startedAt': session.startedAt.toUtc().toIso8601String(),
    'completedAt': session.completedAt?.toUtc().toIso8601String(),
    'mode': session.mode.name,
    'status': session.status.name,
    if (details['completeness'] != null)
      'completeness': '${details['completeness']}',
    'codesObserved': codes.observed,
    'odometerKm': odometer.km,
    'odometerSource': odometer.source,
    'firmwareVersion': session.firmwareVersion,
    if (firmware is Map && firmware.isNotEmpty)
      'firmware': Map<String, dynamic>.from(firmware),
    if (details['legacyFirmware'] is bool)
      'legacyFirmware': details['legacyFirmware'],
    'protocol': session.protocol.isNotEmpty
        ? session.protocol
        : _text(details['protocol']),
    'milOn': session.milOn ?? (details['milOn'] is bool ? details['milOn'] : null),
    'dtcCount': session.dtcCount ??
        (details['milDtcCount'] is num
            ? (details['milDtcCount'] as num).toInt()
            : null),
    'dtcCodes': _normalizedCodes(session.dtcCodes),
    'pendingCodes': _normalizedCodes(session.pendingCodes),
    'permanentCodes': _normalizedCodes(session.permanentCodes),
    'freezeFrameCodes': _normalizedCodes(session.freezeFrameCodes),
    if (details['dtcs'] is List) 'ecuDtcs': _mapList(details['dtcs']),
    if (details['freezeFrames'] is List)
      'freezeFrames': _mapList(details['freezeFrames']),
    if (details['systems'] is List) 'systems': _mapList(details['systems']),
    if (details['ecus'] is List) 'ecus': _mapList(details['ecus']),
    if (details['monitorTests'] is List)
      'monitorTests': _mapList(details['monitorTests']),
    'readinessIncomplete': session.readinessIncomplete.isNotEmpty
        ? session.readinessIncomplete
        : _strings(details['readinessIncomplete']),
    if (details['readinessComplete'] is List)
      'readinessComplete': _strings(details['readinessComplete']),
    if (details['readinessReported'] is bool)
      'readinessReported': details['readinessReported'],
    if (sinceClear.isNotEmpty) 'sinceClear': sinceClear,
    if (details['liveSnapshot'] is Map)
      'liveSnapshot': <String, num>{
        for (final entry in (details['liveSnapshot'] as Map).entries)
          if (entry.value is num) '${entry.key}': entry.value as num,
      },
    if (details['adapterVoltage'] is num)
      'adapterVoltage': details['adapterVoltage'],
    'dataCoverage': session.dataCoverage,
    'unavailable': session.unavailable.map((item) => item.toJson()).toList(),
    if (session.userNotes.trim().isNotEmpty) 'userNotes': session.userNotes,
    if (analysis.isNotEmpty) 'dtcAnalysisSummary': analysis,
  };
}

class _Odometer {
  const _Odometer(this.km, this.source);
  final double? km;
  final String? source;
}

_Odometer _odometer(DiagnosticScanSession session) {
  final km = session.odometerKm;
  if (km != null && km.isFinite && km >= 0) {
    return _Odometer(km, session.odometerSource);
  }
  final raw = session.details?['odometer'];
  if (raw is Map && raw['km'] is num && (raw['km'] as num) >= 0) {
    return _Odometer((raw['km'] as num).toDouble(), raw['source']?.toString());
  }
  return const _Odometer(null, null);
}

/// عنوان وخطورة كل كود من لقطة تحليل DTC المخزنة (بلا النص الكامل).
List<Map<String, dynamic>> _analysisSummary(Map<String, dynamic>? analysis) {
  final faults = analysis?['faults'];
  if (faults is! List) return const <Map<String, dynamic>>[];
  final seen = <String>{};
  return <Map<String, dynamic>>[
    for (final fault in faults)
      if (fault is Map &&
          fault['success'] != false &&
          fault['code'] != null &&
          seen.add('${fault['code']}'.trim().toUpperCase()))
        <String, dynamic>{
          'code': '${fault['code']}'.trim().toUpperCase(),
          'title': _text(fault['title']),
          'severity': _text(fault['severity']),
        },
  ];
}

// ------------------------------------------------------------------
// الخط الزمني عبر الجلسات
// ------------------------------------------------------------------

List<Map<String, dynamic>> _timeline(
  List<DiagnosticScanSession> sessions,
  List<_SessionCodes> observations,
  List<MaintenanceRecord> maintenance,
) {
  final allCodes = <String>{
    for (final item in observations) ...item.states.keys,
  };
  final observedCount = observations.where((o) => o.observed).length;
  final latestObservedIndex =
      observations.lastIndexWhere((item) => item.observed);

  final summaries = <String, Map<String, dynamic>>{};
  for (final session in sessions) {
    for (final item in _analysisSummary(session.dtcAnalysis)) {
      summaries[item['code'] as String] = item; // الأحدث يغلب.
    }
  }

  final entries = <Map<String, dynamic>>[];
  for (final code in allCodes) {
    int? firstIndex;
    int? lastIndex;
    var present = 0;
    var reappearances = 0;
    bool? previouslyPresent;
    final states = <String>{};
    final ecus = <String>{};
    final presence = <Map<String, dynamic>>[];

    for (var i = 0; i < sessions.length; i++) {
      final obs = observations[i];
      final sessionStates = obs.states[code];
      final isPresent = sessionStates != null;
      if (isPresent) {
        firstIndex ??= i;
        lastIndex = i;
        present++;
        states.addAll(sessionStates);
        ecus.addAll(obs.ecus[code] ?? const <String>{});
        if (previouslyPresent == false) reappearances++;
      }
      if (obs.observed) {
        previouslyPresent = isPresent;
        presence.add(<String, dynamic>{
          'sessionId': sessions[i].id,
          'present': isPresent,
          if (isPresent) 'states': sessionStates.toList()..sort(),
        });
      }
    }
    if (firstIndex == null || lastIndex == null) continue;

    final firstSession = sessions[firstIndex];
    final lastSession = sessions[lastIndex];
    final summary = summaries[code];
    entries.add(<String, dynamic>{
      'code': code,
      'firstSeenAt': firstSession.startedAt.toUtc().toIso8601String(),
      'firstSeenSessionId': firstSession.id,
      'lastSeenAt': lastSession.startedAt.toUtc().toIso8601String(),
      'lastSeenSessionId': lastSession.id,
      'sessionsPresent': present,
      'sessionsObserved': observedCount,
      'presentInLatestObservedSession': latestObservedIndex >= 0 &&
          observations[latestObservedIndex].states.containsKey(code),
      'reappearancesWithinSelection': reappearances,
      'states': states.toList()..sort(),
      if (ecus.isNotEmpty) 'ecus': ecus.toList()..sort(),
      if (summary != null && summary['title'] != null)
        'title': summary['title'],
      if (summary != null && summary['severity'] != null)
        'severity': summary['severity'],
      'observedBeforeAndAfterMaintenanceIds': _beforeAndAfter(
          code, sessions, observations, maintenance),
      'presence': presence,
    });
  }
  entries.sort((a, b) {
    final byTime =
        (a['firstSeenAt'] as String).compareTo(b['firstSeenAt'] as String);
    return byTime != 0
        ? byTime
        : (a['code'] as String).compareTo(b['code'] as String);
  });
  return entries;
}

/// صيانات (ضمن النافذة) سبقها الكود — في `dtcCodesBefore` أو في جلسة قبلها —
/// ثم شوهد في جلسة بعدها. حقيقة مسجّلة، لا حكم بفشل الإصلاح.
List<String> _beforeAndAfter(
  String code,
  List<DiagnosticScanSession> sessions,
  List<_SessionCodes> observations,
  List<MaintenanceRecord> maintenance,
) {
  final result = <String>[];
  for (final record in maintenance) {
    final at = record.performedAt.toUtc();
    var before = record.dtcCodesBefore
        .any((item) => item.trim().toUpperCase() == code);
    var after = false;
    for (var i = 0; i < sessions.length; i++) {
      if (!observations[i].states.containsKey(code)) continue;
      final sessionAt = sessions[i].startedAt.toUtc();
      if (sessionAt.isBefore(at)) {
        before = true;
      } else if (sessionAt.isAfter(at)) {
        after = true;
      }
    }
    if (before && after) result.add(record.id);
  }
  return result;
}

// ------------------------------------------------------------------
// الصيانة ودورة حياة الأكواد
// ------------------------------------------------------------------

Map<String, dynamic> _maintenancePayload(MaintenanceRecord record) {
  final verification = record.verification;
  return <String, dynamic>{
    'id': record.id,
    'type': record.type.name,
    'title': record.title,
    if (record.description.trim().isNotEmpty) 'description': record.description,
    'performedAt': record.performedAt.toUtc().toIso8601String(),
    'odometerKm': record.odometerKm,
    'partsReplaced': record.partsReplaced,
    'dtcCodesBefore': _normalizedCodes(record.dtcCodesBefore),
    'scanIdBefore': record.scanIdBefore,
    'verification': verification == null
        ? null
        : <String, dynamic>{
            'verifiedAt': verification.verifiedAt.toUtc().toIso8601String(),
            'outcome': verification.outcome.name,
            'scanId': verification.scanId,
            'resolvedCodes': verification.resolvedCodes,
            'persistingCodes': verification.persistingCodes,
            'newCodes': verification.newCodes,
          },
  };
}

Map<String, dynamic> _lifecyclePayload(DtcRecord record) => <String, dynamic>{
      'code': record.code.trim().toUpperCase(),
      'status': record.status.name,
      'firstSeenAt': record.firstSeenAt.toUtc().toIso8601String(),
      'lastSeenAt': record.lastSeenAt.toUtc().toIso8601String(),
      'lastNotReportedAt': record.lastNotReportedAt?.toUtc().toIso8601String(),
      'occurrenceCount': record.occurrenceCount,
      'scanCount': record.scanCount,
      'activeInLatestScan': record.activeInLatestScan,
      'reappearanceCount': record.reappearanceCount,
      'returnedAfterClear': record.returnedAfterClear,
      'manuallyClearedAt': record.manuallyClearedAt?.toUtc().toIso8601String(),
      'firstSeenOdometerKm': record.firstSeenOdometerKm,
      'lastSeenOdometerKm': record.lastSeenOdometerKm,
      'statesSeen': record.statesSeen,
      'freezeFrame': record.freezeFrame,
      'source': record.source.name,
    };

// ------------------------------------------------------------------
// أدوات
// ------------------------------------------------------------------

List<String> _normalizedCodes(Iterable<String> codes) {
  final seen = <String>{};
  return <String>[
    for (final code in codes)
      if (code.trim().isNotEmpty && seen.add(code.trim().toUpperCase()))
        code.trim().toUpperCase(),
  ];
}

List<Map<String, dynamic>> _mapList(Object? raw) => <Map<String, dynamic>>[
      if (raw is List)
        for (final item in raw)
          if (item is Map) Map<String, dynamic>.from(item),
    ];

List<String> _strings(Object? raw) => <String>[
      if (raw is List)
        for (final item in raw)
          if (item != null && '$item'.trim().isNotEmpty) '$item'.trim(),
    ];

String? _text(Object? raw) {
  final text = raw?.toString().trim();
  return text == null || text.isEmpty ? null : text;
}
