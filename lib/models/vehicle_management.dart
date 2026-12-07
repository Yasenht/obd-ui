/// نماذج واجهة إدارة المركبات:
/// `POST /api/vehicles/` و`GET /api/vehicles/search/` ومسارات
/// `/api/vehicles/:id/telemetry/`.
///
/// الحقول مطابقة لاستجابة الخادم (`_id`، `vehicle_name`،
/// `batteryVoltage`، `recordedAt`، `vehicle`) مع قراءة متسامحة
/// للأسماء البديلة كي لا تتعطل الواجهة عند اختلاف بسيط في التسمية.
library;

import 'vehicle_specs.dart';

double? _asDouble(dynamic value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

int? _asInt(dynamic value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}

DateTime? _asDate(dynamic value) {
  if (value is DateTime) return value;
  if (value is String) return DateTime.tryParse(value);
  return null;
}

Map<String, dynamic>? _asMap(dynamic value) {
  if (value is Map) return Map<String, dynamic>.from(value);
  return null;
}

String? _nonEmpty(dynamic value) {
  final text = value?.toString().trim();
  return text == null || text.isEmpty ? null : text;
}

DateTime _dateOrEpoch(dynamic value) =>
    _asDate(value) ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

/// رقم الهيكل VIN: تطبيع وتحقق مطابقان لقواعد الخادم.
class VehicleVin {
  VehicleVin._();

  static final RegExp _pattern = RegExp(r'^[A-HJ-NPR-Z0-9]{17}$');

  /// إزالة الفراغات الطرفية وتحويل الأحرف إلى كبيرة.
  static String normalize(String vin) => vin.trim().toUpperCase();

  /// 17 محرفاً أبجدياً رقمياً، بلا I أو O أو Q.
  static bool isValid(String vin) => _pattern.hasMatch(normalize(vin));
}

/// مركبة مسجّلة كما تعيدها خدمة إدارة المركبات.
class Vehicle {
  const Vehicle({
    required this.id,
    required this.vin,
    required this.vehicleName,
    required this.createdAt,
    required this.updatedAt,
    this.make,
    this.model,
    this.year,
    this.specs,
  });

  final String id;
  final String vin;
  final String vehicleName;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? make;
  final String? model;
  final int? year;

  /// المواصفات الموسّعة إن أعادها الخادم (حقل `specs` اختياري؛ الخادم
  /// الحالي لا يعيده، فتُقرأ من التخزين المحلي).
  final VehicleSpecs? specs;

  factory Vehicle.fromJson(Map<String, dynamic> json) {
    return Vehicle(
      id: _nonEmpty(json['_id'] ?? json['id']) ?? '',
      vin: _nonEmpty(json['vin']) ?? '',
      vehicleName: _nonEmpty(json['vehicle_name'] ?? json['vehicleName']) ?? '',
      createdAt: _dateOrEpoch(json['createdAt']),
      updatedAt: _dateOrEpoch(json['updatedAt']),
      make: _nonEmpty(json['make']),
      model: _nonEmpty(json['model']),
      year: _asInt(json['year']),
      specs: VehicleSpecs.fromJson(json['specs']),
    );
  }

  Map<String, dynamic> toJson() => {
        '_id': id,
        'vin': vin,
        'vehicle_name': vehicleName,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'make': make,
        'model': model,
        'year': year,
        if (specs != null) 'specs': specs!.toJson(),
      };
}

/// قراءة تليمترية واحدة مخزّنة لمركبة.
class VehicleTelemetry {
  const VehicleTelemetry({
    required this.id,
    required this.vehicleId,
    required this.recordedAt,
    required this.createdAt,
    required this.updatedAt,
    this.speed,
    this.batteryVoltage,
  });

  final String id;
  final String vehicleId;
  final DateTime recordedAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final double? speed;
  final double? batteryVoltage;

  factory VehicleTelemetry.fromJson(Map<String, dynamic> json) {
    return VehicleTelemetry(
      id: _nonEmpty(json['_id'] ?? json['id']) ?? '',
      vehicleId: _vehicleId(json['vehicle']),
      speed: _asDouble(json['speed']),
      batteryVoltage:
          _asDouble(json['batteryVoltage'] ?? json['battery_voltage']),
      recordedAt: _dateOrEpoch(json['recordedAt']),
      createdAt: _dateOrEpoch(json['createdAt']),
      updatedAt: _dateOrEpoch(json['updatedAt']),
    );
  }

  Map<String, dynamic> toJson() => {
        '_id': id,
        'speed': speed,
        'batteryVoltage': batteryVoltage,
        'recordedAt': recordedAt.toIso8601String(),
        'vehicle': vehicleId,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  static String _vehicleId(dynamic value) {
    if (value is Map) {
      return _nonEmpty(value['_id'] ?? value['id']) ?? '';
    }
    return _nonEmpty(value) ?? '';
  }
}

/// صفحة نتائج موحّدة للبحث والتليمترية.
///
/// [totalCount] يكون `null` عندما يُطلب `includeTotalCount=false`.
class PagedResult<T> {
  const PagedResult({required this.results, this.totalCount});

  final List<T> results;
  final int? totalCount;

  factory PagedResult.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic> item) parseItem,
  ) {
    final rawResults = json['results'];
    final results = rawResults is List
        ? rawResults
            .whereType<Map>()
            .map((item) => parseItem(Map<String, dynamic>.from(item)))
            .toList(growable: false)
        : <T>[];
    return PagedResult<T>(
      results: results,
      totalCount: _asInt(json['totalCount']),
    );
  }
}

/// المركبة مع أحدث قراءة تليمترية (`GET /api/vehicles/:id/`).
class VehicleWithLatestTelemetry {
  const VehicleWithLatestTelemetry({
    required this.vehicle,
    this.latestTelemetry,
  });

  final Vehicle vehicle;
  final VehicleTelemetry? latestTelemetry;

  factory VehicleWithLatestTelemetry.fromJson(Map<String, dynamic> json) {
    final vehicleJson = _asMap(json['vehicle']) ?? json;
    final telemetryJson = _asMap(
      json['latestTelemetry'] ?? json['latest_telemetry'] ?? json['telemetry'],
    );

    return VehicleWithLatestTelemetry(
      vehicle: Vehicle.fromJson(vehicleJson),
      latestTelemetry: telemetryJson == null
          ? null
          : VehicleTelemetry.fromJson(telemetryJson),
    );
  }
}

/// معاملات `GET /api/vehicles/search/`.
///
/// يجب توفير واحد على الأقل من [search] أو [vin] أو [vehicleName]؛
/// لا يعيد الخادم كل المركبات بدون استعلام صريح.
class VehicleSearchQuery {
  const VehicleSearchQuery({
    this.search,
    this.vin,
    this.vehicleName,
    this.offset = 0,
    this.limit = 20,
    this.includeTotalCount = true,
  });

  /// بحث جزئي في الاسم أو رقم الهيكل.
  final String? search;

  /// مطابقة دقيقة لرقم الهيكل (غير حساسة لحالة الأحرف).
  final String? vin;

  /// بحث جزئي في اسم المركبة.
  final String? vehicleName;

  final int offset;
  final int limit;
  final bool includeTotalCount;

  bool get hasSearchTerm =>
      _nonEmpty(search) != null ||
      _nonEmpty(vin) != null ||
      _nonEmpty(vehicleName) != null;

  Map<String, String> toQueryParameters() {
    if (offset < 0) {
      throw ArgumentError.value(offset, 'offset', 'لا يمكن أن يكون سالباً.');
    }
    if (limit < 1 || limit > 100) {
      throw ArgumentError.value(limit, 'limit', 'يجب أن يكون بين 1 و100.');
    }

    final parameters = <String, String>{
      'offset': offset.toString(),
      'limit': limit.toString(),
      'includeTotalCount': includeTotalCount.toString(),
    };

    final searchValue = _nonEmpty(search);
    if (searchValue != null) parameters['search'] = searchValue;

    final vinValue = _nonEmpty(vin);
    if (vinValue != null) parameters['vin'] = VehicleVin.normalize(vinValue);

    final nameValue = _nonEmpty(vehicleName);
    if (nameValue != null) parameters['vehicle_name'] = nameValue;

    return parameters;
  }
}

/// معاملات `GET /api/vehicles/:id/telemetry/`.
class VehicleTelemetryQuery {
  const VehicleTelemetryQuery({
    this.offset = 0,
    this.limit = 20,
    this.sort,
    this.includeTotalCount = true,
  });

  final int offset;
  final int limit;

  /// ترتيب خادم MongoDB، مثل `recordedAt` أو `-recordedAt`.
  final String? sort;
  final bool includeTotalCount;

  Map<String, String> toQueryParameters() {
    if (offset < 0) {
      throw ArgumentError.value(offset, 'offset', 'لا يمكن أن يكون سالباً.');
    }
    if (limit < 1 || limit > 100) {
      throw ArgumentError.value(limit, 'limit', 'يجب أن يكون بين 1 و100.');
    }

    final parameters = <String, String>{
      'offset': offset.toString(),
      'limit': limit.toString(),
      'includeTotalCount': includeTotalCount.toString(),
    };

    final sortValue = _nonEmpty(sort);
    if (sortValue != null) parameters['sort'] = sortValue;

    return parameters;
  }
}
