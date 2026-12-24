part of 'app_controller.dart';

// ============================================================================
// حذف مركبة نهائياً (TASK-009): الخادم أولاً، ثم كل ما يخصها على هذا الهاتف.
// ============================================================================

enum VehicleDeletion {
  deleted,

  /// رحلة لهذه المركبة تُسجَّل الآن: تُنهى أولاً.
  tripInProgress,

  /// المركبة في أسطول: تُخرج منه أولاً.
  inFleet,

  /// المركبة لحساب آخر.
  notOwner,

  /// الخادم الحالي لا يدعم الحذف بعد.
  unavailable,

  /// لم يكتمل الطلب (انقطاع أو خطأ في الخادم): لم يُحذف شيء من الهاتف.
  failed,
}

extension AppControllerVehicleDeletion on AppController {
  /// يحذف مركبة الحساب وسجلاتها من الخادم ثم من الهاتف. لا رجعة فيه، وتأكيد
  /// المستخدم على الواجهة.
  ///
  /// لا يُمس شيء على الهاتف حتى يؤكد الخادم. وإعادة الطلب بعد انقطاع آمنة:
  /// «غير موجودة» من الخادم تعني أن الحذف السابق اكتمل.
  Future<VehicleDeletion> deleteVehicle(String vehicleId) async {
    final id = vehicleId.replaceFirst('vehicle:', '').trim();
    if (id.isEmpty) return VehicleDeletion.failed;
    final key = 'vehicle:$id';
    if (tripLog.isRecording && tripLog.activeTrip?.vehicleId == key) {
      return VehicleDeletion.tripInProgress;
    }
    try {
      await vehicleDetailsRepository.delete(id);
    } on VehicleApiException catch (error) {
      final outcome = switch ((error.statusCode, error.code)) {
        (404, 'VEHICLE_NOT_FOUND') => VehicleDeletion.deleted,
        // بلا رمز: المسار نفسه غير موجود على الخادم.
        (404 || 405 || 501, _) => VehicleDeletion.unavailable,
        (409, 'VEHICLE_IN_FLEET') => VehicleDeletion.inFleet,
        (403, _) => VehicleDeletion.notOwner,
        _ => VehicleDeletion.failed,
      };
      if (outcome != VehicleDeletion.deleted) {
        this.log(
            'VEHICLE: لم تُحذف المركبة (${error.statusCode} ${error.code})');
        return outcome;
      }
    }
    if (!_disposed) await _forgetVehicle(id, key);
    return VehicleDeletion.deleted;
  }

  /// يمحو بيانات المركبة من الهاتف. فشل خطوة لا يوقف ما بعدها.
  Future<void> _forgetVehicle(String id, String key) async {
    _deletedVehicles.add(key);
    if (_vehicleLimitReached) {
      _vehicleLimitReached = false;
      _vehicleDetailsError = null;
    }
    if (_healthVehicleId == key) _closeHealthRecord();
    if (_vehicleDetails?.id.trim() == id) deselectVehicle();

    for (final step in <Future<void> Function()>[
      () => outbox.discardVehicle(key),
      () => healthRepository.deleteVehicleData(key),
      () => tripRoutes.storage.deleteVehicle(key),
      () => vehicleSpecStore.remove(id),
      () => garageStore.remove(id),
      () => vehicleImages.forget(key),
      () => notificationCenter.removeVehicle(key),
      () => monitoringSettings.forgetVehicle(key),
      () async => anomalyTracker.forget(key),
      () => _forgetVehiclePreferences(id, key),
    ]) {
      try {
        await step();
      } catch (error) {
        this.log('VEHICLE: بقي جزء من بيانات المركبة على الهاتف '
            '(${error.runtimeType})');
      }
    }
    this.log('VEHICLE: حُذفت المركبة نهائياً');
    if (!_disposed) notifyListeners();
  }

  /// السجل المفتوح لا يتراجع إلى هوية أقل دقة وحده، فيُغلق هنا صراحة حتى لا
  /// يُعاد إنشاء سجل المركبة المحذوفة.
  void _closeHealthRecord() {
    _healthVehicleId = null;
    _pendingHealthReadings.clear();
    _healthProfile = null;
    _healthScans = <DiagnosticScanSession>[];
    _healthDtcRecords = <DtcRecord>[];
    _healthReadings = <SensorReading>[];
    _healthMaintenance = <MaintenanceRecord>[];
    _healthAssessment = null;
  }

  /// كل مفتاح تخزين باسم المركبة (رحلات، خط أساس، صيانة، عداد، تسجيلات،
  /// تحليلات، نسخ احتياطية)، ثم مدخلها في الخرائط المشتركة.
  Future<void> _forgetVehiclePreferences(String id, String key) async {
    final prefs = await storage.prefs();
    final encoded = base64Url.encode(utf8.encode(key)).replaceAll('=', '');
    // حدود المعرّف: لا يطابق `vehicle:12` مفتاح `vehicle:123`.
    final owned = RegExp('(^|[^A-Za-z0-9_-])'
        '(${RegExp.escape(key)}|${RegExp.escape(encoded)})'
        r'($|[^A-Za-z0-9_-])');
    for (final name in prefs.getKeys().where(owned.hasMatch).toList()) {
      await prefs.remove(name);
    }

    _vehiclePaints.remove(id);
    for (final name in const [
      AppController._vehiclePaintKey,
      AppController._vehicleProtocolKey,
      AppController._deviceVehicleMapKey,
    ]) {
      final raw = prefs.getString(name);
      if (raw == null) continue;
      final Object? map;
      try {
        map = jsonDecode(raw);
      } on FormatException {
        continue;
      }
      if (map is! Map) continue;
      final before = map.length;
      map.removeWhere((entry, value) =>
          entry == id || (value is Map && '${value['id']}'.trim() == id));
      if (map.length != before) await prefs.setString(name, jsonEncode(map));
    }
  }
}
