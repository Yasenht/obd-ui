/// حالة المساعد الذكي للمركبة: المحادثات، الرسائل، المرفقات، البث،
/// الإلغاء، إعادة المحاولة، إعادة التوليد، التقييم، والاقتراحات.
///
/// نفس نمط [MaintenanceCenterController] و[TripLogController]: كائن
/// `ChangeNotifier` يملكه `AppController` ويُبدَّل مع المركبة النشطة.
///
/// العزل بين المركبات (§3، §17):
/// - كل الحالة لمركبة واحدة؛ تغيير المركبة يمسح كل شيء ويزيد "الحقبة".
/// - كل عملية غير متزامنة تلتقط الحقبة وتتجاهل نتيجتها إن تغيّرت
///   (رد متأخر لا يظهر أبداً في محادثة مركبة أخرى أو محادثة أخرى).
/// - المرفقات تُرفض إن كانت لمركبة أخرى، والـ API يرفض أي استجابة تخص
///   مركبة/محادثة غير المطلوبة.
///
/// لا منطق خادم هنا: التخزين الدائم، استرجاع السياق، Gemini، الأدلة
/// والإجراءات كلها من الخادم. التطبيق يرسل المعرّفات ويعرض النتيجة.
library;

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/ai_usage.dart';
import '../models/backend_analysis.dart';
import 'health_backend_api.dart';

/// سبب حالة غير طبيعية معروضة في الواجهة (§13.5).
enum AssistantIssueKind {
  vehicleNotSelected,
  offline,
  timeout,
  backendUnavailable,
  unauthorized,
  rateLimited,
  server,
  invalidResponse,
  validation,
  notFound,
}

class AssistantIssue {
  const AssistantIssue(this.kind, this.message);

  final AssistantIssueKind kind;

  /// رسالة الخادم أو الخطأ (عربية في الغالب) — تفاصيل تحت عنوان الحالة.
  final String message;

  /// رفض قد يكون سببه حد الذكاء الاصطناعي. خطأ البث يصل بلا رمز HTTP.
  AiRefusal? get refusal => switch (kind) {
        AssistantIssueKind.rateLimited => AiRefusal.limit,
        AssistantIssueKind.server => AiRefusal.service,
        _ => null,
      };

  static AssistantIssue fromError(Object error) {
    if (error is HealthApiException) {
      if (error.isResourceNotFound) {
        return AssistantIssue(AssistantIssueKind.notFound, error.message);
      }
      final kind = switch (error.kind) {
        HealthApiErrorKind.endpointUnavailable =>
          AssistantIssueKind.backendUnavailable,
        HealthApiErrorKind.network => AssistantIssueKind.offline,
        HealthApiErrorKind.timeout => AssistantIssueKind.timeout,
        HealthApiErrorKind.server => error.statusCode == 429
            ? AssistantIssueKind.rateLimited
            : AssistantIssueKind.server,
        HealthApiErrorKind.validation => AssistantIssueKind.validation,
        HealthApiErrorKind.unauthorized => AssistantIssueKind.unauthorized,
        HealthApiErrorKind.invalidResponse =>
          AssistantIssueKind.invalidResponse,
      };
      return AssistantIssue(kind, error.message);
    }
    if (error is ArgumentError) {
      return AssistantIssue(
          AssistantIssueKind.validation, '${error.message ?? error}');
    }
    return AssistantIssue(AssistantIssueKind.server, '$error');
  }
}

/// مرحلة الطلب الجاري (مؤشر المعالجة — §13.2، §14).
enum AssistantRequestPhase {
  creatingConversation,
  connecting,
  retrievingContext,
  analyzing,
  generating,
  recovering,
  cancelling,
}

AssistantRequestPhase _phaseFromStage(String? stage) {
  final value = (stage ?? '').toLowerCase().replaceAll(RegExp(r'[_\-\s]'), '');
  if (value.contains('context') || value.contains('retriev')) {
    return AssistantRequestPhase.retrievingContext;
  }
  if (value.contains('generat') || value.contains('stream')) {
    return AssistantRequestPhase.generating;
  }
  return AssistantRequestPhase.analyzing;
}

/// ما يلزم لإعادة إرسال طلب فاشل بنفس المعرّف (لا تكرار لدى الخادم).
class _PendingRequest {
  _PendingRequest({
    required this.requestId,
    required this.text,
    required this.attachments,
    required this.language,
    this.source,
    this.liveUnavailableReason,
    this.regenerateOf,
  });

  final String requestId;
  final String text;
  final List<AssistantAttachment> attachments;
  final String language;
  final String? source;
  final String? liveUnavailableReason;

  /// معرّف رد المساعد المُعاد توليده (null لرسالة جديدة).
  final String? regenerateOf;

  /// الحمولة المرسلة أول مرة: إعادة المحاولة تعيد استخدامها فيصل الجسم
  /// نفسه حرفياً مع المفتاح نفسه.
  AssistantMessageRequest? payload;

  Completer<void> _cancelSignal = Completer<void>();
  bool get cancelled => _cancelSignal.isCompleted;
  Future<void> get cancelSignal => _cancelSignal.future;

  void cancel() {
    if (!_cancelSignal.isCompleted) _cancelSignal.complete();
  }

  /// إعادة الاستخدام عند "إعادة المحاولة".
  void reset() {
    if (_cancelSignal.isCompleted) _cancelSignal = Completer<void>();
  }
}

enum _Outcome { completed, failed, unsupported, cancelled, detached }

class VehicleAssistantController extends ChangeNotifier {
  VehicleAssistantController({
    required this.api,
    DateTime Function()? clock,
    Future<void> Function(Duration)? sleep,
    String Function()? idFactory,
    this.streamTimeout = const Duration(minutes: 3),
    this.pollTimeout = const Duration(minutes: 2),
    this.pollDelays = const <Duration>[
      Duration(seconds: 2),
      Duration(seconds: 3),
      Duration(seconds: 5),
      Duration(seconds: 8),
    ],
  })  : _clock = clock ?? DateTime.now,
        _sleep = sleep ?? ((d) => Future<void>.delayed(d)),
        _idFactory = idFactory;

  final HealthBackendApi api;
  final DateTime Function() _clock;
  final Future<void> Function(Duration) _sleep;
  final String Function()? _idFactory;

  /// أقصى مدة لبث رد واحد قبل اعتباره منتهي المهلة.
  final Duration streamTimeout;

  /// أقصى مدة لاستطلاع طلب معلّق (202) قبل اعتباره منتهي المهلة.
  final Duration pollTimeout;
  final List<Duration> pollDelays;

  static const int pageSize = 20;
  static const int messagePageSize = 50;
  static const int maxAttachments = AssistantMessageRequest.maxAttachments;

  final Random _random = Random();
  int _sequence = 0;

  String _newId(String prefix) {
    final custom = _idFactory;
    if (custom != null) return '$prefix-${custom()}';
    _sequence++;
    final time = _clock().toUtc().microsecondsSinceEpoch.toRadixString(36);
    final noise = _random.nextInt(1 << 30).toRadixString(36);
    return '$prefix-$time-$_sequence-$noise';
  }

  bool _disposed = false;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _detachStream();
    super.dispose();
  }

  // ============================================================
  // المركبة والحِقَب
  // ============================================================

  String? _vehicleId;
  String? _vehicleLabel;

  /// تتغير مع المركبة فقط (قائمة المحادثات، الاقتراحات).
  int _vehicleEpoch = 0;

  /// تتغير مع المركبة أو المحادثة المعروضة (الرسائل والطلبات الجارية).
  int _viewEpoch = 0;

  /// انتهت العضوية أو لم يعد الموضوع متاحاً للحساب.
  VoidCallback? onScopeLost;

  /// انتهى طلب رسالة، ناجحاً أو فاشلاً: يتغير رصيد الرسائل.
  void Function(bool failed)? onMessageSettled;

  AssistantIssue _issueOf(Object error) {
    if (error is HealthApiException &&
        error.statusCode == 404 &&
        error.code == 'FLEET_NOT_FOUND') {
      onScopeLost?.call();
    }
    return AssistantIssue.fromError(error);
  }

  String? get vehicleId => _vehicleId;
  String? get vehicleLabel => _vehicleLabel;
  bool get hasVehicle => _vehicleId != null;

  /// تعيين المركبة النشطة (`vehicle:<serverId>`) أو null. أي مركبة أخرى
  /// تمسح كل الحالة: لا محادثة ولا مرفق ولا رد ينتقل بين مركبتين.
  void setVehicle(String? vehicleId, {String? label}) {
    final id = vehicleId?.trim();
    final normalized = id != null && isAssistantScope(id) ? id : null;
    _vehicleLabel = label;
    if (normalized == _vehicleId) {
      notifyListeners();
      return;
    }
    _vehicleEpoch++;
    _viewEpoch++;
    _detachStream();
    _vehicleId = normalized;
    _conversations = <AssistantConversation>[];
    _conversationsLoaded = false;
    _conversationsIssue = null;
    _conversationsHasMore = false;
    _query = '';
    _searchLocalOnly = false;
    _active = null;
    _messages = <AssistantMessage>[];
    _messagesIssue = null;
    _messagesHasMore = false;
    _conversationNotFound = false;
    _attachments.clear();
    _attachmentIssue = null;
    _source = null;
    _prefill = null;
    _activeRequest = null;
    _phase = null;
    _sendIssue = null;
    _actionIssue = null;
    _failed.clear();
    _suggestions = const <AssistantSuggestion>[];
    _suggestionsFromServer = false;
    _suggestionsIssue = null;
    notifyListeners();
  }

  bool _vehicleAlive(int epoch, String vehicle) =>
      !_disposed && epoch == _vehicleEpoch && vehicle == _vehicleId;

  bool _viewAlive(int epoch, String vehicle) =>
      !_disposed && epoch == _viewEpoch && vehicle == _vehicleId;

  // ============================================================
  // قائمة المحادثات
  // ============================================================

  List<AssistantConversation> _conversations = <AssistantConversation>[];
  bool _conversationsLoading = false;
  bool _conversationsLoaded = false;
  AssistantIssue? _conversationsIssue;
  bool _conversationsHasMore = false;
  String _query = '';
  bool _searchLocalOnly = false;

  bool get conversationsLoading => _conversationsLoading;
  bool get conversationsLoaded => _conversationsLoaded;
  AssistantIssue? get conversationsIssue => _conversationsIssue;
  bool get conversationsHasMore => _conversationsHasMore;
  String get searchQuery => _query;

  /// البحث يعمل على المحادثات المحمّلة فقط (لم يقبل الخادم معامل البحث).
  bool get searchLocalOnly => _searchLocalOnly;

  /// المحادثات المعروضة (مع تصفية محلية إن لم يدعم الخادم البحث).
  List<AssistantConversation> get conversations {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty || !_searchLocalOnly) {
      return List<AssistantConversation>.unmodifiable(_conversations);
    }
    return List<AssistantConversation>.unmodifiable(_conversations.where(
        (item) =>
            item.title.toLowerCase().contains(query) ||
            (item.lastMessagePreview ?? '').toLowerCase().contains(query)));
  }

  Future<void> loadConversations({String? query}) async {
    final vehicle = _vehicleId;
    if (vehicle == null) {
      _conversationsIssue = _noVehicle;
      notifyListeners();
      return;
    }
    if (query != null) _query = query.trim();
    final epoch = _vehicleEpoch;
    _conversationsLoading = true;
    _conversationsIssue = null;
    notifyListeners();
    try {
      final page = await api.listAssistantConversations(
        vehicle,
        limit: pageSize,
        query: _searchLocalOnly ? null : _query,
      );
      if (!_vehicleAlive(epoch, vehicle)) return;
      _conversations = page.items.toList();
      _conversationsHasMore = page.hasMore ?? page.items.length >= pageSize;
      _conversationsLoaded = true;
    } on HealthApiException catch (error) {
      if (!_vehicleAlive(epoch, vehicle)) return;
      if (_query.isNotEmpty &&
          !_searchLocalOnly &&
          error.kind == HealthApiErrorKind.validation) {
        // الخادم لا يقبل البحث: نبحث في المحادثات المحمّلة فقط.
        _searchLocalOnly = true;
        _conversationsLoading = false;
        await loadConversations();
        return;
      }
      _conversationsIssue = _issueOf(error);
    } finally {
      if (_vehicleAlive(epoch, vehicle)) {
        _conversationsLoading = false;
        notifyListeners();
      }
    }
  }

  void setSearchQuery(String query) {
    _query = query.trim();
    notifyListeners();
  }

  Future<void> loadMoreConversations() async {
    final vehicle = _vehicleId;
    if (vehicle == null || _conversationsLoading || !_conversationsHasMore) {
      return;
    }
    final epoch = _vehicleEpoch;
    _conversationsLoading = true;
    notifyListeners();
    try {
      final page = await api.listAssistantConversations(
        vehicle,
        limit: pageSize,
        offset: _conversations.length,
        query: _searchLocalOnly ? null : _query,
      );
      if (!_vehicleAlive(epoch, vehicle)) return;
      final known = _conversations.map((item) => item.id).toSet();
      _conversations.addAll(page.items.where((item) => known.add(item.id)));
      _conversationsHasMore = page.hasMore ?? page.items.length >= pageSize;
    } on HealthApiException catch (error) {
      if (!_vehicleAlive(epoch, vehicle)) return;
      _conversationsIssue = _issueOf(error);
    } finally {
      if (_vehicleAlive(epoch, vehicle)) {
        _conversationsLoading = false;
        notifyListeners();
      }
    }
  }

  AssistantIssue? _actionIssue;

  /// خطأ آخر إجراء على محادثة (إعادة تسمية/حذف/تقييم).
  AssistantIssue? get actionIssue => _actionIssue;

  void clearActionIssue() {
    _actionIssue = null;
    notifyListeners();
  }

  Future<bool> renameConversation(String conversationId, String title) async {
    final vehicle = _vehicleId;
    final clean = HealthBackendApi.sanitizeUserText(title, maxLength: 120);
    if (vehicle == null || clean == null) {
      _actionIssue = vehicle == null
          ? _noVehicle
          : const AssistantIssue(
              AssistantIssueKind.validation, 'عنوان المحادثة مطلوب.');
      notifyListeners();
      return false;
    }
    final epoch = _vehicleEpoch;
    try {
      final updated =
          await api.renameAssistantConversation(vehicle, conversationId, clean);
      if (!_vehicleAlive(epoch, vehicle)) return false;
      _conversations = <AssistantConversation>[
        for (final item in _conversations)
          item.id == updated.id ? updated : item,
      ];
      if (_active?.id == updated.id) _active = updated;
      _actionIssue = null;
      notifyListeners();
      return true;
    } on HealthApiException catch (error) {
      if (!_vehicleAlive(epoch, vehicle)) return false;
      _actionIssue = _issueOf(error);
      notifyListeners();
      return false;
    }
  }

  /// حذف نهائي — الواجهة مسؤولة عن طلب التأكيد الصريح قبل الاستدعاء.
  Future<bool> deleteConversation(String conversationId) async {
    final vehicle = _vehicleId;
    if (vehicle == null) return false;
    final epoch = _vehicleEpoch;
    try {
      await api.deleteAssistantConversation(vehicle, conversationId);
      if (!_vehicleAlive(epoch, vehicle)) return false;
      _conversations =
          _conversations.where((item) => item.id != conversationId).toList();
      if (_active?.id == conversationId) startNewConversation();
      _actionIssue = null;
      notifyListeners();
      return true;
    } on HealthApiException catch (error) {
      if (!_vehicleAlive(epoch, vehicle)) return false;
      _actionIssue = _issueOf(error);
      notifyListeners();
      return false;
    }
  }

  // ============================================================
  // المحادثة المعروضة
  // ============================================================

  AssistantConversation? _active;
  List<AssistantMessage> _messages = <AssistantMessage>[];
  bool _messagesLoading = false;
  AssistantIssue? _messagesIssue;
  bool _messagesHasMore = false;
  bool _conversationNotFound = false;

  AssistantConversation? get activeConversation => _active;
  List<AssistantMessage> get messages =>
      List<AssistantMessage>.unmodifiable(_messages);
  bool get messagesLoading => _messagesLoading;
  AssistantIssue? get messagesIssue => _messagesIssue;
  bool get messagesHasMore => _messagesHasMore;
  bool get conversationNotFound => _conversationNotFound;

  /// محادثة جديدة: تُنشأ على الخادم مع أول رسالة.
  void startNewConversation() {
    _viewEpoch++;
    _detachStream();
    _active = null;
    _messages = <AssistantMessage>[];
    _messagesIssue = null;
    _messagesHasMore = false;
    _conversationNotFound = false;
    _activeRequest = null;
    _phase = null;
    _sendIssue = null;
    _failed.clear();
    notifyListeners();
  }

  Future<void> openConversation(String conversationId) async {
    final vehicle = _vehicleId;
    if (vehicle == null) {
      _messagesIssue = _noVehicle;
      notifyListeners();
      return;
    }
    _viewEpoch++;
    _detachStream();
    final epoch = _viewEpoch;
    _active =
        _conversations.where((item) => item.id == conversationId).firstOrNull;
    _messages = <AssistantMessage>[];
    _messagesIssue = null;
    _conversationNotFound = false;
    _messagesHasMore = false;
    _activeRequest = null;
    _phase = null;
    _sendIssue = null;
    _failed.clear();
    _messagesLoading = true;
    notifyListeners();
    try {
      final conversation =
          await api.getAssistantConversation(vehicle, conversationId);
      if (!_viewAlive(epoch, vehicle)) return;
      _active = conversation;
      final page = await api.listAssistantMessages(vehicle, conversationId,
          limit: messagePageSize);
      if (!_viewAlive(epoch, vehicle)) return;
      _messages = page.items.reversed.toList();
      _messagesHasMore = page.hasMore ?? page.items.length >= messagePageSize;
    } on HealthApiException catch (error) {
      if (!_viewAlive(epoch, vehicle)) return;
      final issue = _issueOf(error);
      _conversationNotFound = issue.kind == AssistantIssueKind.notFound;
      if (_conversationNotFound) _active = null;
      _messagesIssue = issue;
    } finally {
      if (_viewAlive(epoch, vehicle)) {
        _messagesLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadOlderMessages() async {
    final vehicle = _vehicleId;
    final conversation = _active;
    if (vehicle == null ||
        conversation == null ||
        _messagesLoading ||
        !_messagesHasMore) {
      return;
    }
    final epoch = _viewEpoch;
    _messagesLoading = true;
    notifyListeners();
    try {
      final serverCount = _messages.where((item) => !item.local).length;
      final page = await api.listAssistantMessages(vehicle, conversation.id,
          limit: messagePageSize, offset: serverCount);
      if (!_viewAlive(epoch, vehicle)) return;
      final known = _messages.map((item) => item.id).toSet();
      _messages = <AssistantMessage>[
        ...page.items.reversed.where((item) => !known.contains(item.id)),
        ..._messages,
      ];
      _messagesHasMore = page.hasMore ?? page.items.length >= messagePageSize;
    } on HealthApiException catch (error) {
      if (!_viewAlive(epoch, vehicle)) return;
      _messagesIssue = _issueOf(error);
    } finally {
      if (_viewAlive(epoch, vehicle)) {
        _messagesLoading = false;
        notifyListeners();
      }
    }
  }

  // ============================================================
  // المرفقات وسياق الشاشة
  // ============================================================

  final List<AssistantAttachment> _attachments = <AssistantAttachment>[];
  String? _attachmentIssue;
  String? _source;
  String? _prefill;

  List<AssistantAttachment> get attachments =>
      List<AssistantAttachment>.unmodifiable(_attachments);
  String? get attachmentIssue => _attachmentIssue;

  /// الشاشة التي فُتح منها المساعد (يُرسل كـ `context.source`).
  String? get source => _source;

  /// نص مقترح يملأ مربع الكتابة مرة واحدة (من شاشة أخرى).
  String? takePrefill() {
    final value = _prefill;
    _prefill = null;
    return value;
  }

  /// يتحقق من المرفق: لمركبة نشطة، يخص هذه المركبة، بلا تكرار، وضمن الحد.
  /// يعيد رسالة الخطأ أو null عند القبول. لقطة حية جديدة تستبدل السابقة.
  String? addAttachment(AssistantAttachment attachment) {
    final vehicle = _vehicleId;
    String? issue;
    if (vehicle == null) {
      issue = 'اختر مركبة مسجّلة أولاً.';
    } else if (attachment.vehicleId != vehicle) {
      issue = 'هذا السجل يخص مركبة أخرى ولا يمكن إرفاقه.';
    } else {
      if (attachment.type == AssistantAttachmentType.liveSnapshot) {
        _attachments.removeWhere(
            (item) => item.type == AssistantAttachmentType.liveSnapshot);
      }
      final index =
          _attachments.indexWhere((item) => item.key == attachment.key);
      if (index >= 0) {
        _attachments[index] = attachment;
      } else if (_attachments.length >= maxAttachments) {
        issue = 'الحد الأقصى $maxAttachments مرفقاً للرسالة الواحدة.';
      } else {
        _attachments.add(attachment);
      }
    }
    _attachmentIssue = issue;
    notifyListeners();
    return issue;
  }

  void removeAttachment(String key) {
    _attachments.removeWhere((item) => item.key == key);
    _attachmentIssue = null;
    notifyListeners();
  }

  void clearAttachments() {
    _attachments.clear();
    _attachmentIssue = null;
    notifyListeners();
  }

  /// تهيئة المساعد من شاشة أخرى: سياق الشاشة، مرفقات، ونص مقترح.
  /// [newConversation] يبدأ محادثة جديدة (لا يخلط السياق بمحادثة قديمة).
  void prepare({
    String? source,
    List<AssistantAttachment> attachments = const <AssistantAttachment>[],
    String? prompt,
    bool newConversation = true,
  }) {
    if (newConversation && !sending) startNewConversation();
    _source = source;
    _attachments.clear();
    for (final attachment in attachments) {
      addAttachment(attachment);
    }
    final text = prompt?.trim();
    _prefill = text == null || text.isEmpty ? null : text;
    notifyListeners();
  }

  // ============================================================
  // الإرسال والبث
  // ============================================================

  _PendingRequest? _activeRequest;
  AssistantRequestPhase? _phase;
  AssistantIssue? _sendIssue;
  final Map<String, _PendingRequest> _failed = <String, _PendingRequest>{};
  StreamSubscription<AssistantStreamEvent>? _streamSub;
  Completer<_Outcome>? _streamDone;
  bool _streamingUnsupported = false;

  bool get sending => _activeRequest != null;
  AssistantRequestPhase? get phase => _phase;
  AssistantIssue? get sendIssue => _sendIssue;

  /// true بعد أن أجاب الخادم بأن نقطة البث غير منشورة (نستخدم JSON).
  bool get streamingUnsupported => _streamingUnsupported;

  String? _lastFailedRequestId;

  /// آخر طلب فشل ويمكن إعادته (لشريط الخطأ — يشمل إعادة التوليد).
  String? get lastFailedRequestId =>
      _lastFailedRequestId != null && _failed.containsKey(_lastFailedRequestId)
          ? _lastFailedRequestId
          : null;

  /// هل يمكن إعادة إرسال الطلب صاحب هذا المعرّف بنفس المعرّف؟
  bool canRetry(String? requestId) =>
      requestId != null && _failed.containsKey(requestId) && !sending;

  void clearSendIssue() {
    _sendIssue = null;
    notifyListeners();
  }

  Future<bool> send(
    String text, {
    required String language,
    String? liveUnavailableReason,
  }) async {
    final vehicle = _vehicleId;
    if (vehicle == null) {
      _sendIssue = _noVehicle;
      notifyListeners();
      return false;
    }
    if (sending) return false;
    final message = text.trim();
    if (message.isEmpty) return false;
    if (message.length > AssistantMessageRequest.maxMessageLength) {
      _sendIssue = const AssistantIssue(AssistantIssueKind.validation,
          'الرسالة أطول من الحد المسموح (4000 حرف).');
      notifyListeners();
      return false;
    }
    final request = _PendingRequest(
      requestId: _newId('req'),
      text: message,
      attachments: List<AssistantAttachment>.of(_attachments),
      language: language,
      source: _source,
      liveUnavailableReason: liveUnavailableReason,
    );
    _attachments.clear();
    _attachmentIssue = null;
    return _run(request);
  }

  /// إعادة إرسال طلب فاشل بنفس `requestId` (الخادم يعيد النتيجة نفسها ولا
  /// ينشئ رسالة مكررة).
  Future<bool> retry(String requestId) async {
    if (sending) return false;
    final request = _failed.remove(requestId);
    if (request == null) return false;
    request.reset();
    _lastFailedRequestId = null;
    if (request.regenerateOf != null) {
      _messages.removeWhere((item) =>
          item.requestId == requestId && item.id != request.regenerateOf);
      return _runRegenerate(request);
    }
    _messages.removeWhere((item) => item.requestId == requestId);
    return _run(request);
  }

  /// إعادة توليد آخر رد للمساعد (طلب جديد بمعرّف جديد).
  Future<bool> regenerate(String messageId, {required String language}) async {
    final vehicle = _vehicleId;
    final conversation = _active;
    if (vehicle == null || conversation == null || sending) return false;
    final target = _messages.where((item) => item.id == messageId).firstOrNull;
    if (target == null || !target.isAssistant || target.local) return false;
    return _runRegenerate(_PendingRequest(
      requestId: _newId('regen'),
      text: '',
      attachments: const <AssistantAttachment>[],
      language: language,
      regenerateOf: messageId,
    ));
  }

  /// إلغاء الطلب الجاري: يقطع البث ويطلب الإلغاء من الخادم (إن دعمه).
  Future<void> cancel() async {
    final request = _activeRequest;
    final vehicle = _vehicleId;
    if (request == null || vehicle == null || request.cancelled) return;
    request.cancel();
    _phase = AssistantRequestPhase.cancelling;
    notifyListeners();
    final done = _streamDone;
    if (done != null && !done.isCompleted) done.complete(_Outcome.cancelled);
    _detachStream();
    try {
      await api.cancelAssistantRequest(vehicle, request.requestId);
    } on HealthApiException {
      // نقطة الإلغاء قد لا تكون منشورة؛ قطع الاتصال يكفي محلياً.
    }
  }

  void _detachStream() {
    final sub = _streamSub;
    _streamSub = null;
    if (sub != null) unawaited(sub.cancel());
    final done = _streamDone;
    _streamDone = null;
    if (done != null && !done.isCompleted) done.complete(_Outcome.detached);
  }

  Future<bool> _run(_PendingRequest request) async {
    final vehicle = _vehicleId!;
    final epoch = _viewEpoch;
    final now = _clock().toUtc();
    final userId = 'local-${request.requestId}';
    final placeholderId = 'pending-${request.requestId}';
    final conversationId = _active?.id ?? '';
    _messages.add(AssistantMessage(
      id: userId,
      conversationId: conversationId,
      vehicleId: vehicle,
      role: AssistantRole.user,
      status: AssistantMessageStatus.sending,
      content: request.text,
      createdAt: now,
      requestId: request.requestId,
      attachments: <AssistantAttachmentRef>[
        for (final item in request.attachments) item.ref,
      ],
      local: true,
    ));
    _messages.add(AssistantMessage(
      id: placeholderId,
      conversationId: conversationId,
      vehicleId: vehicle,
      role: AssistantRole.assistant,
      status: AssistantMessageStatus.pending,
      content: '',
      createdAt: now,
      requestId: request.requestId,
      local: true,
    ));
    _activeRequest = request;
    _phase = AssistantRequestPhase.connecting;
    _sendIssue = null;
    notifyListeners();

    final ids = _Ids(userId: userId, assistantId: placeholderId);
    try {
      var conversation = _active;
      if (conversation == null) {
        _phase = AssistantRequestPhase.creatingConversation;
        notifyListeners();
        conversation = await api.createAssistantConversation(
          vehicleId: vehicle,
          requestId: 'conv-${request.requestId}',
          language: request.language,
          title: _titleFrom(request.text),
          source: request.source,
        );
        if (!_viewAlive(epoch, vehicle)) return false;
        _active = conversation;
        _conversations = <AssistantConversation>[
          conversation,
          ..._conversations.where((item) => item.id != conversation?.id),
        ];
        final id = conversation.id;
        _update(userId, (m) => m.copyWith(conversationId: id));
        _update(ids.assistantId, (m) => m.copyWith(conversationId: id));
      }
      final previous = request.payload;
      final payload = previous != null &&
              previous.conversationId == conversation.id &&
              previous.vehicleId == vehicle
          ? previous
          : AssistantMessageRequest(
              vehicleId: vehicle,
              conversationId: conversation.id,
              requestId: request.requestId,
              message: request.text,
              language: request.language,
              source: request.source,
              attachments: request.attachments,
              liveDataUnavailableReason: request.liveUnavailableReason,
            );
      request.payload = payload;
      final outcome = await _deliver(
        request,
        epoch,
        vehicle,
        ids,
        stream: () => api.streamAssistantMessage(payload),
        json: () => api.sendAssistantMessage(payload),
      );
      if (outcome == _Outcome.completed) _touchConversation(request.text);
      return outcome == _Outcome.completed;
    } on HealthApiException catch (error) {
      if (!_viewAlive(epoch, vehicle)) return false;
      _fail(request, ids, _issueOf(error));
      return false;
    } on ArgumentError catch (error) {
      if (!_viewAlive(epoch, vehicle)) return false;
      _fail(request, ids, _issueOf(error));
      return false;
    } finally {
      if (_viewAlive(epoch, vehicle) && identical(_activeRequest, request)) {
        _activeRequest = null;
        _phase = null;
        notifyListeners();
      }
      if (!_disposed) onMessageSettled?.call(_sendIssue != null);
    }
  }

  Future<bool> _runRegenerate(_PendingRequest request) async {
    final vehicle = _vehicleId!;
    final conversation = _active!;
    final epoch = _viewEpoch;
    final targetId = request.regenerateOf!;
    final index = _messages.indexWhere((item) => item.id == targetId);
    if (index < 0) return false;
    final previous = _messages[index];
    final placeholderId = 'pending-${request.requestId}';
    _messages[index] = AssistantMessage(
      id: placeholderId,
      conversationId: conversation.id,
      vehicleId: vehicle,
      role: AssistantRole.assistant,
      status: AssistantMessageStatus.pending,
      content: '',
      createdAt: _clock().toUtc(),
      requestId: request.requestId,
      local: true,
    );
    _activeRequest = request;
    _phase = AssistantRequestPhase.connecting;
    _sendIssue = null;
    notifyListeners();
    final ids = _Ids(userId: null, assistantId: placeholderId, acked: true);
    try {
      final outcome = await _deliver(
        request,
        epoch,
        vehicle,
        ids,
        stream: () => api.streamRegenerateAssistantMessage(
          vehicleId: vehicle,
          conversationId: conversation.id,
          messageId: targetId,
          requestId: request.requestId,
          language: request.language,
        ),
        json: () => api.regenerateAssistantMessage(
          vehicleId: vehicle,
          conversationId: conversation.id,
          messageId: targetId,
          requestId: request.requestId,
          language: request.language,
        ),
        restoreOnFailure: previous,
      );
      return outcome == _Outcome.completed;
    } on HealthApiException catch (error) {
      if (!_viewAlive(epoch, vehicle)) return false;
      _restore(ids.assistantId, previous);
      _failed[request.requestId] = request;
      _lastFailedRequestId = request.requestId;
      _sendIssue = _issueOf(error);
      return false;
    } finally {
      if (_viewAlive(epoch, vehicle) && identical(_activeRequest, request)) {
        _activeRequest = null;
        _phase = null;
        notifyListeners();
      }
      if (!_disposed) onMessageSettled?.call(_sendIssue != null);
    }
  }

  /// يحاول البث أولاً ثم JSON عادي. بعد انقطاع البث يُسترد الرد بإعادة
  /// الإرسال بنفس `requestId` (idempotent) ثم استطلاع حالة الطلب.
  Future<_Outcome> _deliver(
    _PendingRequest request,
    int epoch,
    String vehicle,
    _Ids ids, {
    required Stream<AssistantStreamEvent> Function() stream,
    required Future<AssistantExchange> Function() json,
    AssistantMessage? restoreOnFailure,
  }) async {
    if (!_streamingUnsupported) {
      final outcome =
          await _deliverStream(request, epoch, vehicle, ids, stream);
      switch (outcome) {
        case _StreamResult(outcome: _Outcome.completed):
          return _Outcome.completed;
        case _StreamResult(outcome: _Outcome.cancelled):
          if (_viewAlive(epoch, vehicle)) _markCancelled(request, ids);
          return _Outcome.cancelled;
        case _StreamResult(outcome: _Outcome.detached):
          return _Outcome.detached;
        case _StreamResult(outcome: _Outcome.unsupported):
          _streamingUnsupported = true;
        case _StreamResult(
            outcome: _Outcome.failed,
            :final issue,
            :final fatal
          ):
          if (fatal) {
            _failAfterStream(request, ids, issue!, restoreOnFailure);
            return _Outcome.failed;
          }
          // انقطاع/مهلة: الاسترداد عبر JSON بنفس المعرّف.
          _phase = AssistantRequestPhase.recovering;
          notifyListeners();
      }
    }
    try {
      return await _deliverJson(request, epoch, vehicle, ids, json,
          restoreOnFailure: restoreOnFailure);
    } on HealthApiException catch (error) {
      if (!_viewAlive(epoch, vehicle)) return _Outcome.detached;
      if (request.cancelled) {
        _markCancelled(request, ids);
        return _Outcome.cancelled;
      }
      _failAfterStream(
          request, ids, _issueOf(error), restoreOnFailure);
      return _Outcome.failed;
    }
  }

  Future<_StreamResult> _deliverStream(
    _PendingRequest request,
    int epoch,
    String vehicle,
    _Ids ids,
    Stream<AssistantStreamEvent> Function() open,
  ) async {
    final done = Completer<_Outcome>();
    _streamDone = done;
    var lastSeq = 0;
    final buffer = StringBuffer();
    var gotFinal = false;
    AssistantStreamEvent? serverError;
    Object? streamError;

    _streamSub = open().listen(
      (event) {
        if (!_viewAlive(epoch, vehicle) || request.cancelled) return;
        switch (event.type) {
          case AssistantStreamEventType.ack:
            _acknowledge(ids, event.userMessage, event.userMessageId,
                event.assistantMessageId);
            _phase = AssistantRequestPhase.retrievingContext;
          case AssistantStreamEventType.status:
            _phase = _phaseFromStage(event.stage);
          case AssistantStreamEventType.delta:
            final seq = event.seq;
            if (seq != null) {
              // نفس الجزء مرتين (إعادة إرسال) يُتجاهل؛ الترتيب محفوظ بالتسلسل.
              if (seq <= lastSeq) return;
              lastSeq = seq;
            }
            buffer.write(event.text ?? '');
            _phase = AssistantRequestPhase.generating;
            final text = buffer.toString();
            _update(
                ids.assistantId,
                (m) => m.copyWith(
                    content: text, status: AssistantMessageStatus.streaming));
          case AssistantStreamEventType.message:
            final message = event.message!;
            if (event.userMessage != null) {
              _acknowledge(ids, event.userMessage, null, null);
            }
            _replace(ids.assistantId, message);
            ids.assistantId = message.id;
            gotFinal = message.status == AssistantMessageStatus.completed;
          case AssistantStreamEventType.error:
            serverError = event;
          case AssistantStreamEventType.done:
            break;
        }
        notifyListeners();
      },
      onError: (Object error) {
        streamError = error;
        if (!done.isCompleted) done.complete(_Outcome.failed);
      },
      onDone: () {
        if (!done.isCompleted) {
          done.complete(gotFinal ? _Outcome.completed : _Outcome.failed);
        }
      },
      cancelOnError: true,
    );

    final outcome = await done.future.timeout(streamTimeout, onTimeout: () {
      final sub = _streamSub;
      _streamSub = null;
      if (sub != null) unawaited(sub.cancel());
      streamError = const HealthApiException(
        'انتهت المهلة قبل اكتمال الرد.',
        kind: HealthApiErrorKind.timeout,
        retryable: true,
      );
      return _Outcome.failed;
    });
    if (identical(_streamDone, done)) {
      _streamDone = null;
      _streamSub = null;
    }
    if (outcome == _Outcome.completed || gotFinal) {
      return const _StreamResult(_Outcome.completed);
    }
    if (outcome == _Outcome.cancelled || outcome == _Outcome.detached) {
      return _StreamResult(outcome);
    }
    if (!_viewAlive(epoch, vehicle)) {
      return const _StreamResult(_Outcome.detached);
    }
    final error = streamError;
    if (error is HealthApiException &&
        error.isEndpointUnavailable &&
        !error.isResourceNotFound &&
        !ids.acked) {
      return const _StreamResult(_Outcome.unsupported);
    }
    final failure = serverError;
    if (failure != null) {
      // خطأ أعلنه الخادم: لا يفيد الاسترداد إلا إن قال إنه قابل للإعادة.
      final issue = AssistantIssue(
        AssistantIssueKind.server,
        failure.errorMessage ?? 'تعذّر على الخادم إكمال الرد.',
      );
      return _StreamResult(_Outcome.failed,
          issue: issue, fatal: failure.retryable != true);
    }
    if (error is HealthApiException && !error.retryable) {
      return _StreamResult(_Outcome.failed,
          issue: _issueOf(error), fatal: true);
    }
    // انقطاع/مهلة/بث ناقص: قابل للاسترداد.
    return const _StreamResult(_Outcome.failed);
  }

  Future<_Outcome> _deliverJson(
    _PendingRequest request,
    int epoch,
    String vehicle,
    _Ids ids,
    Future<AssistantExchange> Function() json, {
    AssistantMessage? restoreOnFailure,
  }) async {
    if (_phase != AssistantRequestPhase.recovering) {
      _phase = AssistantRequestPhase.analyzing;
      notifyListeners();
    }
    var exchange = await _unlessCancelled(json(), request);
    if (!_viewAlive(epoch, vehicle)) return _Outcome.detached;
    if (exchange == null || request.cancelled) {
      _markCancelled(request, ids);
      return _Outcome.cancelled;
    }
    if (_applyExchange(ids, exchange)) return _Outcome.completed;
    if (exchange.status == AssistantMessageStatus.failed) {
      throw HealthApiException(
        exchange.assistantMessage?.errorMessage ??
            'تعذّر على الخادم إكمال الرد.',
        kind: HealthApiErrorKind.server,
      );
    }

    // طلب معلّق (202): استطلاع حالته حتى الاكتمال أو المهلة.
    final deadline = _clock().add(pollTimeout);
    var attempt = 0;
    while (_clock().isBefore(deadline)) {
      await _unlessCancelled(
          _sleep(pollDelays[min(attempt, pollDelays.length - 1)]), request);
      attempt++;
      if (!_viewAlive(epoch, vehicle)) return _Outcome.detached;
      if (request.cancelled) {
        _markCancelled(request, ids);
        return _Outcome.cancelled;
      }
      try {
        final status = await _unlessCancelled(
            api.getAssistantRequest(vehicle, request.requestId), request);
        if (!_viewAlive(epoch, vehicle)) return _Outcome.detached;
        if (status == null || request.cancelled) {
          _markCancelled(request, ids);
          return _Outcome.cancelled;
        }
        final message = status.message;
        if (status.status == AssistantMessageStatus.completed &&
            message != null) {
          _replace(ids.assistantId, message);
          ids.assistantId = message.id;
          notifyListeners();
          return _Outcome.completed;
        }
        if (status.status == AssistantMessageStatus.failed) {
          throw HealthApiException(
            status.errorMessage ?? 'تعذّر على الخادم إكمال الرد.',
            kind: HealthApiErrorKind.server,
            retryable: status.retryable ?? false,
          );
        }
        if (status.status == AssistantMessageStatus.cancelled) {
          _markCancelled(request, ids);
          return _Outcome.cancelled;
        }
        _phase = _phaseFromStage(status.stage);
        notifyListeners();
      } on HealthApiException catch (error) {
        if (error.isEndpointUnavailable && !error.isResourceNotFound) {
          // لا نقطة حالة: إعادة الإرسال بنفس المعرّف تعيد الحالة نفسها.
          final again = await _unlessCancelled(json(), request);
          if (!_viewAlive(epoch, vehicle)) return _Outcome.detached;
          if (again == null || request.cancelled) {
            _markCancelled(request, ids);
            return _Outcome.cancelled;
          }
          exchange = again;
          if (_applyExchange(ids, exchange)) return _Outcome.completed;
        } else if (!error.retryable) {
          rethrow;
        }
      }
    }
    throw const HealthApiException(
      'لم يكتمل الرد في الوقت المحدد. يمكنك إعادة المحاولة لاحقاً.',
      kind: HealthApiErrorKind.timeout,
      retryable: true,
    );
  }

  /// ينتظر [future] أو إلغاء الطلب (null عند الإلغاء). أخطاء [future] بعد
  /// الإلغاء تُهمل.
  static Future<T?> _unlessCancelled<T>(
      Future<T> future, _PendingRequest request) {
    if (request.cancelled) {
      unawaited(future.then((_) {}, onError: (Object _) {}));
      return Future<T?>.value(null);
    }
    return Future.any<T?>(<Future<T?>>[
      future,
      request.cancelSignal.then((_) => null),
    ]);
  }

  /// يطبّق نتيجة JSON؛ true إن وصل الرد مكتملاً.
  bool _applyExchange(_Ids ids, AssistantExchange exchange) {
    _acknowledge(ids, exchange.userMessage, exchange.userMessage?.id,
        exchange.assistantMessage?.id);
    final assistant = exchange.assistantMessage;
    if (assistant != null &&
        assistant.status == AssistantMessageStatus.completed) {
      _replace(ids.assistantId, assistant);
      ids.assistantId = assistant.id;
      notifyListeners();
      return true;
    }
    notifyListeners();
    return false;
  }

  void _acknowledge(_Ids ids, AssistantMessage? user, String? userMessageId,
      String? assistantMessageId) {
    ids.acked = true;
    final userId = ids.userId;
    if (userId != null) {
      if (user != null) {
        final local = _messages.where((item) => item.id == userId).firstOrNull;
        _replace(
            userId,
            user.copyWith(
              local: false,
              attachments: user.attachments.isEmpty ? local?.attachments : null,
            ));
        ids.userId = user.id;
      } else if (userMessageId != null) {
        _update(
            userId,
            (m) => m.copyWith(
                id: userMessageId,
                status: AssistantMessageStatus.completed,
                local: false));
        ids.userId = userMessageId;
      } else {
        _update(userId,
            (m) => m.copyWith(status: AssistantMessageStatus.completed));
      }
    }
    if (assistantMessageId != null && assistantMessageId != ids.assistantId) {
      final current = ids.assistantId;
      _update(current, (m) => m.copyWith(id: assistantMessageId, local: false));
      ids.assistantId = assistantMessageId;
    }
  }

  void _fail(_PendingRequest request, _Ids ids, AssistantIssue issue) {
    _failed[request.requestId] = request;
    _lastFailedRequestId = request.requestId;
    _sendIssue = issue;
    if (!ids.acked) {
      final userId = ids.userId;
      if (userId != null) {
        _update(
            userId,
            (m) => m.copyWith(
                status: AssistantMessageStatus.failed,
                errorMessage: issue.message));
      }
      _messages.removeWhere((item) => item.id == ids.assistantId);
    } else {
      _update(
          ids.assistantId,
          (m) => m.copyWith(
              status: m.content.isEmpty
                  ? AssistantMessageStatus.failed
                  : AssistantMessageStatus.incomplete,
              errorMessage: issue.message));
    }
    notifyListeners();
  }

  void _failAfterStream(_PendingRequest request, _Ids ids, AssistantIssue issue,
      AssistantMessage? restore) {
    if (restore != null) {
      _restore(ids.assistantId, restore);
      _failed[request.requestId] = request;
      _lastFailedRequestId = request.requestId;
      _sendIssue = issue;
      notifyListeners();
      return;
    }
    _fail(request, ids, issue);
  }

  void _markCancelled(_PendingRequest request, _Ids ids) {
    if (!ids.acked && ids.userId != null) {
      _update(ids.userId!,
          (m) => m.copyWith(status: AssistantMessageStatus.cancelled));
      _failed[request.requestId] = request;
      _lastFailedRequestId = request.requestId;
    }
    _update(ids.assistantId,
        (m) => m.copyWith(status: AssistantMessageStatus.cancelled));
    notifyListeners();
  }

  void _restore(String placeholderId, AssistantMessage previous) {
    final index = _messages.indexWhere((item) => item.id == placeholderId);
    if (index >= 0) _messages[index] = previous;
  }

  void _update(String id, AssistantMessage Function(AssistantMessage) change) {
    final index = _messages.indexWhere((item) => item.id == id);
    if (index >= 0) _messages[index] = change(_messages[index]);
  }

  /// يستبدل رسالة محلية برسالة الخادم؛ وإن كانت رسالة الخادم موجودة
  /// مسبقاً (إعادة اتصال) تُحذف النسخة المحلية بدل التكرار.
  void _replace(String id, AssistantMessage message) {
    final existing =
        _messages.indexWhere((item) => item.id == message.id && item.id != id);
    final index = _messages.indexWhere((item) => item.id == id);
    if (existing >= 0) {
      _messages[existing] = message;
      if (index >= 0) _messages.removeAt(index);
      return;
    }
    if (index >= 0) {
      _messages[index] = message;
    } else {
      _messages.add(message);
    }
  }

  void _touchConversation(String text) {
    final active = _active;
    if (active == null) return;
    final updated = active.copyWith(
      updatedAt: _clock().toUtc(),
      lastMessagePreview: text.length > 80 ? text.substring(0, 80) : text,
    );
    _active = updated;
    _conversations = <AssistantConversation>[
      updated,
      ..._conversations.where((item) => item.id != updated.id),
    ];
  }

  static String _titleFrom(String text) {
    final line = text.split('\n').first.trim();
    return line.length > 60 ? '${line.substring(0, 60)}…' : line;
  }

  // ============================================================
  // التقييم
  // ============================================================

  Future<bool> submitFeedback(
    String messageId,
    AssistantFeedbackType type, {
    String? comment,
  }) async {
    final vehicle = _vehicleId;
    final conversation = _active;
    if (vehicle == null || conversation == null) return false;
    final target = _messages.where((item) => item.id == messageId).firstOrNull;
    if (target == null ||
        !target.isAssistant ||
        target.local ||
        target.status != AssistantMessageStatus.completed) {
      return false;
    }
    final epoch = _viewEpoch;
    final previous = target.feedback;
    _update(messageId, (m) => m.copyWith(feedback: type));
    _actionIssue = null;
    notifyListeners();
    try {
      await api.submitAssistantFeedback(
        vehicleId: vehicle,
        conversationId: conversation.id,
        messageId: messageId,
        type: type,
        comment: comment,
      );
      return true;
    } on HealthApiException catch (error) {
      if (!_viewAlive(epoch, vehicle)) return false;
      _update(
          messageId,
          (m) => previous == null
              ? m.copyWith(clearFeedback: true)
              : m.copyWith(feedback: previous));
      _actionIssue = _issueOf(error);
      notifyListeners();
      return false;
    }
  }

  // ============================================================
  // الأسئلة المقترحة
  // ============================================================

  List<AssistantSuggestion> _suggestions = const <AssistantSuggestion>[];
  bool _suggestionsLoading = false;
  bool _suggestionsFromServer = false;
  AssistantIssue? _suggestionsIssue;

  List<AssistantSuggestion> get suggestions => _suggestions;
  bool get suggestionsLoading => _suggestionsLoading;
  bool get suggestionsFromServer => _suggestionsFromServer;
  AssistantIssue? get suggestionsIssue => _suggestionsIssue;

  /// يعرض [local] فوراً (مشتقة من بيانات المركبة + أسئلة عامة) ثم يستبدلها
  /// باقتراحات الخادم إن توفرت.
  Future<void> loadSuggestions({
    required String language,
    required List<AssistantSuggestion> local,
    String? source,
  }) async {
    final vehicle = _vehicleId;
    if (vehicle == null) return;
    final epoch = _vehicleEpoch;
    if (!_suggestionsFromServer) _suggestions = local;
    _suggestionsLoading = true;
    _suggestionsIssue = null;
    notifyListeners();
    try {
      final server = await api.getAssistantSuggestions(vehicle,
          language: language, source: source, conversationId: _active?.id);
      if (!_vehicleAlive(epoch, vehicle)) return;
      if (server.isNotEmpty) {
        _suggestions = server;
        _suggestionsFromServer = true;
      } else {
        _suggestions = local;
        _suggestionsFromServer = false;
      }
    } on HealthApiException catch (error) {
      if (!_vehicleAlive(epoch, vehicle)) return;
      _suggestions = local;
      _suggestionsFromServer = false;
      _suggestionsIssue = _issueOf(error);
    } finally {
      if (_vehicleAlive(epoch, vehicle)) {
        _suggestionsLoading = false;
        notifyListeners();
      }
    }
  }

  static const AssistantIssue _noVehicle = AssistantIssue(
      AssistantIssueKind.vehicleNotSelected,
      'اختر مركبة مسجّلة لاستخدام المساعد الذكي.');
}

/// معرّفات الرسالتين الجاريتين (تتغير عند تأكيد الخادم).
class _Ids {
  _Ids({required this.userId, required this.assistantId, this.acked = false});
  String? userId;
  String assistantId;

  /// استلم الخادم الطلب (ack أو رسالة مستخدم مؤكدة).
  bool acked;
}

class _StreamResult {
  const _StreamResult(this.outcome, {this.issue, this.fatal = false});
  final _Outcome outcome;
  final AssistantIssue? issue;

  /// فشل لا يفيد معه الاسترداد عبر JSON.
  final bool fatal;
}
