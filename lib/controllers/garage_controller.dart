import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/garage_model_library.dart';
import '../data/garage_store.dart';
import '../models.dart';
import '../models/body_signals.dart';
import '../models/garage_model.dart';
import '../models/vehicle_catalog_data.dart' show VehicleBodyType;
import '../models/vehicle_specs.dart' show VehicleSpecs;
import '../services/demo_drive.dart';
import '../services/garage_health_map.dart';
import '../services/vehicle_motion_tracker.dart';
import '../theme/app_theme_settings.dart' show ThemeColorMath;
import '../widgets/vehicle_3d/vehicle_3d_view.dart' show VehiclePaint;
import '../widgets/virtual_garage/garage_engine.dart';
import 'app_controller.dart';

enum GaragePhase {
  /// يبحث عن النموذج المناسب.
  matching,

  /// نموذج تقريبي ينتظر موافقة المستخدم.
  approval,
  loading,
  ready,

  /// لا نموذج مناسب، أو رفض المستخدم التقريبي: تُعرض صورة السيارة.
  photo,
  failed,
}

/// بيئة عرض من assets/virtual_garage/environments.json. [data] يذهب إلى
/// المحرّك كما هو؛ إضافة بيئة لا تحتاج تغيير كود.
@immutable
class GarageEnvironment {
  const GarageEnvironment(this.id, this.data);

  final String id;
  final Map<String, Object?> data;

  static const String asset = 'assets/virtual_garage/environments.json';
  static const String fallbackId = 'showroom';

  Color _color(String group, String key) {
    final value = data[group];
    return ThemeColorMath.tryParseHex(value is Map ? value[key] : null) ??
        const Color(0xFF23282F);
  }

  Color get sky => _color('sky', 'top');
  Color get horizon => _color('sky', 'horizon');
  Color get floor => _color('floor', 'color');

  /// صورة مصغّرة للمكان، أو null للاستوديوهات المرسومة.
  String? get thumbnail {
    final place = data['place'];
    return place is Map && place['picture'] is String
        ? 'assets/virtual_garage/places/${id}_thumb.webp'
        : null;
  }

  /// [group]: `environments` للمرآب، `driving` لمشاهد الطريق.
  static Future<List<GarageEnvironment>> load(AssetBundle bundle,
      {String group = 'environments'}) async {
    final json = jsonDecode(await bundle.loadString(asset));
    return [
      for (final item in (json as Map)[group] as List)
        if (item is Map && item['id'] is String)
          GarageEnvironment(
              item['id'] as String, Map<String, Object?>.from(item)),
    ];
  }
}

/// حالة المرآب الافتراضي: مركبة واحدة، ونموذجها، ومظهرها، وتفاعلاتها.
///
/// يقرأ من [AppController] ولا يكتب فيه إلا لون السيارة الحقيقي حين يؤكده
/// المستخدم. لا يرسل أي أمر إلى جهاز OBD.
class GarageController extends ChangeNotifier {
  GarageController({
    required this.app,
    GarageEngine Function()? engineFactory,
    AssetBundle? bundle,
  })  : _engineFactory = engineFactory ?? WebGarageEngine.new,
        _bundle = bundle ?? rootBundle {
    app.addListener(_onApp);
    unawaited(_open());
  }

  static const int maxUndo = 40;

  final AppController app;
  final GarageEngine Function() _engineFactory;
  final AssetBundle _bundle;

  GarageStore get store => app.garageStore;
  GarageModelLibrary get library => app.garageLibrary;

  GarageEngine? _engine;
  GarageEngine? get engine => _engine;
  VehicleDetailsRecord? _vehicle;
  VehicleDetailsRecord? get vehicle => _vehicle;
  GaragePhase _phase = GaragePhase.matching;
  GaragePhase get phase => _phase;
  GarageMatch? _match;
  GarageMatch? get match => _match;
  GarageModelFailure? _failure;
  GarageModelFailure? get failure => _failure;

  /// 0..1 أثناء تنزيل حقيقي، null حين لا يُعرف التقدم.
  double? _progress;
  double? get progress => _progress;

  List<GarageEnvironment> _environments = const [];
  List<GarageEnvironment> get environments => _environments;
  List<GarageEnvironment> _roads = const [];
  List<GarageEnvironment> get roads => _roads;

  GarageLook _look = GarageLook.original;
  GarageLook get look => _look;
  final List<GarageLook> _undo = [];
  bool get canUndo => _undo.isNotEmpty;
  bool _comparing = false;
  bool get comparing => _comparing;

  final Set<GaragePart> _openParts = {};
  Set<GaragePart> get openParts => _openParts;
  final Map<String, bool> _lamps = {};
  Map<String, bool> get lamps => _lamps;
  bool _spinning = false;
  bool get spinning => _spinning;
  double _steering = 0;
  double get steering => _steering;
  bool _autoRotate = false;
  bool get autoRotate => _autoRotate;
  bool _freeOrbit = false;
  bool get freeOrbit => _freeOrbit;
  GarageView _view = GarageView.frontThreeQuarter;
  GarageView get view => _view;

  /// نموذج نوع الهيكل أثناء القيادة بدل نموذج بلا عجلات تدور، إن اختار
  /// المستخدم ذلك ([GarageDrivingModel.animated]).
  GarageModelInfo? _substitute;
  bool get substituting => _substitute != null;

  /// النموذج المعروض الآن.
  GarageModelInfo? get shownModel => _substitute ?? _match?.model;

  /// صورة المزوّد للسيارة المطابقة: معاينة أثناء التحميل، وبديل حين لا
  /// يُعرض مجسّم. من مضيف مسموح فقط.
  Uri? get providerPreview {
    final provider = _match?.model?.provider;
    final url = provider?.previews[_previewPaint] ?? provider?.preview;
    final remote = library.remote;
    return url != null && remote != null && remote.allows(url) ? url : null;
  }

  /// لون صورة المزوّد الذي وافق عليه المستخدم، أو null للون الأصلي. للعرض
  /// هنا فقط: لا يغيّر لون السيارة المسجّل ولا المجسّم.
  String? _previewPaint;
  String? get previewPaint => _previewPaint;

  /// أقرب لون متاح لصور المزوّد إلى لون السيارة المسجّل، يُقترح ولا يُطبَّق
  /// إلا بموافقة. null إن لم يسجّل المستخدم لوناً أو لم يقرب لون.
  String? get suggestedPreviewPaint {
    final id = _vehicle?.id;
    final paint = id == null ? null : app.vehiclePaint(id);
    final previews = _match?.model?.provider?.previews ?? const {};
    if (paint == null || previews.isEmpty) return null;
    final name = GarageProviderPaint.nearest(paint);
    return previews.containsKey(name) ? name : null;
  }

  void setPreviewPaint(String? name) {
    _previewPaint = name;
    _notify();
  }

  /// تجديد الرابط الموقَّع المنتهي مرة واحدة لكل تحميل.
  bool _renewed = false;

  GarageModelRequest? _request;
  int _generation = 0;
  bool _disposed = false;
  bool _moving = false;
  bool _reducedMotion = false;

  /// السيارة تتحرك فعلاً: التخصيص والتفاعل متوقفان حتى تتوقف.
  bool get locked => _moving || _motion.moving;

  /// الكاميرا للراكب فقط أثناء الحركة.
  bool get cameraLocked => locked && !passenger;

  GarageVehicleSettings get settings => _vehicle == null
      ? GarageVehicleSettings.empty
      : store.settingsFor(_vehicle!.id);

  GarageCapabilities get capabilities =>
      _engine?.capabilities ?? GarageCapabilities.none;

  /// الرسّام المدمج بدل WebGL: اختيار المستخدم أو عدم دعم الجهاز.
  bool get basic =>
      store.quality == GarageQuality.basic ||
      _engine?.status == GarageEngineStatus.unsupported;

  bool get dirty => _look != settings.look;

  // ---- الألوان الفعلية المعروضة ----

  Color get actualPaint =>
      (_vehicle == null ? null : app.vehiclePaint(_vehicle!.id)) ??
      VehiclePaint.fallback.color;
  Color get actualInterior =>
      settings.actualInterior ?? GarageLook.defaultInterior;
  int get actualWheelInches =>
      settings.actualWheelInches ?? GarageLook.defaultWheelInches;

  GarageLook get shownLook => _comparing ? GarageLook.original : _look;
  Color get shownPaint => shownLook.paint ?? actualPaint;

  GarageVehicleQuery get query => queryOf(app,
      make: _vehicle?.make,
      model: _vehicle?.model,
      year: _vehicle?.year,
      specs: _vehicle?.specs);

  /// ما يُرسل إلى الفهرس لسيارة: نوع الهيكل من المواصفات، أو من كتالوج
  /// المركبات إن لم يُحدد.
  static GarageVehicleQuery queryOf(AppController app,
      {String? make, String? model, int? year, VehicleSpecs? specs}) {
    return GarageVehicleQuery(
      make: make,
      model: model,
      year: year,
      generationId: specs?.generationId,
      trim: specs?.trim,
      bodyType: specs?.bodyType ??
          app.vehicleCatalog.bodyTypeFor(
            make: make,
            model: model,
            year: year,
            generationId: specs?.generationId,
          ),
      market: specs?.productionMarket,
    );
  }

  // ---- الفتح والتحميل ----

  void _set(GaragePhase phase) {
    _phase = phase;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _onApp() {
    final next = app.vehicleDetails;
    if (next?.id != _vehicle?.id || _queryChanged(next)) {
      unawaited(_open());
      return;
    }
    _vehicle = next;
    _moving = app.vehicleInMotion;
    _syncMotion();
    _notify();
  }

  bool _queryChanged(VehicleDetailsRecord? next) =>
      next?.make != _vehicle?.make ||
      next?.model != _vehicle?.model ||
      next?.year != _vehicle?.year ||
      next?.specs?.bodyType != _vehicle?.specs?.bodyType ||
      next?.specs?.generationId != _vehicle?.specs?.generationId ||
      next?.specs?.trim != _vehicle?.specs?.trim;

  Future<void> _open() async {
    final generation = ++_generation;
    _request?.cancel();
    _request = null;
    _vehicle = app.vehicleDetails;
    _moving = app.vehicleInMotion;
    _match = null;
    _substitute = null;
    _previewPaint = null;
    _renewed = false;
    _failure = null;
    _progress = null;
    _undo.clear();
    _comparing = false;
    _openParts.clear();
    _lamps.clear();
    _spinning = false;
    _steering = 0;
    _autoRotate = false;
    _view = GarageView.frontThreeQuarter;
    _tracker.reset();
    _demo = null;
    _motion = VehicleMotion.none;
    _passenger = false;
    _engine?.send('resetCamera');
    _set(GaragePhase.matching);
    await store.load();
    if (_environments.isEmpty) {
      _environments = await GarageEnvironment.load(_bundle);
      _roads = await GarageEnvironment.load(_bundle, group: 'driving');
    }
    await app.vehicleCatalog.load();
    if (_disposed || generation != _generation) return;
    _look = settings.look;
    if (_vehicle == null) return _set(GaragePhase.photo);
    final match = await library.match(query);
    if (_disposed || generation != _generation) return;
    _match = match;
    final model = match.model;
    if (model == null || settings.declined.contains(model.id)) {
      return _set(GaragePhase.photo);
    }
    final approximate =
        match.needsApproval || (match.kind == GarageMatchKind.underReview);
    if (approximate && !settings.accepted.contains(model.id)) {
      return _set(GaragePhase.approval);
    }
    await _loadModel();
  }

  Future<void> accept() async {
    final model = _match?.model;
    final id = _vehicle?.id;
    if (model == null || id == null) return;
    await store.update(
        id,
        (s) => s.copyWith(
            accepted: {...s.accepted, model.id},
            declined: {...s.declined}..remove(model.id)));
    await _loadModel();
  }

  Future<void> decline() async {
    final model = _match?.model;
    final id = _vehicle?.id;
    if (model == null || id == null) return;
    await store.update(
        id,
        (s) => s.copyWith(
            declined: {...s.declined, model.id},
            accepted: {...s.accepted}..remove(model.id)));
    _request?.cancel();
    _releaseEngine();
    _set(GaragePhase.photo);
  }

  Future<void> retry() {
    if (_match == null) return _open();
    // رابط منتهٍ: الإعادة تطلب رابطاً جديداً من الخادم، لا الرابط نفسه.
    if (_failure == GarageModelFailure.expired) {
      _renewed = false;
      return _renew();
    }
    return _loadModel(restartEngine: true);
  }

  /// يطلب من الخادم رابطاً جديداً للنموذج نفسه، بلا إعادة ضبط المظهر أو
  /// الحركة.
  Future<void> _renew() async {
    final generation = _generation;
    _renewed = true;
    _set(GaragePhase.loading);
    final match = await library.match(query);
    if (_disposed || generation != _generation) return;
    final before = _match?.model;
    _match = match;
    if (match.model?.id != before?.id) {
      // تغيّر ما يعرضه الفهرس: مسار الفتح الكامل يقرر الموافقة من جديد.
      return _open();
    }
    await _loadModel();
  }

  /// الطول الذي يُكبَّر إليه نموذج مزوّد بلا وحدات حقيقية.
  static double typicalLength(VehicleBodyType? type) => switch (type) {
        VehicleBodyType.hatchback => 4.2,
        VehicleBodyType.liftback => 4.6,
        VehicleBodyType.coupe => 4.5,
        VehicleBodyType.convertible => 4.4,
        VehicleBodyType.roadster => 4.0,
        VehicleBodyType.suv => 4.7,
        VehicleBodyType.crossover => 4.45,
        VehicleBodyType.pickup => 5.3,
        VehicleBodyType.van => 5.1,
        VehicleBodyType.minivan => 4.9,
        VehicleBodyType.truck => 7.5,
        VehicleBodyType.bus => 11.0,
        VehicleBodyType.sedan || VehicleBodyType.wagon || null => 4.75,
      };

  Map<String, Object?>? _fitFor(GarageModelInfo model) =>
      fitFor(model, query.bodyType);

  /// ضبط ملف المزوّد: الطول الحقيقي، وتصحيح مادته الوحيدة.
  static Map<String, Object?>? fitFor(
          GarageModelInfo model, VehicleBodyType? bodyType) =>
      model.provider == null
          ? null
          : {
              'length': model.lengthMetres ?? typicalLength(bodyType),
              'normalize': true,
            };

  Future<void> _loadModel({bool restartEngine = false}) async {
    final model = shownModel;
    if (model == null) return;
    final generation = _generation;
    _failure = null;
    _progress = null;
    if (basic && !restartEngine) return _set(GaragePhase.ready);
    if (!_active) {
      // تبدّلت المركبة والتبويب مخفي: يُحمَّل عند العودة إليه.
      _releaseEngine();
      _asleep = true;
      return _set(GaragePhase.ready);
    }
    if (restartEngine) _releaseEngine();
    _set(GaragePhase.loading);
    _ensureEngine();
    // المحرّك يُعاد استخدامه بين المركبات: لا يرث لوناً ولا بيئة ولا أضواء.
    _sendLook();
    _sendEnvironment();
    _sendMotion();
    final request = library.load(model, onProgress: (value) {
      _progress = value;
      _notify();
    });
    _request = request;
    try {
      final bytes = await request.result;
      if (_disposed || generation != _generation) return;
      _progress = null;
      await _engine?.loadModel(bytes,
          materialMapping: model.materialMapping, fit: _fitFor(model));
    } on Exception catch (error) {
      if (_disposed || generation != _generation) return;
      final failure = error is GarageModelException
          ? error.failure
          : GarageModelFailure.corrupted;
      if (failure == GarageModelFailure.cancelled) return;
      if (failure == GarageModelFailure.expired && !_renewed) {
        return _renew();
      }
      _failure = failure;
      _set(GaragePhase.failed);
    }
  }

  void _ensureEngine() {
    if (_engine != null || store.quality == GarageQuality.basic) return;
    final engine = _engineFactory();
    _engine = engine;
    engine
      ..addListener(_onEngine)
      ..onHotspot = (id) {
        onHotspot?.call(GarageSystem.values.firstWhere((s) => s.hotspot == id));
      };
    _configure();
    engine
      ..send('enable', {'on': !cameraLocked})
      ..send('frameInset', {'bottom': _inset});
    _lockSent = cameraLocked;
  }

  void _releaseEngine() {
    _engine?.removeListener(_onEngine);
    _engine?.dispose();
    _engine = null;
  }

  ValueChanged<GarageSystem>? onHotspot;

  void _onEngine() {
    final engine = _engine;
    if (engine == null) return;
    if (engine.status == GarageEngineStatus.unsupported) {
      if (_phase == GaragePhase.loading) _phase = GaragePhase.ready;
    } else if (engine.modelFailed) {
      _failure = GarageModelFailure.corrupted;
      _phase = GaragePhase.failed;
    } else if (engine.modelReady && _phase == GaragePhase.loading) {
      _phase = GaragePhase.ready;
      // مجسّم جديد يبدأ واقفاً وأبوابه مغلقة: يلحق بحالة السيارة الآن.
      _shownOpen.clear();
      _sendMotion();
      _sendDriveCamera();
    }
    _notify();
  }

  // ---- الإعدادات ----

  String _tier = 'medium';

  void configure({required bool reducedMotion, required double pixelRatio}) {
    final tier = pixelRatio >= 2.75 ? 'high' : 'medium';
    if (reducedMotion == _reducedMotion && tier == _tier) return;
    _reducedMotion = reducedMotion;
    _tier = tier;
    _configure();
  }

  void _configure() => _engine?.send('config', {
        'quality': switch (store.quality) {
          GarageQuality.auto => _tier,
          GarageQuality.basic => 'low',
          final value => value.name,
        },
        'reducedMotion': _reducedMotion,
        'freeOrbit': _freeOrbit,
      });

  Future<void> setQuality(GarageQuality value) async {
    final before = store.quality;
    await store.setQuality(value);
    if (value == GarageQuality.basic) {
      _request?.cancel();
      _releaseEngine();
      if (_phase == GaragePhase.loading || _phase == GaragePhase.failed) {
        _phase = GaragePhase.ready;
      }
      _notify();
    } else if (before == GarageQuality.basic) {
      if (_phase == GaragePhase.ready) await _loadModel(restartEngine: true);
    } else {
      _configure();
      _notify();
    }
  }

  /// المحرّك يحجز نحو 200 MB: يُحرَّر بعد هذه المدة من مغادرة التبويب، ويعود
  /// مع العودة إليه بالمظهر والإعدادات نفسها.
  static const Duration releaseAfter = Duration(seconds: 90);
  Timer? _release;

  bool _watching = false;

  /// الجهاز يستمع إلى الأبواب والأضواء فقط ما دامت هذه الشاشة ظاهرة.
  void _watchBody(bool on) {
    if (on == _watching) return;
    _watching = on;
    on ? app.bodySignals.watch() : app.bodySignals.unwatch();
  }

  void setActive(bool active) {
    _active = active;
    _watchBody(active && !_disposed);
    _engine?.setActive(active);
    _clock?.cancel();
    _clock = null;
    _release?.cancel();
    _release = null;
    if (_disposed) return;
    if (!active) {
      if (_engine != null) _release = Timer(releaseAfter, _sleep);
      return;
    }
    if (_asleep) {
      _asleep = false;
      if (_phase == GaragePhase.ready) unawaited(_loadModel());
    }
    // يكشف توقف وصول القراءات (لا يأتي إشعار حين لا يصل شيء). لا يطلب
    // بيانات، ويتوقف مع مغادرة الشاشة.
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_syncMotion()) _notify();
    });
  }

  bool _asleep = false;
  bool _active = true;

  void _sleep() {
    if (_phase != GaragePhase.ready || _engine == null) return;
    _rest();
    _releaseEngine();
    _asleep = true;
  }

  // ---- الحركة الحية ----

  DemoDrive? _demo;

  /// رحلة تجريبية معزولة، في نسخة التطوير فقط.
  bool get demo => _demo != null;

  void setDemo(bool on) {
    if (!kDebugMode) return;
    _demo = on ? DemoDrive(DateTime.now()) : null;
    _tracker.reset();
    _syncMotion();
    _notify();
  }

  /// القراءة الحالية كما وصلت، بلا استيفاء.
  VehicleMotionSample get sample =>
      _demo?.at(DateTime.now()) ?? VehicleMotionSample.of(app);

  final VehicleMotionTracker _tracker = VehicleMotionTracker();
  Timer? _clock;
  VehicleMotion _motion = VehicleMotion.none;
  VehicleMotion get motion => _motion;
  GarageMotionSettings get motionSettings => store.motion;

  bool _passenger = false;

  /// أكّد المستخدم أنه راكب، في هذه الرحلة فقط.
  bool get passenger => _passenger || app.passengerMode;

  /// المشهد يتحرك فعلاً: الإعداد مفعّل، والمحرّك المتقدم يعمل، والمستخدم لم
  /// يطلب تقليل الحركة.
  bool get animated =>
      motionSettings.sync &&
      motionSettings.animated &&
      !basic &&
      !_reducedMotion;

  bool get onRoad => _motion.onRoad && animated;

  Map<MotionSignal, MotionSignalState> get signals =>
      VehicleMotionTracker.signals(sample, DateTime.now(),
          supportedPids: app.liveSupportedPids);

  /// true إن تغيّر شيء.
  bool _syncMotion() {
    final before = _motion;
    final wasOnRoad = onRoad;
    final wasLocked = _lockSent;
    _motion = motionSettings.sync
        ? _tracker.update(sample, DateTime.now())
        : VehicleMotion.none;
    if (locked && !_rested) {
      _rest();
      _rested = true;
    } else if (!locked) {
      _rested = false;
    }
    if (!_motion.onRoad && !locked) _passenger = false;
    _sendLock();
    if (_motion != before) _sendMotion();
    if (onRoad != wasOnRoad) {
      _changeScene();
      unawaited(_syncDrivingModel());
    }
    return _motion != before || onRoad != wasOnRoad || _lockSent != wasLocked;
  }

  bool _rested = false;
  bool _lockSent = false;

  void _sendLock() {
    if (cameraLocked == _lockSent) return;
    _lockSent = cameraLocked;
    _engine?.send('enable', {'on': !cameraLocked});
  }

  void _sendMotion() {
    final engine = _engine;
    if (engine == null) return;
    final moving = animated ? _motion.speedKmh : 0.0;
    final idle = _motion.mode == MotionMode.idle && animated;
    engine.send('motion', {
      'speed': moving / 3.6,
      'ramp': _motion.ramp.inMilliseconds / 1000,
      'idle': idle ? (((_motion.rpm ?? 0) - 300) / 2200).clamp(.15, 1.0) : 0.0,
      'effects': motionSettings.effects && !_reducedMotion,
      if (_motion.steering case final steering? when capabilities.steering)
        'steer': steering,
    });
    _sendLamps();
    _sendParts();
  }

  // ---- أبواب السيارة الحقيقية وأضواؤها ----

  /// الإشارات المعروفة الآن من السيارة. الغائبة غير معروفة.
  Map<BodySignal, bool> get body => _motion.body ?? const {};

  bool get anyDoorOpen => body.entries.any(
      (entry) => entry.value && entry.key.group == BodySignalGroup.openings);

  static const Map<BodySignal, List<GaragePart>> _bodyParts = {
    BodySignal.doorFrontLeft: [GaragePart.doorFrontLeft],
    BodySignal.doorFrontRight: [GaragePart.doorFrontRight],
    BodySignal.doorRearLeft: [GaragePart.doorRearLeft],
    BodySignal.doorRearRight: [GaragePart.doorRearRight],
    BodySignal.trunk: [GaragePart.trunk, GaragePart.tailgate],
    BodySignal.hood: [GaragePart.hood],
  };

  /// مفتوح في السيارة نفسها، لا في المجسّم فقط.
  bool reallyOpen(GaragePart part) => _bodyParts.entries
      .any((entry) => entry.value.contains(part) && body[entry.key] == true);

  bool isOpen(GaragePart part) => _openParts.contains(part) || reallyOpen(part);

  final Set<GaragePart> _shownOpen = {};

  void _sendParts() {
    for (final part in capabilities.parts) {
      final open = isOpen(part);
      if (open == _shownOpen.contains(part)) continue;
      open ? _shownOpen.add(part) : _shownOpen.remove(part);
      _engine?.send('part', {'name': part.node, 'open': open});
    }
  }

  bool _realLamps = false;

  /// أضواء السيارة الحقيقية تسبق ما شغّله المستخدم في المجسّم.
  void _sendLamps() {
    final lamps = _motion.lamps;
    if (lamps == null) {
      if (_realLamps) _engine?.send('setLamps', {'lamps': _lamps});
      _realLamps = false;
      return;
    }
    _realLamps = true;
    final left = lamps['left'] ?? false, right = lamps['right'] ?? false;
    _engine?.send('setLamps', {
      'lamps': {
        ...lamps,
        'hazard': left && right,
        'tail': lamps['brake'] ?? false,
      },
    });
  }

  /// يبدّل إلى نموذج نوع الهيكل أثناء القيادة، ويعود عند الوقوف، إن طلب
  /// المستخدم ذلك وكان نموذج سيارته قطعة واحدة. تبديل واحد لكل رحلة: الطريق
  /// يبقى 25 ث بعد التوقف، فإشارة المرور لا تعيد التحميل.
  Future<void> _syncDrivingModel() async {
    final matched = _match?.model;
    final want = onRoad &&
        motionSettings.drivingModel == GarageDrivingModel.animated &&
        (matched?.rigid ?? false);
    if (want == substituting) return;
    if (_phase != GaragePhase.ready && _phase != GaragePhase.loading) return;
    final generation = _generation;
    final next = want ? await library.animatedFor(query.bodyType) : null;
    if (_disposed || generation != _generation) return;
    if (want && next == null) return;
    _substitute = next;
    _request?.cancel();
    await _loadModel();
  }

  void _changeScene() {
    _sendEnvironment(fade: true);
    if (onRoad) {
      _sendDriveCamera();
    } else {
      _engine?.send('cinematic', {'on': false});
      resetCamera();
    }
  }

  void _sendDriveCamera() {
    final engine = _engine;
    if (engine == null || !onRoad) return;
    engine.send('view', {'name': motionSettings.camera.command});
    // اللقطات السينمائية للراكب فقط.
    if (motionSettings.cinematic && passenger) {
      engine.send('cinematic', {'on': true});
    }
  }

  void setPassenger(bool value) {
    _passenger = value;
    app.setPassengerMode(value);
    _sendLock();
    _sendDriveCamera();
    _notify();
  }

  Future<void> setMotionSettings(GarageMotionSettings value) async {
    final before = motionSettings;
    final wasOnRoad = onRoad;
    await store.setMotion(value);
    if (_disposed) return;
    _syncMotion();
    _sendMotion();
    if (value.drivingModel != before.drivingModel) {
      unawaited(_syncDrivingModel());
    }
    if (onRoad != wasOnRoad) {
      _changeScene();
    } else if (onRoad) {
      if (value.environmentId != before.environmentId) {
        _sendEnvironment(fade: true);
      }
      if (value.camera != before.camera ||
          value.cinematic != before.cinematic) {
        if (!value.cinematic) _engine?.send('cinematic', {'on': false});
        _sendDriveCamera();
      }
    }
    _notify();
  }

  // ---- المظهر ----

  void _sendLook() {
    final look = shownLook;
    String hex(Color color) => ThemeColorMath.toHex(color);
    _engine?.send('customize', {
      'look': {
        'paint': {
          'color': hex(look.paint ?? actualPaint),
          'finish': look.paintFinish.name,
        },
        'wheels': {
          'color': hex(look.rim ?? GarageLook.defaultRim),
          'finish': look.rimFinish.name,
          'design': look.rimDesign,
          'scale': wheelScale(look.wheelInches ?? actualWheelInches),
        },
        'glass': {'opacity': look.glassOpacity},
        'interior': {
          'color': hex(look.interior ?? actualInterior),
          'seatColor': hex(look.seat ?? GarageLook.defaultSeat),
          'seatMaterial': look.seatMaterial.name,
        },
      },
    });
  }

  /// القطر الخارجي للإطار ثابت؛ الجنط الأكبر يعني جداراً أنحف.
  static double wheelScale(int inches) =>
      1 + (inches - GarageLook.defaultWheelInches) * .035;

  /// بداية سحب متصل (شريط): نقطة تراجع واحدة لكل السحبة.
  void beginChange() {
    if (!locked) _undo.add(_look);
  }

  /// [coalesce]: سحب منتقي الألوان خطوة تراجع واحدة.
  void change(GarageLook next, {bool coalesce = false}) {
    if (locked || next == _look) return;
    if (!coalesce || _undo.isEmpty) {
      _undo.add(_look);
      if (_undo.length > maxUndo) _undo.removeAt(0);
    }
    _look = next;
    _comparing = false;
    _sendLook();
    _notify();
  }

  void undo() {
    if (locked || _undo.isEmpty) return;
    var previous = _undo.removeLast();
    while (previous == _look && _undo.isNotEmpty) {
      previous = _undo.removeLast();
    }
    _look = previous;
    _sendLook();
    _notify();
  }

  void restoreOriginal() => change(GarageLook.original);

  void compare(bool on) {
    if (on == _comparing) return;
    _comparing = on;
    _sendLook();
    _notify();
  }

  Future<void> save() async {
    final id = _vehicle?.id;
    if (id == null) return;
    _undo.clear();
    await store.update(id, (s) => s.copyWith(look: _look));
    _notify();
  }

  void discard() {
    _look = settings.look;
    _undo.clear();
    _sendLook();
    _notify();
  }

  /// مواصفات السيارة الحقيقية كما يعرفها صاحبها: منفصلة عن المظهر.
  Future<void> setActual({Color? paint, Color? interior, int? inches}) async {
    final id = _vehicle?.id;
    if (id == null) return;
    if (paint != null) await app.setVehiclePaint(id, paint);
    if (interior != null || inches != null) {
      await store.update(
          id,
          (s) =>
              s.copyWith(actualInterior: interior, actualWheelInches: inches));
    }
    _sendLook();
    _notify();
  }

  // ---- البيئة والكاميرا ----

  GarageEnvironment? get environment {
    final id = settings.environmentId ?? GarageEnvironment.fallbackId;
    return _environments.where((e) => e.id == id).firstOrNull ??
        _environments.firstOrNull;
  }

  GarageEnvironment? get road =>
      _roads.where((e) => e.id == motionSettings.environmentId).firstOrNull ??
      _roads.firstOrNull;

  void _sendEnvironment({bool fade = false}) {
    if (onRoad ? road : environment case final value?) {
      _engine?.send('setEnvironment', {'definition': value.data, 'fade': fade});
    }
  }

  Future<void> setEnvironment(String id) async {
    final vehicle = _vehicle?.id;
    if (vehicle == null || locked) return;
    await store.update(vehicle, (s) => s.copyWith(environmentId: id));
    _sendEnvironment();
    _notify();
  }

  void setView(GarageView value) {
    _view = value;
    if (_autoRotate) toggleAutoRotate();
    _engine?.send('view', {'name': value.command});
    _notify();
  }

  double _inset = 0;

  /// ما تغطيه اللوحة من أسفل المشهد: السيارة ترتفع لتبقى في الوسط الظاهر.
  void setBottomInset(double pixels) {
    if (pixels == _inset) return;
    _inset = pixels;
    _engine?.send('frameInset', {'bottom': pixels});
  }

  void resetCamera() {
    _autoRotate = false;
    _view = GarageView.frontThreeQuarter;
    if (onRoad) {
      _sendDriveCamera();
    } else {
      _engine?.send('resetCamera');
    }
    _notify();
  }

  void toggleAutoRotate() {
    if (locked && !_autoRotate) return;
    _autoRotate = !_autoRotate;
    if (_autoRotate && _view == GarageView.interior) {
      _view = GarageView.frontThreeQuarter;
      _engine?.send('resetCamera');
    }
    _engine?.send('autoRotate', {'on': _autoRotate});
    _notify();
  }

  void toggleFreeOrbit() {
    _freeOrbit = !_freeOrbit;
    _configure();
    _notify();
  }

  // ---- التفاعل: داخل المجسّم فقط ----

  void togglePart(GaragePart part) {
    if (locked || !capabilities.parts.contains(part)) return;
    _openParts.contains(part) ? _openParts.remove(part) : _openParts.add(part);
    _sendParts();
    _notify();
  }

  /// [name]: head، tail، left، right، hazard. إشارات الانعطاف تتبادل.
  void toggleLamp(String name) {
    if (locked) return;
    final on = !(_lamps[name] ?? false);
    if (on && const {'left', 'right', 'hazard'}.contains(name)) {
      _lamps
        ..remove('left')
        ..remove('right')
        ..remove('hazard');
    }
    _lamps[name] = on;
    _engine?.send('setLamps', {'lamps': _lamps});
    _notify();
  }

  void toggleSpin() {
    if (locked) return;
    _spinning = !_spinning;
    _engine?.send('spinWheels', {'on': _spinning});
    _notify();
  }

  void steer(double value) {
    if (locked) return;
    _steering = value.clamp(-1.0, 1.0);
    _engine?.send('steer', {'value': _steering});
    _notify();
  }

  /// يوقف كل حركة مستمرة.
  void _rest() {
    _autoRotate = false;
    _spinning = false;
    _lamps.clear();
    _openParts.clear();
    _sendParts();
    _engine
      ?..send('autoRotate', {'on': false})
      ..send('spinWheels', {'on': false})
      ..send('setLamps', {'lamps': const <String, bool>{}});
    if (_realLamps) _sendLamps();
  }

  // ---- الخريطة الصحية ----

  List<GarageSystemHealth> get health => GarageHealthMap.of(app);

  void showHotspots(List<Map<String, Object?>> items) =>
      _engine?.send('setHotspots', {'items': items});

  bool get canRequestModel => library.remote != null;

  Future<void> requestModel() async => library.remote?.requestModel(query);

  @override
  void dispose() {
    _disposed = true;
    _watchBody(false);
    _clock?.cancel();
    _release?.cancel();
    _generation++;
    app.removeListener(_onApp);
    _request?.cancel();
    _releaseEngine();
    super.dispose();
  }
}
