import '../models/garage_model.dart';
import '../models/vehicle_catalog_data.dart';

/// محرك مطابقة السيارة بالنموذج (Smart Vehicle Model Matching Engine).
///
/// منطق صِرف بلا شبكة ولا واجهة. المكتبة مفهرسة بالشركة والموديل، فتبقى
/// المطابقة سريعة مع آلاف النماذج. لا يُسمّى تطابق «تاماً» إلا إذا تحقق كل
/// شيء؛ أي معلومة ناقصة تُنزله درجة وتظهر ضمن الفروق.
class GarageModelMatcher {
  GarageModelMatcher(Iterable<GarageModelInfo> library) {
    for (final model in library) {
      // بديل المزوّد العام ليس سيارة أحد: لا يدخل المطابقة أبداً.
      if (model.provider?.placeholder ?? false) continue;
      final coverage = model.coverage;
      if (coverage.generic) {
        (_generic[coverage.bodyType!] ??= []).add(model);
      } else {
        (_vehicles[_key(coverage.make, coverage.model)] ??= []).add(model);
      }
    }
  }

  final Map<String, List<GarageModelInfo>> _vehicles = {};
  final Map<VehicleBodyType, List<GarageModelInfo>> _generic = {};

  static String _key(String? make, String? model) =>
      '${catalogSearchKey(make ?? '')}|${catalogSearchKey(model ?? '')}';

  static bool _same(String a, String b) =>
      catalogSearchKey(a) == catalogSearchKey(b);

  GarageMatch match(GarageVehicleQuery query) {
    var underReview = false;
    GarageMatch? best;
    final candidates = query.make == null || query.model == null
        ? const <GarageModelInfo>[]
        : _vehicles[_key(query.make, query.model)] ?? const [];
    for (final model in candidates) {
      if (model.verification == GarageVerification.rejected) continue;
      if (model.verification == GarageVerification.review || !model.published) {
        underReview = true;
        continue;
      }
      final result = _compare(query, model);
      if (best == null || _better(result, best)) best = result;
    }
    if (best != null) return best;
    if (underReview) {
      // النموذج العام يبقى متاحاً، لكن الحالة تُذكر بصدق.
      return GarageMatch(GarageMatchKind.underReview,
          model: _genericFor(query.bodyType),
          differences: _genericDifferences(query));
    }
    final generic = _genericFor(query.bodyType);
    return generic == null
        ? GarageMatch.unavailable
        : GarageMatch(GarageMatchKind.approximate,
            model: generic, differences: _genericDifferences(query));
  }

  GarageModelInfo? _genericFor(VehicleBodyType? type) =>
      _generic[type ?? VehicleBodyType.sedan]
          ?.where((m) =>
              m.published && m.verification == GarageVerification.approved)
          .firstOrNull;

  List<GarageDifference> _genericDifferences(GarageVehicleQuery query) => [
        GarageDifference.genericShape,
        if (query.bodyType == null) GarageDifference.bodyTypeUnknown,
      ];

  static bool _better(GarageMatch a, GarageMatch b) =>
      a.kind.index != b.kind.index
          ? a.kind.index < b.kind.index
          : a.differences.length < b.differences.length;

  GarageMatch _compare(GarageVehicleQuery q, GarageModelInfo model) {
    final c = model.coverage;
    final differences = <GarageDifference>[];
    var sameGeneration = true;

    // السنة وحدها لا تحسم الجيل: الجيل المسجّل أقوى منها إن عُرف للطرفين.
    final year = q.year;
    final inRange = year != null &&
        (c.yearFrom == null || year >= c.yearFrom!) &&
        (c.yearTo == null || year <= c.yearTo!);
    if (q.generationId != null && c.generationId != null) {
      if (q.generationId != c.generationId) {
        differences.add(GarageDifference.generationDiffers);
        sameGeneration = false;
      }
    } else {
      differences.add(GarageDifference.generationUnknown);
      if (!inRange) sameGeneration = false;
    }
    if (year == null) {
      differences.add(GarageDifference.yearUnknown);
    } else if (!inRange) {
      differences.add(GarageDifference.yearOutside);
    }

    if (q.bodyType == null || c.bodyType == null) {
      differences.add(GarageDifference.bodyTypeUnknown);
    } else if (q.bodyType != c.bodyType) {
      differences.add(GarageDifference.bodyTypeDiffers);
      sameGeneration = false;
    }

    final trim = q.trim;
    if (trim == null || c.trims.isEmpty) {
      differences.add(GarageDifference.trimUnknown);
    } else if (!c.trims.any((item) => _same(item, trim))) {
      differences.add(GarageDifference.trimDiffers);
    }

    if (model.provider?.fromPhoto ?? false) {
      differences.add(GarageDifference.generatedFromPhoto);
    }

    final market = q.market;
    if (market != null && c.markets.isNotEmpty && !c.markets.contains(market)) {
      differences.add(GarageDifference.marketDiffers);
    }

    return GarageMatch(
      differences.isEmpty
          ? GarageMatchKind.exact
          : sameGeneration
              ? GarageMatchKind.generation
              : GarageMatchKind.approximate,
      model: model,
      differences: differences,
    );
  }
}
