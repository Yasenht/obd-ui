import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../controllers/app_controller.dart';
import '../controllers/app_scope.dart';
import '../models/odometer.dart';
import '../models/odometer_ledger.dart';
import '../theme/app_colors.dart';
import 'app_motion.dart';
import 'common.dart';

// ============================================================
// OdometerSyncStatusIndicator + OdometerUpdateHistory
// ============================================================
//
// عرض فقط: الحالة من صندوق الإرسال الموجود، والسجل من
// OdometerSynchronizationService. لا قيمة عداد مستقلة هنا.

class _Strings {
  const _Strings._(this.en);
  final bool en;

  static _Strings of(BuildContext context) =>
      _Strings._(Localizations.maybeLocaleOf(context)?.languageCode == 'en');

  String _t(String ar, String english) => en ? english : ar;

  String get historyTitle =>
      _t('سجل تحديثات العداد', 'Odometer update history');
  String get emptyTitle => _t('لا تحديثات بعد', 'No updates yet');
  String get emptyBody => _t('تظهر هنا كل قراءة للعداد وكل رحلة أُضيفت إليه.',
      'Every odometer reading and added trip appears here.');
  String get close => _t('إغلاق', 'Close');
  String get km => _t('كم', 'km');
  String get keep => _t('الإبقاء على القراءة الحالية', 'Keep the current one');
  String get before => _t('قبل', 'Before');

  /// تحذير الخادم: معلومة لا خطأ (القراءة قُبلت).
  String warning(String code) => code == kOdometerDecreasedWarning
      ? _t('هذه القراءة أقل من العداد المسجّل للمركبة.',
          "This reading is lower than the vehicle's recorded odometer.")
      : code;

  String state(OdometerSyncState state) => switch (state) {
        OdometerSyncState.none => '',
        OdometerSyncState.synced => _t('متزامن مع الخادم', 'Synced'),
        OdometerSyncState.pending =>
          _t('محفوظ بانتظار المزامنة', 'Saved, waiting to sync'),
        OdometerSyncState.failed => _t('تعذّرت المزامنة', 'Sync failed'),
        OdometerSyncState.conflict =>
          _t('قراءة متعارضة', 'Conflicting reading'),
      };

  String cause(OdometerUpdateRecord record) => switch (record.cause) {
        OdometerUpdateCause.initial => _t('أول قراءة', 'First reading'),
        OdometerUpdateCause.manual => _t('تحديث يدوي', 'Manual update'),
        OdometerUpdateCause.ecu =>
          _t('قراءة من السيارة', 'Read from the vehicle'),
        OdometerUpdateCause.trip => _t('رحلة مسجّلة', 'Recorded trip'),
        OdometerUpdateCause.tripEdited =>
          _t('تعديل مسافة رحلة', 'Trip distance changed'),
        OdometerUpdateCause.tripRemoved => _t('حذف رحلة', 'Trip deleted'),
        OdometerUpdateCause.backendSync =>
          _t('مزامنة من الخادم', 'Synced from the server'),
        OdometerUpdateCause.conflict =>
          _t('قراءة لم تُطبَّق', 'Reading not applied'),
      };

  String conflict(OdometerConflict c) => en
      ? 'A reading of ${_number(c.reading.km)} km '
          '(${c.fromBackend ? 'from another device' : 'from the vehicle'}) '
          'contradicts ${_number(c.trusted.km)} km. It was not applied. '
          'Update the odometer manually if it is the correct one.'
      : 'قراءة ${_number(c.reading.km)} كم '
          '(${c.fromBackend ? 'من جهاز آخر' : 'من السيارة'}) تخالف '
          '${_number(c.trusted.km)} كم، فلم تُطبَّق. إن كانت هي الصحيحة '
          'فحدّث العداد يدوياً.';
}

/// رقم بمنزلة عشرية عند الحاجة، معزول الاتجاه داخل النص العربي.
String _number(double km) =>
    '\u2066${NumberFormat('#,##0.#', 'en_US').format(km)}\u2069';

String _signed(double km) =>
    '\u2066${km < 0 ? '−' : '+'}${NumberFormat('#,##0.#', 'en_US').format(km.abs())}\u2069';

(IconData, Color) _stateStyle(OdometerSyncState state, Palette palette) =>
    switch (state) {
      OdometerSyncState.none => (Icons.remove_rounded, palette.textMuted),
      OdometerSyncState.synced => (
          Icons.cloud_done_outlined,
          palette.textMuted
        ),
      OdometerSyncState.pending => (
          Icons.cloud_upload_outlined,
          palette.warning
        ),
      OdometerSyncState.failed => (Icons.cloud_off_rounded, palette.error),
      OdometerSyncState.conflict => (
          Icons.sync_problem_rounded,
          palette.warning
        ),
    };

/// OdometerSyncStatusIndicator — حالة مزامنة عداد المركبة.
///
/// [compact]: أيقونة فقط، ولا تظهر إلا حين يوجد ما يستحق الانتباه (انتظار،
/// فشل، تعارض). لا تظهر خارج شجرة التطبيق (بلا AppScope).
class OdometerSyncStatusIndicator extends StatelessWidget {
  const OdometerSyncStatusIndicator({
    super.key,
    required this.vehicleId,
    this.compact = false,
  });

  final String? vehicleId;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.maybeOf(context);
    if (app == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: Listenable.merge([app.odometerSync, app.outbox]),
      builder: (context, _) {
        final state = app.odometerSyncState(vehicleId);
        if (state == OdometerSyncState.none ||
            (compact && state == OdometerSyncState.synced)) {
          return const SizedBox.shrink();
        }
        final (icon, color) = _stateStyle(state, Palette.of(context));
        final label = _Strings.of(context).state(state);
        if (compact) {
          return Tooltip(
            message: label,
            child: Icon(icon,
                size: AppSizes.iconXs, color: color, semanticLabel: label),
          );
        }
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: AppSizes.iconSm, color: color),
            const SizedBox(width: AppSpace.xs + 2),
            Flexible(
              child: Text(
                label,
                style: TextStyle(fontSize: AppFontSize.caption, color: color),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// يفتح سجل تحديثات عداد المركبة في ورقة سفلية.
Future<void> showOdometerUpdateHistory(
        BuildContext context, String vehicleId) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      builder: (context) => ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .8),
        child: OdometerUpdateHistory(vehicleId: vehicleId),
      ),
    );

/// OdometerUpdateHistory — كيف ومتى تغيّر العداد، الأحدث أولاً.
class OdometerUpdateHistory extends StatelessWidget {
  const OdometerUpdateHistory({super.key, required this.vehicleId});

  final String vehicleId;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = _Strings.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([app.odometerSync, app.outbox]),
      builder: (context, _) {
        final records = app.odometerSync.historyFor(vehicleId);
        final conflict = app.odometerSync.conflictFor(vehicleId);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                  AppSpace.lg, 0, AppSpace.sm, AppSpace.sm),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(s.historyTitle,
                          style: Theme.of(context).textTheme.titleLarge),
                    ),
                  ),
                  IconButton(
                    tooltip: s.close,
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            if (conflict != null)
              _ConflictNotice(
                text: s.conflict(conflict),
                action: s.keep,
                onKeep: () => app.odometerSync.keepCurrent(vehicleId),
              ),
            Flexible(
              child: records.isEmpty
                  ? SingleChildScrollView(
                      padding: const EdgeInsets.all(AppSpace.lg),
                      child: EmptyState(
                        compact: true,
                        icon: Icons.speed_rounded,
                        title: s.emptyTitle,
                        message: s.emptyBody,
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(
                          AppSpace.lg, 0, AppSpace.lg, AppSpace.lg),
                      itemCount: records.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) => _HistoryRow(
                        record: records[index],
                        state: app.odometerRecordSyncState(records[index]),
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _ConflictNotice extends StatelessWidget {
  const _ConflictNotice(
      {required this.text, required this.action, required this.onKeep});

  final String text;
  final String action;
  final VoidCallback onKeep;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Container(
      margin:
          const EdgeInsets.fromLTRB(AppSpace.lg, 0, AppSpace.lg, AppSpace.sm),
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: palette.tint(palette.warning),
        borderRadius: AppRadius.mdAll,
        border: Border.all(color: palette.warning.withValues(alpha: .35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text,
              style: TextStyle(
                  fontSize: AppFontSize.bodySmall,
                  height: AppTypeScale.arabicHeight,
                  color: palette.text)),
          TextButton(
            key: const ValueKey('odometer-conflict-keep'),
            onPressed: onKeep,
            child: Text(action),
          ),
        ],
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.record, required this.state});

  final OdometerUpdateRecord record;
  final OdometerSyncState state;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final s = _Strings.of(context);
    final conflict = record.cause == OdometerUpdateCause.conflict;
    final difference = record.differenceKm;
    final muted = TextStyle(
        fontSize: AppFontSize.caption,
        height: AppTypeScale.arabicHeight,
        color: palette.textMuted);
    final (stateIcon, stateColor) = _stateStyle(state, palette);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            switch (record.cause) {
              OdometerUpdateCause.initial => Icons.flag_outlined,
              OdometerUpdateCause.manual => Icons.edit_note_rounded,
              OdometerUpdateCause.ecu => Icons.memory_rounded,
              OdometerUpdateCause.trip ||
              OdometerUpdateCause.tripEdited =>
                Icons.route_rounded,
              OdometerUpdateCause.tripRemoved => Icons.delete_outline_rounded,
              OdometerUpdateCause.backendSync => Icons.cloud_download_outlined,
              OdometerUpdateCause.conflict => Icons.sync_problem_rounded,
            },
            size: AppSizes.iconMd,
            color: conflict ? palette.warning : palette.textMuted,
          ),
          const SizedBox(width: AppSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.cause(record),
                    style: TextStyle(
                        fontSize: AppFontSize.body,
                        fontWeight: FontWeight.w700,
                        color: palette.text)),
                Text(formatRecordTime(record.at.toLocal()), style: muted),
                if (record.previousKm != null)
                  Text('${s.before}: ${_number(record.previousKm!)} ${s.km}',
                      style: muted),
                if (record.reason.isNotEmpty) Text(record.reason, style: muted),
                if (record.warning case final String warning)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpace.xxs),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.info_outline_rounded,
                            size: AppSizes.iconXs, color: palette.textMuted),
                        const SizedBox(width: AppSpace.xs),
                        Flexible(child: Text(s.warning(warning), style: muted)),
                      ],
                    ),
                  ),
                if (state != OdometerSyncState.none)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpace.xxs),
                    child: Row(
                      children: [
                        Icon(stateIcon,
                            size: AppSizes.iconXs, color: stateColor),
                        const SizedBox(width: AppSpace.xs),
                        Flexible(child: Text(s.state(state), style: muted)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.sm),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${record.source == OdometerSource.estimated ? '≈ ' : ''}'
                '${_number(record.km)} ${s.km}',
                style: TextStyle(
                  fontSize: AppFontSize.body,
                  fontWeight: FontWeight.w700,
                  color: conflict ? palette.textMuted : palette.text,
                  decoration: conflict ? TextDecoration.lineThrough : null,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (difference != null && !conflict)
                Text('${_signed(difference)} ${s.km}', style: muted),
            ],
          ),
        ],
      ),
    );
  }
}
