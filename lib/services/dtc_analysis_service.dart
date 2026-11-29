import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/dtc_analysis.dart';

class DtcAnalysisException implements Exception {
  const DtcAnalysisException(this.message);

  final String message;

  @override
  String toString() => message;
}

class DtcAnalysisService {
  DtcAnalysisService({
    this.endpoint = 'https://backend-obd.onrender.com/api/analyze/dtc',
    this.timeout = const Duration(seconds: 90),
  });

  final String endpoint;

  final Duration timeout;

  /// Preserve existing explanations and fetch only absent or failed codes.
  Future<DtcAnalysisResult?> completeCodes(
      List<String> codes, DtcAnalysisResult? existing) async {
    final unique = codes
        .map((code) => code.trim().toUpperCase())
        .where((code) => code.isNotEmpty)
        .toSet()
        .toList();
    var current = existing;
    final missing = unique.where((code) {
      final fault = current?.faultForCode(code);
      return fault == null || fault.failed;
    }).toList();
    for (var start = 0; start < missing.length; start += 100) {
      final result = await analyzeCodes(missing.skip(start).take(100).toList());
      final replacements =
          result.faults.map((f) => f.code.toUpperCase()).toSet();
      current = DtcAnalysisResult(
        success: result.success,
        status: current?.status ?? result.status,
        title: current?.title ?? result.title,
        description: current?.description ?? result.description,
        totalFaults: unique.length,
        codes: unique,
        faults: [
          ...?current?.faults
              .where((f) => !replacements.contains(f.code.toUpperCase())),
          ...result.faults
        ],
      );
    }
    return current;
  }

  /// إرسال الأكواد المستخرجة من الجهاز إلى الخدمة.
  ///
  /// يعيد [DtcAnalysisResult] عند نجاح الطلب، ويرمي
  /// [DtcAnalysisException] عند فشل الشبكة/المهلة/الاستجابة.
  Future<DtcAnalysisResult> analyzeCodes(List<String> codes) async {
    // مطابقة قيود المخطط: نصوص فريدة بحروف كبيرة، بحد أقصى 100.
    final normalized = <String>[];
    for (final code in codes) {
      final value = code.trim().toUpperCase();
      if (value.isEmpty || normalized.contains(value)) continue;
      normalized.add(value);
      if (normalized.length >= 100) break;
    }

    final client = http.Client();
    try {
      final response = await client
          .post(
            Uri.parse(endpoint),
            headers: const {
              'Content-Type': 'application/json; charset=utf-8',
              'Accept': 'application/json',
            },
            body: jsonEncode({'codes': normalized}),
          )
          .timeout(timeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw DtcAnalysisException(
          'تعذر تحليل الأكواد (HTTP ${response.statusCode}).',
        );
      }

      final dynamic decoded = jsonDecode(utf8.decode(response.bodyBytes));

      Map<String, dynamic>? payload;
      if (decoded is Map) {
        final map = Map<String, dynamic>.from(decoded);
        if (map['faults'] is List || map.containsKey('success')) {
          payload = map;
        } else if (map['data'] is Map) {
          payload = Map<String, dynamic>.from(map['data'] as Map);
        }
      }

      if (payload == null) {
        throw const DtcAnalysisException(
            'صيغة استجابة تحليل الأكواد غير صالحة.');
      }

      final result = DtcAnalysisResult.fromJson(payload);
      if (!result.success) {
        throw DtcAnalysisException(
          payload['message']?.toString() ?? 'فشل تحليل الأكواد في الخادم.',
        );
      }
      return result;
    } on TimeoutException {
      throw const DtcAnalysisException(
        'انتهت مهلة تحليل الأكواد. تحقق من الاتصال وأعد المحاولة.',
      );
    } on http.ClientException {
      throw const DtcAnalysisException(
        'تعذر الاتصال بخدمة تحليل الأكواد. تحقق من الإنترنت وأعد المحاولة.',
      );
    } on FormatException {
      throw const DtcAnalysisException(
        'استجابة خدمة التحليل ليست JSON صالحاً.',
      );
    } finally {
      client.close();
    }
  }
}
