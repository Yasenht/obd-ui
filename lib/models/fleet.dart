/// الأسطول والأدوار والصلاحيات كما يعيدها الخادم.
///
/// الخادم هو الحَكم في كل طلب. ما هنا للعرض، ولمنع التطبيق من طلب ما لا يملكه
/// المستخدم. المرجع: FLEET_ROLES_AND_PERMISSIONS.md.
library;

import 'package:flutter/foundation.dart';

import 'account.dart';
import 'vehicle_management.dart';

enum FleetRole {
  owner,
  manager,
  driver,
  viewer;

  /// دور مجهول = أقل صلاحية، لا أعلاها.
  static FleetRole parse(Object? raw) =>
      values.where((role) => role.name == raw).firstOrNull ?? viewer;
}

enum FleetPermissionGroup {
  vehicle,
  diagnostics,
  maintenance,
  trips,
  tools,
  administration
}

enum FleetPermission {
  viewVehicle('vehicle.view', FleetPermissionGroup.vehicle),
  editVehicle('vehicle.edit', FleetPermissionGroup.vehicle),
  updateOdometer('odometer.update', FleetPermissionGroup.vehicle),
  runDiagnostics('diagnostics.run', FleetPermissionGroup.diagnostics),
  readDtc('dtc.read', FleetPermissionGroup.diagnostics),
  clearDtc('dtc.clear', FleetPermissionGroup.diagnostics, sensitive: true),
  viewLiveData('live.view', FleetPermissionGroup.diagnostics),
  viewDiagnosticHistory(
      'diagnostics.history', FleetPermissionGroup.diagnostics),
  viewHealthHistory('health.history', FleetPermissionGroup.diagnostics),
  viewMaintenance('maintenance.view', FleetPermissionGroup.maintenance),
  createMaintenance('maintenance.create', FleetPermissionGroup.maintenance),
  recordTrips('trips.record', FleetPermissionGroup.trips),
  viewRoutes('routes.view', FleetPermissionGroup.trips, sensitive: true),
  viewFuel('fuel.view', FleetPermissionGroup.trips),
  useAssistant('assistant.use', FleetPermissionGroup.tools),
  generateReports('reports.generate', FleetPermissionGroup.tools),
  useGarage('garage.use', FleetPermissionGroup.tools),
  manageUsers('fleet.users.manage', FleetPermissionGroup.administration,
      sensitive: true),
  manageVehicles('fleet.vehicles.manage', FleetPermissionGroup.administration,
      sensitive: true),
  manageAssignments(
      'fleet.assignments.manage', FleetPermissionGroup.administration,
      sensitive: true),
  viewStatistics('fleet.stats.view', FleetPermissionGroup.administration),
  exportReports('fleet.reports.export', FleetPermissionGroup.administration),
  viewAudit('fleet.audit.view', FleetPermissionGroup.administration);

  const FleetPermission(this.code, this.group, {this.sensitive = false});

  final String code;
  final FleetPermissionGroup group;

  /// يطلب تأكيداً عند منحه.
  final bool sensitive;

  static Set<FleetPermission> parseAll(Object? raw) => raw is! List
      ? const {}
      : {
          for (final permission in values)
            if (raw.contains(permission.code)) permission,
        };

  /// الحد الأعلى لكل دور. لا تُمنح صلاحية خارجه ولو طلبها المالك.
  static Set<FleetPermission> ceiling(FleetRole role) => switch (role) {
        FleetRole.owner => values.toSet(),
        FleetRole.manager => values.toSet(),
        FleetRole.driver => {
            for (final permission in values)
              if (permission.group != FleetPermissionGroup.administration)
                permission,
          },
        FleetRole.viewer => const {
            viewVehicle,
            viewLiveData,
            readDtc,
            viewDiagnosticHistory,
            viewHealthHistory,
            viewMaintenance,
            viewRoutes,
            viewFuel,
            generateReports,
            viewStatistics,
            exportReports,
          },
      };

  /// ما يُختار مسبقاً عند إنشاء مستخدم. لا تتضمن الصلاحيات الحساسة.
  static Set<FleetPermission> defaults(FleetRole role) => switch (role) {
        FleetRole.owner => values.toSet(),
        FleetRole.manager => {
            for (final permission in values)
              if (!permission.sensitive) permission,
          },
        FleetRole.driver => const {
            viewVehicle,
            updateOdometer,
            runDiagnostics,
            readDtc,
            viewLiveData,
            viewHealthHistory,
            viewMaintenance,
            recordTrips,
            useGarage,
          },
        FleetRole.viewer => const {
            viewVehicle,
            viewHealthHistory,
            viewMaintenance,
            generateReports,
          },
      };
}

/// عضوية الحساب الحالي في أسطول: دوره وصلاحياته وسياراته.
@immutable
class FleetMembership {
  const FleetMembership({
    required this.fleetId,
    required this.fleetName,
    required this.role,
    required this.permissions,
    this.vehicleIds,
    this.active = true,
  });

  final String fleetId;
  final String fleetName;
  final FleetRole role;
  final Set<FleetPermission> permissions;

  /// السيارات المسندة. null = كل سيارات الأسطول (المالك، أو مدير غير مقيّد).
  final Set<String>? vehicleIds;
  final bool active;

  bool can(FleetPermission permission) =>
      active && permissions.contains(permission);

  static FleetMembership? fromJson(Object? raw) {
    final json = mapOrNull(raw);
    final id = textOrNull(json?['fleetId']);
    if (json == null || id == null) return null;
    final role = FleetRole.parse(json['role']);
    final vehicles = json['vehicleIds'];
    return FleetMembership(
      fleetId: id,
      fleetName: textOrNull(json['fleetName']) ?? id,
      role: role,
      // الخادم يرسل الصلاحيات الفعلية دائماً، حتى للمالك.
      permissions: FleetPermission.parseAll(json['permissions'])
          .intersection(FleetPermission.ceiling(role)),
      vehicleIds: json['allVehicles'] == true
          ? null
          : {if (vehicles is List) ...vehicles.map(textOrNull).nonNulls},
      active: json['status'] == 'active',
    );
  }

  Map<String, dynamic> toJson() => {
        'fleetId': fleetId,
        'fleetName': fleetName,
        'role': role.name,
        'permissions': [for (final p in permissions) p.code],
        'allVehicles': vehicleIds == null,
        if (vehicleIds != null) 'vehicleIds': vehicleIds!.toList(),
        'status': active ? 'active' : 'suspended',
      };
}

@immutable
class Fleet {
  const Fleet({
    required this.id,
    required this.name,
    this.organization,
    this.description,
    this.contactEmail,
    this.contactPhone,
    this.businessType,
    this.logoUrl,
    this.ownerName,
    this.active = true,
    this.version,
  });

  final String id;
  final String name;
  final String? organization;
  final String? description;
  final String? contactEmail;
  final String? contactPhone;
  final String? businessType;
  final String? logoUrl;
  final String? ownerName;
  final bool active;

  /// لكشف تعديلين متزامنين (`If-Match`).
  final int? version;

  static Fleet? fromJson(Object? raw) {
    final json = mapOrNull(raw);
    final id = textOrNull(json?['id']);
    final name = textOrNull(json?['name']);
    if (json == null || id == null || name == null) return null;
    return Fleet(
      id: id,
      name: name,
      organization: textOrNull(json['organization']),
      description: textOrNull(json['description']),
      contactEmail: textOrNull(json['contactEmail']),
      contactPhone: textOrNull(json['contactPhone']),
      businessType: textOrNull(json['businessType']),
      logoUrl: textOrNull(json['logoUrl']),
      ownerName: textOrNull(mapOrNull(json['owner'])?['displayName']),
      active: json['status'] == 'active',
      version: intOrNull(json['version']),
    );
  }
}

/// ما يُدخله المستخدم عند إنشاء الأسطول أو تعديله.
@immutable
class FleetDraft {
  const FleetDraft({
    required this.name,
    this.organization,
    this.description,
    this.contactEmail,
    this.contactPhone,
    this.businessType,
  });

  final String name;
  final String? organization;
  final String? description;
  final String? contactEmail;
  final String? contactPhone;
  final String? businessType;

  static const List<String> businessTypes = [
    'personal',
    'transport',
    'delivery',
    'taxi',
    'rental',
    'construction',
    'services',
    'government',
    'other',
  ];

  Map<String, dynamic> toJson() => {
        'name': name,
        'organization': organization,
        'description': description,
        'contactEmail': contactEmail,
        'contactPhone': contactPhone,
        'businessType': businessType,
      };
}

/// عمر آخر بيانات وصلت من سيارة.
enum DataFreshness {
  live,
  recent,
  historical,
  stale,
  unavailable;

  /// أطول من فترة إرسال الواقفة (دقيقتان): سيارة واقفة متصلة لا تتذبذب.
  static const Duration liveWithin = Duration(seconds: 150);
  static const Duration recentWithin = Duration(minutes: 15);
  static const Duration historicalWithin = Duration(hours: 24);

  static DataFreshness of(DateTime? at, DateTime now) {
    if (at == null) return unavailable;
    final age = now.toUtc().difference(at.toUtc());
    if (age <= liveWithin) return live;
    if (age <= recentWithin) return recent;
    return age <= historicalWithin ? historical : stale;
  }
}

/// حالة بطاقة السيارة، من الأخطر إلى الأقل. «سليمة» تحتاج دليلاً حديثاً.
enum FleetVehicleState {
  critical,
  warning,
  maintenance,
  healthy,
  disconnected,
  unavailable,
}

enum FleetMotion { moving, stationary, unknown }

@immutable
class FleetLocation {
  const FleetLocation({
    required this.latitude,
    required this.longitude,
    required this.at,
    this.speedKmh,
    this.heading,
  });

  final double latitude;
  final double longitude;
  final DateTime at;
  final double? speedKmh;
  final double? heading;

  static FleetLocation? fromJson(Object? raw) {
    final json = mapOrNull(raw);
    final lat = doubleOrNull(json?['lat']);
    final lng = doubleOrNull(json?['lng']);
    final at = utcOrNull(json?['at']);
    if (json == null || lat == null || lng == null || at == null) return null;
    if (lat.abs() > 90 || lng.abs() > 180 || (lat == 0 && lng == 0)) {
      return null;
    }
    return FleetLocation(
      latitude: lat,
      longitude: lng,
      at: at,
      speedKmh: doubleOrNull(json['speedKmh']),
      heading: doubleOrNull(json['heading']),
    );
  }
}

/// سيارة في الأسطول مع ملخص حالتها. null في أي رقم = لا بيانات، وليس صفراً.
@immutable
class FleetVehicle {
  const FleetVehicle({
    required this.vehicle,
    this.plate,
    this.color,
    this.drivers = const [],
    this.operational = true,
    this.notes,
    this.obdDeviceId,
    this.odometerKm,
    this.fuelPercent,
    this.healthScore,
    this.healthAt,
    this.activeFaults,
    this.criticalFaults,
    this.overdueMaintenance,
    this.dueMaintenance,
    this.nextMaintenanceTitle,
    this.nextMaintenanceKm,
    this.nextMaintenanceAt,
    this.motion = FleetMotion.unknown,
    this.lastDataAt,
    this.location,
  });

  final Vehicle vehicle;
  final String? plate;
  final String? color;
  final List<FleetMemberRef> drivers;
  final bool operational;
  final String? notes;
  final String? obdDeviceId;
  final double? odometerKm;
  final double? fuelPercent;
  final int? healthScore;
  final DateTime? healthAt;
  final int? activeFaults;
  final int? criticalFaults;
  final int? overdueMaintenance;
  final int? dueMaintenance;
  final String? nextMaintenanceTitle;
  final double? nextMaintenanceKm;
  final DateTime? nextMaintenanceAt;
  final FleetMotion motion;
  final DateTime? lastDataAt;
  final FleetLocation? location;

  String get id => vehicle.id;

  String get description =>
      [vehicle.make, vehicle.model, vehicle.year].nonNulls.join(' ');

  DataFreshness freshness(DateTime now) => DataFreshness.of(lastDataAt, now);

  bool connected(DateTime now) => freshness(now) == DataFreshness.live;

  /// الحركة تُعرض لبيانات حية فقط: آخر سرعة من أمس ليست حركة.
  FleetMotion motionNow(DateTime now) =>
      connected(now) ? motion : FleetMotion.unknown;

  /// عطل حرج معروف يبقى حرجاً ولو انقطعت السيارة. أما «سليمة» فتحتاج عدد
  /// أعطال معروفاً وبيانات خلال يوم: الصمت ليس سلامة.
  FleetVehicleState state(DateTime now) {
    if ((criticalFaults ?? 0) > 0) return FleetVehicleState.critical;
    if ((activeFaults ?? 0) > 0) return FleetVehicleState.warning;
    if ((overdueMaintenance ?? 0) > 0 || (dueMaintenance ?? 0) > 0) {
      return FleetVehicleState.maintenance;
    }
    final age = freshness(now);
    if (age == DataFreshness.unavailable || activeFaults == null) {
      return FleetVehicleState.unavailable;
    }
    return age == DataFreshness.stale
        ? FleetVehicleState.disconnected
        : FleetVehicleState.healthy;
  }

  static FleetVehicle? fromJson(Object? raw) {
    final json = mapOrNull(raw);
    final vehicleJson = mapOrNull(json?['vehicle']);
    if (json == null || vehicleJson == null) return null;
    final vehicle = Vehicle.fromJson(vehicleJson);
    if (vehicle.id.isEmpty) return null;
    final drivers = json['drivers'];
    final score = intOrNull(json['healthScore']);
    return FleetVehicle(
      vehicle: vehicle,
      plate: textOrNull(json['plate']),
      color: textOrNull(json['color']),
      drivers: [
        if (drivers is List) ...drivers.map(FleetMemberRef.fromJson).nonNulls,
      ],
      operational: json['operationalStatus'] != 'out_of_service',
      notes: textOrNull(json['notes']),
      obdDeviceId: textOrNull(json['obdDeviceId']),
      odometerKm: doubleOrNull(json['odometerKm']),
      fuelPercent: doubleOrNull(json['fuelPercent']),
      healthScore: score == null || score < 0 || score > 100 ? null : score,
      healthAt: utcOrNull(json['healthAt']),
      activeFaults: intOrNull(json['activeFaults']),
      criticalFaults: intOrNull(json['criticalFaults']),
      overdueMaintenance: intOrNull(json['overdueMaintenance']),
      dueMaintenance: intOrNull(json['dueMaintenance']),
      nextMaintenanceTitle:
          textOrNull(mapOrNull(json['nextMaintenance'])?['title']),
      nextMaintenanceKm:
          doubleOrNull(mapOrNull(json['nextMaintenance'])?['dueKm']),
      nextMaintenanceAt:
          utcOrNull(mapOrNull(json['nextMaintenance'])?['dueAt']),
      motion: switch (json['motion']) {
        'moving' => FleetMotion.moving,
        'stationary' => FleetMotion.stationary,
        _ => FleetMotion.unknown,
      },
      lastDataAt: utcOrNull(json['lastDataAt']),
      location: FleetLocation.fromJson(json['location']),
    );
  }
}

@immutable
class FleetMemberRef {
  const FleetMemberRef(this.id, this.name);
  final String id;
  final String name;

  static FleetMemberRef? fromJson(Object? raw) {
    final json = mapOrNull(raw);
    final id = textOrNull(json?['memberId']);
    return id == null
        ? null
        : FleetMemberRef(id, textOrNull(json?['displayName']) ?? id);
  }
}

enum FleetMemberStatus {
  active,

  /// أُنشئ ولم يغيّر كلمة المرور المؤقتة بعد.
  pendingActivation,
  suspended,
  revoked;

  static FleetMemberStatus parse(Object? raw) => switch (raw) {
        'active' => active,
        'pending_activation' => pendingActivation,
        'suspended' => suspended,
        _ => revoked,
      };
}

@immutable
class FleetMember {
  const FleetMember({
    required this.id,
    required this.username,
    required this.name,
    required this.role,
    required this.status,
    required this.permissions,
    this.vehicleIds,
    this.email,
    this.emailVerified = false,
    this.phone,
    this.lastActiveAt,
  });

  final String id;
  final String username;
  final String name;
  final FleetRole role;
  final FleetMemberStatus status;
  final Set<FleetPermission> permissions;

  /// null = كل سيارات الأسطول.
  final Set<String>? vehicleIds;
  final String? email;
  final bool emailVerified;
  final String? phone;
  final DateTime? lastActiveAt;

  static FleetMember? fromJson(Object? raw) {
    final json = mapOrNull(raw);
    final id = textOrNull(json?['memberId']);
    final username = textOrNull(json?['username']);
    if (json == null || id == null || username == null) return null;
    final role = FleetRole.parse(json['role']);
    final vehicles = json['vehicleIds'];
    return FleetMember(
      id: id,
      username: username,
      name: textOrNull(json['displayName']) ?? username,
      role: role,
      status: FleetMemberStatus.parse(json['status']),
      permissions: FleetPermission.parseAll(json['permissions'])
          .intersection(FleetPermission.ceiling(role)),
      vehicleIds: json['allVehicles'] == true
          ? null
          : {if (vehicles is List) ...vehicles.map(textOrNull).nonNulls},
      email: textOrNull(json['email']),
      emailVerified: json['emailVerified'] == true,
      phone: textOrNull(json['phone']),
      lastActiveAt: utcOrNull(json['lastActiveAt']),
    );
  }
}

/// رمز يختار به العضو كلمة مروره. يصل مرة واحدة ولا يُحفظ في أي مكان.
@immutable
class FleetInvitation {
  const FleetInvitation(
      {required this.code, required this.expiresAt, required this.emailed});

  final String code;
  final DateTime? expiresAt;

  /// سلّمه الخادم إلى خدمة البريد أيضاً.
  final bool emailed;

  static FleetInvitation? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final code = textOrNull(raw['code']);
    return code == null
        ? null
        : FleetInvitation(
            code: code,
            expiresAt: utcOrNull(raw['expiresAt']),
            emailed: raw['emailed'] == true,
          );
  }
}

/// حساب جديد لسائق أو موظف.
@immutable
class FleetMemberDraft {
  const FleetMemberDraft({
    required this.name,
    required this.username,
    required this.phone,
    required this.role,
    required this.permissions,
    required this.vehicleIds,
    this.email,
  });

  final String name;
  final String username;
  final String phone;
  final FleetRole role;
  final Set<FleetPermission> permissions;

  /// null = كل سيارات الأسطول.
  final Set<String>? vehicleIds;
  final String? email;

  Map<String, dynamic> toJson() => {
        'displayName': name,
        'username': username,
        'phone': phone,
        if (email != null) 'email': email,
        'role': role.name,
        'permissions': [for (final p in permissions) p.code],
        'allVehicles': vehicleIds == null,
        'vehicleIds': [...?vehicleIds],
      };
}

@immutable
class VehicleAssignment {
  const VehicleAssignment({
    required this.id,
    required this.vehicleId,
    required this.memberId,
    required this.memberName,
    required this.startsAt,
    this.vehicleName,
    this.endsAt,
    this.endedAt,
  });

  final String id;
  final String vehicleId;
  final String? vehicleName;
  final String memberId;
  final String memberName;
  final DateTime startsAt;

  /// نهاية مخططة لإسناد مؤقت.
  final DateTime? endsAt;

  /// أُلغي فعلاً. السجل يبقى في التاريخ.
  final DateTime? endedAt;

  bool activeAt(DateTime now) {
    final at = now.toUtc();
    return endedAt == null &&
        !startsAt.isAfter(at) &&
        (endsAt == null || endsAt!.isAfter(at));
  }

  bool upcomingAt(DateTime now) =>
      endedAt == null && startsAt.isAfter(now.toUtc());

  static VehicleAssignment? fromJson(Object? raw) {
    final json = mapOrNull(raw);
    final id = textOrNull(json?['id']);
    final vehicle = textOrNull(json?['vehicleId']);
    final member = textOrNull(json?['memberId']);
    final starts = utcOrNull(json?['startsAt']);
    if (json == null ||
        id == null ||
        vehicle == null ||
        member == null ||
        starts == null) {
      return null;
    }
    return VehicleAssignment(
      id: id,
      vehicleId: vehicle,
      vehicleName: textOrNull(json['vehicleName']),
      memberId: member,
      memberName: textOrNull(json['memberName']) ?? member,
      startsAt: starts,
      endsAt: utcOrNull(json['endsAt']),
      endedAt: utcOrNull(json['endedAt']),
    );
  }
}

/// أرقام لوحة الأسطول. يحسبها الخادم من بيانات فعلية، وnull = لا يمكن حسابه.
@immutable
class FleetOverview {
  const FleetOverview(this.values, this.generatedAt, this.scoredVehicles);

  final Map<FleetMetric, num?> values;
  final DateTime? generatedAt;

  /// عدد السيارات الداخلة في متوسط الصحة.
  final int? scoredVehicles;

  num? operator [](FleetMetric metric) => values[metric];

  static FleetOverview fromJson(Map<String, dynamic> json) => FleetOverview(
        {
          for (final metric in FleetMetric.values)
            metric: doubleOrNull(json[metric.name]),
        },
        utcOrNull(json['generatedAt']),
        intOrNull(json['scoredVehicles']),
      );
}

enum FleetMetric {
  totalVehicles,
  connectedVehicles,
  movingVehicles,
  stationaryVehicles,
  unavailableVehicles,
  criticalVehicles,
  maintenanceDueVehicles,
  maintenanceOverdueVehicles,
  totalDistanceKm,
  totalFuelLiters,
  totalTrips,
  totalDrivers,
  averageHealthScore,
}

/// فترة التقارير. البداية شاملة والنهاية غير شاملة، بتوقيت الهاتف.
enum FleetPeriod {
  today,
  week,
  month,
  year,
  custom;

  (DateTime, DateTime) range(DateTime now) {
    final day = DateTime(now.year, now.month, now.day);
    final end = DateTime(now.year, now.month, now.day + 1);
    return switch (this) {
      today => (day, end),
      // الأسبوع يبدأ السبت.
      week => (
          DateTime(now.year, now.month, now.day - (now.weekday + 1) % 7),
          end
        ),
      month => (DateTime(now.year, now.month), end),
      year => (DateTime(now.year), end),
      custom => (day, end),
    };
  }
}

/// سطر سيارة في تقرير الأسطول.
@immutable
class FleetReportRow {
  const FleetReportRow({
    required this.vehicleId,
    required this.name,
    this.plate,
    this.distanceKm,
    this.fuelLiters,
    this.trips,
    this.healthScore,
    this.activeFaults,
    this.repeatedFaults = const [],
    this.maintenanceDue,
    this.maintenanceCost,
  });

  final String vehicleId;
  final String name;
  final String? plate;
  final double? distanceKm;
  final double? fuelLiters;
  final int? trips;
  final int? healthScore;
  final int? activeFaults;

  /// أكواد تكررت في أكثر من جلسة خلال الفترة.
  final List<String> repeatedFaults;
  final int? maintenanceDue;

  /// مجموع تكاليف سُجّلت فعلاً، أو null.
  final double? maintenanceCost;

  /// لتر/100 كم: فقط حين تكفي المسافة.
  double? get consumption =>
      fuelLiters != null && distanceKm != null && distanceKm! >= 10
          ? fuelLiters! / distanceKm! * 100
          : null;

  static FleetReportRow? fromJson(Object? raw) {
    final json = mapOrNull(raw);
    final id = textOrNull(json?['vehicleId']);
    if (json == null || id == null) return null;
    final repeated = json['repeatedFaults'];
    return FleetReportRow(
      vehicleId: id,
      name: textOrNull(json['name']) ?? id,
      plate: textOrNull(json['plate']),
      distanceKm: doubleOrNull(json['distanceKm']),
      fuelLiters: doubleOrNull(json['fuelLiters']),
      trips: intOrNull(json['trips']),
      healthScore: intOrNull(json['healthScore']),
      activeFaults: intOrNull(json['activeFaults']),
      repeatedFaults: [
        if (repeated is List) ...repeated.map(textOrNull).nonNulls,
      ],
      maintenanceDue: intOrNull(json['maintenanceDue']),
      maintenanceCost: doubleOrNull(json['maintenanceCost']),
    );
  }
}

@immutable
class FleetReport {
  const FleetReport({
    required this.from,
    required this.to,
    required this.rows,
    this.currency,
    this.generatedAt,
    this.drivers = const [],
  });

  final DateTime from;
  final DateTime to;
  final List<FleetReportRow> rows;
  final String? currency;
  final DateTime? generatedAt;

  /// (الاسم، الرحلات، المسافة): نشاط مسجّل فقط، بلا تقييم للسائق.
  final List<(String, int?, double?)> drivers;

  static FleetReport fromJson(
      Map<String, dynamic> json, DateTime from, DateTime to) {
    final rows = json['vehicles'];
    final drivers = json['drivers'];
    return FleetReport(
      from: from,
      to: to,
      rows: [
        if (rows is List) ...rows.map(FleetReportRow.fromJson).nonNulls,
      ],
      currency: textOrNull(json['currency']),
      generatedAt: utcOrNull(json['generatedAt']),
      drivers: [
        if (drivers is List)
          for (final item in drivers)
            if (mapOrNull(item) case final driver?)
              if (textOrNull(driver['displayName']) case final name?)
                (
                  name,
                  intOrNull(driver['trips']),
                  doubleOrNull(driver['distanceKm']),
                ),
      ],
    );
  }
}

@immutable
class FleetAuditEntry {
  const FleetAuditEntry({
    required this.id,
    required this.action,
    required this.at,
    required this.success,
    this.actor,
    this.target,
  });

  final String id;

  /// مثل `member.create` أو `permission.change`.
  final String action;
  final DateTime at;
  final bool success;
  final String? actor;
  final String? target;

  static FleetAuditEntry? fromJson(Object? raw) {
    final json = mapOrNull(raw);
    final id = textOrNull(json?['id']);
    final action = textOrNull(json?['action']);
    final at = utcOrNull(json?['at']);
    if (json == null || id == null || action == null || at == null) return null;
    return FleetAuditEntry(
      id: id,
      action: action,
      at: at,
      success: json['result'] != 'denied' && json['result'] != 'failed',
      actor: textOrNull(json['actorName']),
      target: textOrNull(json['targetName']),
    );
  }
}
