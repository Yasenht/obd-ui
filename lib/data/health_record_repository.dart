import '../models/vehicle_health.dart';

/// أخطاء طبقة سجل الصحة.
class HealthRepositoryException implements Exception {
  const HealthRepositoryException(this.message, {this.statusCode, this.code});

  final String message;
  final int? statusCode;

  /// `messages[].code` إن أرسله الخادم.
  final String? code;

  @override
  String toString() => message;
}

/// عقد مستودع سجل صحة المركبة.
///
/// التنفيذ الافتراضي محلي ([LocalHealthRecordRepository]) لأنه لا توجد
/// بعد نقاط نهاية صحية في الباك إند. عند جاهزية الخادم يمكن استبداله
/// بـ [RemoteHealthRecordRepository] دون تغيير الواجهة أو محرك التحليل.
abstract interface class HealthRecordRepository {
  Future<VehicleHealthProfile?> getProfile(String vehicleId);

  Future<void> saveProfile(VehicleHealthProfile profile);

  Future<List<VehicleHealthProfile>> listProfiles();

  Future<List<DiagnosticScanSession>> getScans(
    String vehicleId, {
    int limit = 100,
  });

  Future<void> saveScan(DiagnosticScanSession scan);

  Future<List<DtcRecord>> getDtcRecords(String vehicleId);

  /// دمج أكواد جلسة جديدة مع السجل التاريخي وإرجاع القائمة المحدثة.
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
  });

  /// تسجيل مسح يدوي للأكواد عبر التطبيق (لتتبع "عاد بعد المسح").
  /// لا يحذف أي سجل تاريخي.
  Future<void> recordManualClear({
    required String vehicleId,
    required DateTime clearedAt,
  });

  Future<List<SensorReading>> getReadings(
    String vehicleId, {
    String? key,
    DateTime? since,
    int limit = 2000,
  });

  Future<void> addReadings(List<SensorReading> readings);

  Future<List<MaintenanceRecord>> getMaintenance(String vehicleId);

  Future<void> saveMaintenance(MaintenanceRecord record);

  Future<void> deleteMaintenance(String vehicleId, String recordId);

  /// دمج سجل قديم (VIN/الجهاز) في هوية أكثر تحديداً (مركبة مسجّلة).
  Future<void> migrate(
    String fromVehicleId,
    String toVehicleId, {
    VehicleHealthProfile? targetProfile,
  });

  /// حذف كل سجلات مركبة (حق الحذف/الخصوصية).
  Future<void> deleteVehicleData(String vehicleId);

  void dispose();
}
