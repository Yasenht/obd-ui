import 'dart:async';

import 'package:flutter/material.dart';

import '../models.dart';
import '../models/vehicle_catalog_data.dart';
import '../models/vehicle_specs.dart';
import '../services/vehicle_catalog.dart';
import '../theme/app_colors.dart';
import 'app_motion.dart';
import 'vehicle_brand_logo.dart';
import 'vehicle_picker.dart';

// ============================================================
// اختيار مواصفات المركبة خطوة بخطوة:
// 1 الشركة ← 2 الموديل ← 3 السنة ← 4 الجيل/الفئة ← 5 المحرك ← 6 الوقود ←
// 7 ناقل الحركة (+ الهيكل والدفع والسوق اختيارياً).
//
// كل خطوة تقبل الإدخال اليدوي، ولا شيء يُفترض نيابة عن المستخدم: المحرك
// يُختار تلقائياً فقط عندما لا يوجد غير خيار واحد، و«غير متأكد» متاح دائماً.
// ============================================================

/// الحقول التي قد تُملأ من رقم الهيكل (لعرض شارة المصدر).
enum VehicleSpecField {
  make,
  model,
  year,
  generation,
  engine,
  fuel,
  transmission,
  body,
  drive,
}

/// تنظيف اسم مُدخل يدوياً: مسافات زائدة ومحارف تحكم، وحد أقصى للطول.
/// null إن لم يبقَ حرف أو رقم.
String? cleanVehicleName(String? raw, {int maxLength = 40}) {
  if (raw == null) return null;
  var value = raw
      .replaceAll(RegExp(r'[\u0000-\u001F\u007F]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (value.length > maxLength) value = value.substring(0, maxLength).trim();
  if (!RegExp(r'[A-Za-z0-9ء-ي]').hasMatch(value)) return null;
  return value;
}

/// حالة الاختيار (مشتركة بين نموذج التسجيل ومحرر المواصفات).
class VehicleSpecDraft extends ChangeNotifier {
  VehicleSpecDraft({VehicleCatalog? catalog})
      : catalog = catalog ?? VehicleCatalog.shared;

  final VehicleCatalog catalog;

  CatalogManufacturer? manufacturer;
  String? customMake;
  CatalogModel? model;
  String? customModel;
  int? year;
  CatalogGeneration? generation;
  String? customGeneration;
  String? trim;
  CatalogEngine? engine;
  bool engineUnknown = false;
  double? customDisplacement;
  String? customEngineCode;
  VehicleFuelType? fuel;
  VehicleTransmissionType? transmission;
  VehicleBodyType? body;
  VehicleDriveType? drive;
  String? market;

  /// الحقول التي مُلئت من فك ترميز VIN ولم يغيّرها المستخدم بعد.
  final Set<VehicleSpecField> fromVin = <VehicleSpecField>{};
  List<String> vinSources = const <String>[];

  String? get makeName => manufacturer?.name ?? customMake;
  String? get modelName => model?.name ?? customModel;
  bool get hasIdentity => makeName != null && modelName != null && year != null;
  bool get hasEngine =>
      engine != null || customDisplacement != null || customEngineCode != null;

  void _touch(VehicleSpecField field) {
    fromVin.remove(field);
  }

  void _clearFromModelDown() {
    generation = null;
    customGeneration = null;
    trim = null;
    engine = null;
    engineUnknown = false;
    customDisplacement = null;
    customEngineCode = null;
    fromVin.removeAll(<VehicleSpecField>{
      VehicleSpecField.generation,
      VehicleSpecField.engine,
    });
  }

  void selectManufacturer(CatalogManufacturer value) {
    _touch(VehicleSpecField.make);
    if (manufacturer?.id == value.id && customMake == null) return;
    manufacturer = value;
    customMake = null;
    model = null;
    customModel = null;
    year = null;
    fromVin.removeAll(<VehicleSpecField>{
      VehicleSpecField.model,
      VehicleSpecField.year,
    });
    _clearFromModelDown();
    notifyListeners();
  }

  /// شركة غير موجودة في الكتالوج. إن طابق الاسم شركة معروفة (VW، مرسيدس)
  /// تُختار المعروفة بدلاً منه منعاً للتكرار — ويعيد عندها `true`.
  bool setCustomManufacturer(String raw) {
    final name = cleanVehicleName(raw);
    if (name == null) return false;
    final known = catalog.resolveManufacturer(name);
    if (known != null) {
      selectManufacturer(known);
      return true;
    }
    _touch(VehicleSpecField.make);
    manufacturer = null;
    customMake = name;
    model = null;
    customModel = null;
    year = null;
    _clearFromModelDown();
    notifyListeners();
    return false;
  }

  void selectModel(CatalogModel value) {
    _touch(VehicleSpecField.model);
    if (model?.id == value.id && customModel == null) return;
    model = value;
    customModel = null;
    if (year != null && !value.years.contains(year!, slack: 1)) {
      year = null;
      fromVin.remove(VehicleSpecField.year);
    }
    _clearFromModelDown();
    if (body == null && value.bodies.length == 1) body = value.bodies.first;
    if (year != null) _autoGeneration();
    notifyListeners();
  }

  /// موديل غير موجود في الكتالوج (يُطابَق أولاً مع الأسماء البديلة).
  bool setCustomModel(String raw) {
    final name = cleanVehicleName(raw);
    if (name == null) return false;
    final known = catalog.resolveModel(manufacturer, name);
    if (known != null) {
      selectModel(known);
      return true;
    }
    _touch(VehicleSpecField.model);
    model = null;
    customModel = name;
    _clearFromModelDown();
    notifyListeners();
    return false;
  }

  void selectYear(int value) {
    _touch(VehicleSpecField.year);
    year = value;
    if (generation != null && !generation!.years.contains(value, slack: 1)) {
      generation = null;
      trim = null;
    }
    _autoGeneration();
    final engines = availableEngines;
    if (engine != null && !engines.any((e) => e.id == engine!.id)) {
      engine = null;
    }
    notifyListeners();
  }

  void _autoGeneration() {
    final gens = availableGenerations;
    if (generation == null && customGeneration == null && gens.length == 1) {
      generation = gens.first;
    }
    if (engine == null && !engineUnknown && customDisplacement == null) {
      final engines = availableEngines;
      if (engines.length == 1) _applyEngine(engines.first);
    }
  }

  void selectGeneration(CatalogGeneration? value) {
    _touch(VehicleSpecField.generation);
    generation = value;
    customGeneration = null;
    if (value != null && trim != null && !value.trims.contains(trim)) {
      trim = null;
    }
    final engines = availableEngines;
    if (engine != null && !engines.any((e) => e.id == engine!.id)) {
      engine = null;
    }
    notifyListeners();
  }

  void setCustomGeneration(String? raw) {
    _touch(VehicleSpecField.generation);
    generation = null;
    customGeneration = cleanVehicleName(raw, maxLength: 30);
    notifyListeners();
  }

  void selectTrim(String? value) {
    trim = cleanVehicleName(value, maxLength: 30);
    notifyListeners();
  }

  void _applyEngine(CatalogEngine value) {
    engine = value;
    engineUnknown = false;
    customDisplacement = null;
    customEngineCode = null;
    fuel = value.fuel;
    fromVin.remove(VehicleSpecField.fuel);
    if (value.transmissions.length == 1) {
      transmission = value.transmissions.first;
    } else if (transmission != null &&
        value.transmissions.isNotEmpty &&
        !value.transmissions.contains(transmission)) {
      transmission = null;
    }
    if (value.drives.length == 1) {
      drive = value.drives.first;
    } else if (drive != null &&
        value.drives.isNotEmpty &&
        !value.drives.contains(drive)) {
      drive = null;
    }
  }

  void selectEngine(CatalogEngine value) {
    _touch(VehicleSpecField.engine);
    _applyEngine(value);
    notifyListeners();
  }

  void setEngineUnknown() {
    _touch(VehicleSpecField.engine);
    engine = null;
    engineUnknown = true;
    customDisplacement = null;
    customEngineCode = null;
    notifyListeners();
  }

  void setCustomEngine({double? displacementL, String? code}) {
    _touch(VehicleSpecField.engine);
    engine = null;
    engineUnknown = displacementL == null && cleanVehicleName(code) == null;
    customDisplacement =
        displacementL != null && displacementL > 0.4 && displacementL < 12
            ? (displacementL * 10).round() / 10
            : null;
    customEngineCode = cleanVehicleName(code, maxLength: 24);
    notifyListeners();
  }

  void selectFuel(VehicleFuelType? value) {
    _touch(VehicleSpecField.fuel);
    fuel = value;
    if (value == VehicleFuelType.electric) {
      transmission ??= VehicleTransmissionType.singleSpeed;
    }
    notifyListeners();
  }

  void selectTransmission(VehicleTransmissionType? value) {
    _touch(VehicleSpecField.transmission);
    transmission = value;
    notifyListeners();
  }

  void selectBody(VehicleBodyType? value) {
    _touch(VehicleSpecField.body);
    body = value;
    notifyListeners();
  }

  void selectDrive(VehicleDriveType? value) {
    _touch(VehicleSpecField.drive);
    drive = value;
    notifyListeners();
  }

  void selectMarket(String? value) {
    market = value;
    notifyListeners();
  }

  /// الأجيال المطابقة للسنة (أو كل الأجيال قبل اختيارها).
  List<CatalogGeneration> get availableGenerations =>
      model?.generationsFor(year) ?? const <CatalogGeneration>[];

  /// الفئات الشائعة للجيل المختار.
  List<String> get availableTrims => generation?.trims ?? const <String>[];

  /// المحركات المعروفة: محركات الجيل المختار، وإلا محركات الأجيال المطابقة
  /// للسنة، ثم محركات الموديل العامة.
  List<CatalogEngine> get availableEngines {
    final current = model;
    if (current == null) return const <CatalogEngine>[];
    if (generation != null && generation!.engines.isNotEmpty) {
      return generation!.engines;
    }
    final seen = <String>{};
    final engines = <CatalogEngine>[];
    if (generation == null && year != null) {
      for (final gen in current.generationsFor(year)) {
        for (final e in gen.engines) {
          if (seen.add(e.id)) engines.add(e);
        }
      }
    }
    for (final e in current.engines) {
      if (seen.add(e.id)) engines.add(e);
    }
    return engines;
  }

  /// شركات قريبة (الأم والعلامات الفرعية) — Range Rover ↔ Land Rover.
  List<CatalogManufacturer> _related(CatalogManufacturer make) =>
      catalog.dataOrSeed.manufacturers
          .where((m) =>
              m.id != make.id && (m.parent == make.id || m.id == make.parent))
          .toList();

  /// تعبئة الحقول من فك ترميز VIN. افتراضياً تُملأ الحقول الفارغة فقط
  /// (لا يُستبدل اختيار المستخدم)؛ [overwrite] = تطبيق صريح من المستخدم.
  /// يعيد الحقول التي تغيّرت.
  Set<VehicleSpecField> applyVin(VinDecodeResult result,
      {bool overwrite = false}) {
    final applied = <VehicleSpecField>{};

    // 1) الشركة.
    if (overwrite || makeName == null) {
      if (result.manufacturerIds.length == 1) {
        final make = catalog.manufacturerById(result.manufacturerIds.first);
        if (make != null) {
          if (manufacturer?.id != make.id) selectManufacturer(make);
          applied.add(VehicleSpecField.make);
        }
      } else if (result.manufacturerIds.isEmpty && result.make != null) {
        setCustomManufacturer(result.make!);
        applied.add(VehicleSpecField.make);
      }
    }

    // 2) الموديل (فقط بعد معرفة الشركة).
    final decodedModel = result.model;
    if (decodedModel != null &&
        makeName != null &&
        (overwrite || modelName == null)) {
      var found = catalog.resolveModel(manufacturer, decodedModel);
      if (found == null && manufacturer != null) {
        for (final related in _related(manufacturer!)) {
          final candidate = catalog.resolveModel(related, decodedModel);
          if (candidate != null) {
            selectManufacturer(related);
            found = candidate;
            break;
          }
        }
      }
      if (found != null) {
        selectModel(found);
      } else {
        setCustomModel(decodedModel);
      }
      applied.add(VehicleSpecField.model);
    }

    // 3) السنة — خارج أمريكا الشمالية قد لا يرمز الموضع 10 للسنة، فلا تُملأ
    // تلقائياً إلا بتطبيق صريح من المستخدم.
    if (result.modelYear != null &&
        (overwrite || (year == null && result.modelYearReliable))) {
      selectYear(result.modelYear!);
      applied.add(VehicleSpecField.year);
    }

    // 4) المحرك.
    final noEngine = engine == null &&
        customDisplacement == null &&
        customEngineCode == null;
    if ((result.displacementL != null || result.engineCode != null) &&
        (overwrite || noEngine)) {
      final match = _matchEngine(result);
      if (match != null) {
        _applyEngine(match);
      } else {
        engine = null;
        engineUnknown = false;
        customDisplacement = result.displacementL;
        customEngineCode = result.engineCode;
      }
      applied.add(VehicleSpecField.engine);
    }

    // 5) الوقود وناقل الحركة والهيكل والدفع.
    if (result.fuelType != null && (overwrite || fuel == null)) {
      fuel = result.fuelType;
      applied.add(VehicleSpecField.fuel);
    }
    if (result.transmission != null && (overwrite || transmission == null)) {
      transmission = result.transmission;
      applied.add(VehicleSpecField.transmission);
    }
    if (result.bodyType != null && (overwrite || body == null)) {
      body = result.bodyType;
      applied.add(VehicleSpecField.body);
    }
    if (result.driveType != null && (overwrite || drive == null)) {
      drive = result.driveType;
      applied.add(VehicleSpecField.drive);
    }

    fromVin.addAll(applied);
    if (applied.isNotEmpty) {
      vinSources = <String>{
        ...vinSources,
        for (final source in result.sources) source.name,
      }.toList();
    }
    notifyListeners();
    return applied;
  }

  CatalogEngine? _matchEngine(VinDecodeResult result) {
    final engines = availableEngines;
    if (engines.isEmpty) return null;
    final code = catalogSearchKey(result.engineCode ?? '');
    if (code.isNotEmpty) {
      final byCode = engines
          .where((e) => e.code != null && catalogSearchKey(e.code!) == code)
          .toList();
      if (byCode.length == 1) return byCode.first;
    }
    final litres = result.displacementL;
    if (litres == null) return null;
    final byLitres = engines.where((e) {
      if (e.displacementL == null) return false;
      if ((e.displacementL! - litres).abs() > 0.05) return false;
      final fuelType = result.fuelType;
      return fuelType == null ||
          e.fuel == fuelType ||
          (fuelType == VehicleFuelType.flexFuel &&
              e.fuel == VehicleFuelType.petrol);
    }).toList();
    return byLitres.length == 1 ? byLitres.first : null;
  }

  VehicleSpecSource get _source {
    final custom = (manufacturer == null && customMake != null) ||
        (model == null && customModel != null);
    if (fromVin.isNotEmpty) {
      return custom ? VehicleSpecSource.mixed : VehicleSpecSource.vin;
    }
    return custom ? VehicleSpecSource.manual : VehicleSpecSource.catalog;
  }

  /// المواصفات للحفظ.
  VehicleSpecs toSpecs() {
    final e = engine;
    return VehicleSpecs(
      manufacturerId: manufacturer?.id,
      modelId: model?.id,
      generationId: generation?.id,
      generation: generation?.name ?? customGeneration,
      trim: trim,
      engineId: e?.id,
      engineCode: e?.code ?? customEngineCode,
      displacementL: e?.displacementL ?? customDisplacement,
      cylinders: e?.cylinders,
      powerKw: e?.powerKw,
      fuelType: fuel,
      transmission: transmission,
      bodyType: body,
      driveType: drive,
      productionMarket: market,
      customManufacturer: manufacturer == null && customMake != null,
      customModel: model == null && customModel != null,
      source: _source,
      vinDecodeSources: vinSources,
      catalogVersion: catalog.dataOrSeed.version,
    );
  }

  /// تعبئة من مركبة مسجّلة (لتعديل مواصفاتها).
  void loadFromRecord(VehicleDetailsRecord vehicle) {
    final specs = vehicle.specs;
    manufacturer = catalog.manufacturerById(specs?.manufacturerId) ??
        catalog.resolveManufacturer(vehicle.make);
    customMake = manufacturer == null ? cleanVehicleName(vehicle.make) : null;
    model = catalog.dataOrSeed.modelById(specs?.modelId) ??
        catalog.resolveModel(manufacturer, vehicle.model);
    customModel = model == null ? cleanVehicleName(vehicle.model) : null;
    year = vehicle.year;
    generation = null;
    customGeneration = null;
    if (model != null && specs?.generationId != null) {
      for (final gen in model!.generations) {
        if (gen.id == specs!.generationId) generation = gen;
      }
    }
    if (generation == null) customGeneration = specs?.generation;
    trim = specs?.trim;
    engine = null;
    for (final e in availableEngines) {
      if (e.id == specs?.engineId) engine = e;
    }
    if (engine == null) {
      customDisplacement = specs?.displacementL;
      customEngineCode = specs?.engineCode;
    }
    engineUnknown = engine == null &&
        customDisplacement == null &&
        customEngineCode == null &&
        specs != null;
    fuel = specs?.fuelType;
    transmission = specs?.transmission;
    body = specs?.bodyType;
    drive = specs?.driveType;
    market = specs?.productionMarket;
    vinSources = specs?.vinDecodeSources ?? const <String>[];
    fromVin.clear();
    // مركبة بلا مواصفات محفوظة (مسجّلة قبل الكتالوج): نفس قاعدة التسجيل —
    // الجيل/المحرك يُختاران فقط إن لم يوجد غير خيار واحد.
    if (specs == null && year != null) _autoGeneration();
    notifyListeners();
  }
}

// ============================================================
// النصوص (عربي افتراضياً، إنجليزي عند لغة en)
// ============================================================

bool _isEnglish(BuildContext context) =>
    Localizations.maybeLocaleOf(context)?.languageCode == 'en';

String _t(BuildContext context, String ar, String en) =>
    _isEnglish(context) ? en : ar;

// ============================================================
// الواجهة
// ============================================================

/// رقم الخطوة في دائرة (تتحول إلى علامة صح عند اكتمالها).
class VehicleStepNumber extends StatelessWidget {
  const VehicleStepNumber({super.key, required this.number, this.done = false});

  final int number;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return AnimatedContainer(
      duration: AppMotion.duration(context, AppMotion.card),
      curve: AppMotion.standard,
      width: 24,
      height: 24,
      margin: const EdgeInsets.only(top: 1),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done
            ? palette.onPrimary
            : palette.onPrimary.withValues(alpha: 0.12),
      ),
      child: done
          ? Icon(Icons.check_rounded,
              size: 15, color: Theme.of(context).colorScheme.onPrimary)
          : Text(
              '$number',
              style: TextStyle(
                fontSize: AppFontSize.micro,
                fontWeight: FontWeight.w800,
                color: palette.onPrimary,
              ),
            ),
    );
  }
}

/// خطوة مرقّمة: الرقم بجوار محتواها (عنوان الحقل نفسه هو عنوان الخطوة).
class VehicleStep extends StatelessWidget {
  const VehicleStep({
    super.key,
    required this.number,
    required this.child,
    this.done = false,
  });

  final int number;
  final bool done;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VehicleStepNumber(number: number, done: done),
          const SizedBox(width: 10),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// عنوان خطوة بلا حقل اختيار (الخيارات كشرائح).
class _StepTitle extends StatelessWidget {
  const _StepTitle(this.text, {this.badge, this.optional = false});

  final String text;
  final String? badge;
  final bool optional;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Flexible(
            child: Text(
              optional
                  ? '$text ${_t(context, '(اختياري)', '(optional)')}'
                  : text,
              style: TextStyle(
                fontSize: AppFontSize.caption,
                fontWeight: FontWeight.w700,
                color: palette.textMuted,
              ),
            ),
          ),
          if (badge != null) ...[
            const SizedBox(width: 6),
            PickerBadge(label: badge!),
          ],
        ],
      ),
    );
  }
}

/// نموذج الخطوات 1–7. [identityLocked] لتعديل مواصفات مركبة مسجّلة:
/// الشركة/الموديل/السنة تُعرض للقراءة فقط (يملكها سجل الخادم).
class VehicleSpecForm extends StatefulWidget {
  const VehicleSpecForm({
    super.key,
    required this.draft,
    this.identityLocked = false,
  });

  final VehicleSpecDraft draft;
  final bool identityLocked;

  @override
  State<VehicleSpecForm> createState() => _VehicleSpecFormState();
}

class _VehicleSpecFormState extends State<VehicleSpecForm> {
  bool _moreFuels = false;
  bool _allTransmissions = false;
  bool _showExtras = false;
  bool _onlineLoading = false;
  List<String> _frequent = const <String>[];

  VehicleSpecDraft get _draft => widget.draft;
  VehicleCatalog get _catalog => _draft.catalog;

  @override
  void initState() {
    super.initState();
    _draft.addListener(_changed);
    _catalog.addListener(_changed);
    unawaited(_catalog.load());
    unawaited(_catalog.frequentManufacturerIds().then((ids) {
      if (mounted) setState(() => _frequent = ids);
    }));
  }

  @override
  void didUpdateWidget(covariant VehicleSpecForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.draft, widget.draft)) {
      oldWidget.draft.removeListener(_changed);
      widget.draft.addListener(_changed);
    }
  }

  @override
  void dispose() {
    _draft.removeListener(_changed);
    _catalog.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _hint(String message) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String? _vinBadge(VehicleSpecField field) => _draft.fromVin.contains(field)
      ? _t(context, 'من رقم الهيكل', 'From VIN')
      : null;

  // ---- الخطوة 1: الشركة ----------------------------------------------------

  VehiclePickerItem<String> _makeItem(CatalogManufacturer m) {
    final en = _isEnglish(context);
    final country = m.country.isEmpty ? null : m.country;
    return VehiclePickerItem<String>(
      value: m.id,
      label: m.name,
      subtitle: <String>[
        if (!en && m.nameAr != m.name) m.nameAr,
        if (country != null) country,
        if (m.models.isNotEmpty)
          en ? '${m.models.length} models' : '${m.models.length} موديل',
      ].join(' · '),
      searchTerms: <String>[m.nameAr, ...m.aliases],
      leading: VehicleBrandLogo(make: m.name, slug: m.logo, size: 34),
    );
  }

  Future<void> _pickManufacturer() async {
    final all = _catalog.manufacturers();
    final frequent = <CatalogManufacturer>[
      for (final id in _frequent)
        if (_catalog.manufacturerById(id) != null)
          _catalog.manufacturerById(id)!,
    ];
    final popular = _catalog
        .popular(limit: 14)
        .where((m) => !frequent.any((f) => f.id == m.id))
        .toList();
    final outcome = await showVehicleItemPickerSheet<String>(
      context,
      title: _t(context, 'الشركة المصنّعة', 'Manufacturer'),
      icon: Icons.factory_rounded,
      selected: _draft.manufacturer?.id,
      manualEntryLabel:
          _t(context, 'لم تجد الشركة؟ أدخلها يدوياً', 'Not listed? Enter it'),
      sections: <VehiclePickerSection<String>>[
        if (frequent.isNotEmpty)
          VehiclePickerSection<String>(
            title: _t(context, 'الأكثر اختياراً', 'Frequently selected'),
            icon: Icons.history_rounded,
            items: frequent.map(_makeItem).toList(),
          ),
        if (popular.isNotEmpty)
          VehiclePickerSection<String>(
            title: _t(context, 'الشائعة في ليبيا والمنطقة', 'Popular in Libya'),
            icon: Icons.local_fire_department_rounded,
            items: popular.map(_makeItem).toList(),
          ),
        VehiclePickerSection<String>(
          title: _t(context, 'كل الشركات (A–Z)', 'All manufacturers (A–Z)'),
          icon: Icons.sort_by_alpha_rounded,
          items: all.map(_makeItem).toList(),
        ),
      ],
    );
    if (!mounted || outcome == null) return;
    if (outcome.isManual) {
      final text = await _promptText(
        title: _t(context, 'اسم الشركة المصنّعة', 'Manufacturer name'),
        hint: _t(context, 'مثال: Kenbo', 'e.g. Kenbo'),
        initial: outcome.manualText,
      );
      if (!mounted || text == null) return;
      final matched = _draft.setCustomManufacturer(text);
      if (matched) {
        _hint(_t(context, 'تم التعرّف على «${_draft.makeName}» في الكتالوج.',
            'Matched “${_draft.makeName}” in the catalog.'));
      } else if (_draft.customMake == null) {
        _hint(_t(context, 'أدخل اسماً صالحاً.', 'Enter a valid name.'));
      }
      return;
    }
    final make = _catalog.manufacturerById(outcome.value);
    if (make != null) _draft.selectManufacturer(make);
  }

  // ---- الخطوة 2: الموديل ---------------------------------------------------

  Future<void> _pickModel() async {
    final make = _draft.manufacturer;
    final en = _isEnglish(context);
    final models =
        make == null ? const <CatalogModel>[] : _catalog.modelsOf(make);
    final outcome = await showVehicleItemPickerSheet<String>(
      context,
      title: _t(context, 'الموديل', 'Model'),
      selected: _draft.model?.id,
      manualEntryLabel:
          _t(context, 'لم تجد الموديل؟ أدخله يدوياً', 'Not listed? Enter it'),
      sections: <VehiclePickerSection<String>>[
        VehiclePickerSection<String>(items: <VehiclePickerItem<String>>[
          for (final m in models)
            VehiclePickerItem<String>(
              value: m.id,
              label: m.name,
              subtitle: <String>[
                m.years.format(english: en),
                if (m.bodies.isNotEmpty)
                  m.bodies.map((b) => b.label(english: en)).join('، '),
              ].join(' · '),
              searchTerms: m.aliases,
            ),
        ]),
      ],
    );
    if (!mounted || outcome == null) return;
    if (outcome.isManual) {
      final text = await _promptText(
        title: _t(context, 'اسم الموديل', 'Model name'),
        hint: _t(context, 'كما يظهر على السيارة', 'As written on the car'),
        initial: outcome.manualText,
      );
      if (!mounted || text == null) return;
      final matched = _draft.setCustomModel(text);
      if (matched) {
        _hint(_t(context, 'تم التعرّف على «${_draft.modelName}» في الكتالوج.',
            'Matched “${_draft.modelName}” in the catalog.'));
      }
      return;
    }
    final model = make?.models.where((m) => m.id == outcome.value).firstOrNull;
    if (model != null) _draft.selectModel(model);
  }

  bool get _canSearchOnline {
    final make = _draft.manufacturer;
    if (make == null) return _draft.customMake != null;
    return make.regions.contains('na') || make.regions.contains('global');
  }

  Future<void> _searchOnlineModels() async {
    final make = _draft.makeName;
    if (make == null || _onlineLoading) return;
    setState(() => _onlineLoading = true);
    List<String> models;
    try {
      models = await _catalog.onlineModels(make, year: _draft.year);
    } on VehicleCatalogOnlineException catch (error) {
      if (mounted) {
        setState(() => _onlineLoading = false);
        _hint(error.message);
      }
      return;
    }
    if (!mounted) return;
    setState(() => _onlineLoading = false);
    if (models.isEmpty) {
      _hint(_t(context, 'لا توجد موديلات إضافية لدى NHTSA لهذه الشركة.',
          'NHTSA has no extra models for this make.'));
      return;
    }
    final outcome = await showVehicleItemPickerSheet<String>(
      context,
      title: _t(context, 'موديلات NHTSA (السوق الأمريكي)', 'NHTSA models (US)'),
      icon: Icons.public_rounded,
      footerNote: _t(
          context,
          'المصدر: NHTSA vPIC — يغطي السيارات المباعة في أمريكا الشمالية فقط.',
          'Source: NHTSA vPIC — North-American market only.'),
      sections: <VehiclePickerSection<String>>[
        VehiclePickerSection<String>(items: <VehiclePickerItem<String>>[
          for (final name in models)
            VehiclePickerItem<String>(value: name, label: name),
        ]),
      ],
    );
    if (!mounted || outcome?.value == null) return;
    _draft.setCustomModel(outcome!.value!);
  }

  // ---- الخطوة 3: السنة -----------------------------------------------------

  Future<void> _pickYear({bool all = false}) async {
    final model = _draft.model;
    final years = _catalog.yearsFor(model, all: all);
    final outcome = await showVehicleItemPickerSheet<int>(
      context,
      title: _t(context, 'سنة الصنع', 'Model year'),
      icon: Icons.event_available_rounded,
      selected: _draft.year,
      manualEntryLabel: model == null || all
          ? null
          : _t(context, 'سنتك غير موجودة؟ عرض كل السنوات',
              'Year missing? Show all years'),
      sections: <VehiclePickerSection<int>>[
        VehiclePickerSection<int>(items: <VehiclePickerItem<int>>[
          for (final year in years)
            VehiclePickerItem<int>(value: year, label: '$year'),
        ]),
      ],
    );
    if (!mounted || outcome == null) return;
    if (outcome.isManual) {
      final typed = int.tryParse(outcome.manualText ?? '');
      final last = DateTime.now().year + 1;
      if (typed != null && typed >= 1950 && typed <= last) {
        _draft.selectYear(typed);
      } else {
        await _pickYear(all: true);
      }
      return;
    }
    if (outcome.value != null) _draft.selectYear(outcome.value!);
  }

  // ---- مربعات الإدخال اليدوي ----------------------------------------------

  Future<String?> _promptText({
    required String title,
    String? hint,
    String? initial,
  }) async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _TextPromptDialog(
        title: title,
        hint: hint,
        initial: initial,
        cancel: _t(context, 'إلغاء', 'Cancel'),
        confirm: _t(context, 'تأكيد', 'Confirm'),
      ),
    );
    return cleanVehicleName(result);
  }

  Future<void> _customEngine() async {
    final result = await showDialog<(double?, String)>(
      context: context,
      builder: (_) => _EngineDialog(
        english: _isEnglish(context),
        initialLitres: _draft.customDisplacement,
        initialCode: _draft.customEngineCode,
      ),
    );
    if (result == null || !mounted) return;
    _draft.setCustomEngine(displacementL: result.$1, code: result.$2);
  }

  // ---- البناء --------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final draft = _draft;
    final en = _isEnglish(context);
    final showDetails = draft.year != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // حالة الكتالوج: مؤشر ثابت (بلا حركة مستمرة) — القائمة الأساسية تعمل
        // فوراً، والكامل يظهر عند اكتمال التحميل.
        if (!_catalog.isLoaded || _catalog.loadError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                Icon(
                    _catalog.loadError == null
                        ? Icons.hourglass_top_rounded
                        : Icons.info_outline_rounded,
                    size: 16,
                    color: Palette.of(context).textMuted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _catalog.loadError == null
                        ? _t(
                            context,
                            'جارٍ تحميل كتالوج المركبات الكامل… القائمة الأساسية متاحة الآن.',
                            'Loading the full vehicle catalog… the basic list is available now.')
                        : _t(
                            context,
                            'تعذّر تحميل الكتالوج الكامل — تُعرض القائمة الأساسية، والإدخال اليدوي متاح.',
                            'Full catalog unavailable — showing the basic list; manual entry is available.'),
                    style: TextStyle(
                        fontSize: AppFontSize.micro,
                        color: Palette.of(context).textMuted),
                  ),
                ),
              ],
            ),
          ),
        if (widget.identityLocked)
          _LockedIdentity(draft: draft)
        else ...[
          VehicleStep(
            number: 1,
            done: draft.makeName != null,
            child: VehiclePickerField(
              key: const ValueKey('spec-make'),
              label: 'الماركة',
              hint: _t(context, 'اختر الشركة المصنّعة', 'Choose manufacturer'),
              value: draft.makeName,
              values: const <String>[],
              onChanged: (_) {},
              onTap: _pickManufacturer,
              icon: Icons.factory_rounded,
              badge: _vinBadge(VehicleSpecField.make) ??
                  (draft.customMake != null
                      ? _t(context, 'إدخال يدوي', 'Manual')
                      : null),
              leading: draft.manufacturer == null
                  ? null
                  : VehicleBrandLogo(
                      make: draft.manufacturer!.name,
                      slug: draft.manufacturer!.logo,
                      size: 30),
              subtitle: draft.manufacturer == null
                  ? null
                  : (en
                      ? draft.manufacturer!.country
                      : draft.manufacturer!.nameAr),
            ),
          ),
          VehicleStep(
            number: 2,
            done: draft.modelName != null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                VehiclePickerField(
                  key: const ValueKey('spec-model'),
                  label: 'الموديل',
                  hint: _t(context, 'اختر الموديل', 'Choose model'),
                  value: draft.modelName,
                  values: const <String>[],
                  onChanged: (_) {},
                  onTap: _pickModel,
                  enabled: draft.makeName != null,
                  disabledHint: draft.makeName == null
                      ? _t(context, 'اختر الماركة أولاً',
                          'Choose the make first')
                      : null,
                  badge: _vinBadge(VehicleSpecField.model) ??
                      (draft.customModel != null
                          ? _t(context, 'إدخال يدوي', 'Manual')
                          : null),
                  subtitle: draft.model == null
                      ? null
                      : <String>[
                          draft.model!.years.format(english: en),
                          if (draft.model!.bodies.isNotEmpty)
                            draft.model!.bodies
                                .map((b) => b.label(english: en))
                                .join('، '),
                        ].join(' · '),
                ),
                if (draft.makeName != null && _canSearchOnline)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      key: const ValueKey('spec-online-models'),
                      onPressed: _onlineLoading ? null : _searchOnlineModels,
                      icon: _onlineLoading
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.public_rounded, size: 16),
                      label: Text(
                        _t(context, 'موديلات إضافية من NHTSA (وارد أمريكي)',
                            'More models from NHTSA (US imports)'),
                        style: const TextStyle(fontSize: AppFontSize.caption),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          VehicleStep(
            number: 3,
            done: draft.year != null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                VehicleYearPickerField(
                  key: const ValueKey('spec-year'),
                  label: 'سنة الصنع',
                  hint: _t(context, 'اختر سنة الصنع', 'Choose year'),
                  value: draft.year,
                  values: const <int>[],
                  onChanged: (_) {},
                  onTap: _pickYear,
                  enabled: draft.modelName != null,
                  disabledHint: draft.modelName == null
                      ? _t(context, 'اختر الموديل أولاً',
                          'Choose the model first')
                      : null,
                  badge: _vinBadge(VehicleSpecField.year),
                ),
                const SizedBox(height: 4),
                Text(
                  draft.model == null
                      ? 'السنوات عامة؛ يرجى التحقق من سنة إنتاج هذا الموديل.'
                      : _t(
                          context,
                          'سنوات إنتاج ${draft.model!.name}: '
                              '${draft.model!.years.format()} (تقريبية وتختلف حسب السوق).',
                          '${draft.model!.name} production: '
                              '${draft.model!.years.format(english: true)} (approximate).'),
                  style: TextStyle(
                      color: Palette.of(context).textMuted,
                      fontSize: AppFontSize.micro),
                ),
              ],
            ),
          ),
        ],
        AnimatedSize(
          duration: AppMotion.sizeDuration(context, AppMotion.card),
          curve: AppMotion.standard,
          alignment: AlignmentDirectional.topStart,
          child: showDetails || widget.identityLocked
              ? MotionEntrance(
                  key: const ValueKey('spec-details'),
                  child: _details(context),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }

  Widget _details(BuildContext context) {
    final draft = _draft;
    final en = _isEnglish(context);
    final gens = draft.availableGenerations;
    final trims = draft.availableTrims;
    final engines = draft.availableEngines;
    final engineTrans = draft.engine?.transmissions ?? const [];

    final fuels = <VehicleFuelType>[
      VehicleFuelType.petrol,
      VehicleFuelType.diesel,
      VehicleFuelType.hybrid,
      VehicleFuelType.plugInHybrid,
      VehicleFuelType.electric,
      if (_moreFuels ||
          (draft.fuel != null &&
              !const <VehicleFuelType>[
                VehicleFuelType.petrol,
                VehicleFuelType.diesel,
                VehicleFuelType.hybrid,
                VehicleFuelType.plugInHybrid,
                VehicleFuelType.electric,
              ].contains(draft.fuel)))
        ...VehicleFuelType.values.where((f) => !const <VehicleFuelType>[
              VehicleFuelType.petrol,
              VehicleFuelType.diesel,
              VehicleFuelType.hybrid,
              VehicleFuelType.plugInHybrid,
              VehicleFuelType.electric,
            ].contains(f)),
    ];
    final transmissions = engineTrans.isNotEmpty && !_allTransmissions
        ? <VehicleTransmissionType>[
            ...engineTrans,
            if (draft.transmission != null &&
                !engineTrans.contains(draft.transmission))
              draft.transmission!,
          ]
        : VehicleTransmissionType.values;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 4) الجيل والفئة.
        VehicleStep(
          number: 4,
          done: draft.generation != null || draft.customGeneration != null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _StepTitle(_t(context, 'الجيل والفئة', 'Generation & trim'),
                  optional: true),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final gen in gens)
                    ChoiceChip(
                      label: Text(
                        gen.label == null
                            ? gen.displayName
                            : '${gen.displayName} · ${gen.label}',
                      ),
                      selected: draft.generation?.id == gen.id,
                      onSelected: (on) =>
                          draft.selectGeneration(on ? gen : null),
                    ),
                  ChoiceChip(
                    avatar: const Icon(Icons.edit_rounded, size: 16),
                    label: Text(draft.customGeneration ??
                        _t(context, 'جيل آخر…', 'Other…')),
                    selected: draft.customGeneration != null,
                    onSelected: (_) async {
                      final text = await _promptText(
                        title: _t(context, 'الجيل', 'Generation'),
                        hint: 'E170 / Mk7 / W205',
                        initial: draft.customGeneration,
                      );
                      if (mounted && text != null) {
                        draft.setCustomGeneration(text);
                      }
                    },
                  ),
                ],
              ),
              if (gens.isEmpty && draft.model != null)
                _Note(_t(
                    context,
                    'لا توجد بيانات أجيال لهذا الموديل في الكتالوج — يمكنك كتابته.',
                    'No generation data for this model — you can type it.')),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final trim in trims)
                    ChoiceChip(
                      label: Text(trim),
                      selected: draft.trim == trim,
                      onSelected: (on) => draft.selectTrim(on ? trim : null),
                    ),
                  ChoiceChip(
                    avatar: const Icon(Icons.edit_rounded, size: 16),
                    label: Text(
                        draft.trim != null && !trims.contains(draft.trim)
                            ? draft.trim!
                            : _t(context, 'الفئة…', 'Trim…')),
                    selected: draft.trim != null && !trims.contains(draft.trim),
                    onSelected: (_) async {
                      final text = await _promptText(
                        title: _t(context, 'الفئة (Trim)', 'Trim'),
                        hint: 'GLX / XLi / Limited',
                        initial: draft.trim,
                      );
                      if (mounted && text != null) draft.selectTrim(text);
                    },
                  ),
                ],
              ),
            ],
          ),
        ),

        // 5) المحرك.
        VehicleStep(
          number: 5,
          done: draft.hasEngine || draft.engineUnknown,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _StepTitle(_t(context, 'المحرك', 'Engine'),
                  badge: _vinBadge(VehicleSpecField.engine), optional: true),
              for (final engine in engines)
                _OptionTile(
                  key: ValueKey('engine:${engine.id}'),
                  selected: draft.engine?.id == engine.id,
                  title: engine.label(english: en),
                  subtitle: <String>[
                    engine.fuel.label(english: en),
                    if (engine.transmissions.isNotEmpty)
                      engine.transmissions.map((t) => t.code).join('/'),
                    if (engine.drives.isNotEmpty)
                      engine.drives.map((d) => d.code).join('/'),
                    if (engine.markets.isNotEmpty)
                      engine.markets
                          .map((m) => VehicleMarket.label(m, english: en))
                          .join('، '),
                  ].join(' · '),
                  onTap: () => draft.selectEngine(engine),
                ),
              if (engines.isEmpty && draft.model != null)
                _Note(_t(
                    context,
                    'لا تتوفر بيانات محركات لهذا الطراز في الكتالوج.',
                    'No engine data for this model in the catalog.')),
              if (draft.engine == null &&
                  (draft.customDisplacement != null ||
                      draft.customEngineCode != null))
                _OptionTile(
                  selected: true,
                  title: VehicleSpecs(
                        displacementL: draft.customDisplacement,
                        engineCode: draft.customEngineCode,
                      ).engineLabel(english: en) ??
                      '',
                  subtitle: _t(context, 'إدخال يدوي', 'Manual entry'),
                  onTap: _customEngine,
                ),
              Wrap(
                spacing: 6,
                children: [
                  ChoiceChip(
                    key: const ValueKey('engine-unknown'),
                    label: Text(_t(context, 'غير متأكد', 'Not sure')),
                    selected: draft.engineUnknown,
                    onSelected: (_) => draft.setEngineUnknown(),
                  ),
                  ActionChip(
                    key: const ValueKey('engine-manual'),
                    avatar: const Icon(Icons.edit_rounded, size: 16),
                    label: Text(_t(context, 'إدخال يدوي…', 'Enter manually…')),
                    onPressed: _customEngine,
                  ),
                ],
              ),
            ],
          ),
        ),

        // 6) الوقود.
        VehicleStep(
          number: 6,
          done: draft.fuel != null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _StepTitle(_t(context, 'نوع الوقود', 'Fuel type'),
                  badge: _vinBadge(VehicleSpecField.fuel)),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final fuel in fuels)
                    ChoiceChip(
                      label: Text(fuel.label(english: en)),
                      selected: draft.fuel == fuel,
                      onSelected: (on) => draft.selectFuel(on ? fuel : null),
                    ),
                  if (!_moreFuels)
                    ActionChip(
                      label: Text(_t(context, 'المزيد…', 'More…')),
                      onPressed: () => setState(() => _moreFuels = true),
                    ),
                ],
              ),
            ],
          ),
        ),

        // 7) ناقل الحركة.
        VehicleStep(
          number: 7,
          done: draft.transmission != null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _StepTitle(_t(context, 'ناقل الحركة', 'Transmission'),
                  badge: _vinBadge(VehicleSpecField.transmission)),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final t in transmissions)
                    ChoiceChip(
                      label: Text(t.label(english: en)),
                      selected: draft.transmission == t,
                      onSelected: (on) =>
                          draft.selectTransmission(on ? t : null),
                    ),
                  if (engineTrans.isNotEmpty && !_allTransmissions)
                    ActionChip(
                      label: Text(_t(context, 'أنواع أخرى…', 'Other…')),
                      onPressed: () => setState(() => _allTransmissions = true),
                    ),
                ],
              ),
            ],
          ),
        ),

        // مواصفات إضافية: الهيكل، الدفع، سوق المواصفات.
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 34),
          child: TextButton.icon(
            key: const ValueKey('spec-extras'),
            onPressed: () => setState(() => _showExtras = !_showExtras),
            icon: Icon(
                _showExtras
                    ? Icons.expand_less_rounded
                    : Icons.expand_more_rounded,
                size: 18),
            label: Text(_t(context, 'مواصفات إضافية: الهيكل، الدفع، السوق',
                'More: body, drive, market')),
          ),
        ),
        if (_showExtras)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 34, bottom: 8),
            child: _extras(context),
          ),
      ],
    );
  }

  Widget _extras(BuildContext context) {
    final draft = _draft;
    final en = _isEnglish(context);
    final modelBodies = draft.model?.bodies ?? const <VehicleBodyType>[];
    final bodies = <VehicleBodyType>[
      ...modelBodies,
      ...VehicleBodyType.values.where((b) => !modelBodies.contains(b)),
    ];
    final engineDrives = draft.engine?.drives ?? const <VehicleDriveType>[];
    const markets = <String>['gcc', 'na', 'eu', 'kr', 'jp', 'cn', 'mena'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StepTitle(_t(context, 'شكل الهيكل', 'Body type'),
            badge: _vinBadge(VehicleSpecField.body)),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final b in bodies)
            ChoiceChip(
              label: Text(b.label(english: en)),
              selected: draft.body == b,
              onSelected: (on) => draft.selectBody(on ? b : null),
            ),
        ]),
        const SizedBox(height: 10),
        _StepTitle(_t(context, 'نظام الدفع', 'Drive type'),
            badge: _vinBadge(VehicleSpecField.drive)),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final d in <VehicleDriveType>[
            ...engineDrives,
            ...VehicleDriveType.values.where((d) => !engineDrives.contains(d)),
          ])
            ChoiceChip(
              label: Text(d.label(english: en)),
              selected: draft.drive == d,
              onSelected: (on) => draft.selectDrive(on ? d : null),
            ),
        ]),
        const SizedBox(height: 10),
        _StepTitle(_t(context, 'مواصفات السوق', 'Market spec'), optional: true),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final m in markets)
            ChoiceChip(
              label: Text(VehicleMarket.label(m, english: en)),
              selected: draft.market == m,
              onSelected: (on) => draft.selectMarket(on ? m : null),
            ),
        ]),
      ],
    );
  }
}

/// الشركة/الموديل/السنة للقراءة فقط (تعديل مواصفات مركبة مسجّلة).
class _LockedIdentity extends StatelessWidget {
  const _LockedIdentity({required this.draft});

  final VehicleSpecDraft draft;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          VehicleBrandLogo(
              make: draft.makeName, slug: draft.manufacturer?.logo, size: 40),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  <String>[
                    if (draft.makeName != null) draft.makeName!,
                    if (draft.modelName != null) draft.modelName!,
                    if (draft.year != null) '${draft.year}',
                  ].join(' '),
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontSize: AppFontSize.body,
                    fontWeight: FontWeight.w800,
                    color: palette.text,
                  ),
                ),
                Text(
                  _t(
                      context,
                      'الشركة والموديل والسنة محفوظة في سجل المركبة على الخادم.',
                      'Make, model and year are stored on the server record.'),
                  style: TextStyle(
                      fontSize: AppFontSize.micro, color: palette.textMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    super.key,
    required this.selected,
    required this.title,
    required this.onTap,
    this.subtitle,
  });

  final bool selected;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: selected
            ? palette.onPrimary.withValues(alpha: 0.10)
            : palette.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                color: selected
                    ? palette.onPrimary.withValues(alpha: 0.45)
                    : palette.border,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  size: 18,
                  color: selected ? palette.onPrimary : palette.textMuted,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: AppFontSize.bodySmall,
                          fontWeight: FontWeight.w700,
                          color: palette.text,
                        ),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty)
                        Text(
                          subtitle!,
                          style: TextStyle(
                            fontSize: AppFontSize.micro,
                            color: palette.textMuted,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(
        text,
        style: TextStyle(
          fontSize: AppFontSize.micro,
          color: Palette.of(context).textMuted,
        ),
      ),
    );
  }
}

/// مربع إدخال نص يملك متحكمه (لا يُتلف قبل انتهاء حركة الإغلاق).
class _TextPromptDialog extends StatefulWidget {
  const _TextPromptDialog({
    required this.title,
    required this.cancel,
    required this.confirm,
    this.hint,
    this.initial,
  });

  final String title;
  final String? hint;
  final String? initial;
  final String cancel;
  final String confirm;

  @override
  State<_TextPromptDialog> createState() => _TextPromptDialogState();
}

class _TextPromptDialogState extends State<_TextPromptDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initial ?? '');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 40,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(hintText: widget.hint, counterText: ''),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(widget.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: Text(widget.confirm),
        ),
      ],
    );
  }
}

/// إدخال المحرك يدوياً: السعة (تقبل الأرقام العربية والفاصلة) والرمز.
class _EngineDialog extends StatefulWidget {
  const _EngineDialog({
    required this.english,
    this.initialLitres,
    this.initialCode,
  });

  final bool english;
  final double? initialLitres;
  final String? initialCode;

  @override
  State<_EngineDialog> createState() => _EngineDialogState();
}

class _EngineDialogState extends State<_EngineDialog> {
  late final TextEditingController _litres = TextEditingController(
      text: widget.initialLitres?.toStringAsFixed(1) ?? '');
  late final TextEditingController _code =
      TextEditingController(text: widget.initialCode ?? '');

  @override
  void dispose() {
    _litres.dispose();
    _code.dispose();
    super.dispose();
  }

  static double? parseLitres(String raw) => double.tryParse(raw
      .trim()
      .replaceAll('٫', '.')
      .replaceAll(',', '.')
      .replaceAllMapped(
          RegExp('[٠-٩]'), (m) => '${m.group(0)!.codeUnitAt(0) - 0x0660}'));

  @override
  Widget build(BuildContext context) {
    final en = widget.english;
    return AlertDialog(
      title: Text(en ? 'Engine (manual)' : 'المحرك (إدخال يدوي)'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const ValueKey('custom-engine-litres'),
            controller: _litres,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              labelText: en ? 'Displacement (L)' : 'السعة (لتر)',
              hintText: '1.6',
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey('custom-engine-code'),
            controller: _code,
            textCapitalization: TextCapitalization.characters,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              labelText: en ? 'Engine code (optional)' : 'رمز المحرك (اختياري)',
              hintText: 'G4FC',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(en ? 'Cancel' : 'إلغاء'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context)
              .pop((parseLitres(_litres.text), _code.text)),
          child: Text(en ? 'Save' : 'حفظ'),
        ),
      ],
    );
  }
}
