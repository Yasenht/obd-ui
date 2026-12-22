import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/account.dart';
import '../models/fleet.dart';
import '../models/vehicle_notification.dart';
import '../services/access_policy.dart';
import '../services/fleet_api.dart';
import '../services/health_backend_api.dart';

/// بيانات تُحمَّل من الخادم، مع حالتها. البيانات السابقة تبقى ظاهرة أثناء
/// التحديث وبعد فشله، ومعها وقتها.
@immutable
class Loadable<T> {
  const Loadable({this.data, this.error, this.loading = false, this.at});

  final T? data;
  final HealthApiException? error;
  final bool loading;

  /// وقت وصول [data].
  final DateTime? at;

  /// الخادم لا يوفر هذه الخدمة بعد.
  bool get unavailable => error?.isEndpointUnavailable ?? false;

  Loadable<T> get asLoading => Loadable(data: data, loading: true, at: at);
  Loadable<T> failed(HealthApiException error) =>
      Loadable(data: data, error: error, at: at);
}

/// قائمة مرقّمة مع بحث.
@immutable
class FleetList<T> {
  const FleetList(this.items, {this.total, this.more = false});

  final List<T> items;
  final int? total;
  final bool more;
}

/// الأساطيل التي يصل إليها الحساب، والأسطول المفتوح وبياناته.
///
/// يُبنى لحساب واحد مع `AppController` ويُتلف معه. كل رد يُقارن بالأسطول الذي
/// طُلب له: رد متأخر لأسطول سابق يُهمل.
class FleetController extends ChangeNotifier {
  FleetController({
    required this.api,
    required UserAccount? Function() account,
    required Future<void> Function() refreshAccount,
    required Future<SharedPreferences> Function() preferences,
    DateTime Function()? clock,
  })  : _account = account,
        _refreshAccount = refreshAccount,
        _preferences = preferences,
        now = clock ?? DateTime.now;

  static const int pageSize = 30;
  static const Duration pollInterval = Duration(seconds: 30);
  static const String _selectedKey = 'selected_fleet_v1';
  static const String _cacheKey = 'fleet_cache_v1';

  final FleetApi api;
  final UserAccount? Function() _account;
  final Future<void> Function() _refreshAccount;
  final Future<SharedPreferences> Function() _preferences;
  final DateTime Function() now;

  String? _selectedId;
  bool _disposed = false;
  int _generation = 0;
  Timer? _poll;
  int _watchers = 0;

  Loadable<Fleet> fleet = const Loadable();
  Loadable<FleetOverview> overview = const Loadable();
  Loadable<FleetList<FleetVehicle>> vehicles = const Loadable();
  Loadable<FleetList<FleetMember>> members = const Loadable();
  Loadable<FleetList<VehicleAssignment>> assignments = const Loadable();
  Loadable<List<VehicleNotification>> alerts = const Loadable();
  Loadable<FleetReport> report = const Loadable();
  Loadable<FleetList<FleetAuditEntry>> audit = const Loadable();

  String _search = '';
  String get search => _search;
  FleetVehicleState? _filter;
  FleetVehicleState? get filter => _filter;

  /// سيارات عُرف أنها من الأسطول المفتوح (لعضويات «كل السيارات»).
  final Map<String, Set<String>> _known = {};

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  // ---- العضويات ----

  List<FleetMembership> get memberships => [
        ...?_account()?.memberships.where((m) => m.active),
      ];

  FleetMembership? get membership =>
      memberships.where((m) => m.fleetId == _selectedId).firstOrNull ??
      memberships.firstOrNull;

  String? get fleetId => membership?.fleetId;

  bool can(FleetPermission permission) => membership?.can(permission) ?? false;

  bool get canCreate => _account()?.canCreateFleet ?? false;

  AccessPolicy accessTo(String? vehicleId) => AccessPolicy.resolve(
        _account(),
        vehicleId,
        inFleet: (fleet, vehicle) => _known[fleet]?.contains(vehicle),
      );

  /// تخزين الهاتف هنا للراحة فقط: تعطّله لا يوقف بيانات الخادم.
  Future<void> _stored(FutureOr<void> Function(SharedPreferences) use) async {
    try {
      await use(await _preferences());
    } on Object catch (error) {
      debugPrint('FleetController: storage unavailable ($error)');
    }
  }

  Future<void> load() async {
    await _stored((prefs) {
      _selectedId = textOrNull(prefs.get(_selectedKey));
      _readCache(prefs);
    });
    _notify();
  }

  /// تغيّر الحساب أو عضوياته: أسطول أُلغي الوصول إليه يختفي ببياناته.
  Future<void> onAccountChanged() async {
    final ids = {for (final m in memberships) m.fleetId};
    _known.removeWhere((id, _) => !ids.contains(id));
    if (_loadedFor != null && _loadedFor != fleetId) {
      _clear();
      _cache = {};
      await _stored((prefs) async => prefs.remove(_cacheKey));
    }
    _notify();
  }

  String? _loadedFor;

  Future<void> select(String id) async {
    if (id == fleetId) return;
    _selectedId = id;
    _clear();
    _notify();
    await _stored((prefs) async => prefs.setString(_selectedKey, id));
    await refresh();
  }

  void _clear() {
    _generation++;
    _loadedFor = null;
    fleet = const Loadable();
    overview = const Loadable();
    vehicles = const Loadable();
    members = const Loadable();
    assignments = const Loadable();
    alerts = const Loadable();
    report = const Loadable();
    audit = const Loadable();
    _extra.clear();
    _search = '';
    _filter = null;
  }

  // ---- التحميل ----

  /// يشغّل الطلب ويهمل نتيجته إن تبدّل الأسطول. [set] يستقبل كل حالة.
  Future<void> _run<T>(
    Loadable<T> Function() get,
    void Function(Loadable<T>) set,
    Future<T> Function(String fleetId) request,
  ) async {
    final id = fleetId;
    if (id == null) return;
    final generation = _generation;
    _loadedFor = id;
    // الشاشات تطلب التحميل أثناء بنائها، والإشعار وقتها ممنوع.
    await Future<void>.value();
    if (_disposed || generation != _generation) return;
    set(get().asLoading);
    _notify();
    try {
      final data = await request(id);
      if (_disposed || generation != _generation) return;
      set(Loadable(data: data, at: now()));
    } on HealthApiException catch (error) {
      if (_disposed || generation != _generation) return;
      set(get().failed(error));
      // العضوية تغيّرت على الخادم: تُحدَّث هنا أيضاً.
      if (error.statusCode == 403 || error.isResourceNotFound) {
        unawaited(_refreshAccount());
      }
    }
    _notify();
  }

  Future<void> refresh() async {
    await Future.wait([
      loadFleet(),
      loadVehicles(),
      if (can(FleetPermission.viewStatistics)) loadOverview(),
    ]);
  }

  Future<void> loadFleet() =>
      _run(() => fleet, (v) => fleet = v, (id) => api.get(id));

  Future<void> loadOverview() =>
      _run(() => overview, (v) => overview = v, (id) async {
        final json = await api.overviewJson(id);
        unawaited(_writeCache(id, 'overview', json));
        return FleetOverview.fromJson(json);
      });

  int _vehicleQuery = 0;

  Future<void> loadVehicles({bool more = false}) {
    final previous = vehicles.data;
    final offset = more ? previous?.items.length ?? 0 : 0;
    final query = ++_vehicleQuery;
    final search = _search, filter = _filter;
    return _run(() => vehicles, (v) {
      // بحث أحدث بدأ: نتيجة القديم لا تحل محله.
      if (query == _vehicleQuery) vehicles = v;
    }, (id) async {
      final data = await api.vehiclesJson(id,
          limit: pageSize, offset: offset, search: search, state: filter);
      final page = FleetApi.vehiclesPage(data, pageSize, offset);
      (_known[id] ??= {}).addAll(page.items.map((v) => v.id));
      if (offset == 0 && search.isEmpty && filter == null) {
        unawaited(_writeCache(id, 'vehicles', data));
      }
      return _merge(previous, page, more, (v) => v.id);
    });
  }

  static FleetList<T> _merge<T>(FleetList<T>? previous, HealthApiPage<T> page,
      bool more, String Function(T) idOf) {
    final seen = <String>{};
    final items = [
      if (more) ...?previous?.items,
      ...page.items,
    ].where((item) => seen.add(idOf(item))).toList();
    return FleetList(items,
        total: page.totalCount,
        more: page.hasMore ?? page.items.length >= page.limit);
  }

  void setQuery({String? search, FleetVehicleState? filter, bool all = false}) {
    _search = search?.trim() ?? _search;
    _filter = all ? null : filter ?? _filter;
    unawaited(loadVehicles());
  }

  int _memberQuery = 0;

  Future<void> loadMembers({bool more = false, String? search}) {
    final previous = members.data;
    final offset = more ? previous?.items.length ?? 0 : 0;
    final query = ++_memberQuery;
    return _run(() => members, (v) {
      if (query == _memberQuery) members = v;
    },
        (id) async => _merge(
            previous,
            await api.members(id,
                limit: pageSize, offset: offset, search: search),
            more,
            (m) => m.id));
  }

  int _assignmentQuery = 0;

  Future<void> loadAssignments(
      {String? vehicleId, bool history = false, bool more = false}) {
    final previous = assignments.data;
    final offset = more ? previous?.items.length ?? 0 : 0;
    final query = ++_assignmentQuery;
    // «الحالية» و«السابقة» قائمتان: لا تظهر إحداهما تحت عنوان الأخرى.
    if (!more) assignments = const Loadable();
    return _run(() => assignments, (v) {
      if (query == _assignmentQuery) assignments = v;
    },
        (id) async => _merge(
            previous,
            await api.assignments(id,
                limit: pageSize,
                offset: offset,
                vehicleId: vehicleId,
                history: history),
            more,
            (a) => a.id));
  }

  Future<void> loadAlerts() =>
      _run(() => alerts, (v) => alerts = v, (id) async {
        final at = now();
        final items = [
          for (final json in await api.alerts(id))
            if (VehicleNotification.fromJson(json,
                    forceOrigin: NotificationOrigin.backend,
                    fallbackCreatedAt: at)
                case final alert?)
              alert,
        ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        // حالة واحدة لم تتغير = تنبيه واحد، الأحدث.
        final seen = <String>{};
        final unique = items
            .where((a) => seen.add('${a.vehicleId}|${a.dedupeKey}'))
            .toList();
        await _loadAlertVehicles(id, unique);
        return unique;
      });

  final Map<String, FleetVehicle> _extra = {};

  /// سيارة معروفة بمعرّفها، ولو لم تكن في الصفحة المحمّلة.
  FleetVehicle? vehicleById(String? vehicleId) {
    final id = vehicleId?.replaceFirst('vehicle:', '');
    return vehicles.data?.items.where((v) => v.id == id).firstOrNull ??
        _extra[id];
  }

  /// سيارات التنبيهات التي ليست في الصفحة الأولى، بحد معقول.
  Future<void> _loadAlertVehicles(
      String fleet, List<VehicleNotification> items) async {
    final missing = {
      for (final alert in items)
        if (alert.vehicleId case final id? when vehicleById(id) == null)
          id.replaceFirst('vehicle:', ''),
    }.take(10);
    await Future.wait(missing.map((id) async {
      try {
        _extra[id] = await api.vehicle(fleet, id);
        (_known[fleet] ??= {}).add(id);
      } on HealthApiException {
        // تبقى «سيارة غير معروفة».
      }
    }));
  }

  Future<void> loadReport(DateTime from, DateTime to) =>
      _run(() => report, (v) => report = v, (id) => api.report(id, from, to));

  Future<void> loadAudit({bool more = false}) {
    final previous = audit.data;
    final offset = more ? previous?.items.length ?? 0 : 0;
    return _run(
        () => audit,
        (v) => audit = v,
        (id) async => _merge(
            previous,
            await api.audit(id, limit: pageSize, offset: offset),
            more,
            (e) => e.id));
  }

  // ---- التحديث الدوري: أثناء ظهور شاشة تحتاجه فقط ----

  void watch() {
    if (++_watchers > 1) return;
    _poll = Timer.periodic(pollInterval, (_) {
      // الصفحات اللاحقة لا تُعاد إلى الأولى تحت إصبع المستخدم.
      if (!vehicles.loading && (vehicles.data?.items.length ?? 0) <= pageSize) {
        unawaited(loadVehicles());
      }
      if (!overview.loading && can(FleetPermission.viewStatistics)) {
        unawaited(loadOverview());
      }
    });
  }

  void unwatch() {
    if (_watchers == 0 || --_watchers > 0) return;
    _poll?.cancel();
    _poll = null;
  }

  // ---- التعديل: لا يُعرض نجاح قبل تأكيد الخادم ----

  static final Random _random = Random.secure();

  /// مفتاح يمنع تكرار العملية إن أُعيد إرسالها.
  static String newRequestId(String prefix) =>
      '$prefix-${List.generate(16, (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';

  Future<Fleet> create(FleetDraft draft, String requestId) async {
    final created = await api.create(draft, requestId: requestId);
    // العضوية والصلاحيات يقررهما الخادم.
    await _refreshAccount();
    await select(created.id);
    return created;
  }

  Future<void> update(FleetDraft draft) async {
    final current = fleet.data!;
    fleet = Loadable(data: await api.update(current, draft), at: now());
    _notify();
    unawaited(_refreshAccount());
  }

  Future<void> addVehicle(String vehicleId,
      {String? plate, String? color, String? notes}) async {
    final id = fleetId!;
    await api.addVehicle(id, vehicleId,
        plate: plate, color: color, notes: notes);
    await refresh();
  }

  Future<void> updateVehicle(FleetVehicle vehicle,
      {String? plate,
      String? color,
      String? notes,
      required bool operational}) async {
    await api.updateVehicle(fleetId!, vehicle.id,
        plate: plate, color: color, notes: notes, operational: operational);
    await loadVehicles();
  }

  Future<void> removeVehicle(String vehicleId) async {
    final id = fleetId!;
    await api.removeVehicle(id, vehicleId);
    _known[id]?.remove(vehicleId);
    await refresh();
  }

  Future<FleetInvitation?> createMember(
      FleetMemberDraft draft, String requestId) async {
    final invitation =
        await api.createMember(fleetId!, draft, requestId: requestId);
    unawaited(loadMembers());
    return invitation;
  }

  Future<void> updateMember(FleetMember member,
      {required FleetRole role,
      required Set<FleetPermission> permissions,
      required Set<String>? vehicleIds}) async {
    await api.updateMember(fleetId!, member.id,
        role: role, permissions: permissions, vehicleIds: vehicleIds);
    await loadMembers();
  }

  Future<void> setMemberActive(FleetMember member, bool active) async {
    await api.setMemberActive(fleetId!, member.id, active);
    await loadMembers();
  }

  Future<FleetInvitation?> resetMemberAccess(FleetMember member) async {
    final invitation = await api.resetMemberAccess(fleetId!, member.id);
    unawaited(loadMembers());
    return invitation;
  }

  Future<void> assign(
      {required String vehicleId,
      required String memberId,
      required DateTime startsAt,
      DateTime? endsAt,
      required String requestId}) async {
    await api.assign(fleetId!,
        vehicleId: vehicleId,
        memberId: memberId,
        startsAt: startsAt,
        endsAt: endsAt,
        requestId: requestId);
    await Future.wait([loadAssignments(), loadVehicles()]);
  }

  Future<void> endAssignment(String assignmentId) async {
    await api.endAssignment(fleetId!, assignmentId);
    await Future.wait([loadAssignments(), loadVehicles()]);
  }

  /// ما يستطيع المستخدم الحالي منحه: لا أكثر مما يملك، ولا فوق حد الدور.
  Set<FleetPermission> grantable(FleetRole role) =>
      FleetPermission.ceiling(role)
          .intersection(membership?.permissions ?? const {});

  /// الأدوار التي يستطيع إنشاءها. المالك واحد، ولا ينشئ مدير مديراً.
  List<FleetRole> get creatableRoles => switch (membership?.role) {
        FleetRole.owner => const [
            FleetRole.driver,
            FleetRole.manager,
            FleetRole.viewer
          ],
        FleetRole.manager => const [FleetRole.driver, FleetRole.viewer],
        _ => const [],
      };

  /// لا يعدّل المدير مالكاً ولا مديراً مثله.
  bool canManage(FleetMember member) =>
      can(FleetPermission.manageUsers) && creatableRoles.contains(member.role);

  // ---- نسخة للعرض بلا إنترنت (لهذا الحساب وحده، بلا مواقع) ----

  Map<String, dynamic> _cache = {};

  void _readCache(SharedPreferences prefs) {
    final raw = prefs.get(_cacheKey);
    final id = fleetId;
    if (raw is! String || id == null) return;
    try {
      final json = mapOrNull(jsonDecode(raw));
      if (json?['fleetId'] != id) return;
      _cache = json!;
      final at = utcOrNull(json['at']);
      if (json['vehicles'] case final Object data) {
        final page = FleetApi.vehiclesPage(data, pageSize, 0);
        (_known[id] ??= {}).addAll(page.items.map((v) => v.id));
        vehicles =
            Loadable(data: _merge(null, page, false, (v) => v.id), at: at);
      }
      if (mapOrNull(json['overview']) case final data?) {
        overview = Loadable(data: FleetOverview.fromJson(data), at: at);
      }
      _loadedFor = id;
    } on Exception {
      _cache = {};
    }
  }

  Future<void> _writeCache(String id, String part, dynamic data) async {
    if (_cache['fleetId'] != id) _cache = {'fleetId': id};
    _cache[part] = _withoutLocation(data);
    _cache['at'] = now().toUtc().toIso8601String();
    await _stored(
        (prefs) async => prefs.setString(_cacheKey, jsonEncode(_cache)));
  }

  static Object? _withoutLocation(Object? value) => switch (value) {
        final Map<Object?, Object?> map => {
            for (final MapEntry(:key, :value) in map.entries)
              if (key != 'location') '$key': _withoutLocation(value),
          },
        final List<Object?> list => [
            for (final item in list) _withoutLocation(item)
          ],
        _ => value,
      };

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _poll?.cancel();
    super.dispose();
  }
}
