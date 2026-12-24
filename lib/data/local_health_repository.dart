import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/vehicle_health.dart';
import 'account_storage.dart';
import 'health_record_repository.dart';

/// مستودع محلي دائم لسجل صحة المركبة.
///
/// يُستخدم افتراضياً لأن نقاط نهاية سجل الصحة غير متوفرة في الباك إند بعد.
/// التخزين في [SharedPreferences] بمفاتيح مشفّرة بـ Base64Url لكل مركبة،
/// مع حدود احتفاظ صريحة:
/// - آخر 100 جلسة فحص لكل مركبة.
/// - آخر 4000 قراءة حساس لكل مركبة.
/// - آخر 500 سجل صيانة لكل مركبة.
///
/// كل عمليات الكتابة تُسلسَل عبر طابور واحد لتجنّب فقدان التحديثات عند
/// تداخل الاستدعاءات (قراءات حية + فحص أكواد في الوقت نفسه).
class LocalHealthRecordRepository implements HealthRecordRepository {
  LocalHealthRecordRepository({
    Future<SharedPreferences> Function()? preferencesLoader,
    this.maxScansPerVehicle = 100,
    this.maxReadingsPerVehicle = 4000,
    this.maxMaintenancePerVehicle = 500,
  }) : _preferencesLoader = preferencesLoader ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _preferencesLoader;
  Future<SharedPreferences>? _prefs;

  /// يُنشأ عند أول عملية فعلية — لا يفشل إنشاء المستودع في بيئة اختبار
  /// لم تُهيّئ فيه منصة التخزين بعد.
  Future<SharedPreferences> get _preferences =>
      _prefs ??= _preferencesLoader();
  final int maxScansPerVehicle;
  final int maxReadingsPerVehicle;
  final int maxMaintenancePerVehicle;

  static const String _prefix = 'vehicle_health_v1';
  static const String _profileIndexKey = '$_prefix.profile_index';

  /// من هذا الطول يُحوَّل JSON في isolate كي لا تتوقف الواجهة أثناءه.
  static const int _largeJson = 64 * 1024;

  /// القراءات الجديدة تُجمع في كتلة صغيرة تُعاد كتابتها وحدها، ولا يُعاد كتابة
  /// الأرشيف (حتى 4000 قراءة) إلا عند امتلائها.
  static const int _recentReadingsLimit = 240;

  Future<void> _writeQueue = Future<void>.value();
  bool _disposed = false;

  String _vehicleKey(String vehicleId, String suffix) {
    final encoded =
        base64Url.encode(utf8.encode(vehicleId)).replaceAll('=', '');
    return '$_prefix.vehicle.$encoded.$suffix';
  }

  String _scansKey(String vehicleId) => _vehicleKey(vehicleId, 'scans');
  String _dtcKey(String vehicleId) => _vehicleKey(vehicleId, 'dtcs');
  String _readingsKey(String vehicleId) => _vehicleKey(vehicleId, 'readings');
  String _recentReadingsKey(String vehicleId) =>
      _vehicleKey(vehicleId, 'readings_recent');
  String _maintenanceKey(String vehicleId) =>
      _vehicleKey(vehicleId, 'maintenance');
  String _profileKey(String vehicleId) => _vehicleKey(vehicleId, 'profile');

  Future<T> _serialize<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    final previous = _writeQueue;
    _writeQueue = previous.then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  static Future<R> _run<M, R>(int size, R Function(M) job, M message) async =>
      size < _largeJson ? job(message) : await compute(job, message);

  Future<List<dynamic>> _readList(String key) async =>
      _parseList(await (await _preferences).loadString(key));

  static List<dynamic> _parseList(String? raw) {
    if (raw == null || raw.isEmpty) return <dynamic>[];
    try {
      final decoded = jsonDecode(raw);
      return decoded is List ? decoded : <dynamic>[];
    } catch (_) {
      return <dynamic>[];
    }
  }

  Future<void> _writeList(String key, List<dynamic> items) async {
    await (await _preferences).setString(key, jsonEncode(items));
  }

  static List<T> _decodeItems<T>(
    List<dynamic> raw,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    final result = <T>[];
    for (final item in raw) {
      if (item is! Map) continue;
      try {
        result.add(fromJson(Map<String, dynamic>.from(item)));
      } catch (_) {
        // عنصر تالف لا يجب أن يُفقد بقية السجل.
      }
    }
    return result;
  }

  static List<DiagnosticScanSession> _parseScans(String? raw) =>
      _decodeItems<DiagnosticScanSession>(
          _parseList(raw), DiagnosticScanSession.fromJson)
        ..sort((a, b) {
          final aTime = a.completedAt ?? a.startedAt;
          final bTime = b.completedAt ?? b.startedAt;
          return bTime.compareTo(aTime);
        });

  static String _withScan((String?, DiagnosticScanSession, int) job) {
    final (raw, scan, max) = job;
    final updated = <DiagnosticScanSession>[
      for (final item in _parseScans(raw))
        if (item.id != scan.id) item,
      scan,
    ]..sort((a, b) {
        final aTime = a.completedAt ?? a.startedAt;
        final bTime = b.completedAt ?? b.startedAt;
        return bTime.compareTo(aTime);
      });
    return jsonEncode(updated.take(max).map((item) => item.toJson()).toList());
  }

  /// الأرشيف مع الكتلة الحديثة، بالترتيب الزمني وضمن الحد. قراءة موجودة في
  /// الاثنين (انقطاع أثناء الدمج) تُحسب مرة واحدة.
  static List<SensorReading> _joinReadings((String?, String?, int) job) {
    final (archive, recent, max) = job;
    final readings = _decodeItems<SensorReading>(
        _parseList(archive), SensorReading.fromJson);
    final added =
        _decodeItems<SensorReading>(_parseList(recent), SensorReading.fromJson);
    if (added.isNotEmpty) {
      final known = <String>{for (final item in readings) item.id};
      readings.addAll(added.where((item) => !known.contains(item.id)));
    }
    readings.sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
    return readings.length > max
        ? readings.sublist(readings.length - max)
        : readings;
  }

  static String _joinReadingsText((String?, String?, int) job) =>
      jsonEncode(_joinReadings(job).map((item) => item.toJson()).toList());

  Future<List<SensorReading>> _allReadings(String vehicleId) async {
    final prefs = await _preferences;
    final archiveKey = _readingsKey(vehicleId);
    final recentKey = _recentReadingsKey(vehicleId);
    await prefs.loadString(archiveKey);
    await prefs.loadString(recentKey);
    // تُقرآن معاً بلا انتظار بينهما: دمج جارٍ لا يُسقط الكتلة الحديثة.
    final archive = prefs.getString(archiveKey);
    final recent = prefs.getString(recentKey);
    return _run((archive?.length ?? 0) + (recent?.length ?? 0), _joinReadings,
        (archive, recent, maxReadingsPerVehicle));
  }

  @override
  Future<VehicleHealthProfile?> getProfile(String vehicleId) async {
    final raw = (await _preferences).getString(_profileKey(vehicleId));
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return VehicleHealthProfile.fromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> saveProfile(VehicleHealthProfile profile) {
    return _serialize(() async {
      try {
        await (await _preferences).setString(
          _profileKey(profile.id),
          jsonEncode(profile.toJson()),
        );
        final index = _decodeItems<VehicleHealthProfile>(
          await _readList(_profileIndexKey),
          VehicleHealthProfile.fromJson,
        );
        final updated = <Map<String, dynamic>>[
          for (final item in index)
            if (item.id != profile.id) item.toJson(),
          profile.toJson(),
        ];
        await _writeList(_profileIndexKey, updated);
      } catch (error) {
        throw HealthRepositoryException(
          'تعذر حفظ ملف المركبة في السجل المحلي: $error',
        );
      }
    });
  }

  @override
  Future<List<VehicleHealthProfile>> listProfiles() async {
    final index = _decodeItems<VehicleHealthProfile>(
      await _readList(_profileIndexKey),
      VehicleHealthProfile.fromJson,
    );
    final profiles = <VehicleHealthProfile>[];
    for (final entry in index) {
      // نعتمد الملف الفعلي إن وُجد، فالفهرس مجرد تسريع.
      final stored = await getProfile(entry.id);
      profiles.add(stored ?? entry);
    }
    profiles.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return profiles;
  }

  @override
  Future<List<DiagnosticScanSession>> getScans(
    String vehicleId, {
    int limit = 100,
  }) async {
    final raw = await (await _preferences).loadString(_scansKey(vehicleId));
    final scans = await _run(raw?.length ?? 0, _parseScans, raw);
    return scans.take(limit.clamp(1, maxScansPerVehicle)).toList();
  }

  @override
  Future<void> saveScan(DiagnosticScanSession scan) {
    return _serialize(() async {
      try {
        final prefs = await _preferences;
        final key = _scansKey(scan.vehicleId);
        final raw = await prefs.loadString(key);
        await prefs.setString(
          key,
          await _run(
              raw?.length ?? 0, _withScan, (raw, scan, maxScansPerVehicle)),
        );
      } catch (error) {
        throw HealthRepositoryException(
          'تعذر حفظ جلسة الفحص في السجل المحلي: $error',
        );
      }
    });
  }

  @override
  Future<List<DtcRecord>> getDtcRecords(String vehicleId) async {
    final records = _decodeItems<DtcRecord>(
      await _readList(_dtcKey(vehicleId)),
      DtcRecord.fromJson,
    );
    records.sort((a, b) {
      if (a.activeInLatestScan != b.activeInLatestScan) {
        return a.activeInLatestScan ? -1 : 1;
      }
      return b.lastSeenAt.compareTo(a.lastSeenAt);
    });
    return records;
  }

  @override
  Future<List<DtcRecord>> recordDtcObservation({
    required String vehicleId,
    required String scanId,
    required List<String> codes,
    required DateTime observedAt,
    required ObservationOrigin source,
    String ecu = '',
    String protocol = '',
    String raw = '',
    List<String> freezeFrameCodes = const <String>[],
    DtcState state = DtcState.stored,
    Map<String, DtcState> states = const <String, DtcState>{},
    Map<String, String> ecuByCode = const <String, String>{},
    double? odometerKm,
  }) {
    return _serialize(() async {
      try {
        final observed = <String>{
          for (final code in codes)
            if (code.trim().isNotEmpty) code.trim().toUpperCase(),
        };
        final freezeFrame = <String>{
          for (final code in freezeFrameCodes)
            if (code.trim().isNotEmpty) code.trim().toUpperCase(),
        };
        final existing = _decodeItems<DtcRecord>(
          await _readList(_dtcKey(vehicleId)),
          DtcRecord.fromJson,
        );
        final byCode = <String, DtcRecord>{
          for (final record in existing) record.code: record,
        };

        for (final code in observed) {
          final previous = byCode[code];
          final codeState = states[code] ?? state;
          final codeEcu = ecuByCode[code] ?? ecu;
          if (previous == null) {
            byCode[code] = DtcRecord(
              code: code,
              status: codeState,
              firstSeenAt: observedAt.toUtc(),
              lastSeenAt: observedAt.toUtc(),
              occurrenceCount: 1,
              scanCount: 1,
              activeInLatestScan: true,
              source: source,
              ecu: codeEcu,
              protocol: protocol,
              raw: raw,
              freezeFrame: freezeFrame.contains(code),
              firstSeenOdometerKm: odometerKm,
              lastSeenOdometerKm: odometerKm,
              statesSeen: <String>[codeState.name],
            );
            continue;
          }
          // ظهر مجدداً بعد أن غاب في فحص سابق = متكرر (ملاحظة تطبيق).
          final reappeared = !previous.activeInLatestScan &&
              previous.lastNotReportedAt != null;
          final cleared = previous.manuallyClearedAt;
          byCode[code] = previous.copyWith(
            status: codeState,
            lastSeenAt: observedAt.toUtc(),
            occurrenceCount: previous.occurrenceCount + 1,
            scanCount: previous.scanCount + 1,
            activeInLatestScan: true,
            source: source,
            ecu: codeEcu.isEmpty ? previous.ecu : codeEcu,
            protocol: protocol.isEmpty ? previous.protocol : protocol,
            raw: raw.isEmpty ? previous.raw : raw,
            freezeFrame: previous.freezeFrame || freezeFrame.contains(code),
            firstSeenOdometerKm: previous.firstSeenOdometerKm ?? odometerKm,
            lastSeenOdometerKm: odometerKm ?? previous.lastSeenOdometerKm,
            reappearanceCount:
                previous.reappearanceCount + (reappeared ? 1 : 0),
            returnedAfterClear: previous.returnedAfterClear ||
                (cleared != null && observedAt.toUtc().isAfter(cleared)),
            statesSeen: <String>{...previous.statesSeen, codeState.name}
                .toList(),
          );
        }

        // أكواد لم تُبلَّغ في هذا الفحص تصبح تاريخية بعد أول فحص ناجح
        // لا يذكرها — ملاحظة تطبيق، وليست حكماً بأن ECU نسيها.
        for (final entry in byCode.entries.toList()) {
          if (observed.contains(entry.key)) continue;
          final previous = entry.value;
          if (!previous.activeInLatestScan) continue;
          byCode[entry.key] = previous.copyWith(
            activeInLatestScan: false,
            lastNotReportedAt: observedAt.toUtc(),
            status: state == DtcState.pending
                ? DtcState.historical
                : previous.status,
          );
        }

        final updated = byCode.values.toList()
          ..sort((a, b) {
            if (a.activeInLatestScan != b.activeInLatestScan) {
              return a.activeInLatestScan ? -1 : 1;
            }
            return b.lastSeenAt.compareTo(a.lastSeenAt);
          });
        await _writeList(
          _dtcKey(vehicleId),
          updated.map((item) => item.toJson()).toList(),
        );
        return updated;
      } catch (error) {
        if (error is HealthRepositoryException) rethrow;
        throw HealthRepositoryException(
          'تعذر تحديث سجل الأعطال المحلي: $error',
        );
      }
    });
  }

  @override
  Future<void> recordManualClear({
    required String vehicleId,
    required DateTime clearedAt,
  }) {
    return _serialize(() async {
      try {
        final existing = _decodeItems<DtcRecord>(
          await _readList(_dtcKey(vehicleId)),
          DtcRecord.fromJson,
        );
        final updated = <DtcRecord>[
          for (final record in existing)
            record.activeInLatestScan
                ? record.copyWith(manuallyClearedAt: clearedAt.toUtc())
                : record,
        ];
        await _writeList(
          _dtcKey(vehicleId),
          updated.map((item) => item.toJson()).toList(),
        );
      } catch (error) {
        if (error is HealthRepositoryException) rethrow;
        throw HealthRepositoryException('تعذر تسجيل مسح الأكواد: $error');
      }
    });
  }

  @override
  Future<List<SensorReading>> getReadings(
    String vehicleId, {
    String? key,
    DateTime? since,
    int limit = 2000,
  }) async {
    var readings = await _allReadings(vehicleId);
    if (key != null && key.isNotEmpty) {
      readings = readings.where((item) => item.key == key).toList();
    }
    if (since != null) {
      readings = readings
          .where((item) => !item.recordedAt.isBefore(since.toUtc()))
          .toList();
    }
    if (readings.length > limit) {
      readings = readings.sublist(readings.length - limit);
    }
    return readings;
  }

  @override
  Future<void> addReadings(List<SensorReading> readings) {
    if (readings.isEmpty) return Future<void>.value();
    return _serialize(() async {
      try {
        final byVehicle = <String, List<SensorReading>>{};
        for (final reading in readings) {
          if (reading.vehicleId.isEmpty || reading.key.isEmpty) continue;
          if (!reading.value.toDouble().isFinite) continue;
          byVehicle
              .putIfAbsent(reading.vehicleId, () => <SensorReading>[])
              .add(reading);
        }
        for (final entry in byVehicle.entries) {
          final prefs = await _preferences;
          final recentKey = _recentReadingsKey(entry.key);
          final recent = <SensorReading>[
            ..._decodeItems<SensorReading>(
                await _readList(recentKey), SensorReading.fromJson),
            ...entry.value,
          ];
          final text = jsonEncode(recent.map((item) => item.toJson()).toList());
          if (recent.length < _recentReadingsLimit) {
            await prefs.setString(recentKey, text);
            continue;
          }
          final archiveKey = _readingsKey(entry.key);
          final archive = await prefs.loadString(archiveKey);
          final joined = await _run((archive?.length ?? 0) + text.length,
              _joinReadingsText, (archive, text, maxReadingsPerVehicle));
          // الكتلة لا تُحذف قبل أن يُحفظ الأرشيف الذي ضمّها.
          if (await prefs.setString(archiveKey, joined)) {
            await prefs.remove(recentKey);
          }
        }
      } catch (error) {
        throw HealthRepositoryException(
          'تعذر حفظ قراءات الحساسات محلياً: $error',
        );
      }
    });
  }

  @override
  Future<List<MaintenanceRecord>> getMaintenance(String vehicleId) async {
    final records = _decodeItems<MaintenanceRecord>(
      await _readList(_maintenanceKey(vehicleId)),
      MaintenanceRecord.fromJson,
    );
    records.sort((a, b) => b.performedAt.compareTo(a.performedAt));
    return records;
  }

  @override
  Future<void> saveMaintenance(MaintenanceRecord record) {
    return _serialize(() async {
      try {
        final records = _decodeItems<MaintenanceRecord>(
          await _readList(_maintenanceKey(record.vehicleId)),
          MaintenanceRecord.fromJson,
        );
        final updated = <MaintenanceRecord>[
          for (final item in records)
            if (item.id != record.id) item,
          record,
        ]..sort((a, b) => b.performedAt.compareTo(a.performedAt));
        await _writeList(
          _maintenanceKey(record.vehicleId),
          updated
              .take(maxMaintenancePerVehicle)
              .map((item) => item.toJson())
              .toList(),
        );
      } catch (error) {
        throw HealthRepositoryException(
          'تعذر حفظ سجل الصيانة محلياً: $error',
        );
      }
    });
  }

  @override
  Future<void> deleteMaintenance(String vehicleId, String recordId) {
    return _serialize(() async {
      try {
        final records = _decodeItems<MaintenanceRecord>(
          await _readList(_maintenanceKey(vehicleId)),
          MaintenanceRecord.fromJson,
        );
        final updated = records.where((item) => item.id != recordId).toList();
        await _writeList(
          _maintenanceKey(vehicleId),
          updated.map((item) => item.toJson()).toList(),
        );
      } catch (error) {
        throw HealthRepositoryException(
          'تعذر حذف سجل الصيانة محلياً: $error',
        );
      }
    });
  }

  @override
  Future<void> migrate(
    String fromVehicleId,
    String toVehicleId, {
    VehicleHealthProfile? targetProfile,
  }) {
    if (fromVehicleId == toVehicleId) return Future<void>.value();
    return _serialize(() async {
      try {
        final profiles = await Future.wait<VehicleHealthProfile?>([
          getProfile(fromVehicleId),
          getProfile(toVehicleId),
        ]);
        final sourceProfile = profiles[0];
        final targetStoredProfile = profiles[1];
        final resolvedTarget = targetProfile ??
            targetStoredProfile ??
            sourceProfile?.copyWith(id: toVehicleId);
        if (resolvedTarget != null) {
          await (await _preferences).setString(
            _profileKey(toVehicleId),
            jsonEncode(resolvedTarget.toJson()),
          );
        }

        final sourceScans = _decodeItems<DiagnosticScanSession>(
          await _readList(_scansKey(fromVehicleId)),
          DiagnosticScanSession.fromJson,
        );
        if (sourceScans.isNotEmpty) {
          final targetScans = _decodeItems<DiagnosticScanSession>(
            await _readList(_scansKey(toVehicleId)),
            DiagnosticScanSession.fromJson,
          );
          final byId = <String, DiagnosticScanSession>{
            for (final scan in targetScans) scan.id: scan,
            for (final scan in sourceScans)
              scan.id: scan.copyWith(vehicleId: toVehicleId),
          };
          final merged = byId.values.toList()
            ..sort((a, b) {
              final aTime = a.completedAt ?? a.startedAt;
              final bTime = b.completedAt ?? b.startedAt;
              return bTime.compareTo(aTime);
            });
          await _writeList(
            _scansKey(toVehicleId),
            merged.take(maxScansPerVehicle).map((item) => item.toJson()).toList(),
          );
        }

        final sourceDtc = _decodeItems<DtcRecord>(
          await _readList(_dtcKey(fromVehicleId)),
          DtcRecord.fromJson,
        );
        if (sourceDtc.isNotEmpty) {
          await _mergeDtcRecords(toVehicleId, sourceDtc);
        }

        final sourceReadings = await _allReadings(fromVehicleId);
        if (sourceReadings.isNotEmpty) {
          await _mergeReadings(
            toVehicleId,
            sourceReadings
                .map((item) => item.copyWith(vehicleId: toVehicleId))
                .toList(),
          );
        }

        final sourceMaintenance = _decodeItems<MaintenanceRecord>(
          await _readList(_maintenanceKey(fromVehicleId)),
          MaintenanceRecord.fromJson,
        );
        if (sourceMaintenance.isNotEmpty) {
          final targetMaintenance = _decodeItems<MaintenanceRecord>(
            await _readList(_maintenanceKey(toVehicleId)),
            MaintenanceRecord.fromJson,
          );
          final byId = <String, MaintenanceRecord>{
            for (final record in targetMaintenance) record.id: record,
            for (final record in sourceMaintenance)
              record.id: record.copyWith(vehicleId: toVehicleId),
          };
          final merged = byId.values.toList()
            ..sort((a, b) => b.performedAt.compareTo(a.performedAt));
          await _writeList(
            _maintenanceKey(toVehicleId),
            merged
                .take(maxMaintenancePerVehicle)
                .map((item) => item.toJson())
                .toList(),
          );
        }

        await _removeVehicleKeys(fromVehicleId);
        final index = _decodeItems<VehicleHealthProfile>(
          await _readList(_profileIndexKey),
          VehicleHealthProfile.fromJson,
        );
        final updatedIndex = <Map<String, dynamic>>[
          for (final item in index)
            if (item.id != fromVehicleId && item.id != toVehicleId)
              item.toJson(),
          if (resolvedTarget != null) resolvedTarget.toJson(),
        ];
        await _writeList(_profileIndexKey, updatedIndex);
      } catch (error) {
        if (error is HealthRepositoryException) rethrow;
        throw HealthRepositoryException(
          'تعذر ترحيل سجل الصحة إلى الهوية الجديدة: $error',
        );
      }
    });
  }

  Future<void> _mergeDtcRecords(
    String vehicleId,
    List<DtcRecord> incoming,
  ) async {
    final existing = _decodeItems<DtcRecord>(
      await _readList(_dtcKey(vehicleId)),
      DtcRecord.fromJson,
    );
    final byCode = <String, DtcRecord>{
      for (final record in existing) record.code: record,
    };
    for (final record in incoming) {
      final previous = byCode[record.code];
      if (previous == null) {
        byCode[record.code] = record;
        continue;
      }
      byCode[record.code] = previous.copyWith(
        status: record.status,
        firstSeenAt: record.firstSeenAt.isBefore(previous.firstSeenAt)
            ? record.firstSeenAt
            : previous.firstSeenAt,
        lastSeenAt: record.lastSeenAt.isAfter(previous.lastSeenAt)
            ? record.lastSeenAt
            : previous.lastSeenAt,
        lastNotReportedAt: record.lastNotReportedAt ?? previous.lastNotReportedAt,
        occurrenceCount: previous.occurrenceCount + record.occurrenceCount,
        scanCount: previous.scanCount + record.scanCount,
        activeInLatestScan:
            record.lastSeenAt.isAfter(previous.lastSeenAt)
                ? record.activeInLatestScan
                : previous.activeInLatestScan,
        freezeFrame: previous.freezeFrame || record.freezeFrame,
        ecu: previous.ecu.isEmpty ? record.ecu : previous.ecu,
        protocol: previous.protocol.isEmpty ? record.protocol : previous.protocol,
        raw: previous.raw.isEmpty ? record.raw : previous.raw,
        description:
            previous.description.isEmpty ? record.description : previous.description,
      );
    }
    final updated = byCode.values.toList()
      ..sort((a, b) => b.lastSeenAt.compareTo(a.lastSeenAt));
    await _writeList(
      _dtcKey(vehicleId),
      updated.map((item) => item.toJson()).toList(),
    );
  }

  Future<void> _mergeReadings(
    String vehicleId,
    List<SensorReading> incoming,
  ) async {
    final existing = await _allReadings(vehicleId);
    final byId = <String, SensorReading>{
      for (final reading in existing) reading.id: reading,
      for (final reading in incoming) reading.id: reading,
    };
    final merged = byId.values.toList()
      ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
    final trimmed = merged.length > maxReadingsPerVehicle
        ? merged.sublist(merged.length - maxReadingsPerVehicle)
        : merged;
    await _writeList(
      _readingsKey(vehicleId),
      trimmed.map((item) => item.toJson()).toList(),
    );
    await (await _preferences).remove(_recentReadingsKey(vehicleId));
  }

  Future<void> _removeVehicleKeys(String vehicleId) async {
    await (await _preferences).remove(_profileKey(vehicleId));
    await (await _preferences).remove(_scansKey(vehicleId));
    await (await _preferences).remove(_dtcKey(vehicleId));
    await (await _preferences).remove(_readingsKey(vehicleId));
    await (await _preferences).remove(_recentReadingsKey(vehicleId));
    await (await _preferences).remove(_maintenanceKey(vehicleId));
  }

  @override
  Future<void> deleteVehicleData(String vehicleId) {
    return _serialize(() async {
      try {
        await _removeVehicleKeys(vehicleId);
        final index = _decodeItems<VehicleHealthProfile>(
          await _readList(_profileIndexKey),
          VehicleHealthProfile.fromJson,
        );
        await _writeList(
          _profileIndexKey,
          [
            for (final item in index)
              if (item.id != vehicleId) item.toJson(),
          ],
        );
      } catch (error) {
        throw HealthRepositoryException(
          'تعذر حذف سجل صحة المركبة محلياً: $error',
        );
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
  }

  /// يُستخدم في الاختبارات للتأكد من اكتمال كل الكتابات المؤجلة.
  Future<void> flush() async {
    if (_disposed) return;
    await _writeQueue;
  }
}
