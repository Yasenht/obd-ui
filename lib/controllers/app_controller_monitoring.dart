part of 'app_controller.dart';

// ============================================================================
// المراقبة التلقائية والتنبيهات الذكية — ربط [VehicleMonitor] و
// [AlertDispatcher] و[VehicleImageRepository] بحالة AppController.
//
// كل قراءة تمر بالخدمات الموجودة نفسها: `DiagnosticScanService` للأكواد،
// مسار `_ingestLiveValues` للحساسات (تنبيهات/رحلات/خط أساس)، و
// `_persistDtcScan` لسجل الصحة، وصندوق الإرسال المؤجل للخادم.
// ============================================================================

/// منفذ المنظِّم الزمني إلى المتحكم (وصول لأعضاء المكتبة الخاصة).
class _ControllerMonitorPort implements VehicleMonitorPort {
  _ControllerMonitorPort(this._c);

  final AppController _c;

  @override
  String? get monitorableVehicle {
    if (!_c.canDiagnose || _c._vinCheck != null) return null;
    final link = _c.vehicleLink;
    // الجهاز يُبلغ صراحةً أن ECU لا تستجيب/في الاستعداد: إيقاف مؤقت.
    if (link == VehicleLinkState.noResponse ||
        link == VehicleLinkState.standby) {
      return null;
    }
    return _c._activeVehicleKey;
  }

  @override
  bool get exclusiveOperationActive =>
      _c._busy ||
      _c._comprehensiveScanning ||
      _c._healthScanning ||
      _c.bodySignals.scanning ||
      _c._detectionActionBusy;

  @override
  Future<MonitorDtcRead> readDtcs() => _c._monitorReadDtcs();

  @override
  Future<bool> sampleSensors() => _c._liveTick();

  @override
  Future<void> onDtcChange(
    String vehicleKey,
    DtcSnapshot? previous,
    DtcSnapshot current,
    DtcChangeSet changes,
    MonitorDtcRead read,
  ) =>
      _c._onMonitorDtcChange(vehicleKey, previous, current, changes, read);
}

extension AppControllerMonitoring on AppController {
  // ==========================================================================
  // الواجهة العامة
  // ==========================================================================

  /// حالة المراقبة كما تُعرض (مشتقة من وقائع فعلية فقط).
  MonitoringStatusResult get monitoringStatus {
    final link = vehicleLink;
    final live = _liveLastUpdate?.toUtc();
    final activity = monitor.lastActivityAt;
    return deriveMonitoringStatus(MonitoringInputs(
      enabled: monitoringSettings.preferences.anyMonitoring,
      bluetoothOn: bluetoothAdapterState != BluetoothAdapterState.off,
      deviceConnected: connected,
      hasRegisteredVehicle: _hasRegisteredVehicle,
      vehicleSupported: !vehicleUnsupported,
      vinMatches: !vinMismatch,
      // البلوتوث وحده لا يكفي: الجهاز يُبلغ عن ECU، أو دورات الجمع لا تعيد
      // أي قيمة من ECU.
      ecuResponding: link != VehicleLinkState.noResponse &&
          link != VehicleLinkState.standby &&
          _ecuCommunicating != false,
      appInBackground: _appInBackground,
      backgroundCapable: backgroundHost.running,
      now: DateTime.now().toUtc(),
      lastActivityAt:
          live != null && (activity == null || live.isAfter(activity))
              ? live
              : activity,
      monitoringSince: monitor.monitoringSince,
    ));
  }

  /// تنبيهات تُعرض داخل التطبيق وهو في الواجهة (شريط + اهتزاز لمسي).
  Stream<VehicleNotification> get inAppAlerts => _inAppAlerts.stream;

  /// طلبات فتح تنبيه (نقر إشعار النظام) — الواجهة تنتقل إلى تفاصيله.
  Stream<String> get notificationOpenRequests =>
      _notificationOpenRequests.stream;

  /// تنبيه فتح التطبيقَ من حالة الإغلاق (يُستهلك مرة).
  String? takePendingNotificationOpen() {
    final id = _pendingNotificationOpen;
    _pendingNotificationOpen = null;
    return id;
  }

  /// الجمع التلقائي للبيانات الحية مفعّل (تفضيل محفوظ؛ الافتراضي نعم).
  bool get autoLiveCollection =>
      monitoringSettings.preferences.sensorMonitoring;

  /// تشغيل/إيقاف الجمع التلقائي دون اشتراط الاتصال الآن (تفضيل يسري عند
  /// الاتصال التالي).
  Future<void> setAutoLiveCollection(bool enabled) async {
    final prefs = monitoringSettings.preferences;
    if (prefs.sensorMonitoring != enabled) {
      await monitoringSettings
          .update(prefs.copyWith(sensorMonitoring: enabled));
    }
    _refreshMonitoring();
  }

  /// حالة حساس للعرض: طبيعي، قيد المراقبة، شذوذ…، قديمة، غير متاح.
  SensorStatus sensorStatus(String key, DateTime now) {
    final pid = PidCatalog.byKey(key)?.pid;
    final supported =
        pid == null || !firmwareV2 || liveSupportedPids.contains(pid);
    return anomalyTracker.statusFor(
      _activeVehicleKey,
      key,
      value: liveValue(key),
      now: now,
      staleAfter: AppController.liveStaleAfter,
      supported: supported,
    );
  }

  /// حلقات الشذوذ لحساس في المركبة النشطة (الأحدث أولاً).
  List<SensorAnomalyRecord> sensorAnomalies(String key) {
    final vehicleKey = _activeVehicleKey;
    return vehicleKey == null
        ? const <SensorAnomalyRecord>[]
        : anomalyTracker.forSensor(vehicleKey, key);
  }

  /// كل "النطاقات المتوقعة" المتاحة لحساس مع مصادرها.
  List<SensorReferenceRange> sensorReferenceRanges(String key) {
    final vehicleKey = _activeVehicleKey;
    final (thresholds, source) = monitoringSettings.thresholdsFor(vehicleKey);
    PreliminaryComparisonItem? item;
    if (vehicleKey != null && baseline.vehicleId == vehicleKey) {
      for (final candidate in baseline.preliminary) {
        if (candidate.sensorKey == key) item = candidate;
      }
    }
    return referenceRangesFor(
      sensorKey: key,
      thresholds: thresholds,
      thresholdSource: source,
      aiRanges: vehicleKey == null
          ? const <SensorReferenceRange>[]
          : monitoringSettings.aiReferenceRanges(vehicleKey),
      baseline: item,
    );
  }

  /// الإشعار المرتبط بحلقة شذوذ (إن نُشر ولم يُحذف).
  VehicleNotification? notificationForAnomaly(SensorAnomalyRecord record) {
    for (final id in record.notificationIds.reversed) {
      final n = notificationCenter.byId(id);
      if (n != null) return n;
    }
    for (final n in notificationCenter.notifications) {
      if (n.anomaly?.anomalyId == record.id) return n;
    }
    return null;
  }

  /// مفتاح المركبة النشطة (`vehicle:<id>`) أو null.
  String? get activeVehicleKey => _activeVehicleKey;

  /// أسماء المركبات المعروفة لتصفية مركز الإشعارات.
  Map<String, String> get vehicleLabels => monitoringSettings.knownVehicles;

  bool get appInBackground => _appInBackground;

  /// يستدعيها مستمع دورة حياة التطبيق في الواجهة.
  void onAppLifecycleChanged(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(userActivity.onForeground());
      // صلاحية أو سيارة سُحبت والتطبيق في الخلفية.
      if (auth?.signedIn ?? false) unawaited(auth!.refreshAccount());
    } else if (state != AppLifecycleState.inactive && !_appInBackground) {
      unawaited(userActivity.onBackground());
      unawaited(tripLog.flush());
      unawaited(tripRoutes.flush());
      unawaited(flushHealthReadings());
    }
    final background = state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached;
    if (background == _appInBackground) return;
    _appInBackground = background;
    if (!background) {
      // عودة للواجهة: إعادة تقييم فورية (قد يكون النظام علّق المؤقتات).
      _refreshMonitoring();
      bleService.retryReconnectNow();
      unawaited(syncPendingSubmissions());
      final vehicleId = _activeVehicleKey;
      if (vehicleId != null) unawaited(_pullRemoteOdometer(vehicleId));
    }
    notifyListeners();
  }

  // ---- رسالة العودة بعد الغياب (SmartWelcomeBackCard) ----

  /// لا تظهر فوق تحذير حرج نشط، ولا أثناء القيادة أو الفحص.
  bool get canShowWelcomeBack =>
      _welcomeBackDataReady &&
      !vehicleInMotion &&
      !healthScanning &&
      notificationCenter.activeCritical(vehicleId: _activeVehicleKey).isEmpty;

  /// عند الإقلاع تُستعاد المركبة وبياناتها تدريجياً: لا تُكتب رسالة تقول
  /// «لا مركبة» أو «لا قراءة عداد» قبل معرفة ذلك فعلاً.
  bool get _welcomeBackDataReady {
    if (_started && !_vehicleRestoreDone) return false;
    final vehicleId = _activeVehicleKey;
    if (vehicleId == null) return true;
    return maintenanceCenter.vehicleId == vehicleId &&
        !maintenanceCenter.loading &&
        (!odometerSync.started || odometerSync.ledgerFor(vehicleId) != null);
  }

  /// عداد المركبة النشطة (من مركز الصيانة)، أو null إن لم يُحمَّل لها.
  OdometerReading? get activeOdometer {
    final vehicleId = _activeVehicleKey;
    return vehicleId != null && maintenanceCenter.vehicleId == vehicleId
        ? maintenanceCenter.currentOdometer
        : null;
  }

  WelcomeBackContext welcomeBackContext(WelcomeBackReturn pending) {
    final vehicle = vehicleDetails;
    final vehicleId = _activeVehicleKey;
    if (vehicle == null || vehicleId == null) {
      return WelcomeBackContext(
          inactiveFor: pending.inactiveFor, variation: pending.variation);
    }
    final reading = activeOdometer;
    final due = maintenanceCenter.vehicleId == vehicleId
        ? maintenanceCenter.dueSoon
        : const <MaintenanceDueSummary>[];
    final recent = reading != null &&
        DateTime.now().difference(reading.recordedAt) <
            WelcomeBackPolicy.longAbsence;
    return WelcomeBackContext(
      inactiveFor: pending.inactiveFor,
      variation: pending.variation,
      vehicleName: vehicle.name,
      odometer: reading,
      automaticOdometer: recent &&
          (reading.source == OdometerSource.ecu ||
              (reading.isTripAccumulated &&
                  odometerSync.reliabilityOf(vehicleId) ==
                      OdometerReliability.estimated)),
      recordedTripKm: tripLog.vehicleId == vehicleId
          ? tripLog.trips
              .where((trip) =>
                  trip.completeness != TripCompleteness.insufficient &&
                  (trip.endedAt?.isAfter(pending.lastActiveAt) ?? false))
              .fold<double>(0, (sum, trip) => sum + (trip.distanceKm ?? 0))
          : 0,
      pendingTripKm: odometerSync.pendingTripKm(vehicleId),
      overdueMaintenance: due.where((item) => item.overdue).length,
      upcomingMaintenance: due.where((item) => !item.overdue).length,
      vehicleSpecsMissing: vehicle.specs == null,
    );
  }

  // ---- حالة مزامنة العداد (من صندوق الإرسال الموجود) ----

  /// حالة مزامنة عداد مركبة: قراءاتها ورحلاتها المنتظرة في صندوق الإرسال.
  OdometerSyncState odometerSyncState(String? vehicleId) {
    if (vehicleId == null) return OdometerSyncState.none;
    if (odometerSync.conflictFor(vehicleId) != null) {
      return OdometerSyncState.conflict;
    }
    bool relevant(PendingSubmission item) =>
        item.vehicleId == vehicleId &&
        (item.kind == PendingSubmissionKind.odometer ||
            item.kind == PendingSubmissionKind.trip);
    if (outbox.failed.any(relevant)) return OdometerSyncState.failed;
    if (outbox.items.any(relevant)) return OdometerSyncState.pending;
    return odometerSync
            .historyFor(vehicleId)
            .any((record) => record.submissionId != null)
        ? OdometerSyncState.synced
        : OdometerSyncState.none;
  }

  /// حالة مزامنة سطر واحد من سجل تحديثات العداد.
  OdometerSyncState odometerRecordSyncState(OdometerUpdateRecord record) {
    final id = record.submissionId;
    if (id == null) return OdometerSyncState.none;
    if (outbox.failed.any((item) => item.id == id)) {
      return OdometerSyncState.failed;
    }
    return outbox.items.any((item) => item.id == id)
        ? OdometerSyncState.pending
        : OdometerSyncState.synced;
  }

  Future<void> updateMonitoringPreferences(MonitoringPreferences next) async {
    final enablingSystem = next.systemNotifications &&
        !monitoringSettings.preferences.systemNotifications;
    await monitoringSettings.update(next);
    if (enablingSystem) await requestNotificationPermission();
  }

  /// الحدود الفعّالة للمركبة النشطة ومصدرها.
  (AlertThresholds, ThresholdSource) get activeVehicleThresholds =>
      monitoringSettings.thresholdsFor(_activeVehicleKey);

  /// حفظ حدود يضبطها المستخدم للمركبة النشطة (null = إعادة الافتراضي).
  Future<bool> setActiveVehicleThresholds(AlertThresholds? thresholds) async {
    final key = _activeVehicleKey;
    if (key == null) return false;
    await monitoringSettings.setUserThresholds(key, thresholds);
    _liveAlerts.reset(key);
    unawaited(_enqueueSubmission(
      id: 'alert-thresholds:$key',
      kind: PendingSubmissionKind.alertThresholds,
      vehicleId: key,
      payload: <String, dynamic>{
        'vehicleId': key,
        'userThresholds': thresholds?.toJson(),
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      },
    ));
    return true;
  }

  Future<bool> requestNotificationPermission() async {
    _notificationPermissionAsked = true;
    final granted = await systemNotifier.requestPermission();
    notifyListeners();
    return granted;
  }

  Future<bool?> notificationPermissionGranted() =>
      systemNotifier.permissionGranted();

  Future<void> acknowledgeNotification(String id) =>
      notificationCenter.acknowledge(id);

  /// حفظ صورة مخصصة (مُعالجة) للمركبة النشطة.
  Future<CustomVehicleImageMeta> saveCustomVehicleImage(
      ProcessedVehicleImage image) {
    final key = _activeVehicleKey;
    if (key == null) {
      throw const VehicleImageException('اختر مركبة مسجّلة أولاً.');
    }
    return vehicleImages.saveCustom(key, image);
  }

  Future<void> restoreDefaultVehicleImage() async {
    final key = _activeVehicleKey;
    if (key == null) return;
    await vehicleImages.restoreDefault(key);
  }

  // ==========================================================================
  // الإقلاع والتنظيف
  // ==========================================================================

  void _startMonitoringServices() {
    monitoringSettings.addListener(_onMonitoringSettingsChanged);
    monitor.addListener(_onMonitorChanged);
    notificationCenter.addListener(_onNotificationCenterChanged);
    alertDispatcher.start();
    _monitoringSubscriptions
      ..add(notificationCenter.posted.listen(_onNotificationPosted))
      ..add(notificationCenter.changed.listen(_onNotificationsChanged))
      ..add(systemNotifier.taps.listen(_onSystemNotificationTap));
    unawaited(monitoringSettings.load().then((_) => _refreshMonitoring()));
    unawaited(vehicleImages.load());
    unawaited(systemNotifier.initialize().then((ready) async {
      if (!ready) return;
      final tap = await systemNotifier.takeLaunchTap();
      if (tap != null) _onSystemNotificationTap(tap);
    }));
  }

  void _disposeMonitoringServices() {
    monitoringSettings.removeListener(_onMonitoringSettingsChanged);
    monitor.removeListener(_onMonitorChanged);
    notificationCenter.removeListener(_onNotificationCenterChanged);
    for (final sub in _monitoringSubscriptions) {
      unawaited(sub.cancel());
    }
    _monitoringSubscriptions.clear();
    _preferencesSyncDebounce?.cancel();
    _backgroundGraceTimer?.cancel();
    alertDispatcher.dispose();
    monitor.dispose();
    unawaited(backgroundHost.stop());
    systemNotifier.dispose();
    vehicleImages.dispose();
    anomalyTracker.dispose();
    monitoringSettings.dispose();
    unawaited(_inAppAlerts.close());
    unawaited(_notificationOpenRequests.close());
  }

  /// إعادة تقييم شروط المراقبة (اتصال، مركبة، تفضيلات، دورة حياة).
  void _refreshMonitoring() {
    if (_disposed) return;
    monitor.refresh();
    _syncLiveCollection();
    unawaited(_syncBackground());
  }

  /// الجمع الحي يتبع دورة حياة المراقبة لا الشاشة: يبدأ تلقائياً حين تصبح
  /// المركبة قابلة للتشخيص (اتصال + مركبة مسجّلة + ECU لا يُبلَّغ عنه صامتاً)
  /// والتفضيل مفعّل، ويتوقف عند الانقطاع ويُستأنف بعد إعادة الاتصال.
  void _syncLiveCollection() {
    if (_disposed) return;
    final key = _activeVehicleKey;
    final should = key != null &&
        monitor.running &&
        monitor.vehicleKey == key &&
        monitoringSettings.preferences.sensorMonitoring &&
        canDiagnose &&
        !vehicleUnsupported;
    if (should == _liveEnabled) return;
    if (!should) {
      _liveEnabled = false;
      notifyListeners();
      return;
    }
    _liveEnabled = true;
    _liveSessionStartedAt = DateTime.now();
    _liveTickCount = 0;
    _liveEmptyTicks = 0;
    _ecuCommunicating = null;
    _pidMisses.clear();
    _pidRetryAt.clear();
    _liveDiscoveryRetryAt = null;
    // إعادة التحقق بعد إعادة الاتصال: الحالات غير المحلولة تُتابَع حتى يثبت
    // تعافيها بقراءات جديدة (لا تبقى معلّقة، ولا تُعلن متعافية بلا دليل).
    _liveAlerts.markActive(key, <String>{
      for (final n in notificationCenter.notifications)
        if (n.vehicleId == key && !n.isResolved && n.conditionKey != null)
          n.dedupeKey,
      for (final record in anomalyTracker.openFor(key))
        if (record.dedupeKey != null) record.dedupeKey!,
    });
    anomalyTracker.resetPotential(key);
    notifyListeners();
    monitor.collectNow();
  }

  /// فحص التغيّر التدريجي عن خط الأساس كل 5 دقائق من الجمع (لا كل لقطة).
  void _maybeCheckBaselineDrift(String vehicleId, DateTime at) {
    final last = _lastDriftCheck;
    if (last != null && at.difference(last) < const Duration(minutes: 5)) {
      return;
    }
    _lastDriftCheck = at;
    if (baseline.vehicleId != vehicleId) return;
    final result = detectBaselineDrift(
      vehicleId: vehicleId,
      current: baseline.aggregates,
      reference: baseline.lastSubmittedReference,
      at: at,
    );
    final candidates = anomalyTracker.ingestDrift(vehicleId, result,
        at: at, activeDtcs: _dtcCodes);
    for (final condition
        in anomalyTracker.recoveredDriftConditions(vehicleId, at.toUtc())) {
      unawaited(notificationCenter.resolveCondition(vehicleId,
          conditionKey: condition,
          note: 'عاد المتوسط قريباً من المرجع المحفوظ.'));
    }
    if (candidates.isNotEmpty) {
      unawaited(notificationCenter.postAll(candidates));
    }
  }

  void _onMonitoredVehicleChanged(String vehicleKey, String name) {
    unawaited(anomalyTracker.load(vehicleKey));
    unawaited(_fetchRemoteAnomalies(vehicleKey));
    unawaited(monitoringSettings.rememberVehicle(vehicleKey, name));
    unawaited(vehicleImages.refreshFromServer(vehicleKey));
    unawaited(_fetchServerThresholds(vehicleKey));
    _refreshMonitoring();
  }

  void _onMonitoringSettingsChanged() {
    _refreshMonitoring();
    _schedulePreferencesSync();
    notifyListeners();
  }

  /// الإشعار يُعاد فقط عند تغيّر ما يُعرض (لا مع كل لقطة حساسات).
  void _onMonitorChanged() {
    final signature = '${monitor.running}|${monitor.dtcScanInProgress}|'
        '${monitor.lastDtcScanAt}|${monitor.lastScanError}|'
        '${monitor.consecutiveFailures}|${monitor.lastChangeAt}';
    if (signature == _lastMonitorSignature) return;
    _lastMonitorSignature = signature;
    _syncLiveCollection();
    notifyListeners();
    unawaited(_syncBackground());
  }

  // ==========================================================================
  // قراءات المراقبة (عبر الخدمات الموجودة)
  // ==========================================================================

  /// قراءة أكواد هادئة: بلا سجل أوامر ولا رسائل خطأ في الواجهة، بأولوية
  /// منخفضة في طابور BLE.
  Future<MonitorDtcRead> _monitorReadDtcs() async {
    if (!canDiagnose) {
      return const MonitorDtcRead.failed('لا اتصال تشخيص بالمركبة.');
    }
    if (bleService.identifying || _vinCheckDue) {
      await bleService.identified;
      await _checkVin();
      if (!canDiagnose) {
        return const MonitorDtcRead.failed('لا اتصال تشخيص بالمركبة.');
      }
    }
    if (firmwareV2) {
      final quick =
          await scanService.readDtcsQuick(priority: CommandPriority.low);
      return MonitorDtcRead(
        ok: quick.ok,
        dtcs: quick.dtcs,
        raw: quick.raw,
        error: quick.error,
        modes: const <String>['03', '07', '0A'],
        unread: quick.unread,
      );
    }
    String? lastError;
    for (final command in const <String>[
      ObdCommands.readDtc,
      ObdCommands.readDtcCached,
    ]) {
      try {
        final response = await bleService.sendCommand(command,
            timeout: const Duration(seconds: 14),
            priority: CommandPriority.low);
        if (ObdParser.isError(response)) {
          lastError = response.trim();
          continue;
        }
        final codes = ObdParser.parseDtc(response);
        return MonitorDtcRead(
          ok: true,
          dtcs: <ScannedDtc>[
            for (final code in codes)
              ScannedDtc(code: code, state: DtcState.stored, sourceMode: '03'),
          ],
          raw: response,
        );
      } catch (error) {
        lastError = '$error';
      }
    }
    return MonitorDtcRead.failed(lastError ?? 'رد غير صالح على طلب الأكواد.');
  }

  // ==========================================================================
  // تغيّر الأعطال في الفحص التلقائي
  // ==========================================================================

  Future<void> _onMonitorDtcChange(
    String vehicleKey,
    DtcSnapshot? previous,
    DtcSnapshot current,
    DtcChangeSet changes,
    MonitorDtcRead read,
  ) async {
    final vehicle = _vehicleDetails;
    if (vehicle == null ||
        'vehicle:${vehicle.id.trim()}' != vehicleKey ||
        vinMismatch) {
      return;
    }
    final now = DateTime.now().toUtc();
    final sessionId = 'scan-${now.microsecondsSinceEpoch}';
    final odometer = maintenanceCenter.currentOdometer?.km;
    // أكواد لم يتأكد زوالها تبقى معروضة ومسجّلة كما كانت.
    final reported = read.dtcs.map((d) => d.code.toUpperCase()).toSet();
    final dtcs = <ScannedDtc>[
      ...read.dtcs,
      for (final MapEntry(key: code, value: state) in current.states.entries)
        if (!reported.contains(code))
          _scannedDtcs
                  .where((d) => d.code.toUpperCase() == code)
                  .firstOrNull ??
              ScannedDtc(code: code, state: state, sourceMode: ''),
    ];
    final assessments = <String, LocalDtcAssessment>{
      for (final entry in current.states.entries)
        entry.key: DtcAlertClassifier.assess(entry.key, state: entry.value),
    };

    // 1) الحرج أولاً وفوراً — قبل أي حفظ أو طلب شبكة.
    final escalated = changes.escalations.map((c) => c.code).toSet();
    final critical = <String>{...changes.appeared, ...escalated}
        .where((code) => assessments[code]?.isCritical ?? false);
    if (critical.isNotEmpty) {
      await notificationCenter.postAll(alertRules.evaluateDtcScan(
        vehicleId: vehicleKey,
        sessionId: sessionId,
        criticalCodes: critical,
        assessments: assessments,
        odometerKm: odometer,
      ));
    }

    // 2) تصاعد الحالة (معلّق → مؤكد → دائم).
    for (final change in changes.escalations) {
      final alert = alertRules.faultStatusChanged(
        vehicleId: vehicleKey,
        sessionId: sessionId,
        code: change.code,
        from: change.from,
        to: change.to,
        assessment: assessments[change.code],
        odometerKm: odometer,
      );
      if (alert != null) await notificationCenter.post(alert);
    }

    // 3) أكواد اختفت: تُعلَّم حالاتها محلولة (يُزال الحرج الثابت).
    for (final code in changes.resolved) {
      await notificationCenter.resolveCondition(vehicleKey,
          conditionKey: 'dtc:$code',
          note: 'لم يعد الكود $code مسجلاً في الفحص التلقائي.');
    }

    // 4) قائمة الأعطال المعروضة + سجل الصحة (التنبيهات الجديدة/المتكررة
    //    تُنشر من _persistDtcScan بتصنيف محلي).
    _applyScannedDtcs(dtcs);
    _lastScanCompletedAt = DateTime.now();
    _reportMilStatus = null;
    _lastScanLiveMetrics = _liveMetricsSnapshot();
    final lamp = _refreshMilStatus();
    notifyListeners();
    List<String> codesIn(DtcState state) => dtcs
        .where((d) => d.state == state)
        .map((d) => d.code)
        .toSet()
        .toList();
    final scan = await _persistDtcScan(
      codes: codesIn(DtcState.stored),
      response: read.raw,
      mil: await lamp,
      mode: ScanMode.dtcScan,
      scanId: sessionId,
      registeredVehicleId: vehicle.id,
      registeredVin: vehicle.vin,
      pendingCodes: codesIn(DtcState.pending),
      permanentCodes: codesIn(DtcState.permanent),
      states: current.states,
      ecuByCode: _ecuOf(dtcs),
      details: <String, dynamic>{
        'trigger': 'automatic',
        'intervalSeconds': monitorDtcInterval.inSeconds,
        'modes': read.modes,
        'changes': <String, dynamic>{
          'appeared': changes.appeared.toList()..sort(),
          'resolved': changes.resolved.toList()..sort(),
          'statusChanges': <Map<String, String>>[
            for (final c in changes.statusChanges)
              <String, String>{
                'code': c.code,
                'from': c.from.name,
                'to': c.to.name,
              },
          ],
        },
        'dtcs': read.dtcs.map((d) => d.toJson()).toList(),
        'unread': read.unread.map((state) => state.name).toList(),
      },
      rawCommand: 'AUTO ${read.modes.join('/')}',
      notes: 'فحص تلقائي دوري (قراءة فقط) — حُفظ لأن الأعطال تغيّرت عن '
          'الفحص السابق. لم يُنفَّذ أي مسح أو برمجة.',
    );

    // 5) السجل على الخادم عبر صندوق الإرسال (إعادة محاولة تلقائية).
    if (scan != null) unawaited(_enqueueScanSubmission(scan, vehicle));

    // 6) التحليل المفصل (الخادم/Gemini) بعد التنبيهات المحلية لا قبلها.
    if (current.codes.isNotEmpty) {
      unawaited(analyzeDtcCodes(current.codes.toList()..sort(),
          scanId: scan?.id,
          vehicleId: vehicle.id,
          trigger: 'automatic_monitoring'));
    }
  }

  Future<void> _enqueueScanSubmission(
      DiagnosticScanSession scan, VehicleDetailsRecord vehicle) {
    final vehicleId = 'vehicle:${vehicle.id.trim()}';
    final snapshot = scan.copyWith(vin: VehicleVin.normalize(vehicle.vin));
    return _enqueueSubmission(
      id: 'scan:${scan.id}',
      kind: PendingSubmissionKind.scan,
      vehicleId: vehicleId,
      payload: <String, dynamic>{
        'scan': snapshot.toJson(),
        'vehicleSnapshot': <String, dynamic>{
          'vin': snapshot.vin,
          'vehicle_name': vehicle.name,
          if (vehicle.make != null) 'make': vehicle.make,
          if (vehicle.model != null) 'model': vehicle.model,
          if (vehicle.year != null) 'year': vehicle.year,
        },
        'sensorReadings': _healthReadings
            .where((reading) =>
                reading.vehicleId == vehicleId && reading.scanId == scan.id)
            .map((reading) => <String, dynamic>{
                  'key': reading.key,
                  'value': reading.value,
                  'unit': reading.unit,
                  'recordedAt': reading.recordedAt.toUtc().toIso8601String(),
                })
            .toList(),
      },
    );
  }

  // ==========================================================================
  // التسليم داخل التطبيق والنقر على إشعارات النظام
  // ==========================================================================

  void _emitInAppAlert(VehicleNotification notification) {
    if (!_inAppAlerts.isClosed) _inAppAlerts.add(notification);
  }

  void _onSystemNotificationTap(SystemNotificationTap tap) {
    if (tap.action == SystemNotificationTap.actionAcknowledge) {
      unawaited(notificationCenter.acknowledge(tap.notificationId));
      return;
    }
    unawaited(notificationCenter.markRead(tap.notificationId));
    if (_notificationOpenRequests.hasListener) {
      _notificationOpenRequests.add(tap.notificationId);
    } else {
      _pendingNotificationOpen = tap.notificationId;
    }
  }

  // ==========================================================================
  // المزامنة مع الخادم (صندوق الإرسال المؤجل)
  // ==========================================================================

  void _onNotificationPosted(VehicleNotification n) {
    final vehicleId = n.vehicleId;
    if (n.origin != NotificationOrigin.local ||
        vehicleId == null ||
        !vehicleId.startsWith('vehicle:')) {
      return;
    }
    unawaited(_enqueueSubmission(
      id: 'notification:${n.id}',
      kind: PendingSubmissionKind.notification,
      vehicleId: vehicleId,
      payload: n.toJson(),
    ));
  }

  void _onNotificationsChanged(List<VehicleNotification> items) {
    final byVehicle = <String, List<Map<String, dynamic>>>{};
    for (final n in items) {
      final vehicleId = n.vehicleId;
      if (vehicleId == null || !vehicleId.startsWith('vehicle:')) continue;
      byVehicle.putIfAbsent(vehicleId, () => <Map<String, dynamic>>[]).add(
        <String, dynamic>{
          'id': n.id,
          'read': n.read,
          if (n.acknowledgedAt != null)
            'acknowledgedAt': n.acknowledgedAt!.toUtc().toIso8601String(),
          if (n.resolvedAt != null)
            'resolvedAt': n.resolvedAt!.toUtc().toIso8601String(),
        },
      );
    }
    final stamp = DateTime.now().toUtc().microsecondsSinceEpoch;
    for (final entry in byVehicle.entries) {
      unawaited(_enqueueSubmission(
        id: 'notification-state:${entry.key}:$stamp',
        kind: PendingSubmissionKind.notificationState,
        vehicleId: entry.key,
        payload: <String, dynamic>{
          'vehicleId': entry.key,
          'updates': entry.value,
        },
      ));
    }
  }

  /// تغيّر تفعيل أنواع التنبيهات يُزامن مع التفضيلات (بتأخير بسيط).
  void _onNotificationCenterChanged() => _schedulePreferencesSync();

  void _schedulePreferencesSync() {
    if (_activeVehicleKey == null || !monitoringSettings.isLoaded) return;
    _preferencesSyncDebounce?.cancel();
    _preferencesSyncDebounce = Timer(const Duration(seconds: 3), () {
      final key = _activeVehicleKey;
      if (key == null || _disposed) return;
      final prefs = monitoringSettings.preferences;
      final payload = <String, dynamic>{
        'vehicleId': key,
        'enabledTypes': <String, bool>{
          for (final entry in notificationCenter.enabled.entries)
            entry.key.name: entry.value,
        },
        'autoDtcScan': prefs.autoDtcScan,
        'sensorMonitoring': prefs.sensorMonitoring,
        'backgroundMonitoring': prefs.backgroundMonitoring,
        'delivery': <String, dynamic>{
          'systemNotifications': prefs.systemNotifications,
          'sound': prefs.sound,
          'vibration': prefs.vibration,
          'minSystemSeverity': prefs.minSystemSeverity.name,
          'reminderMinutes': prefs.reminderInterval?.inMinutes,
        },
      };
      final signature = jsonEncode(payload);
      if (signature == _lastSyncedPreferences) return;
      _lastSyncedPreferences = signature;
      unawaited(_enqueueSubmission(
        id: 'notification-preferences:$key',
        kind: PendingSubmissionKind.notificationPreferences,
        vehicleId: key,
        payload: <String, dynamic>{
          ...payload,
          'updatedAt': DateTime.now().toUtc().toIso8601String(),
        },
      ));
    });
  }

  /// حدود خاصة بالمركبة من الخادم (مرة لكل مركبة في الجلسة).
  Future<void> _fetchServerThresholds(String vehicleKey) async {
    if (!_thresholdsFetched.add(vehicleKey)) return;
    try {
      final data = await healthBackend.getAlertThresholds(vehicleKey);
      if (data == null) return;
      final reported = data['vehicleId'] ?? data['vehicle_id'];
      if (reported != null && '$reported' != vehicleKey) return;
      final manufacturer = data['manufacturerThresholds'] ??
          data['manufacturer_thresholds'] ??
          data['thresholds'];
      await monitoringSettings.setServerThresholds(vehicleKey,
          manufacturer is Map ? Map<String, dynamic>.from(manufacturer) : null);
      // الخادم قد يرفق مقترحاً محفوظاً مسبقاً؛ وإلا يُطلب إن لم توجد مواصفات.
      final ai = data['aiSuggested'] ?? data['ai_suggested'];
      if (ai is Map) {
        await monitoringSettings.setAiReference(
            vehicleKey, Map<String, dynamic>.from(ai));
      } else if (manufacturer is! Map) {
        unawaited(_maybeFetchAiReference(vehicleKey));
      }
      final user = data['userThresholds'] ?? data['user_thresholds'];
      if (user is Map &&
          monitoringSettings.userThresholds(vehicleKey) == null) {
        // حدود ضبطها المستخدم على جهاز آخر: تُعتمد إن لم يضبط هنا شيئاً.
        await monitoringSettings.setUserThresholds(
            vehicleKey, AlertThresholds.fromJson(user));
      }
    } on HealthApiException catch (error) {
      if (!error.isEndpointUnavailable) {
        _thresholdsFetched.remove(vehicleKey);
        this.log('MONITOR: thresholds: ${error.message}');
      }
    } catch (error) {
      _thresholdsFetched.remove(vehicleKey);
      this.log('MONITOR: thresholds: $error');
    }
  }

  /// حلقة شذوذ تُرسل كحدث (إنشاء/تصاعد/استمرار/تعافٍ أو ملخص كل دقيقة
  /// كحد أقصى) — لا قراءة لكل لقطة. المعرّف نفسه يستبدل الحمولة المعلّقة.
  void _enqueueAnomalySync(SensorAnomalyRecord record) {
    if (!record.vehicleId.startsWith('vehicle:')) return;
    unawaited(_enqueueSubmission(
      id: 'sensor-anomaly:${record.id}',
      kind: PendingSubmissionKind.sensorAnomaly,
      vehicleId: record.vehicleId,
      payload: record.toJson(),
    ));
  }

  /// سجل الشذوذ من الخادم (أجهزة أخرى) — مرة لكل مركبة في الجلسة.
  Future<void> _fetchRemoteAnomalies(String vehicleKey) async {
    if (!_anomaliesFetched.add(vehicleKey)) return;
    try {
      final items = await healthBackend.getSensorAnomalies(vehicleKey);
      await anomalyTracker.mergeRemote(vehicleKey, items);
    } on HealthApiException catch (error) {
      if (!error.isEndpointUnavailable) {
        _anomaliesFetched.remove(vehicleKey);
        this.log('MONITOR: anomalies: ${error.message}');
      }
    } catch (error) {
      _anomaliesFetched.remove(vehicleKey);
      this.log('MONITOR: anomalies: $error');
    }
  }

  /// نطاقات مرجعية وحدود مقترحة بالذكاء الاصطناعي **على الخادم** (Gemini
  /// لا يُستدعى من التطبيق). تُطلب فقط حين لا تتوفر مواصفات الشركة
  /// المصنّعة، ومرة كل 30 يوماً كحد أقصى لكل مركبة.
  Future<void> _maybeFetchAiReference(String vehicleKey) async {
    final fetched = monitoringSettings.aiReferenceFetchedAt(vehicleKey);
    if (fetched != null &&
        DateTime.now().toUtc().difference(fetched) < const Duration(days: 30)) {
      return;
    }
    try {
      final suggestion = await healthBackend.suggestSensorReference(
        vehicleKey,
        <String, dynamic>{
          'vehicleId': vehicleKey,
          'supportedSensors': <String>[
            for (final pid in _liveSupportedPids ?? const <int>{})
              if (PidCatalog.of(pid)?.key case final key?) key,
          ]..sort(),
          'protocol': _liveIsCan ? 'can' : null,
        },
      );
      aiUsage.used();
      if (suggestion != null) {
        await monitoringSettings.setAiReference(vehicleKey, suggestion);
        _liveAlerts.reset(vehicleKey);
      }
    } on HealthApiException catch (error) {
      if (!error.isEndpointUnavailable) {
        this.log('MONITOR: ai reference: ${error.message}');
      }
    } catch (error) {
      this.log('MONITOR: ai reference: $error');
    }
  }

  void _enqueueVehicleImageSync(VehicleImageSyncRequest request) {
    unawaited(_enqueueSubmission(
      id: 'vehicle-image:${request.vehicleKey}',
      kind: PendingSubmissionKind.vehicleImage,
      vehicleId: request.vehicleKey,
      payload: request.toJson(),
    ));
  }

  Future<void> _sendMonitoringSubmission(PendingSubmission item) async {
    switch (item.kind) {
      case PendingSubmissionKind.notification:
        await healthBackend.submitNotification(item.vehicleId, item.payload);
        return;
      case PendingSubmissionKind.notificationState:
        final updates = <Map<String, dynamic>>[
          for (final update in (item.payload['updates'] as List?) ?? const [])
            if (update is Map) Map<String, dynamic>.from(update),
        ];
        await healthBackend.updateNotificationStates(item.vehicleId, updates);
        return;
      case PendingSubmissionKind.notificationPreferences:
        await healthBackend.putNotificationPreferences(
            item.vehicleId, item.payload);
        return;
      case PendingSubmissionKind.alertThresholds:
        await healthBackend.putAlertThresholds(item.vehicleId, item.payload);
        return;
      case PendingSubmissionKind.sensorAnomaly:
        await healthBackend.upsertSensorAnomaly(item.vehicleId, item.payload);
        return;
      case PendingSubmissionKind.vehicleImage:
        final request = VehicleImageSyncRequest.fromJson(item.payload);
        if (request == null || request.vehicleKey != item.vehicleId) {
          throw const HealthApiException(
            'طلب مزامنة صورة المركبة غير صالح.',
            kind: HealthApiErrorKind.validation,
          );
        }
        await vehicleImages.performSync(request);
        return;
    }
  }

  // ==========================================================================
  // المراقبة في الخلفية (خدمة أمامية على Android)
  // ==========================================================================

  static const Duration _backgroundGrace = Duration(minutes: 10);

  /// مزامنة متسلسلة: طلبات متزامنة كثيرة (اتصال، مراقبة، تفضيلات) لا تبدأ
  /// الخدمة مرتين ولا تتسابق على إيقافها (قفل التشغيل لا يتسرب).
  Future<void> _syncBackground() async {
    if (_disposed || !backgroundHost.supported) return;
    if (_backgroundSyncBusy) {
      _backgroundSyncAgain = true;
      return;
    }
    _backgroundSyncBusy = true;
    try {
      do {
        _backgroundSyncAgain = false;
        await _syncBackgroundOnce();
      } while (_backgroundSyncAgain && !_disposed);
    } finally {
      _backgroundSyncBusy = false;
    }
  }

  Future<void> _syncBackgroundOnce() async {
    if (_disposed) return;
    final host = backgroundHost;
    final prefs = monitoringSettings.preferences;
    final now = DateTime.now();
    if (connected) {
      _backgroundDisconnectedSince = null;
      _backgroundGraceTimer?.cancel();
      _backgroundGraceTimer = null;
    } else if (host.running && _backgroundDisconnectedSince == null) {
      // انقطاع غير مقصود: مهلة لإعادة الاتصال التلقائي ثم إيقاف الخدمة
      // حتى لا يبقى قفل التشغيل نشطاً والمركبة بعيدة.
      _backgroundDisconnectedSince = now;
      _backgroundGraceTimer?.cancel();
      _backgroundGraceTimer =
          Timer(_backgroundGrace, () => unawaited(_syncBackground()));
    }
    final withinGrace = connected ||
        (_backgroundDisconnectedSince != null &&
            now.difference(_backgroundDisconnectedSince!) < _backgroundGrace);
    final wanted = prefs.backgroundMonitoring &&
        prefs.anyMonitoring &&
        _hasRegisteredVehicle &&
        !vehicleUnsupported &&
        !_userRequestedDisconnect &&
        withinGrace &&
        (monitor.running || host.running);
    if (!wanted) {
      if (host.running) {
        await host.stop();
        _backgroundText = null;
        notifyListeners();
      }
      return;
    }
    final status = monitoringStatus;
    final last = monitor.lastDtcScanAt?.toLocal();
    final text = [
      batterySaving && status.status == MonitoringStatus.active
          ? 'توفير البطارية: المحرك متوقف'
          : status.status.label,
      if (last != null)
        'آخر فحص للأعطال ${last.hour.toString().padLeft(2, '0')}:'
            '${last.minute.toString().padLeft(2, '0')}',
    ].join(' • ');
    const title = 'DriveScope يراقب مركبتك';
    if (!host.running) {
      if (prefs.systemNotifications && !_notificationPermissionAsked) {
        _notificationPermissionAsked = true;
        await systemNotifier.requestPermission();
      }
      if (await host.start(title: title, text: text)) {
        _backgroundText = text;
        notifyListeners();
      }
      return;
    }
    if (text != _backgroundText) {
      _backgroundText = text;
      await host.update(title: title, text: text);
    }
  }
}
