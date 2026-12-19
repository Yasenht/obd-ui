/// يضيف رمز الحساب إلى طلبات خادم DriveScope وحدها، ويجدده عند انتهائه.
///
/// كل عملاء HTTP في التطبيق يقبلون `http.Client` محقوناً، فيصلهم التفويض من هنا
/// دون تعديل أي منهم. الرمز لا يُرسل إلى أي مضيف آخر (خرائط، صور، شعارات).
library;

import 'dart:convert';

import 'package:http/http.dart' as http;

/// من يملك الجلسة. تنفذه `AuthController`.
abstract interface class SessionCredentials {
  /// رمز صالح للحساب [accountId]، مجدَّد إن اقترب انتهاؤه. null = لا جلسة له.
  Future<String?> accessTokenFor(String accountId);

  /// رفض الخادم [rejected]: يجدد مرة واحدة لكل الطلبات المتزامنة. null = انتهت
  /// الجلسة.
  Future<String?> renew(String accountId, String rejected);

  /// هل [accountId] هو الحساب الحالي؟ null = بلا حساب.
  bool isCurrent(String? accountId);

  /// رفض يخص الحساب كله: موقوف، أو جلسته أُلغيت.
  void onAccountDenied(String accountId, String code);

  /// طلب بلا حساب رفضه الخادم لأنه يتطلب الدخول.
  void onSignInRequired();
}

class SessionHttpClient extends http.BaseClient {
  SessionHttpClient({
    required this.credentials,
    required this.accountId,
    required String baseUrl,
    http.Client? inner,
  })  : _inner = inner ?? http.Client(),
        _base = Uri.parse(baseUrl);

  final SessionCredentials credentials;

  /// الحساب الذي أُنشئ له هذا العميل، ولا يتغير: طلب بدأ لحساب لا يُكمل لغيره.
  final String? accountId;
  final http.Client _inner;
  final Uri _base;

  static const Set<String> accountDenials = {
    'ACCOUNT_SUSPENDED',
    'ACCOUNT_DISABLED',
    'SESSION_REVOKED',
    'PASSWORD_CHANGE_REQUIRED',
  };

  bool _isApi(Uri url) =>
      url.scheme == _base.scheme &&
      url.host == _base.host &&
      url.port == _base.port &&
      (url.path == _base.path || url.path.startsWith('${_base.path}/'));

  void _requireCurrent(Uri url) {
    if (!credentials.isCurrent(accountId)) {
      throw http.ClientException('account changed', url);
    }
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (!_isApi(request.url)) return _inner.send(request);
    _requireCurrent(request.url);
    final account = accountId;
    if (account == null) {
      final response = await _inner.send(request);
      _requireCurrent(request.url);
      if (response.statusCode == 401) credentials.onSignInRequired();
      return response;
    }

    final token = await credentials.accessTokenFor(account);
    if (token == null) {
      throw http.ClientException('session expired', request.url);
    }
    final retry = _copy(request);
    request.headers['Authorization'] = 'Bearer $token';
    var response = await _inner.send(request);

    if (response.statusCode == 401) {
      final renewed = await credentials.renew(account, token);
      if (renewed != null && retry != null) {
        await response.stream.drain<void>();
        _requireCurrent(request.url);
        retry.headers['Authorization'] = 'Bearer $renewed';
        response = await _inner.send(retry);
      }
    }
    _requireCurrent(request.url);
    if (response.statusCode != 401 && response.statusCode != 403) {
      return response;
    }
    return _inspectDenial(account, response);
  }

  /// الطلبات متعددة الأجزاء لا تُعاد: جسمها يُقرأ مرة واحدة، ويعيدها صندوق
  /// الإرسال.
  static http.BaseRequest? _copy(http.BaseRequest request) {
    if (request is! http.Request) return null;
    final copy = request is http.AbortableRequest
        ? http.AbortableRequest(request.method, request.url,
            abortTrigger: request.abortTrigger)
        : http.Request(request.method, request.url);
    return copy
      ..headers.addAll(request.headers)
      ..bodyBytes = request.bodyBytes
      ..followRedirects = request.followRedirects
      ..maxRedirects = request.maxRedirects;
  }

  Future<http.StreamedResponse> _inspectDenial(
      String account, http.StreamedResponse response) async {
    final bytes = await response.stream.toBytes();
    final code = _code(bytes);
    if (code != null && accountDenials.contains(code)) {
      credentials.onAccountDenied(account, code);
    }
    return http.StreamedResponse(
      Stream.value(bytes),
      response.statusCode,
      contentLength: bytes.length,
      request: response.request,
      headers: response.headers,
      reasonPhrase: response.reasonPhrase,
    );
  }

  static String? _code(List<int> bytes) {
    try {
      final json = jsonDecode(utf8.decode(bytes, allowMalformed: true));
      final messages = json is Map ? json['messages'] : null;
      final first = messages is List ? messages.firstOrNull : null;
      return first is Map ? first['code']?.toString() : null;
    } on FormatException {
      return null;
    }
  }

  @override
  void close() => _inner.close();
}
