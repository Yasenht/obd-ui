import 'dart:async';

import 'package:flutter/material.dart';

import '../controllers/app_controller_assistant.dart';
import '../controllers/app_scope.dart';
import '../models/odometer.dart';
import '../models/trip.dart';
import '../services/operating_condition.dart';
import '../services/trip_log_controller.dart';
import '../theme/app_colors.dart';
import '../widgets/app_motion.dart';
import '../widgets/common.dart';
import 'vehicle_assistant_screen.dart';

/// شاشة سجل الرحلات (المواصفة §14).
///
/// تعرض الرحلة الجارية، والتسجيل التلقائي، والرحلات المحفوظة مع حالة
/// اكتمالها، وحدود التسجيل في هذا الإصدار. لا تُعرض رحلة جزئية أو غير كافية
/// كرحلة مكتملة، وكل قيمة غير متاحة تُعرض "غير متاح" مع السبب.
class TripsScreen extends StatelessWidget {
  const TripsScreen({super.key, required this.controller, this.vehicleLabel});

  final TripLogController controller;
  final String? vehicleLabel;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: const Text('سجل الرحلات'),
          actions: [
            if (controller.vehicleId != null)
              IconButton(
                tooltip: 'تحديث',
                onPressed: controller.loading
                    ? null
                    : () => controller.load(controller.vehicleId),
                icon: const Icon(Icons.refresh_rounded),
              ),
            const SizedBox(width: 4),
          ],
        ),
        body: _buildBody(context),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (controller.vehicleId == null) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: const [
          EmptyState(
            icon: Icons.directions_car_outlined,
            title: 'لم تُختر مركبة',
            message: 'اختر مركبة أو سجّلها أولاً لعرض رحلاتها وتسجيل '
                'رحلات جديدة.',
          ),
          SizedBox(height: 8),
          _LimitationsCard(maxGapSeconds: 10),
        ],
      );
    }

    if (controller.loading && !controller.loaded) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('جارٍ تحميل سجل الرحلات...'),
          ],
        ),
      );
    }

    if (!controller.loaded && controller.error != null) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          ErrorBanner(message: controller.error!),
          const SizedBox(height: 8),
          EmptyState(
            icon: Icons.error_outline_rounded,
            title: 'تعذّر تحميل سجل الرحلات',
            message: 'لم يُحذف أي سجل. أعد المحاولة.',
            action: SizedBox(
              height: 44,
              child: ElevatedButton.icon(
                onPressed: () => controller.load(controller.vehicleId),
                icon: const Icon(Icons.refresh_rounded, size: 19),
                label: const Text('إعادة المحاولة'),
              ),
            ),
          ),
        ],
      );
    }

    final trips = controller.trips;
    final active = controller.activeTrip;
    return RefreshIndicator(
      onRefresh: () => controller.load(controller.vehicleId),
      child: ListView(
        padding: kScreenPadding,
        children: [
          if (vehicleLabel != null && vehicleLabel!.isNotEmpty) ...[
            Text(
              vehicleLabel!,
              style: TextStyle(
                fontSize: AppFontSize.bodySmall,
                fontWeight: FontWeight.w700,
                color: Palette.of(context).textMuted,
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (controller.error != null) ...[
            ErrorBanner(
              message: controller.error!,
              onDismiss: controller.clearError,
            ),
            const SizedBox(height: 10),
          ],
          if (controller.warning != null) ...[
            _NoticeBanner(
              message: controller.warning!,
              onDismiss: controller.clearWarning,
            ),
            const SizedBox(height: 10),
          ],
          MotionEntrance(
            child: active != null
                ? _ActiveTripCard(controller: controller, trip: active)
                : _IdleRecorderCard(controller: controller),
          ),
          const SizedBox(height: 12),
          MotionEntrance(
            index: 1,
            child: _AutoRecordCard(controller: controller),
          ),
          if (trips.isNotEmpty) ...[
            const SizedBox(height: 12),
            MotionEntrance(
              index: 2,
              child: _TotalsCard(totals: controller.totals),
            ),
          ],
          const SizedBox(height: 18),
          SectionHeader(
            title: 'الرحلات المسجّلة',
            subtitle:
                trips.isEmpty ? null : '${trips.length} رحلة — الأحدث أولاً',
            icon: Icons.route_rounded,
          ),
          const SizedBox(height: 10),
          if (trips.isEmpty)
            const EmptyState(
              compact: true,
              icon: Icons.route_outlined,
              title: 'لا توجد رحلات بعد',
              message: 'تُسجّل الرحلات أثناء اتصال الهاتف بالجهاز وتفعيل '
                  'القراءة الحية — يدوياً أو تلقائياً عند تشغيل المحرك.',
            )
          else
            ...trips.map(
              (trip) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _TripTile(
                  trip: trip,
                  onTap: () => showTripDetails(context, trip),
                  onDelete: () => _confirmDelete(context, trip),
                ),
              ),
            ),
          const SizedBox(height: 8),
          _LimitationsCard(maxGapSeconds: controller.maxGap.inSeconds),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, TripSummary trip) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف الرحلة؟'),
        content: Text(
          'ستُحذف رحلة ${formatRecordTime(trip.startedAt.toLocal())} من هذا '
          'الجهاز نهائياً.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await controller.deleteTrip(trip.id);
  }
}

// ============================================================
// الرحلة الجارية
// ============================================================

class _ActiveTripCard extends StatefulWidget {
  const _ActiveTripCard({required this.controller, required this.trip});

  final TripLogController controller;
  final TripSummary trip;

  @override
  State<_ActiveTripCard> createState() => _ActiveTripCardState();
}

class _ActiveTripCardState extends State<_ActiveTripCard> {
  Timer? _ticker;
  bool _stopping = false;

  @override
  void initState() {
    super.initState();
    // تحديث المدة المعروضة كل ثانية (لا يغيّر أي قيمة محسوبة).
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final trip = widget.trip;
    final controller = widget.controller;
    final now = controller.now();
    final elapsed = now.difference(trip.startedAt).inSeconds;
    final lastSample = controller.lastSampleAt;
    final staleSeconds =
        lastSample == null ? null : now.difference(lastSample).inSeconds;
    final stale =
        staleSeconds != null && staleSeconds > controller.maxGap.inSeconds;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(kRadius),
        border: Border.all(color: AppColors.success.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: const BoxDecoration(
                  color: AppColors.success,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'جارٍ تسجيل رحلة',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: AppFontSize.title,
                    color: palette.text,
                  ),
                ),
              ),
              Text(
                'بدأت ${kTimeFormatter.format(trip.startedAt.toLocal())}',
                style: TextStyle(
                    fontSize: AppFontSize.caption, color: palette.textMuted),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              MetricTile(
                icon: Icons.timer_outlined,
                label: 'المدة',
                value: formatTripDuration(elapsed < 0 ? 0 : elapsed),
                color: palette.onPrimary,
              ),
              const SizedBox(width: 8),
              MetricTile(
                icon: Icons.route_rounded,
                label: 'المسافة',
                value: trip.distanceKm == null
                    ? '—'
                    : '${formatKm(trip.distanceKm!)} كم',
                color: AppColors.success,
              ),
              const SizedBox(width: 8),
              MetricTile(
                icon: Icons.speed_rounded,
                label: 'السرعة القصوى',
                value: trip.maxSpeedKph == null
                    ? '—'
                    : '${trip.maxSpeedKph!.round()} كم/س',
                color: AppColors.warning,
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (lastSample == null)
            _HintLine(
              icon: Icons.hourglass_top_rounded,
              text: 'بانتظار أول قراءة حية — تأكد من الاتصال بالجهاز وتفعيل '
                  'البيانات الحية.',
            )
          else if (stale)
            _HintLine(
              icon: Icons.warning_amber_rounded,
              color: AppColors.warning,
              text: 'لا تصل قراءات حية منذ $staleSeconds ث — هذه الفترة لن '
                  'تُحتسب، وستُعلَّم الرحلة جزئية إن طالت الفجوة.',
            )
          else
            _HintLine(
              icon: Icons.sensors_rounded,
              text: '${trip.sampleCount} قراءة حتى الآن — المسافة من تكامل '
                  'السرعة.',
            ),
          const SizedBox(height: 12),
          SizedBox(
            height: 44,
            child: FilledButton.icon(
              onPressed: _stopping
                  ? null
                  : () async {
                      setState(() => _stopping = true);
                      final summary = await controller.stopTrip();
                      if (!context.mounted) return;
                      if (summary != null) {
                        showFeedback(context,
                            'حُفظت الرحلة: ${summary.completeness.label}');
                      } else {
                        // فشل الإيقاف لا يترك الزر معطّلاً للأبد.
                        setState(() => _stopping = false);
                        showFeedback(context, 'تعذر إيقاف الرحلة. حاول مجدداً.',
                            tone: StatusTone.warning);
                      }
                    },
              icon: const Icon(Icons.stop_circle_outlined),
              label: const Text('إنهاء الرحلة'),
            ),
          ),
        ],
      ),
    );
  }
}

class _IdleRecorderCard extends StatelessWidget {
  const _IdleRecorderCard({required this.controller});

  final TripLogController controller;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(kRadius),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            title: 'لا توجد رحلة جارية',
            subtitle: controller.autoRecord
                ? 'ستبدأ رحلة تلقائياً عند رصد دوران المحرك.'
                : 'ابدأ رحلة يدوياً أو فعّل التسجيل التلقائي.',
            icon: Icons.route_outlined,
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 44,
            child: OutlinedButton.icon(
              onPressed: controller.ready ? controller.startTrip : null,
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('بدء رحلة يدوياً'),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'تُسجَّل القراءات فقط أثناء اتصال الهاتف بالجهاز وتفعيل القراءة '
            'الحية.',
            style: TextStyle(
              fontSize: AppFontSize.micro,
              color: palette.textMuted,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

class _AutoRecordCard extends StatelessWidget {
  const _AutoRecordCard({required this.controller});

  final TripLogController controller;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(kRadius),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          Icon(Icons.auto_mode_rounded, color: palette.onPrimary, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'تسجيل تلقائي للرحلات',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: AppFontSize.body,
                    color: palette.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'تبدأ الرحلة عند أول قراءة دوران محرك وتنتهي بعد توقف '
                  'المحرك ${controller.engineOffFor.inSeconds} ث متواصلة.',
                  style: TextStyle(
                    fontSize: AppFontSize.micro,
                    color: palette.textMuted,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: controller.autoRecord,
            onChanged: controller.loading ? null : controller.setAutoRecord,
          ),
        ],
      ),
    );
  }
}

class _TotalsCard extends StatelessWidget {
  const _TotalsCard({required this.totals});

  final TripTotals totals;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(kRadius),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              MetricTile(
                icon: Icons.route_rounded,
                label: 'مجموع المسافة',
                value: totals.distanceKm == null
                    ? '—'
                    : '${formatKm(totals.distanceKm!)} كم',
                color: AppColors.success,
              ),
              const SizedBox(width: 8),
              MetricTile(
                icon: Icons.format_list_numbered_rounded,
                label: 'رحلات محتسبة',
                value: '${totals.countedTrips}',
                color: palette.onPrimary,
              ),
              const SizedBox(width: 8),
              MetricTile(
                icon: Icons.timer_outlined,
                label: 'مدة القيادة',
                value: formatTripDuration(totals.durationSeconds),
                color: AppColors.warning,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            totals.countedTrips == 0
                ? 'لا توجد رحلات مكتملة أو جزئية تُحتسب في المجموع.'
                : totals.label,
            style: TextStyle(
              fontSize: AppFontSize.micro,
              color: palette.textMuted,
              height: 1.45,
            ),
          ),
          if (totals.insufficientCount > 0)
            Text(
              'لا تُحتسب ${totals.insufficientCount} رحلة ببيانات غير كافية.',
              style: TextStyle(
                fontSize: AppFontSize.micro,
                color: palette.textMuted,
                height: 1.45,
              ),
            ),
        ],
      ),
    );
  }
}

// ============================================================
// بطاقة رحلة في القائمة
// ============================================================

class _TripTile extends StatelessWidget {
  const _TripTile({
    required this.trip,
    required this.onTap,
    required this.onDelete,
  });

  final TripSummary trip;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final distance = trip.distanceKm == null
        ? 'المسافة غير متاحة'
        : '${formatKm(trip.distanceKm!)} كم';
    return MotionPress(
      child: Material(
        color: palette.card,
        borderRadius: BorderRadius.circular(kRadius),
        child: InkWell(
          borderRadius: BorderRadius.circular(kRadius),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(kRadius),
              border: Border.all(color: palette.border),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        formatRecordTime(trip.startedAt.toLocal()),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: AppFontSize.body,
                          color: palette.text,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${formatTripDuration(trip.durationSeconds)} • '
                        '$distance',
                        style: TextStyle(
                          fontSize: AppFontSize.caption,
                          color: palette.textMuted,
                        ),
                      ),
                      const SizedBox(height: 8),
                      CompletenessChip(completeness: trip.completeness),
                      if (trip.completenessReasons.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          trip.completenessReasons.first,
                          style: TextStyle(
                            fontSize: AppFontSize.micro,
                            color: palette.textMuted,
                            height: 1.4,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'خيارات الرحلة',
                  onSelected: (value) {
                    if (value == 'details') onTap();
                    if (value == 'delete') onDelete();
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'details', child: Text('التفاصيل')),
                    PopupMenuItem(value: 'delete', child: Text('حذف الرحلة')),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// شارة حالة اكتمال الرحلة.
class CompletenessChip extends StatelessWidget {
  const CompletenessChip({super.key, required this.completeness});

  final TripCompleteness completeness;

  @override
  Widget build(BuildContext context) {
    final color = completenessColor(completeness, context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            switch (completeness) {
              TripCompleteness.complete => Icons.check_circle_rounded,
              TripCompleteness.partial => Icons.timelapse_rounded,
              TripCompleteness.insufficient => Icons.help_outline_rounded,
            },
            size: 13,
            color: color,
          ),
          const SizedBox(width: 5),
          Text(
            completeness.label,
            style: TextStyle(
              color: color,
              fontSize: AppFontSize.caption,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

Color completenessColor(TripCompleteness completeness, BuildContext context) {
  switch (completeness) {
    case TripCompleteness.complete:
      return AppColors.success;
    case TripCompleteness.partial:
      return AppColors.warning;
    case TripCompleteness.insufficient:
      return Palette.of(context).textMuted;
  }
}

// ============================================================
// تفاصيل الرحلة (ورقة سفلية)
// ============================================================

const String _unavailable = 'غير متاح';

Future<void> showTripDetails(BuildContext context, TripSummary trip) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) {
      final palette = Palette.of(context);
      final maxHeight = MediaQuery.of(context).size.height * 0.85;
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
          children: [
            Text(
              formatRecordTime(trip.startedAt.toLocal()),
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: AppFontSize.title,
                color: palette.text,
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: CompletenessChip(completeness: trip.completeness),
            ),
            // §11: تفاصيل الرحلة ← المساعد الذكي (رحلات المركبة النشطة فقط).
            if (AppScope.maybeOf(context)?.assistantVehicleId ==
                trip.vehicleId) ...[
              const SizedBox(height: 8),
              AskAssistantButton(
                source: 'trip_details',
                attachments: (c, language) =>
                    [c.assistantTripAttachment(trip.id, language)],
                promptAr: 'حلّل هذه الرحلة: هل ظهرت مؤشرات غير طبيعية في '
                    'استهلاك الوقود أو الحرارة أو الأعطال؟',
                promptEn: 'Analyse this trip: were there abnormal signs in '
                    'fuel use, temperature or faults?',
              ),
            ],
            const SizedBox(height: 6),
            Text(
              trip.completeness.explanation,
              style: TextStyle(
                fontSize: AppFontSize.caption,
                color: palette.textMuted,
                height: 1.5,
              ),
            ),
            ...trip.completenessReasons.map(
              (reason) => Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  '• $reason',
                  style: TextStyle(
                    fontSize: AppFontSize.caption,
                    color: completenessColor(trip.completeness, context),
                    height: 1.45,
                  ),
                ),
              ),
            ),
            _DetailSection(title: 'الوقت', rows: [
              _DetailRow('البداية', formatRecordTime(trip.startedAt.toLocal())),
              _DetailRow(
                'النهاية',
                trip.endedAt == null
                    ? null
                    : formatRecordTime(trip.endedAt!.toLocal()),
                reason: 'الرحلة ما زالت قيد التسجيل.',
              ),
              _DetailRow('سبب الانتهاء', trip.endReason.label),
              _DetailRow('المدة', formatTripDuration(trip.durationSeconds)),
              _DetailRow(
                  'زمن تشغيل المحرك', formatTripDuration(trip.engineRunSeconds),
                  note: 'من الفترات المغطاة بقراءات دوران المحرك فقط.'),
              _DetailRow('زمن الحركة', formatTripDuration(trip.movingSeconds)),
              _DetailRow('زمن الخمول', formatTripDuration(trip.idleSeconds),
                  note: 'المحرك يعمل والسرعة ≤ 0.5 كم/س.'),
            ]),
            _DetailSection(title: 'المسافة والسرعة', rows: [
              _DetailRow(
                'المسافة',
                trip.distanceKm == null
                    ? null
                    : '${formatKm(trip.distanceKm!)} كم',
                reason: 'لم تُستلم قراءات سرعة متتالية ضمن الفجوة المسموحة.',
                note: 'من تكامل قراءات السرعة (ليست من العداد) — تغطي '
                    '${formatPercent(trip.distanceCoverageRatio)} من مدة '
                    'الرحلة.',
              ),
              _DetailRow(
                'متوسط السرعة',
                trip.averageSpeedKph == null
                    ? null
                    : '${trip.averageSpeedKph!.toStringAsFixed(1)} كم/س',
                reason: 'لم تُستلم قراءات سرعة متتالية ضمن الفجوة المسموحة.',
                note: 'متوسط زمني خلال الفترات المرصودة ويشمل التوقفات.',
              ),
              _DetailRow(
                'السرعة القصوى',
                trip.maxSpeedKph == null
                    ? null
                    : '${trip.maxSpeedKph!.round()} كم/س',
                reason: 'لم تُستلم أي قراءة سرعة.',
              ),
            ]),
            _DetailSection(title: 'الوقود', rows: _fuelRows(trip)),
            _DetailSection(title: 'حرارة المحرك', rows: [
              _DetailRow(
                'أقصى حرارة لسائل التبريد',
                trip.coolantMaxC == null
                    ? null
                    : '${trip.coolantMaxC!.round()} °م',
                reason: 'لم تُستلم قراءات حرارة سائل التبريد.',
              ),
              _DetailRow(
                'متوسط حرارة سائل التبريد',
                trip.coolantAvgC == null
                    ? null
                    : '${trip.coolantAvgC!.round()} °م',
                reason: 'لم تُستلم قراءات حرارة سائل التبريد.',
                note: 'متوسط القراءات المستلمة.',
              ),
            ]),
            _DetailSection(title: 'عداد المسافة', rows: [
              _DetailRow(
                'عند البداية',
                _odometerText(trip.odometerStartKm, trip.odometerStartSource),
                reason: 'لم تتوفر قراءة عداد حديثة عند بداية الرحلة.',
              ),
              _DetailRow(
                'عند النهاية',
                _odometerText(trip.odometerEndKm, trip.odometerEndSource),
                reason: 'لم تتوفر قراءة عداد حديثة عند نهاية الرحلة.',
              ),
            ]),
            _ConditionsSection(trip: trip),
            _DtcSection(trip: trip),
            _DetailSection(title: 'الموقع الجغرافي (GPS)', rows: [
              _DetailRow(
                'المسار',
                trip.gpsAvailable ? 'متاح' : null,
                reason: trip.gpsNote,
              ),
            ]),
            _DetailSection(title: 'جودة البيانات', rows: [
              _DetailRow('عدد القراءات', '${trip.sampleCount}'),
              _DetailRow('الفجوات غير المحتسبة', '${trip.gapCount}'),
              _DetailRow('تغطية القراءات', formatPercent(trip.coverageRatio),
                  note: 'نسبة مدة الرحلة المغطاة بقراءات متتالية.'),
            ]),
          ],
        ),
      );
    },
  );
}

List<_DetailRow> _fuelRows(TripSummary trip) {
  final rows = <_DetailRow>[
    _DetailRow(
      'الوقود المستهلك',
      trip.fuelUsedL == null ? null : '${trip.fuelUsedL!.toStringAsFixed(2)} ل',
      reason: 'لم تُبلغ وحدة التحكم عن معدل استهلاك الوقود (PID 015E).',
      note: trip.fuelUsedL == null || trip.fuelCoverageRatio == null
          ? null
          : 'من تكامل معدل الوقود المُبلَّغ — يغطي '
              '${formatPercent(trip.fuelCoverageRatio!)} من مدة الرحلة.',
    ),
  ];
  if (trip.fuelUsedL == null) {
    rows.add(_DetailRow(
      'تقدير الوقود (تقدير)',
      trip.fuelEstimateL == null
          ? null
          : '≈ ${trip.fuelEstimateL!.toStringAsFixed(2)} ل',
      reason: 'لم تتوفر قراءات تدفق الهواء (MAF) لحساب تقدير.',
      note: trip.fuelEstimateL == null
          ? null
          : 'تقدير منخفض الثقة من تدفق الهواء MAF بافتراض بنزين بنسبة '
              '${TripMethods.gasolineAfr}:1 وكثافة '
              '${TripMethods.gasolineDensityKgPerL} كغ/ل — ليس قياساً'
              '${trip.fuelCoverageRatio == null ? '' : '، يغطي ${formatPercent(trip.fuelCoverageRatio!)} من مدة الرحلة'}.',
      estimate: trip.fuelEstimateL != null,
    ));
  }
  return rows;
}

String? _odometerText(double? km, String? source) {
  if (km == null) return null;
  final sourceLabel = OdometerSource.values
      .where((item) => item.name == source)
      .map((item) => item.label)
      .firstOrNull;
  return sourceLabel == null
      ? '${km.toStringAsFixed(1)} كم'
      : '${km.toStringAsFixed(1)} كم ($sourceLabel)';
}

class _DetailRow {
  const _DetailRow(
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

class _DetailSection extends StatelessWidget {
  const _DetailSection({required this.title, required this.rows});

  final String title;
  final List<_DetailRow> rows;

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
            ...rows.map((row) => _DetailRowView(row: row)),
          ],
        ),
      ),
    );
  }
}

class _DetailRowView extends StatelessWidget {
  const _DetailRowView({required this.row});

  final _DetailRow row;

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
                  row.value ?? _unavailable,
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

class _ConditionsSection extends StatelessWidget {
  const _ConditionsSection({required this.trip});

  final TripSummary trip;

  @override
  Widget build(BuildContext context) {
    final entries = trip.conditionSeconds.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return _DetailSection(
      title: 'ظروف التشغيل',
      rows: entries.isEmpty
          ? const [
              _DetailRow(
                'التوزيع',
                null,
                reason: 'لا توجد فترات مغطاة كافية لتصنيف ظروف التشغيل.',
              ),
            ]
          : entries
              .map((entry) => _DetailRow(
                    OperatingCondition.values
                            .where((item) => item.name == entry.key)
                            .map((item) => item.label)
                            .firstOrNull ??
                        entry.key,
                    formatTripDuration(entry.value),
                  ))
              .toList(),
    );
  }
}

class _DtcSection extends StatelessWidget {
  const _DtcSection({required this.trip});

  final TripSummary trip;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final caption = TextStyle(
      fontSize: AppFontSize.micro,
      color: palette.textMuted,
      height: 1.4,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(kRadiusSmall),
          border: Border.all(color: palette.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'الأعطال والقراءات غير الطبيعية',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: AppFontSize.bodySmall,
                color: palette.text,
              ),
            ),
            const SizedBox(height: 8),
            if (trip.dtcCodes.isEmpty)
              Text(
                'لم تُسجَّل أكواد أعطال خلال الرحلة. تُسجَّل الأكواد فقط إن '
                'قُرئت أثناء الرحلة — هذا لا يعني خلوّ المركبة من الأعطال.',
                style: caption,
              )
            else
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: trip.dtcCodes
                    .map((code) => DtcCodeBadge(code: code, compact: true))
                    .toList(),
              ),
            const SizedBox(height: 10),
            if (trip.abnormalReadings.isEmpty)
              Text('لم تُسجَّل قراءات غير طبيعية خلال الرحلة.', style: caption)
            else
              ...trip.abnormalReadings.map(
                (item) => Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    '• $item',
                    style: TextStyle(
                      fontSize: AppFontSize.caption,
                      color: palette.text,
                      height: 1.4,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// بطاقات مساعدة
// ============================================================

class _LimitationsCard extends StatelessWidget {
  const _LimitationsCard({required this.maxGapSeconds});

  final int maxGapSeconds;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final items = <String>[
      'لا يتوفر موقع GPS من الجهاز للتطبيق في هذا الإصدار — لا تُسجَّل '
          'مسارات جغرافية.',
      'تُسجَّل الرحلات فقط أثناء اتصال الهاتف بالجهاز وتفعيل القراءة الحية؛ '
          'ما يحدث خارج الاتصال لا يُرصد.',
      'البرنامج الثابت للجهاز لا يخزّن الرحلات حالياً لاسترجاعها لاحقاً من '
          'التطبيق.',
      'المسافة محسوبة من تكامل قراءات السرعة وليست من عداد المركبة، والفجوات '
          'الأطول من $maxGapSeconds ث لا تُحتسب.',
      'الوقود المستهلك يُعرض فقط إن أبلغت وحدة التحكم عن معدل الوقود؛ وإلا '
          'يُعرض تقدير منخفض الثقة من MAF بافتراض بنزين.',
      'لا تُعرض الرحلات الجزئية أو ذات البيانات غير الكافية كرحلات مكتملة.',
    ];
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(kRadiusSmall),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline_rounded,
                  size: 16, color: palette.onPrimary),
              const SizedBox(width: 6),
              Text(
                'حدود تسجيل الرحلات',
                style: TextStyle(
                  fontSize: AppFontSize.caption,
                  fontWeight: FontWeight.w700,
                  color: palette.text,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ...items.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '• $item',
                style: TextStyle(
                  fontSize: AppFontSize.micro,
                  height: 1.45,
                  color: palette.textMuted,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NoticeBanner extends StatelessWidget {
  const _NoticeBanner({required this.message, this.onDismiss});

  final String message;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(kRadiusSmall),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.30)),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded,
              color: AppColors.warning, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: Palette.of(context).text,
                fontSize: AppFontSize.bodySmall,
                height: 1.4,
              ),
            ),
          ),
          if (onDismiss != null)
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'إخفاء',
              icon: const Icon(Icons.close_rounded,
                  size: 16, color: AppColors.warning),
              onPressed: onDismiss,
            ),
        ],
      ),
    );
  }
}

class _HintLine extends StatelessWidget {
  const _HintLine({required this.icon, required this.text, this.color});

  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final effective = color ?? palette.textMuted;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 15, color: effective),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
                fontSize: AppFontSize.caption, color: effective, height: 1.45),
          ),
        ),
      ],
    );
  }
}

// ============================================================
// تنسيق
// ============================================================

String formatTripDuration(int seconds) {
  final safe = seconds < 0 ? 0 : seconds;
  final h = safe ~/ 3600;
  final m = (safe % 3600) ~/ 60;
  final s = safe % 60;
  if (h > 0) return '$h س ${m.toString().padLeft(2, '0')} د';
  if (m > 0) return '$m د ${s.toString().padLeft(2, '0')} ث';
  return '$s ث';
}

String formatKm(double km) =>
    km < 10 ? km.toStringAsFixed(2) : km.toStringAsFixed(1);

String formatPercent(double ratio) => '${(ratio * 100).round()}%';
