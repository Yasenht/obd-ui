import 'package:flutter/material.dart';

import '../controllers/app_controller.dart';
import '../controllers/app_scope.dart';
import '../models/odometer.dart';
import '../models/trip.dart';
import '../services/freematics_gnss_service.dart';
import '../services/trip_fuel_consumption_calculator.dart';
import '../theme/app_colors.dart';
import '../widgets/app_motion.dart';
import '../widgets/common.dart';
import 'trip_route_screen.dart';
import 'trips_screen.dart' show formatKm, formatPercent, formatTripDuration;

// ============================================================
// بطاقات تفاصيل الرحلة: الملخص، المسار، العداد، الوقود، اكتمال البيانات
// ============================================================

/// ما أضافته الرحلة إلى عداد مركبتها؛ null إن لم تُحتسب.
double? tripCountedInOdometer(BuildContext context, TripSummary trip) =>
    AppScope.maybeOf(context)
        ?.odometerSync
        .countedKmOf(trip.vehicleId, trip.id);

/// TripSummaryCard — أهم أرقام الرحلة.
class TripSummaryCard extends StatelessWidget {
  const TripSummaryCard({super.key, required this.trip});

  final TripSummary trip;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    Widget stat(String label, String value) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label,
                style: TextStyle(
                    fontSize: AppFontSize.caption, color: palette.textMuted)),
            Text(value,
                style: TextStyle(
                    fontSize: AppFontSize.titleLarge,
                    fontWeight: FontWeight.w800,
                    color: palette.text)),
          ],
        );
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.lg),
      child: Wrap(
        spacing: AppSpace.xxl,
        runSpacing: AppSpace.md,
        children: [
          stat(
              'المسافة المسجّلة',
              trip.distanceKm == null
                  ? '—'
                  : '${formatKm(trip.distanceKm!)} كم'),
          stat('المدة المسجّلة', formatTripDuration(trip.durationSeconds)),
          if (trip.averageSpeedKph != null)
            stat('متوسط السرعة',
                '${trip.averageSpeedKph!.toStringAsFixed(0)} كم/س'),
          if (trip.maxSpeedKph != null)
            stat('أقصى سرعة', '${trip.maxSpeedKph!.round()} كم/س'),
        ],
      ),
    );
  }
}

/// مسار الرحلة داخل التفاصيل: زر العرض، أو سبب عدم توفره.
class TripRouteSection extends StatelessWidget {
  const TripRouteSection({super.key, required this.trip});

  final TripSummary trip;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final route = trip.route;
    final drawable = route?.isDrawable ?? false;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ViewTripRouteButton(
              onPressed: drawable ? () => openTripRoute(context, trip) : null),
          const SizedBox(height: AppSpace.xs),
          Text(
            !drawable
                ? (route == null
                    ? trip.gpsNote
                    : 'سُجّل موقع واحد فقط؛ لا يكفي لرسم مسار.')
                : route!.gapCount == 0
                    ? '${route.pointCount} نقطة من جهاز Freematics.'
                    : '${route.pointCount} نقطة من جهاز Freematics. المسار غير '
                        'مكتمل: انقطع الموقع أثناء الرحلة.',
            style: TextStyle(
                fontSize: AppFontSize.caption,
                height: AppTypeScale.arabicHeight,
                color: palette.textMuted),
          ),
        ],
      ),
    );
  }
}

/// ViewTripRouteButton — «عرض المسار» / View Route.
class ViewTripRouteButton extends StatelessWidget {
  const ViewTripRouteButton({super.key, required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final english = Localizations.maybeLocaleOf(context)?.languageCode == 'en';
    return MotionPress(
      child: FilledButton.icon(
        key: const ValueKey('view-trip-route'),
        onPressed: onPressed,
        icon: const Icon(Icons.map_outlined, size: AppSizes.iconMd),
        label: Text(english ? 'View Route' : 'عرض المسار'),
      ),
    );
  }
}

/// TripOdometerSummaryCard — عداد البداية والنهاية وما أُضيف للعداد.
class TripOdometerSummaryCard extends StatelessWidget {
  const TripOdometerSummaryCard({super.key, required this.trip});

  final TripSummary trip;

  static String? _source(String? name) => OdometerSource.values
      .where((item) => item.name == name)
      .map((item) => item.label)
      .firstOrNull;

  static String? _km(double? km) =>
      km == null ? null : '${km.toStringAsFixed(1)} كم';

  @override
  Widget build(BuildContext context) {
    final counted = tripCountedInOdometer(context, trip);
    final endSource = _source(trip.odometerEndSource);
    return TripDetailSection(title: 'عداد المسافة', rows: [
      TripDetailRow(
        'عند البداية',
        _km(trip.odometerStartKm),
        note: _source(trip.odometerStartSource),
        reason: 'لم تكن للمركبة قراءة عداد معروفة عند بداية الرحلة.',
      ),
      TripDetailRow(
        'عند النهاية',
        _km(trip.odometerEndKm),
        note: trip.odometerEndSource == OdometerSource.estimated.name
            ? 'عداد البداية + مسافة الرحلة.'
            : endSource,
        estimate: trip.odometerEndSource == OdometerSource.estimated.name,
        reason: 'يلزم عداد البداية ومسافة مسجّلة.',
      ),
      if (counted != null)
        TripDetailRow(
          'أُضيفت إلى العداد',
          counted > 0 ? '${counted.toStringAsFixed(1)} كم' : 'ضمن قراءة لاحقة',
          note: counted > 0
              ? 'مرة واحدة فوق آخر قراءة مؤكدة للعداد.'
              : 'قراءة العداد المؤكدة بعدها تشمل مسافتها.',
        ),
    ]);
  }
}

/// TripFuelSummaryCard — مستوى الوقود قبل الرحلة وبعدها والاستهلاك.
class TripFuelSummaryCard extends StatelessWidget {
  const TripFuelSummaryCard({super.key, required this.trip});

  final TripSummary trip;

  @override
  Widget build(BuildContext context) {
    final fuel = const TripFuelConsumptionCalculator().calculate(trip);
    final estimated = fuel.provenance == TripFuelProvenance.estimated;
    final liters = fuel.liters;
    final per100 = fuel.litersPer100Km;
    final coverage = trip.fuelCoverageRatio == null
        ? ''
        : ' يغطي ${formatPercent(trip.fuelCoverageRatio!)} من مدة الرحلة.';
    String? percent(double? value) =>
        value == null ? null : '${value.round()}%';
    const levelReason = 'لم تُبلغ المركبة عن مستوى الخزان.';
    return TripDetailSection(title: 'الوقود', rows: [
      TripDetailRow('مستوى الخزان قبل الرحلة', percent(trip.fuelStartPct),
          reason: levelReason),
      TripDetailRow(
        'مستوى الخزان بعد الرحلة',
        percent(trip.fuelEndPct),
        reason: levelReason,
        note: trip.refuelDetected
            ? 'ارتفع المستوى أثناء الرحلة (تعبئة وقود).'
            : null,
      ),
      TripDetailRow(
        'الوقود المستهلك',
        liters == null
            ? null
            : '${estimated ? '≈ ' : ''}${liters.toStringAsFixed(2)} ل',
        estimate: estimated,
        reason: fuel.reason == TripFuelUnavailableReason.fuelTypeNotSuitable
            ? 'المركبة لا تُبلغ عن معدل الوقود، وتقدير تدفق الهواء لا يصلح '
                'لنوع وقودها.'
            : 'لم تُبلغ المركبة عن معدل الوقود ولا تدفق الهواء.',
        note: estimated
            ? 'تقدير منخفض الثقة من تدفق الهواء MAF بافتراض بنزين بنسبة '
                '${TripMethods.gasolineAfr}:1 وكثافة '
                '${TripMethods.gasolineDensityKgPerL} كغ/ل. ليس قياساً.$coverage'
            : 'محسوب من معدل الوقود الذي أبلغت به المركبة.$coverage',
      ),
      TripDetailRow(
        'متوسط الاستهلاك',
        per100 == null
            ? null
            : '${estimated ? '≈ ' : ''}${per100.toStringAsFixed(1)} ل/100 كم',
        reason: liters == null
            ? 'يلزم معرفة الوقود المستهلك.'
            : 'الرحلة أقصر من 1 كم، أو قراءات الوقود والمسافة لا تغطي الجزء '
                'نفسه منها.',
      ),
    ]);
  }
}

/// TripDataCompletenessIndicator — ما اكتمل من بيانات الرحلة وما نقص.
class TripDataCompletenessIndicator extends StatelessWidget {
  const TripDataCompletenessIndicator({super.key, required this.trip});

  final TripSummary trip;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final fuel = const TripFuelConsumptionCalculator().calculate(trip);
    final route = trip.route;
    const ok = Icons.check_circle_outline_rounded;
    const part = Icons.timelapse_rounded;
    const none = Icons.remove_circle_outline_rounded;
    final complete = trip.completeness == TripCompleteness.complete;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.lg),
      child: _Panel(
        title: 'اكتمال البيانات',
        child: Column(
          children: [
            _StatusLine(
              icon: complete ? ok : part,
              color: complete ? palette.success : palette.warning,
              label: 'التسجيل',
              value: complete ? 'مكتمل' : 'حُفظ جزئياً',
            ),
            _StatusLine(
              icon: Icons.flag_outlined,
              color: palette.textMuted,
              label: 'سبب الانتهاء',
              value: trip.isActive ? 'ما زالت جارية' : trip.endReason.label,
            ),
            _StatusLine(
              icon: route == null || !route.isDrawable
                  ? none
                  : route.isComplete
                      ? ok
                      : part,
              color: route == null || !route.isDrawable
                  ? palette.textMuted
                  : route.isComplete
                      ? palette.success
                      : palette.warning,
              label: 'المسار',
              value: route == null || !route.isDrawable
                  ? 'غير مسجّل'
                  : route.isComplete
                      ? 'مسجّل'
                      : 'غير مكتمل',
            ),
            _StatusLine(
              icon: switch (fuel.provenance) {
                TripFuelProvenance.calculated => ok,
                TripFuelProvenance.estimated => part,
                TripFuelProvenance.unavailable => none,
              },
              color: switch (fuel.provenance) {
                TripFuelProvenance.calculated => palette.success,
                TripFuelProvenance.estimated => palette.warning,
                TripFuelProvenance.unavailable => palette.textMuted,
              },
              label: 'الوقود',
              value: switch (fuel.provenance) {
                TripFuelProvenance.calculated => 'محسوب من قراءات المركبة',
                TripFuelProvenance.estimated => 'تقديري',
                TripFuelProvenance.unavailable => 'غير متوفر',
              },
            ),
            TripSyncStatusIndicator(trip: trip),
          ],
        ),
      ),
    );
  }
}

/// TripSyncStatusIndicator — حالة إرسال الرحلة (من صندوق الإرسال الموجود).
class TripSyncStatusIndicator extends StatelessWidget {
  const TripSyncStatusIndicator({super.key, required this.trip});

  final TripSummary trip;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.maybeOf(context);
    if (app == null || trip.isActive) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: app.outbox,
      builder: (context, _) {
        final palette = Palette.of(context);
        final (
          IconData icon,
          Color color,
          String value
        ) = app.outbox.failed.any((item) => item.id == trip.id)
            ? (Icons.cloud_off_rounded, palette.error, 'تعذّرت المزامنة')
            : app.outbox.items.any((item) => item.id == trip.id)
                ? (
                    Icons.cloud_upload_outlined,
                    palette.warning,
                    'بانتظار المزامنة'
                  )
                : trip.completeness == TripCompleteness.insufficient
                    ? (
                        Icons.phone_android_rounded,
                        palette.textMuted,
                        'على هذا الهاتف فقط'
                      )
                    : (Icons.cloud_done_outlined, palette.textMuted, 'متزامنة');
        return _StatusLine(
            icon: icon, color: color, label: 'المزامنة', value: value);
      },
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.sm),
      child: Row(
        children: [
          Icon(icon, size: AppSizes.iconMd, color: color),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Text(label,
                style: TextStyle(
                    fontSize: AppFontSize.bodySmall, color: palette.textMuted)),
          ),
          const SizedBox(width: AppSpace.sm),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                  fontSize: AppFontSize.bodySmall,
                  fontWeight: FontWeight.w700,
                  color: palette.text),
            ),
          ),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(kRadiusSmall),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: AppFontSize.bodySmall,
              color: palette.text,
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          child,
        ],
      ),
    );
  }
}

// ============================================================
// موافقة تسجيل المسار (شاشة الرحلات)
// ============================================================

/// TripRouteConsentCard — مفتاح تسجيل المسار. الموقع بيانات حساسة: متوقف
/// حتى يوافق المستخدم صراحةً، ويمكن إيقافه وحذف المسارات في أي وقت.
class TripRouteConsentCard extends StatelessWidget {
  const TripRouteConsentCard({super.key, required this.vehicleId});

  final String vehicleId;

  Future<void> _change(
      BuildContext context, AppController app, bool value) async {
    if (!value) {
      await app.tripRoutes.setEnabled(false);
      return;
    }
    final agreed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تسجيل مسار رحلاتك؟'),
        content: const SingleChildScrollView(
          child: Text(
            'يسجّل التطبيق موقع السيارة من جهاز Freematics أثناء الرحلات '
            'فقط، ليعرض لك مسارها.\n\n'
            '• يُحفظ المسار على هذا الهاتف فقط، ولا يُرسل إلى الخادم ولا إلى '
            'المساعد الذكي.\n'
            '• يمكنك إيقافه أو حذف المسارات في أي وقت.',
            style: TextStyle(height: 1.55),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('ليس الآن'),
          ),
          FilledButton(
            key: const ValueKey('trip-route-consent'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('أوافق'),
          ),
        ],
      ),
    );
    if (agreed == true) await app.tripRoutes.setEnabled(true);
  }

  Future<void> _deleteAll(BuildContext context, AppController app) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف كل المسارات؟'),
        content: const Text('ستُحذف مسارات هذه المركبة نهائياً من الهاتف. '
            'تبقى الرحلات وأرقامها.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف المسارات'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await app.tripRoutes.deleteAll(vehicleId);
      // صور الخريطة المحفوظة تدل على مناطق الرحلات.
      await app.streetTiles.clearCache();
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.maybeOf(context);
    if (app == null) return const SizedBox.shrink();
    final palette = Palette.of(context);
    return ListenableBuilder(
      listenable: app.tripRoutes,
      builder: (context, _) {
        final routes = app.tripRoutes;
        final recording = routes.enabled && app.tripLog.isRecording;
        final status = !routes.enabled
            ? 'متوقف. يُحفظ على هذا الهاتف فقط عند تفعيله.'
            : routes.gnss.status == GnssStatus.unsupported
                ? 'الجهاز لا يوفر الموقع.'
                : recording
                    ? (routes.recordedPoints > 0
                        ? 'سُجّلت ${routes.recordedPoints} نقطة في هذه الرحلة.'
                        : 'بانتظار إشارة الموقع من الجهاز.')
                    : 'يبدأ مع الرحلة القادمة، من جهاز Freematics.';
        final hasRoutes = app.tripLog.trips.any((trip) => trip.route != null);
        return Container(
          margin: const EdgeInsets.only(top: AppSpace.md),
          padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 8, 10),
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: BorderRadius.circular(kRadius),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('تسجيل مسار الرحلات',
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: AppFontSize.body,
                                color: palette.text)),
                        const SizedBox(height: 2),
                        Text(status,
                            style: TextStyle(
                                fontSize: AppFontSize.micro,
                                height: 1.45,
                                color: palette.textMuted)),
                      ],
                    ),
                  ),
                  Switch(
                    key: const ValueKey('trip-route-switch'),
                    value: routes.enabled,
                    onChanged: (value) => _change(context, app, value),
                  ),
                ],
              ),
              if (hasRoutes)
                TextButton.icon(
                  key: const ValueKey('trip-route-delete-all'),
                  onPressed: () => _deleteAll(context, app),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('حذف كل المسارات'),
                ),
            ],
          ),
        );
      },
    );
  }
}

// ============================================================
// صفوف التفاصيل
// ============================================================

class TripDetailRow {
  const TripDetailRow(
    this.label,
    this.value, {
    this.reason,
    this.note,
    this.estimate = false,
  });

  final String label;
  final String? value;

  /// سبب عدم التوفر (يُعرض عندما [value] == null).
  final String? reason;

  /// ملاحظة منهجية تُعرض مع القيمة المتاحة.
  final String? note;
  final bool estimate;
}

class TripDetailSection extends StatelessWidget {
  const TripDetailSection({super.key, required this.title, required this.rows});

  final String title;
  final List<TripDetailRow> rows;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(kRadiusSmall),
          border: Border.all(color: palette.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: AppFontSize.bodySmall,
                color: palette.text,
              ),
            ),
            const SizedBox(height: 6),
            ...rows.map((row) => _TripDetailRowView(row: row)),
          ],
        ),
      ),
    );
  }
}

class _TripDetailRowView extends StatelessWidget {
  const _TripDetailRowView({required this.row});

  final TripDetailRow row;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final available = row.value != null;
    final caption = available ? row.note : row.reason;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  row.label,
                  style: TextStyle(
                      fontSize: AppFontSize.bodySmall,
                      color: palette.textMuted),
                ),
              ),
              const SizedBox(width: 8),
              if (row.estimate) ...[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: const Text(
                    'تقدير',
                    style: TextStyle(
                      fontSize: AppFontSize.micro,
                      fontWeight: FontWeight.w700,
                      color: AppColors.warning,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  row.value ?? 'غير متاح',
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontSize: AppFontSize.bodySmall,
                    fontWeight: FontWeight.w700,
                    color: available ? palette.text : palette.textMuted,
                  ),
                ),
              ),
            ],
          ),
          if (caption != null && caption.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                caption,
                style: TextStyle(
                  fontSize: AppFontSize.micro,
                  color: palette.textMuted,
                  height: 1.4,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
