import 'package:flutter/material.dart';

import '../controllers/app_controller_assistant.dart';
import '../controllers/app_scope.dart';
import '../models/backend_analysis.dart' show AssistantLiveSnapshotMode;

import '../models/baseline.dart';
import '../models/vehicle_health.dart';
import '../services/baseline_controller.dart';
import '../services/operating_condition.dart';
import '../theme/app_colors.dart';
import '../widgets/app_motion.dart';
import '../widgets/common.dart';
import '../widgets/health_chart.dart';
import 'vehicle_assistant_screen.dart';

/// شاشة خط الأساس الصحي للمركبة (المواصفة §12.7 و§16.8).
///
/// تفصل بوضوح بين:
/// - نتيجة الخادم (خط الأساس الفعلي ونسخه وانحرافاته) — المصدر الوحيد للحكم.
/// - حالة الجمع المحلي على هذا الجهاز — جاهزية فقط.
/// - مقارنة محلية أولية — وصفية، بلا حكم خطورة.
class BaselineScreen extends StatelessWidget {
  const BaselineScreen({
    super.key,
    required this.controller,
    this.vehicleLabel,
  });

  final BaselineController controller;
  final String? vehicleLabel;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('خط الأساس الصحي'),
        actions: [
          // §11: خط الأساس ← المساعد مع تقرير الانحرافات (داخل التطبيق فقط).
          if (AppScope.maybeOf(context)?.assistantVehicleId != null &&
              AppScope.maybeOf(context)?.assistantVehicleId ==
                  controller.vehicleId)
            AskAssistantButton(
              source: 'vehicle_health_baseline',
              compact: true,
              attachments: (c, language) => [
                c.assistantBaselineAttachment(language),
                c.assistantLiveSnapshot(language,
                    mode: AssistantLiveSnapshotMode.session),
              ],
              promptAr: 'اشرح هذا الانحراف عن الأداء المعتاد لمركبتي.',
              promptEn:
                  "Explain this deviation from my vehicle's normal performance.",
            ),
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) => IconButton(
              tooltip: 'تحديث من الخادم',
              onPressed: controller.remoteConfigured &&
                      controller.loaded &&
                      controller.remoteState != BaselineRemoteState.loading
                  ? () => controller.refreshRemote()
                  : null,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => _buildBody(context),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (!controller.loaded) {
      if (controller.loading) {
        return const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 12),
              Text('جارٍ تحميل بيانات خط الأساس...'),
            ],
          ),
        );
      }
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          if (controller.loadError != null) ...[
            ErrorBanner(message: controller.loadError!),
            const SizedBox(height: 12),
          ],
          EmptyState(
            icon: Icons.timeline_rounded,
            title: controller.vehicleId == null
                ? 'لم تُحدَّد مركبة'
                : 'بيانات خط الأساس غير محمّلة',
            message: controller.vehicleId == null
                ? 'اختر مركبة مسجّلة لبدء جمع قراءات خط الأساس.'
                : 'تعذّر تحميل بيانات الجمع لهذه المركبة؛ لم يُحذف أي شيء.',
            action: controller.vehicleId == null
                ? null
                : OutlinedButton.icon(
                    onPressed: () => controller.load(controller.vehicleId!),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('إعادة المحاولة'),
                  ),
          ),
        ],
      );
    }

    final palette = Palette.of(context);
    final canRefresh = controller.remoteConfigured &&
        controller.remoteState != BaselineRemoteState.loading;
    final list = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: kScreenPadding,
      children: [
        if (vehicleLabel != null && vehicleLabel!.trim().isNotEmpty) ...[
          Text(
            vehicleLabel!,
            style: TextStyle(
              fontSize: AppFontSize.title,
              fontWeight: FontWeight.w800,
              color: palette.text,
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (controller.loadWarning != null) ...[
          ErrorBanner(
            message: controller.loadWarning!,
            onDismiss: controller.clearLoadWarning,
          ),
          const SizedBox(height: 10),
        ],
        if (controller.submitError != null) ...[
          ErrorBanner(
            message: controller.submitError!,
            onDismiss: controller.clearSubmitError,
          ),
          const SizedBox(height: 10),
        ],
        MotionEntrance(child: _BackendCard(controller: controller)),
        const SizedBox(height: 12),
        MotionEntrance(
          index: 1,
          child: _LocalCollectionCard(controller: controller),
        ),
        const SizedBox(height: 12),
        MotionEntrance(
          index: 2,
          child: _PreliminaryCard(controller: controller),
        ),
        const SizedBox(height: 12),
        MotionEntrance(index: 3, child: _ActionsCard(controller: controller)),
        const SizedBox(height: 12),
        const MotionEntrance(index: 4, child: _NotesCard()),
      ],
    );
    // سحب للتحديث من الخادم (نفس إجراء زر التحديث أعلى الشاشة).
    return canRefresh
        ? RefreshIndicator(
            onRefresh: () => controller.refreshRemote(), child: list)
        : list;
  }
}

// ============================================================
// (أ) خط الأساس لدى الخادم
// ============================================================

class _BackendCard extends StatelessWidget {
  const _BackendCard({required this.controller});

  final BaselineController controller;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final remote = controller.remote;
    final state = controller.remoteState;
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionHeader(
            icon: Icons.cloud_outlined,
            title: 'خط الأساس لدى الخادم',
            subtitle: 'يُنشئه الخادم ويحفظ نسخه ويحلّل الانحرافات',
          ),
          const SizedBox(height: 12),
          switch (state) {
            BaselineRemoteState.notConfigured => _Notice(
                icon: Icons.cloud_off_rounded,
                text: '${BaselineController.notConfiguredRemoteMessage} '
                    'لا تُعرض أي نتيجة خط أساس قبل ربطها.',
              ),
            BaselineRemoteState.neverFetched => const EmptyState(
                compact: true,
                icon: Icons.cloud_download_outlined,
                title: 'لم تُجلب نتيجة من الخادم بعد',
                message: 'استخدم "تحديث من الخادم" لجلب حالة خط الأساس '
                    'والانحرافات المحلَّلة.',
              ),
            BaselineRemoteState.loading => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const LinearProgressIndicator(minHeight: 3),
                  const SizedBox(height: 8),
                  Text(
                    'جارٍ جلب نتيجة خط الأساس من الخادم...',
                    style: TextStyle(
                        fontSize: AppFontSize.caption,
                        color: palette.textMuted),
                  ),
                ],
              ),
            BaselineRemoteState.unavailable => ErrorBanner(
                message: 'مقارنة الخادم غير متاحة: '
                    '${controller.remoteError ?? 'سبب غير معروف'}',
              ),
            BaselineRemoteState.available => const SizedBox.shrink(),
          },
          if (remote != null && state != BaselineRemoteState.loading) ...[
            if (state != BaselineRemoteState.available)
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 4),
                child: Text(
                  'آخر نتيجة محفوظة من الخادم (قد تكون قديمة):',
                  style: TextStyle(
                    fontSize: AppFontSize.caption,
                    fontWeight: FontWeight.w700,
                    color: palette.textMuted,
                  ),
                ),
              ),
            _RemoteDetails(
              remote: remote,
              fetchedAt: controller.remoteFetchedAt,
              fromCache: controller.remoteFromCache ||
                  state != BaselineRemoteState.available,
            ),
          ],
        ],
      ),
    );
  }
}

class _RemoteDetails extends StatelessWidget {
  const _RemoteDetails({
    required this.remote,
    required this.fetchedAt,
    required this.fromCache,
  });

  final BaselineComparison remote;
  final DateTime? fetchedAt;
  final bool fromCache;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final statusColor = _remoteStatusColor(remote, palette);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _Chip(text: remote.statusLabel, color: statusColor),
            _Chip(
              text: remote.baselineVersion == null
                  ? 'الإصدار: غير مُعلن'
                  : 'الإصدار: ${remote.baselineVersion}',
              color: palette.onPrimary,
            ),
          ],
        ),
        if (remote.isInsufficientData) ...[
          const SizedBox(height: 10),
          const _Notice(
            icon: Icons.hourglass_empty_rounded,
            text: 'لا توجد لدى الخادم بيانات كافية لإنشاء خط أساس نهائي بعد. '
                'لا يُنشأ خط أساس من بيانات غير كافية.',
          ),
        ],
        const SizedBox(height: 12),
        _OptionalPercentBar(
          label: 'اكتمال خط الأساس (من الخادم)',
          value: remote.completeness,
          color: palette.onPrimary,
        ),
        const SizedBox(height: 8),
        _OptionalPercentBar(
          label: 'ثقة خط الأساس (من الخادم)',
          value: remote.confidence,
          color: statusColor,
        ),
        const SizedBox(height: 10),
        _MetaLine(
          icon: Icons.update_rounded,
          text: remote.updatedAt == null
              ? 'آخر تحديث لخط الأساس: غير مُعلن من الخادم'
              : 'آخر تحديث لخط الأساس: '
                  '${formatRecordTime(remote.updatedAt!.toLocal())}',
        ),
        if (fetchedAt != null)
          _MetaLine(
            icon: Icons.download_done_rounded,
            text: 'جُلبت النتيجة: ${formatRecordTime(fetchedAt!.toLocal())}'
                '${fromCache ? ' (نسخة محفوظة)' : ''}',
          ),
        const SizedBox(height: 12),
        _SubTitle(text: 'الانحرافات المحلَّلة (${remote.deviations.length})'),
        const SizedBox(height: 6),
        if (remote.deviations.isEmpty)
          Text(
            remote.isInsufficientData
                ? 'لا تُحلَّل الانحرافات قبل اكتمال البيانات لدى الخادم.'
                : 'لم يُبلغ الخادم عن انحرافات.',
            style: TextStyle(
                fontSize: AppFontSize.caption, color: palette.textMuted),
          )
        else
          ...remote.deviations.map((item) => _DeviationTile(deviation: item)),
        if (remote.recommendations.isNotEmpty) ...[
          const SizedBox(height: 10),
          const _SubTitle(text: 'الإجراءات المقترحة من الخادم'),
          const SizedBox(height: 4),
          ...remote.recommendations.map((item) => _Bullet(text: item)),
        ],
        if (remote.repairComparison != null) ...[
          const SizedBox(height: 12),
          _RepairComparisonView(comparison: remote.repairComparison!),
        ],
      ],
    );
  }
}

class _DeviationTile extends StatelessWidget {
  const _DeviationTile({required this.deviation});

  final BaselineDeviation deviation;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final color = _severityColor(deviation.severity, palette);
    final unit = HealthSensorKeys.unit(deviation.sensorKey);
    final ambient = deviation.ambient;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(kRadiusSmall),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.insights_rounded, size: 16, color: color),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  HealthSensorKeys.label(deviation.sensorKey),
                  style: TextStyle(
                    fontSize: AppFontSize.bodySmall,
                    fontWeight: FontWeight.w700,
                    color: palette.text,
                  ),
                ),
              ),
              _Chip(
                text: baselineSeverityLabel(deviation.severity),
                color: color,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            ambient == null || ambient == AmbientBand.unknown
                ? deviation.conditionLabel
                : '${deviation.conditionLabel} • ${ambient.label}',
            style: TextStyle(
                fontSize: AppFontSize.micro, color: palette.textMuted),
          ),
          const SizedBox(height: 6),
          Text(
            'المرجع: ${_valueOrDash(deviation.referenceMean, unit)}'
            '  •  الحالي: ${_valueOrDash(deviation.currentMean, unit)}',
            style:
                TextStyle(fontSize: AppFontSize.caption, color: palette.text),
          ),
          const SizedBox(height: 3),
          Row(
            children: [
              Expanded(
                child: Text(
                  deviation.deviationPct == null
                      ? 'الانحراف: غير مُعلن'
                      : 'الانحراف: ${_signedPct(deviation.deviationPct!)}',
                  style: TextStyle(
                    fontSize: AppFontSize.caption,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                deviation.confidence == null
                    ? 'ثقة غير مُعلنة'
                    : 'ثقة ${(deviation.confidence! * 100).round()}%',
                style: TextStyle(
                    fontSize: AppFontSize.micro, color: palette.textMuted),
              ),
            ],
          ),
          if (deviation.deviationPct != null) ...[
            const SizedBox(height: AppSpace.sm),
            _DeviationBar(
                pct: deviation.deviationPct!.toDouble(), color: color),
          ],
          if (deviation.note != null) ...[
            const SizedBox(height: 6),
            Text(
              deviation.note!,
              style: TextStyle(
                fontSize: AppFontSize.micro,
                height: 1.5,
                color: palette.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RepairComparisonView extends StatelessWidget {
  const _RepairComparisonView({required this.comparison});

  final BaselineRepairComparison comparison;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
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
          const _SubTitle(text: 'مقارنة قبل الإصلاح وبعده (من الخادم)'),
          if (comparison.repairedAt != null || comparison.description != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                [
                  if (comparison.description != null) comparison.description!,
                  if (comparison.repairedAt != null)
                    formatRecordTime(comparison.repairedAt!.toLocal()),
                ].join(' • '),
                style: TextStyle(
                    fontSize: AppFontSize.micro, color: palette.textMuted),
              ),
            ),
          const SizedBox(height: 6),
          if (comparison.items.isEmpty)
            Text(
              'لم يُرسل الخادم بنود مقارنة.',
              style: TextStyle(
                  fontSize: AppFontSize.micro, color: palette.textMuted),
            ),
          ...comparison.items.map((item) {
            final unit = HealthSensorKeys.unit(item.sensorKey);
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${HealthSensorKeys.label(item.sensorKey)} — '
                    '${item.conditionLabel}',
                    style: TextStyle(
                      fontSize: AppFontSize.caption,
                      fontWeight: FontWeight.w700,
                      color: palette.text,
                    ),
                  ),
                  Text(
                    'قبل: ${_valueOrDash(item.preRepairMean, unit)}  •  '
                    'بعد: ${_valueOrDash(item.postRepairMean, unit)}'
                    '${item.changePct == null ? '' : '  •  التغير: ${_signedPct(item.changePct!)}'}',
                    style: TextStyle(
                        fontSize: AppFontSize.micro, color: palette.textMuted),
                  ),
                  if (item.note != null)
                    Text(
                      item.note!,
                      style: TextStyle(
                          fontSize: AppFontSize.micro,
                          color: palette.textMuted),
                    ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

// ============================================================
// (ب) الجمع المحلي
// ============================================================

class _LocalCollectionCard extends StatelessWidget {
  const _LocalCollectionCard({required this.controller});

  final BaselineController controller;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final completeness = controller.completeness;
    final status = completeness?.localStatus ?? BaselineLocalStatus.notStarted;
    final statusColor = switch (status) {
      BaselineLocalStatus.notStarted => palette.textMuted,
      BaselineLocalStatus.collecting => palette.onPrimary,
      BaselineLocalStatus.provisional => AppColors.warning,
      BaselineLocalStatus.sufficientForSubmission => AppColors.success,
    };
    final aggregates = controller.aggregates;
    final faultAggregates = controller.faultContextAggregates;
    final codes = controller.activeFaultCodes;
    final windowStart = controller.windowStartedAt;
    final lastSubmitted = controller.lastSubmittedAt;

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionHeader(
            icon: Icons.sensors_rounded,
            title: 'الجمع المحلي على هذا الجهاز',
            subtitle: 'جاهزية جمع القراءات فقط — ليست خط الأساس',
          ),
          const SizedBox(height: 12),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: _Chip(text: status.label, color: statusColor),
          ),
          const SizedBox(height: 6),
          Text(
            status.description,
            style: TextStyle(
              fontSize: AppFontSize.micro,
              height: 1.5,
              color: palette.textMuted,
            ),
          ),
          const SizedBox(height: 10),
          _OptionalPercentBar(
            label: 'اكتمال الجمع المحلي (الهدف '
                '${completeness?.targetSamples ?? controller.config.targetSamples} '
                'عينة × ${completeness?.targetDays ?? controller.config.targetDays} '
                'أيام لكل حساس)',
            value: completeness?.overall ?? 0,
            color: statusColor,
          ),
          const SizedBox(height: 10),
          if (windowStart != null)
            _MetaLine(
              icon: Icons.play_circle_outline_rounded,
              text: 'بدأت نافذة الجمع: '
                  '${formatRecordTime(windowStart.toLocal())}',
            ),
          _MetaLine(
            icon: Icons.cloud_upload_outlined,
            text: lastSubmitted == null
                ? 'لم تُرسل أي دفعة إلى الخادم بعد'
                : 'آخر إرسال: ${formatRecordTime(lastSubmitted.toLocal())}',
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              MetricTile(
                icon: Icons.check_circle_outline_rounded,
                label: 'لقطات مقبولة',
                value: '${controller.acceptedSampleCount}',
                color: AppColors.success,
              ),
              const SizedBox(width: 6),
              MetricTile(
                icon: Icons.block_rounded,
                label: 'قيم غير معقولة',
                value: '${controller.excludedInvalidCount}',
                color: AppColors.error,
              ),
              const SizedBox(width: 6),
              MetricTile(
                icon: Icons.warning_amber_rounded,
                label: 'أثناء أعطال',
                value: '${controller.excludedDuringFaultCount}',
                color: AppColors.warning,
              ),
              const SizedBox(width: 6),
              MetricTile(
                icon: Icons.swap_vert_rounded,
                label: 'ظروف غير مستقرة',
                value: '${controller.excludedIneligibleConditionCount}',
                color: palette.textMuted,
              ),
            ],
          ),
          if (codes.isNotEmpty) ...[
            const SizedBox(height: 10),
            _Notice(
              icon: Icons.warning_amber_rounded,
              color: AppColors.warning,
              text: 'توجد أكواد أعطال نشطة (${codes.join('، ')}): القراءات '
                  'الحالية لا تُضاف إلى المرجع السليم، وتُحفظ منفصلة ليقيّمها '
                  'الخادم.',
            ),
          ],
          const SizedBox(height: 12),
          _SubTitle(
              text: 'المرجع المجموع لكل حساس وظرف (${aggregates.length})'),
          const SizedBox(height: 6),
          if (aggregates.isEmpty)
            Text(
              'لا توجد قراءات مقبولة بعد. تُجمع القراءات تلقائياً أثناء القراءة '
              'الحية في الظروف المستقرة (خمول، سير ثابت، إحماء، تشغيل بارد، '
              'حمل مرتفع).',
              style: TextStyle(
                fontSize: AppFontSize.micro,
                height: 1.5,
                color: palette.textMuted,
              ),
            )
          else
            ...aggregates.map(
              (stats) => _StatsRow(
                stats: stats,
                progress: controller.collector?.progressOf(stats),
              ),
            ),
          if (faultAggregates.isNotEmpty)
            Theme(
              data:
                  Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: EdgeInsets.zero,
                title: Text(
                  'قراءات أثناء وجود أعطال (${faultAggregates.length}) — '
                  'لا تُعتمد مرجعاً',
                  style: TextStyle(
                    fontSize: AppFontSize.caption,
                    fontWeight: FontWeight.w700,
                    color: AppColors.warning,
                  ),
                ),
                children: faultAggregates
                    .map((stats) => _StatsRow(stats: stats, progress: null))
                    .toList(),
              ),
            ),
        ],
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.stats, required this.progress});

  final SensorConditionStats stats;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final unit = HealthSensorKeys.unit(stats.sensorKey);
    final sd = stats.stdDev;
    final condition = stats.ambient == AmbientBand.unknown
        ? stats.condition.label
        : '${stats.condition.label} • ${stats.ambient.label}';
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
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
              Expanded(
                child: Text(
                  HealthSensorKeys.label(stats.sensorKey),
                  style: TextStyle(
                    fontSize: AppFontSize.caption,
                    fontWeight: FontWeight.w700,
                    color: palette.text,
                  ),
                ),
              ),
              Flexible(
                child: Text(
                  condition,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                      fontSize: AppFontSize.micro, color: palette.textMuted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${stats.count} عينة • ${stats.distinctDays} يوم'
            '  •  المتوسط ${_fmt(stats.mean)}'
            '${sd == null ? '' : ' ± ${_fmt(sd)}'} $unit',
            style: TextStyle(fontSize: AppFontSize.micro, color: palette.text),
          ),
          Text(
            stats.min == null || stats.max == null
                ? 'النطاق: —'
                : 'النطاق: ${_fmt(stats.min!)} – ${_fmt(stats.max!)} $unit',
            style: TextStyle(
                fontSize: AppFontSize.micro, color: palette.textMuted),
          ),
          if (progress != null) ...[
            const SizedBox(height: 5),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              child: LinearProgressIndicator(
                value: progress!.clamp(0.0, 1.0),
                minHeight: 4,
                backgroundColor: palette.border,
                valueColor: AlwaysStoppedAnimation<Color>(palette.onPrimary),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ============================================================
// (ج) مقارنة محلية أولية
// ============================================================

class _PreliminaryCard extends StatelessWidget {
  const _PreliminaryCard({required this.controller});

  final BaselineController controller;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final sample = controller.latestSample;
    final condition = controller.currentCondition;
    final items = controller.preliminary;

    Widget body;
    if (sample == null) {
      body = const _Notice(
        icon: Icons.sensors_off_rounded,
        text: 'لا توجد قراءة حية بعد. شغّل القراءة الحية لعرض المقارنة.',
      );
    } else if (controller.latestSampleIsStale) {
      body = _Notice(
        icon: Icons.history_toggle_off_rounded,
        text: 'آخر قراءة حية قديمة (${formatRecordTime(sample.at.toLocal())}) '
            '— لا تُعرض مقارنة بقيم قديمة.',
      );
    } else if (condition == null || !condition.condition.baselineEligible) {
      body = _Notice(
        icon: Icons.swap_vert_rounded,
        text: 'الظرف الحالي (${condition?.condition.label ?? 'غير محدد'}) '
            'غير مستقر ولا يصلح للمقارنة بالمرجع.',
      );
    } else if (items.isEmpty) {
      body = _Notice(
        icon: Icons.hourglass_bottom_rounded,
        text:
            'لا يوجد بعد مرجع محلي بـ ${controller.config.minReferenceSamples} '
            'عينة على الأقل تحت ظرف "${condition.condition.label}" '
            '(${condition.ambient.label}).',
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'الظرف الحالي: ${condition.condition.label} • '
            '${condition.ambient.label}',
            style: TextStyle(
              fontSize: AppFontSize.caption,
              fontWeight: FontWeight.w600,
              color: palette.text,
            ),
          ),
          const SizedBox(height: 8),
          ...items.map(
            (item) => _PreliminaryTile(
              item: item,
              recent: controller.recentValues(item.sensorKey),
            ),
          ),
        ],
      );
    }

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionHeader(
            icon: Icons.compare_arrows_rounded,
            title: 'مقارنة محلية أولية — ليست حكم خط الأساس',
            subtitle: 'القيمة الحالية مقابل مرجع مجموع على هذا الجهاز '
                'تحت نفس ظرف التشغيل',
          ),
          const SizedBox(height: 12),
          body,
          const SizedBox(height: 8),
          Text(
            'مقارنة وصفية فقط بلا حكم خطورة؛ الحكم والانحرافات المعتمدة من '
            'تحليل الخادم.',
            style: TextStyle(
                fontSize: AppFontSize.micro, color: palette.textMuted),
          ),
        ],
      ),
    );
  }
}

class _PreliminaryTile extends StatelessWidget {
  const _PreliminaryTile({required this.item, required this.recent});

  final PreliminaryComparisonItem item;
  final List<double> recent;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final unit = HealthSensorKeys.unit(item.sensorKey);
    final sd = item.referenceStdDev;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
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
              Expanded(
                child: Text(
                  HealthSensorKeys.label(item.sensorKey),
                  style: TextStyle(
                    fontSize: AppFontSize.caption,
                    fontWeight: FontWeight.w700,
                    color: palette.text,
                  ),
                ),
              ),
              Text(
                '${_fmt(item.currentValue)} $unit',
                style: TextStyle(
                  fontSize: AppFontSize.bodySmall,
                  fontWeight: FontWeight.w800,
                  color: palette.onPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'المرجع (${item.source.label}): ${_fmt(item.referenceMean)}'
            '${sd == null ? '' : ' ± ${_fmt(sd)}'} $unit — '
            '${item.sampleCount} عينة، ${item.distinctDays} يوم',
            style: TextStyle(
                fontSize: AppFontSize.micro, color: palette.textMuted),
          ),
          Text(
            item.deviationPct == null
                ? 'الفرق النسبي: غير قابل للحساب (المرجع صفر)'
                : 'الفرق النسبي: ${_signedPct(item.deviationPct!)}',
            style: TextStyle(
              fontSize: AppFontSize.micro,
              fontWeight: FontWeight.w600,
              color: palette.text,
            ),
          ),
          if (recent.length >= 2) ...[
            const SizedBox(height: 6),
            SensorSparkline(values: recent, height: 40),
            Text(
              'آخر ${recent.length} قراءة حية (كل الظروف)',
              style: TextStyle(
                  fontSize: AppFontSize.tick, color: palette.textMuted),
            ),
          ],
        ],
      ),
    );
  }
}

// ============================================================
// (د) الإجراءات
// ============================================================

class _ActionsCard extends StatelessWidget {
  const _ActionsCard({required this.controller});

  final BaselineController controller;

  Future<void> _submit(BuildContext context) async {
    final ok = await controller.submitNow();
    if (!context.mounted || !ok) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('أُرسلت بيانات الجمع إلى الخادم وبدأت نافذة جمع جديدة.'),
      ),
    );
  }

  Future<void> _confirmReset(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إعادة ضبط نافذة الجمع؟'),
        content: const Text(
          'ستُحذف القراءات المجمّعة محلياً في النافذة الحالية ولم تُرسل بعد، '
          'ويبدأ جمع جديد. لا يتأثر ما أُرسل سابقاً إلى الخادم. '
          'لا يمكن التراجع عن هذه العملية.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('إعادة الضبط'),
          ),
        ],
      ),
    );
    if (confirmed == true) await controller.resetCurrentWindow();
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final status = controller.localStatus;
    String? submitNote;
    if (!controller.submitConfigured) {
      submitNote = BaselineController.notConfiguredSubmitMessage;
    } else if (controller.acceptedSampleCount == 0) {
      submitNote = 'لا توجد قراءات سليمة مقبولة لإرسالها بعد.';
    } else if (status != BaselineLocalStatus.sufficientForSubmission) {
      submitNote = 'يمكن الإرسال الآن، لكن الجمع المحلي لم يبلغ حد الكفاية؛ '
          'قد يعدّ الخادم البيانات غير كافية.';
    }
    final canSubmit = controller.submitConfigured && controller.canSubmit;
    final canRefresh = controller.remoteConfigured &&
        controller.remoteState != BaselineRemoteState.loading;

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionHeader(
            icon: Icons.tune_rounded,
            title: 'الإجراءات',
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 44,
            child: ElevatedButton.icon(
              onPressed: canSubmit ? () => _submit(context) : null,
              icon: controller.submitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.cloud_upload_rounded, size: 19),
              label: Text(controller.submitting
                  ? 'جارٍ الإرسال...'
                  : 'إرسال بيانات الجمع إلى الخادم'),
            ),
          ),
          if (submitNote != null) ...[
            const SizedBox(height: 4),
            Text(
              submitNote,
              style: TextStyle(
                  fontSize: AppFontSize.micro, color: palette.textMuted),
            ),
          ],
          const SizedBox(height: 10),
          SizedBox(
            height: 44,
            child: OutlinedButton.icon(
              onPressed: canRefresh ? () => controller.refreshRemote() : null,
              icon: const Icon(Icons.cloud_sync_rounded, size: 19),
              label: const Text('تحديث نتيجة الخادم'),
            ),
          ),
          if (!controller.remoteConfigured) ...[
            const SizedBox(height: 4),
            Text(
              BaselineController.notConfiguredRemoteMessage,
              style: TextStyle(
                  fontSize: AppFontSize.micro, color: palette.textMuted),
            ),
          ],
          const SizedBox(height: 6),
          TextButton.icon(
            onPressed: controller.submitting ||
                    controller.acceptedSampleCount +
                            controller.excludedDuringFaultCount ==
                        0
                ? null
                : () => _confirmReset(context),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            icon: const Icon(Icons.restart_alt_rounded, size: 19),
            label: const Text('إعادة ضبط نافذة الجمع الحالية'),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// (هـ) ملاحظات
// ============================================================

class _NotesCard extends StatelessWidget {
  const _NotesCard();

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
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
                'ملاحظات مهمة',
                style: TextStyle(
                  fontSize: AppFontSize.caption,
                  fontWeight: FontWeight.w700,
                  color: palette.text,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const _Bullet(
            text: 'الانحراف عن خط الأساس ليس عطلاً مؤكداً؛ يلزم فحص فني '
                'للتأكيد.',
          ),
          const _Bullet(
            text: 'خط الأساس معلوماتي: يُنشئه الخادم ويحفظ نسخه السابقة، '
                'والتطبيق يجمع القراءات ويرسلها ويعرض النتائج فقط.',
          ),
          const _Bullet(
            text: 'لا تُقارن قراءات من ظروف تشغيل مختلفة (تشغيل بارد مقابل '
                'سير ثابت مثلاً).',
          ),
          const _Bullet(
            text: 'تُستبعد القيم غير المعقولة فيزيائياً، ولا تُعتمد قراءات '
                'وقت وجود أكواد أعطال مرجعاً سليماً دون تقييم.',
          ),
          const _Bullet(
            text: 'الإرسال يبدأ نافذة جمع جديدة ولا يستبدل خط الأساس تلقائياً، '
                'حتى لا يُطبَّع التدهور التدريجي.',
          ),
        ],
      ),
    );
  }
}

// ============================================================
// عناصر مساعدة
// ============================================================

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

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
      child: child,
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: AppFontSize.micro,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text, this.color});

  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final tint = color ?? palette.onPrimary;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(kRadiusSmall),
        border: Border.all(color: tint.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: tint),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: AppFontSize.caption,
                height: 1.5,
                color: color ?? palette.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OptionalPercentBar extends StatelessWidget {
  const _OptionalPercentBar({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final double? value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final v = value;
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                    fontSize: AppFontSize.micro, color: palette.textMuted),
              ),
            ),
            Text(
              v == null ? 'غير مُعلن' : '${(v.clamp(0, 1) * 100).round()}%',
              style: TextStyle(
                fontSize: AppFontSize.micro,
                fontWeight: FontWeight.w700,
                color: palette.text,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.xs),
        // «غير مُعلن» مسار فارغ بلا حركة (ليس 0%)؛ القيمة المعلنة تمتلئ بحركة.
        AnimatedProgressBar(
          value: v?.clamp(0.0, 1.0).toDouble(),
          color: color,
          trackColor: v == null
              ? palette.border.withValues(alpha: 0.35)
              : palette.border,
          semanticsLabel: v == null ? '$label: غير مُعلن' : label,
        ),
      ],
    );
  }
}

/// مؤشر انحراف القراءة الحالية عن المرجع: المرجع في المنتصف، والعلامة
/// عند الانحراف المُعلن (مقياس عرض ±50%، يُقص ما بعده مع سهم). الاتجاه
/// رقمي (سالب يساراً، موجب يميناً) في العربية والإنجليزية.
class _DeviationBar extends StatelessWidget {
  const _DeviationBar({required this.pct, required this.color});

  final double pct;
  final Color color;

  static const double _scale = 50;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final clipped = pct.abs() > _scale;
    final target = (pct.clamp(-_scale, _scale) / _scale + 1) / 2;
    Widget bar(double t) => LayoutBuilder(builder: (context, constraints) {
          final w = constraints.maxWidth;
          final x = (w * t).clamp(6.0, w - 6.0);
          final center = w / 2;
          return SizedBox(
            height: 18,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 7,
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: palette.border,
                      borderRadius: AppRadius.pillAll,
                    ),
                  ),
                ),
                Positioned(
                  left: x < center ? x : center,
                  width: (x - center).abs(),
                  top: 7,
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.6),
                      borderRadius: AppRadius.pillAll,
                    ),
                  ),
                ),
                Positioned(
                  left: center - 1,
                  top: 2,
                  child: Container(width: 2, height: 14, color: palette.text),
                ),
                Positioned(
                  left: x - 6,
                  top: 3,
                  child: Icon(
                    clipped
                        ? (pct > 0
                            ? Icons.arrow_right_rounded
                            : Icons.arrow_left_rounded)
                        : Icons.circle,
                    size: clipped ? 14 : 12,
                    color: color,
                  ),
                ),
              ],
            ),
          );
        });
    return Semantics(
      label:
          'الانحراف عن المرجع ${pct > 0 ? '+' : ''}${pct.toStringAsFixed(1)}%',
      excludeSemantics: true,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Column(
          children: [
            AppMotion.reduced(context)
                ? bar(target)
                : TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0.5, end: target),
                    duration: AppMotion.progress,
                    curve: AppMotion.standard,
                    builder: (context, t, _) => bar(t),
                  ),
            Row(
              children: [
                Text('−50%',
                    style: TextStyle(
                        fontSize: AppFontSize.tick, color: palette.textMuted)),
                const Spacer(),
                Text('المرجع',
                    style: TextStyle(
                        fontSize: AppFontSize.tick, color: palette.textMuted)),
                const Spacer(),
                Text('+50%',
                    style: TextStyle(
                        fontSize: AppFontSize.tick, color: palette.textMuted)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MetaLine extends StatelessWidget {
  const _MetaLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        children: [
          Icon(icon, size: 14, color: palette.textMuted),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                  fontSize: AppFontSize.micro, color: palette.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}

class _SubTitle extends StatelessWidget {
  const _SubTitle({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: AppFontSize.bodySmall,
        fontWeight: FontWeight.w700,
        color: Palette.of(context).text,
      ),
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        '• $text',
        style: TextStyle(
          fontSize: AppFontSize.micro,
          height: 1.45,
          color: Palette.of(context).textMuted,
        ),
      ),
    );
  }
}

Color _remoteStatusColor(BaselineComparison remote, Palette palette) {
  switch (remote.status) {
    case BaselineComparison.statusEstablished:
      return AppColors.success;
    case BaselineComparison.statusEstablishing:
      return AppColors.warning;
    case BaselineComparison.statusInsufficientData:
      return palette.textMuted;
    default:
      return palette.onPrimary;
  }
}

Color _severityColor(String? severity, Palette palette) {
  switch (severity) {
    case 'critical':
      return AppColors.error;
    case 'high':
    case 'medium':
      return AppColors.warning;
    case 'low':
    case 'info':
      return AppColors.oliveLight;
    default:
      return palette.textMuted;
  }
}

String _fmt(double value) {
  if (value == value.roundToDouble() && value.abs() < 1e9) {
    return value.round().toString();
  }
  final abs = value.abs();
  if (abs >= 100) return value.toStringAsFixed(0);
  if (abs >= 10) return value.toStringAsFixed(1);
  return value.toStringAsFixed(2);
}

String _valueOrDash(double? value, String unit) =>
    value == null ? '—' : '${_fmt(value)}${unit.isEmpty ? '' : ' $unit'}';

String _signedPct(double value) {
  final rounded =
      value.abs() >= 10 ? value.toStringAsFixed(0) : value.toStringAsFixed(1);
  return value > 0 ? '+$rounded%' : '$rounded%';
}
