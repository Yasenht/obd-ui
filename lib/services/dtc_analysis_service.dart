import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/ai_usage.dart';
import '../models/dtc_analysis.dart';
import '../models/dtc_analysis_context.dart';
import '../models/fault_insight.dart';

/// سبب فشل طلب `POST /api/analyze/dtc` كما يحتاجه العرض.
enum DtcAnalysisErrorKind {
  /// `503 ANALYSIS_UNAVAILABLE` أو `502`: الخدمة غير متاحة مؤقتاً.
  unavailable,

  /// `504 ANALYSIS_TIMEOUT` أو انتهاء مهلة التطبيق.
  timeout,

  /// `429`: حد عام للطلبات على الخادم.
  busy,

  /// `400`/`422` بعد إعادة الإرسال بالأكواد وحدها. نص الخادم تقني فلا يُعرض.
  rejected,

  /// `413 PAYLOAD_TOO_LARGE` حتى بعد تخفيف الطلب.
  payloadTooLarge,

  /// لا اتصال بالخادم.
  network,

  /// استجابة ليست بالصيغة المتوقعة.
  invalidResponse,

  /// تحليل يخص مركبة أخرى.
  otherVehicle,

  /// أي خطأ آخر من الخادم.
  server,
}

class DtcAnalysisException implements Exception {
  const DtcAnalysisException(
    this.message, {
    this.kind = DtcAnalysisErrorKind.server,
    this.code,
    this.statusCode,
  });

  /// نص آمن للعرض.
  final String message;
  final DtcAnalysisErrorKind kind;

  /// `messages[0].code` من غلاف الخطأ، إن وُجد.
  final String? code;
  final int? statusCode;

  /// «غير متاح مؤقتاً»: الأكواد تبقى معروضة مع إرشاد مبدئي وزر إعادة.
  bool get temporarilyUnavailable =>
      kind == DtcAnalysisErrorKind.unavailable ||
      kind == DtcAnalysisErrorKind.timeout ||
      kind == DtcAnalysisErrorKind.busy;

  /// رفض قد يكون سببه حد الذكاء الاصطناعي. null = سبب آخر.
  AiRefusal? get refusal => switch (kind) {
        DtcAnalysisErrorKind.busy => AiRefusal.limit,
        DtcAnalysisErrorKind.unavailable => AiRefusal.service,
        _ => null,
      };

  /// يفيد تكرار الطلب نفسه لاحقاً.
  bool get retryable =>
      temporarilyUnavailable ||
      kind == DtcAnalysisErrorKind.network ||
      kind == DtcAnalysisErrorKind.server;

  @override
  String toString() => message;
}

class DtcAnalysisService {
  DtcAnalysisService({
    this.endpoint = 'https://backend-obd.onrender.com/api/analyze/dtc',
    this.timeout = const Duration(seconds: 90),
    http.Client Function()? clientFactory,
  }) : _clientFactory = clientFactory ?? http.Client.new;

  final String endpoint;

  final http.Client Function() _clientFactory;

  /// الخادم الحالي رفض حقول السياق (400/422): لا نكرر الطلب المزدوج لبقية
  /// الجلسة ونكتفي بالشكل الأساسي `{codes}`.
  bool _contextRejected = false;

  final Duration timeout;

  /// Preserve existing explanations and fetch only absent or failed codes.
  Future<DtcAnalysisResult?> completeCodes(
      List<String> codes, DtcAnalysisResult? existing,
      {DtcAnalysisContext? context}) async {
    final unique = codes
        .map((code) => code.trim().toUpperCase())
        .where((code) => code.isNotEmpty)
        .toSet()
        .toList();
    var current = existing;
    final missing = unique.where((code) {
      final fault = current?.faultForCode(code);
      return fault == null || (fault.failed && !fault.invalidCode);
    }).toList();
    for (var start = 0; start < missing.length; start += 100) {
      final result = await analyzeCodes(missing.skip(start).take(100).toList(),
          context: context);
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
        relatedFaults: <RelatedFaultGroup>[
          ...?current?.relatedFaults,
          ...result.relatedFaults,
        ],
        vehicleId: result.vehicleId ?? current?.vehicleId,
      );
    }
    return current;
  }

  /// إرسال الأكواد المستخرجة من الجهاز إلى الخدمة.
  ///
  /// يعيد [DtcAnalysisResult] عند نجاح الطلب، ويرمي
  /// [DtcAnalysisException] عند فشل الشبكة/المهلة/الاستجابة.
  ///
  /// [context]: أدلة المركبة المتاحة (الحالة، وحدة التحكم، إطار التجميد…).
  /// حقول إضافية متوافقة مع الخلف: إن رفضها الخادم (400/422) يُعاد الطلب
  /// مرة واحدة بالشكل الأساسي `{codes}` فلا تفقد الميزة الحالية عملها.
  /// إن كان الطلب أكبر من المسموح (413) يُخفَّف: بلا إطارات تجميد وسجل
  /// وقراءات حية، ثم بالأكواد وحدها.
  ///
  /// الكود غير الصالح الصيغة (مثل `P4000`) لا يُرسل: يعود مدخلاً فاشلاً
  /// `{code, success: false, error}` كما يفعل الخادم.
  Future<DtcAnalysisResult> analyzeCodes(List<String> codes,
      {DtcAnalysisContext? context}) async {
    // مطابقة قيود المخطط: نصوص فريدة بحروف كبيرة، بحد أقصى 100.
    final normalized = <String>[];
    for (final code in codes) {
      final value = code.trim().toUpperCase();
      if (value.isEmpty || normalized.contains(value)) continue;
      normalized.add(value);
      if (normalized.length >= 100) break;
    }
    final language = context?.language ?? 'ar';
    final valid = normalized.where(isValidDtcCode).toList();
    final invalid = normalized.where((code) => !isValidDtcCode(code)).toList();
    if (valid.isEmpty && invalid.isNotEmpty) {
      return _invalidOnly(normalized, language, context?.vehicleId);
    }

    final client = _clientFactory();
    Future<http.Response> post(Map<String, dynamic> body) => client
        .post(
          Uri.parse(endpoint),
          headers: const {
            'Content-Type': 'application/json; charset=utf-8',
            'Accept': 'application/json',
          },
          body: jsonEncode(body),
        )
        .timeout(timeout);
    try {
      final basic = <String, dynamic>{'codes': valid};
      var extra = _contextRejected || valid.isEmpty
          ? const <String, dynamic>{}
          : context?.toJson(valid) ?? const <String, dynamic>{};
      var response = await post(<String, dynamic>{...basic, ...extra});
      if (extra.isNotEmpty && response.statusCode == 413) {
        final lighter = _lighter(extra);
        if (lighter.length < extra.length) {
          extra = lighter;
          response = await post(<String, dynamic>{...basic, ...extra});
        }
        if (response.statusCode == 413) {
          extra = const <String, dynamic>{};
          response = await post(basic);
        }
      }
      if (extra.isNotEmpty &&
          (response.statusCode == 400 || response.statusCode == 422)) {
        response = await post(basic);
        if (response.statusCode >= 200 && response.statusCode < 300) {
          _contextRejected = true;
        }
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw _errorFor(response, language);
      }

      final dynamic decoded = jsonDecode(utf8.decode(response.bodyBytes));

      Map<String, dynamic>? payload;
      if (decoded is Map) {
        final map = Map<String, dynamic>.from(decoded);
        if (map['faults'] is List || map.containsKey('success')) {
          payload = map;
        } else if (map['data'] is Map) {
          payload = Map<String, dynamic>.from(map['data'] as Map);
        } else if (map['status'] == false) {
          throw _errorFor(response, language);
        }
      }

      if (payload == null) {
        throw const DtcAnalysisException(
            'صيغة استجابة تحليل الأكواد غير صالحة.',
            kind: DtcAnalysisErrorKind.invalidResponse);
      }

      final result = _withInvalid(
          DtcAnalysisResult.fromJson(payload), invalid, language);
      if (!result.success) {
        // كل الأكواد غير صالحة: صفوف «رمز غير صالح» لا خطأ عام.
        final onlyInvalid = result.faults.isNotEmpty &&
            result.faults.every((fault) => fault.invalidCode);
        if (!onlyInvalid) {
          // الوضع القديم (`200 analysis_failed` حين يفشل Gemini لكل كود)
          // يُعامل كـ 503: غير متاح مؤقتاً، والأكواد تبقى معروضة.
          throw DtcAnalysisException(
            _safeText(payload['message']) ?? _unavailableText(language),
            kind: DtcAnalysisErrorKind.unavailable,
            code: 'ANALYSIS_FAILED',
            statusCode: response.statusCode,
          );
        }
      }
      // ربط النتيجة بمصدرها: تحليل لمركبة أخرى يُرفض، وكود لم نرسله يُسقط.
      final echoed = result.vehicleId;
      if (echoed != null &&
          context?.vehicleId != null &&
          echoed != context!.vehicleId) {
        throw const DtcAnalysisException(
            'أعاد الخادم تحليلاً لمركبة أخرى؛ لم يُعرض.',
            kind: DtcAnalysisErrorKind.otherVehicle);
      }
      return result.restrictedTo(normalized);
    } on TimeoutException {
      throw const DtcAnalysisException(
        'انتهت مهلة تحليل الأكواد. تحقق من الاتصال وأعد المحاولة.',
        kind: DtcAnalysisErrorKind.timeout,
      );
    } on http.ClientException {
      throw const DtcAnalysisException(
        'تعذر الاتصال بخدمة تحليل الأكواد. تحقق من الإنترنت وأعد المحاولة.',
        kind: DtcAnalysisErrorKind.network,
      );
    } on FormatException {
      throw const DtcAnalysisException(
        'استجابة خدمة التحليل ليست JSON صالحاً.',
        kind: DtcAnalysisErrorKind.invalidResponse,
      );
    } finally {
      client.close();
    }
  }

  /// الطلب بلا أثقل الأدلة (إطارات التجميد، السجل، القراءات الحية).
  static Map<String, dynamic> _lighter(Map<String, dynamic> extra) =>
      <String, dynamic>{
        for (final entry in extra.entries)
          if (!const {'freezeFrames', 'history', 'liveReadings'}
              .contains(entry.key))
            entry.key: entry.value,
      };

  static String _invalidText(String language) =>
      language == 'en' ? 'Invalid fault code' : 'رمز العطل غير صالح';

  static String _unavailableText(String language) => language == 'en'
      ? 'Smart analysis is temporarily unavailable. Try again shortly.'
      : 'التحليل الذكي غير متاح مؤقتاً. أعد المحاولة بعد قليل.';

  static DtcFault _invalidFault(String code, String language) =>
      DtcFault(code: code, success: false, error: _invalidText(language));

  /// كل الأكواد غير صالحة: نتيجة محلية بلا طلب، بشكل رد الخادم نفسه.
  static DtcAnalysisResult _invalidOnly(
          List<String> codes, String language, String? vehicleId) =>
      DtcAnalysisResult(
        success: false,
        status: 'analysis_failed',
        title: _invalidText(language),
        description: language == 'en'
            ? 'A fault code is a letter (P, C, B or U), a digit from 0 to 3, '
                'then three characters.'
            : 'كود العطل حرف (P أو C أو B أو U) ثم رقم من 0 إلى 3 ثم ثلاث خانات.',
        totalFaults: codes.length,
        codes: codes,
        faults: [for (final code in codes) _invalidFault(code, language)],
        vehicleId: vehicleId,
      );

  /// يضيف مدخلات الأكواد غير الصالحة التي لم تُرسل إلى نتيجة الخادم.
  static DtcAnalysisResult _withInvalid(
      DtcAnalysisResult result, List<String> invalid, String language) {
    if (invalid.isEmpty) return result;
    final missing = invalid.where((code) => result.faultForCode(code) == null);
    return DtcAnalysisResult(
      success: result.success,
      status: result.status,
      title: result.title,
      description: result.description,
      totalFaults: result.totalFaults + invalid.length,
      codes: <String>{...result.codes, ...invalid}.toList(),
      faults: <DtcFault>[
        ...result.faults,
        for (final code in missing) _invalidFault(code, language),
      ],
      relatedFaults: result.relatedFaults,
      vehicleId: result.vehicleId,
    );
  }

  /// خطأ HTTP → استثناء بنص آمن. غلاف المشروع:
  /// `{status: false, messages: [{code, message}]}`، والقديم
  /// `{success: false, message}` ما زال مقروءاً.
  static DtcAnalysisException _errorFor(
      http.Response response, String language) {
    String? code;
    String? message;
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map) {
        final messages = decoded['messages'];
        final first = messages is List && messages.isNotEmpty
            ? messages.first
            : null;
        if (first is Map) {
          code = _safeText(first['code']);
          message = _safeText(first['message']);
        } else {
          code = _safeText(decoded['code']);
          message = _safeText(decoded['message']);
        }
      }
    } on FormatException {
      // جسم ليس JSON (صفحة وسيط مثلاً): يكفي رمز الحالة.
    }
    final status = response.statusCode;
    final en = language == 'en';
    if (code == 'ANALYSIS_TIMEOUT' || status == 504) {
      return DtcAnalysisException(
        message ??
            (en
                ? 'The analysis took too long. Try again shortly.'
                : 'استغرق التحليل وقتاً أطول من المعتاد. أعد المحاولة بعد قليل.'),
        kind: DtcAnalysisErrorKind.timeout,
        code: code,
        statusCode: status,
      );
    }
    if (code == 'ANALYSIS_UNAVAILABLE' || status == 503 || status == 502) {
      // نص 503/504 بلغة الطلب وآمن للعرض (الوثيقة §2).
      return DtcAnalysisException(message ?? _unavailableText(language),
          kind: DtcAnalysisErrorKind.unavailable,
          code: code,
          statusCode: status);
    }
    if (status == 429) {
      return DtcAnalysisException(
          en
              ? 'The analysis service is busy. Try again shortly.'
              : 'خدمة التحليل مشغولة الآن. أعد المحاولة بعد قليل.',
          kind: DtcAnalysisErrorKind.busy,
          code: code,
          statusCode: status);
    }
    if (code == 'PAYLOAD_TOO_LARGE' || status == 413) {
      return DtcAnalysisException(
          en
              ? 'The analysis request is too large.'
              : 'طلب التحليل أكبر من المسموح.',
          kind: DtcAnalysisErrorKind.payloadTooLarge,
          code: code,
          statusCode: status);
    }
    if (status == 400 || status == 422) {
      // نص المدقق تقني: لا يُعرض.
      return DtcAnalysisException(
          en
              ? 'The analysis service did not accept the request.'
              : 'لم تقبل خدمة التحليل الطلب.',
          kind: DtcAnalysisErrorKind.rejected,
          code: code,
          statusCode: status);
    }
    return DtcAnalysisException('تعذر تحليل الأكواد (HTTP $status).',
        kind: DtcAnalysisErrorKind.server, code: code, statusCode: status);
  }

  static String? _safeText(Object? value) {
    if (value is! String) return null;
    final text = value.trim();
    if (text.isEmpty) return null;
    return text.length > 200 ? '${text.substring(0, 199)}…' : text;
  }
}
