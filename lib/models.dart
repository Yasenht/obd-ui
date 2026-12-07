import 'dart:convert';

import 'models/vehicle_specs.dart';

/// نتيجة قراءة PID واحدة بعد فك ترميز رد ELM327.
class PidReading {
  const PidReading({
    required this.pid,
    required this.label,
    required this.value,
    required this.unit,
    required this.raw,
    this.detail = '',
  });

  final int pid;
  final String label;
  final num value;
  final String unit;
  final String raw;

  /// التفسير النصي للقراءة — للأوامر التي لا قيمة رقمية حصيلة لها
  /// مثل "0100" (خريطة الأوامر المدعومة) و"0101" (حالة MIL).
  final String detail;

  /// القيمة المعروضة في النتيجة: التفسير النصي إن وُجد، وإلا
  /// "القيمة + الوحدة" (مثل "76 °C" أو "13.53 V" أو "50 %").
  String get displayValue => detail.isNotEmpty ? detail : '$value $unit'.trim();
}

/// سجل فحص محفوظ محلياً لكي يظهر حتى بعد إعادة تشغيل التطبيق.
class InspectionRecord {
  const InspectionRecord({
    required this.id,
    required this.createdAt,
    required this.title,
    required this.result,
    required this.success,
    this.rawResponse = '',
  });

  final String id;
  final DateTime createdAt;
  final String title;
  final String result;
  final bool success;
  final String rawResponse;

  Map<String, dynamic> toJson() => {
        'id': id,
        'createdAt': createdAt.toIso8601String(),
        'title': title,
        'result': result,
        'success': success,
        'rawResponse': rawResponse,
      };

  factory InspectionRecord.fromJson(Map<String, dynamic> json) {
    return InspectionRecord(
      id: json['id'] as String? ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      title: json['title'] as String? ?? 'فحص',
      result: json['result'] as String? ?? '',
      success: json['success'] as bool? ?? false,
      rawResponse: json['rawResponse'] as String? ?? '',
    );
  }
}

String encodeHistory(List<InspectionRecord> records) =>
    jsonEncode(records.map((record) => record.toJson()).toList());

List<InspectionRecord> decodeHistory(String value) {
  final decoded = jsonDecode(value);
  if (decoded is! List) return <InspectionRecord>[];
  return decoded
      .whereType<Map>()
      .map((item) => InspectionRecord.fromJson(Map<String, dynamic>.from(item)))
      .toList();
}

/// تفاصيل المركبة التي يُدخلها المستخدم: اسم المركبة ورقم الهيكل (VIN).
///
/// تُسجَّل في قاعدة بيانات الباك إند عبر `POST /api/vehicles/`
/// (انظر VehicleDetailsRepository). [vinSource] يوضّح مصدر رقم الهيكل:
/// "device" (قرأه الجهاز)، أو "manual" (أدخله المستخدم)، أو "search"
/// (اختياره من نتائج البحث).
class VehicleDetailsRecord {
  const VehicleDetailsRecord({
    required this.id,
    required this.name,
    required this.vin,
    required this.vinSource,
    required this.createdAt,
    this.make,
    this.model,
    this.year,
    this.specs,
  });

  final String id;
  final String name;
  final String vin;

  /// مصدر رقم الهيكل: "device" أو "manual" أو "search".
  final String vinSource;
  final DateTime createdAt;
  final String? make;
  final String? model;
  final int? year;

  /// المواصفات الموسّعة (الجيل، المحرك، الوقود...) — اختيارية؛ السجلات
  /// القديمة بلا مواصفات تبقى صالحة كما هي.
  final VehicleSpecs? specs;

  /// نسخة بمواصفات جديدة (أو بلا مواصفات عند null).
  VehicleDetailsRecord withSpecs(VehicleSpecs? value) => VehicleDetailsRecord(
        id: id,
        name: name,
        vin: vin,
        vinSource: vinSource,
        createdAt: createdAt,
        make: make,
        model: model,
        year: year,
        specs: value,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'vin': vin,
        'vinSource': vinSource,
        'make': make,
        'model': model,
        'year': year,
        'createdAt': createdAt.toIso8601String(),
        if (specs != null) 'specs': specs!.toJson(),
      };

  factory VehicleDetailsRecord.fromJson(Map<String, dynamic> json) {
    return VehicleDetailsRecord(
      id: json['id'] as String? ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      name: json['name'] as String? ?? '',
      vin: json['vin'] as String? ?? '',
      vinSource: json['vinSource'] as String? ?? 'manual',
      make: json['make'] as String?,
      model: json['model'] as String?,
      year: json['year'] as int?,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      specs: VehicleSpecs.fromJson(json['specs']),
    );
  }
}
