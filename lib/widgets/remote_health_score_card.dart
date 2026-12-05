import 'dart:async';

import 'package:flutter/material.dart';

import '../controllers/app_controller.dart';
import '../controllers/app_scope.dart';
import '../models/backend_analysis.dart';
import '../models/vehicle_health.dart';
import '../screens/diagnostic_common.dart';
import '../theme/app_colors.dart';
import 'app_motion.dart';
import 'common.dart';
import 'health_chart.dart';

/// بطاقة «درجة الخادم»: درجة صحة المركبة كما حسبها الخادم، منفصلة بوضوح
/// عن «التقدير المحلي» الذي يحسبه التطبيق.
///
/// لا تُعرض أي درجة ما لم يُرسلها الخادم مع بيانات كافية؛ غياب الواجهة على
/// الخادم حالة محايدة وليست خطأ.
class RemoteHealthScoreCard extends StatelessWidget {
  const RemoteHealthScoreCard({super.key});

  static const String disclaimer = 'مؤشر معلوماتي وليس شهادة سلامة';

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    final palette = Palette.of(context);
    final hasVehicle = controller.hasRegisteredVehicle;
    final loading = controller.remoteHealthScoreLoading;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: palette.onPrimary.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Icon(Icons.cloud_outlined,
                      color: palette.onPrimary, size: 21),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'درجة الخادم',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: AppFontSize.body,
                          color: palette.text,
                        ),
                      ),
                      Text(
                        'محسوبة على الخادم — منفصلة عن التقدير المحلي',
                        style: TextStyle(
                            fontSize: AppFontSize.caption,
                            color: palette.textMuted),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'تحديث درجة الخادم',
                  onPressed: !hasVehicle || loading
                      ? null
                      : () => unawaited(controller.refreshRemoteHealthScore()),
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (loading) ...[
              const LinearProgressIndicator(minHeight: 2),
              const SizedBox(height: 10),
            ],
            ..._content(context, controller),
            const SizedBox(height: 12),
            _LocalEstimate(assessment: controller.healthAssessment),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.info_outline_rounded,
                    size: 14, color: palette.textMuted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    disclaimer,
                    style: TextStyle(
                      fontSize: AppFontSize.micro,
                      fontWeight: FontWeight.w600,
                      color: palette.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _content(BuildContext context, AppController controller) {
    final palette = Palette.of(context);
    if (!controller.hasRegisteredVehicle) {
      return [
        Text(
          'اختر مركبة مسجّلة لعرض درجة الخادم.',
          style: TextStyle(
              fontSize: AppFontSize.caption, color: palette.textMuted),
        ),
      ];
    }
    if (controller.remoteHealthScoreUnavailable) {
      return const [
        DiagNotice(
          icon: Icons.cloud_off_rounded,
          title: 'غير متاحة على الخادم بعد',
          message: 'خدمة درجة صحة المركبة لم تُنشر على الخادم حتى الآن. '
              'التقدير المحلي أدناه يبقى متاحاً.',
        ),
      ];
    }
    final error = controller.remoteHealthScoreError;
    final score = controller.remoteHealthScore;
    final widgets = <Widget>[];
    if (error != null) {
      widgets.addAll([
        ErrorBanner(message: error),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton.icon(
            onPressed: controller.remoteHealthScoreLoading
                ? null
                : () => unawaited(controller.refreshRemoteHealthScore()),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('إعادة المحاولة'),
          ),
        ),
      ]);
    }
    if (score == null) {
      if (error == null && !controller.remoteHealthScoreLoading) {
        widgets.add(Text(
          'لم يُرسل الخادم درجة لهذه المركبة بعد.',
          style: TextStyle(
              fontSize: AppFontSize.caption, color: palette.textMuted),
        ));
      }
      return widgets;
    }
    widgets.add(_ScoreBody(
      score: score,
      history: controller.remoteHealthScoreHistory,
    ));
    return widgets;
  }
}

Color _statusColor(HealthStatus? status, Palette palette) {
  switch (status) {
    case HealthStatus.good:
      return palette.isDark ? AppColors.oliveLight : AppColors.success;
    case HealthStatus.attention:
      return AppColors.warning;
    case HealthStatus.warning:
      return Color.lerp(AppColors.warning, AppColors.error, 0.5)!;
    case HealthStatus.critical:
      return AppColors.error;
    case HealthStatus.insufficientData:
    case null:
      return palette.textMuted;
  }
}

String _pct(double? unit) =>
    unit == null ? 'غير محددة' : '${(unit * 100).round()}%';

class _ScoreBody extends StatelessWidget {
  const _ScoreBody({required this.score, required this.history});

  final RemoteHealthScore score;
  final List<HealthScorePoint> history;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final color = _statusColor(score.healthStatus, palette);
    final points = [...history]..sort((a, b) => a.at.compareTo(b.at));
    final statusLabel = score.healthStatus?.label ?? score.status;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (score.hasScore)
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // يعدّ من القيمة السابقة إلى درجة الخادم الفعلية ويستقر عليها.
              AnimatedNumber(
                value: score.overallScore!.round(),
                format: (v) => v.round().toString(),
                duration: const Duration(milliseconds: 900),
                semanticsLabel: 'درجة الخادم من 100',
                style: TextStyle(
                  fontSize: AppFontSize.hero,
                  fontWeight: FontWeight.w800,
                  color: color,
                  height: 1,
                ),
              ),
              const SizedBox(width: 4),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '/ 100',
                  style: TextStyle(
                      fontSize: AppFontSize.caption, color: palette.textMuted),
                ),
              ),
              const SizedBox(width: 10),
              if (statusLabel != null)
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: DiagTag(label: statusLabel, color: color),
                  ),
                ),
            ],
          )
        else
          const DiagNotice(
            icon: Icons.data_usage_rounded,
            title: 'بيانات غير كافية',
            message: 'لم يحسب الخادم درجة لهذه المركبة لعدم كفاية البيانات — '
                'لا يُعرض رقم تقديري.',
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            DiagTag(
              label: 'الثقة: ${_pct(score.confidence)}',
              color: palette.onPrimary,
            ),
            DiagTag(
              label: 'التغطية: ${_pct(score.coverage)}',
              color: palette.onPrimary,
            ),
            if (score.generatedAt != null)
              DiagTag(
                label: formatRecordTime(score.generatedAt!.toLocal()),
                color: palette.textMuted,
                icon: Icons.schedule_rounded,
              ),
          ],
        ),
        if (score.systems.isNotEmpty) ...[
          const SizedBox(height: 12),
          _subTitle(context, 'درجات الأنظمة'),
          for (final system in score.systems) _SystemRow(system: system),
        ],
        if (score.factors.isNotEmpty) ...[
          const SizedBox(height: 10),
          _subTitle(context, 'العوامل المؤثرة'),
          for (final factor in score.factors) _FactorRow(factor: factor),
        ],
        if (score.recommendations.isNotEmpty) ...[
          const SizedBox(height: 10),
          _subTitle(context, 'توصيات الخادم'),
          for (final item in score.recommendations) _bullet(context, item),
        ],
        if (score.limitations.isNotEmpty) ...[
          const SizedBox(height: 10),
          _subTitle(context, 'القيود'),
          for (final item in score.limitations) _bullet(context, item),
        ],
        const SizedBox(height: 12),
        _subTitle(context, 'سجل درجة الخادم'),
        if (points.length >= 2)
          SensorSparkline(
            values: [for (final point in points) point.score],
            color: palette.onPrimary,
          )
        else
          Text(
            'يلزم نقطتان على الأقل في سجل الخادم لرسم الاتجاه.',
            style: TextStyle(
                fontSize: AppFontSize.micro, color: palette.textMuted),
          ),
      ],
    );
  }
}

Widget _subTitle(BuildContext context, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: AppFontSize.caption,
          color: Palette.of(context).text,
        ),
      ),
    );

Widget _bullet(BuildContext context, String text) {
  final palette = Palette.of(context);
  return Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Icon(Icons.circle, size: 5, color: palette.textMuted),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
                fontSize: AppFontSize.caption,
                color: palette.text,
                height: 1.5),
          ),
        ),
      ],
    ),
  );
}

class _SystemRow extends StatelessWidget {
  const _SystemRow({required this.system});

  final RemoteSystemScore system;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final unsupported = system.supported == false;
    final value = unsupported
        ? 'غير مدعوم/لم يُفحص'
        : system.score != null
            ? '${system.score!.round()}'
            : (system.healthStatus?.label ?? 'لا درجة');
    final color = unsupported
        ? palette.textMuted
        : _statusColor(system.healthStatus, palette);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              system.label,
              style:
                  TextStyle(fontSize: AppFontSize.caption, color: palette.text),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(child: DiagTag(label: value, color: color)),
          if (system.confidence != null) ...[
            const SizedBox(width: 6),
            Text(
              'ثقة ${_pct(system.confidence)}',
              style: TextStyle(
                  fontSize: AppFontSize.micro, color: palette.textMuted),
            ),
          ],
        ],
      ),
    );
  }
}

class _FactorRow extends StatelessWidget {
  const _FactorRow({required this.factor});

  final HealthScoreFactor factor;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final impact = factor.impact;
    final Color color;
    final IconData icon;
    final String impactText;
    if (impact == null) {
      color = palette.textMuted;
      icon = Icons.remove_rounded;
      impactText = 'أثر غير محدد';
    } else if (impact < 0) {
      color = AppColors.error;
      icon = Icons.trending_down_rounded;
      impactText = '−${formatDiagNumber(impact.abs(), decimals: 1)}';
    } else if (impact > 0) {
      color = palette.isDark ? AppColors.oliveLight : AppColors.success;
      icon = Icons.trending_up_rounded;
      impactText = '+${formatDiagNumber(impact, decimals: 1)}';
    } else {
      color = palette.textMuted;
      icon = Icons.trending_flat_rounded;
      impactText = '0';
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              [
                factor.factor,
                if (factor.description != null &&
                    factor.description != factor.factor)
                  factor.description!,
              ].join(' — '),
              style: TextStyle(
                  fontSize: AppFontSize.caption,
                  color: palette.text,
                  height: 1.45),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            impactText,
            textDirection: TextDirection.ltr,
            style: TextStyle(
              fontSize: AppFontSize.caption,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _LocalEstimate extends StatelessWidget {
  const _LocalEstimate({required this.assessment});

  final VehicleHealthAssessment? assessment;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final a = assessment;
    final value = a?.overallScore == null
        ? 'غير متاح'
        : '${a!.overallScore!.round()} / 100';
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(kRadiusSmall),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          Icon(Icons.phone_android_rounded, size: 18, color: palette.textMuted),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'تقدير محلي',
                  style: TextStyle(
                    fontSize: AppFontSize.caption,
                    fontWeight: FontWeight.w700,
                    color: palette.textMuted,
                  ),
                ),
                Text(
                  a == null
                      ? 'لا يوجد تقييم محلي بعد'
                      : 'ثقة ${_pct(a.overallConfidence)} • تغطية '
                          '${_pct(a.dataCoverage)} — يحسبه التطبيق',
                  style: TextStyle(
                      fontSize: AppFontSize.micro, color: palette.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: AppFontSize.body,
              fontWeight: FontWeight.w800,
              color: palette.text,
            ),
          ),
        ],
      ),
    );
  }
}
