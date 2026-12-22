import 'package:flutter/material.dart';

import '../services/drive_verdict.dart';
import '../services/dtc_classifier.dart';
import '../theme/app_colors.dart';
import 'common.dart';

/// بطاقة «هل أقود السيارة؟» في أعلى نتيجة الفحص: جواب واحد، وسببه، وما يجب
/// فعله، ووقت الفحص الذي بُني عليه.
class DriveVerdictCard extends StatelessWidget {
  const DriveVerdictCard({
    super.key,
    required this.verdict,
    required this.scannedAt,
    required this.now,
    required this.onShowFault,
    required this.onRescan,
  });

  final DriveVerdict verdict;
  final DateTime scannedAt;
  final DateTime now;

  /// فتح تفاصيل أخطر عطل.
  final void Function(String code, String ecuId) onShowFault;

  /// null حين لا يمكن بدء فحص الآن (سببه ظاهر في بطاقة بدء الفحص).
  final VoidCallback? onRescan;

  static String _degrees(double value) => '${value.round()}°';

  String get _title => switch (verdict.answer) {
        DriveAnswer.stop => 'توقف، ولا تكمل القيادة',
        DriveAnswer.caution => 'قُد بحذر، وافحصها قريباً',
        DriveAnswer.nothingFound => 'لم يجد الفحص ما يمنع القيادة',
        DriveAnswer.unknown => 'لا يمكن الحكم من هذا الفحص',
      };

  IconData get _icon => switch (verdict.answer) {
        DriveAnswer.stop => Icons.front_hand_rounded,
        DriveAnswer.caution => Icons.warning_amber_rounded,
        DriveAnswer.nothingFound => Icons.check_circle_outline_rounded,
        DriveAnswer.unknown => Icons.help_outline_rounded,
      };

  static String _faultName(LocalDtcAssessment fault) {
    final description = fault.description ?? '';
    return description.isEmpty ? 'عطل في ${fault.systemLabel}' : description;
  }

  static String _others(int count) => switch (count) {
        1 => 'وعطل آخر أقل خطورة أو مثله.',
        2 => 'وعطلان آخران أقل خطورة أو مثله.',
        <= 10 => 'و$count أعطال أخرى أقل خطورة أو مثله.',
        _ => 'و$count عطلاً آخر أقل خطورة أو مثله.',
      };

  /// العطل سبب الجواب، لا مجرد عطل بسيط بجانب حرارة مرتفعة.
  bool get _faultIsReason {
    final fault = verdict.mainFault;
    if (fault == null) return false;
    return switch (verdict.answer) {
      DriveAnswer.stop => fault.isCritical,
      DriveAnswer.caution => fault.severity.index <= 2,
      DriveAnswer.nothingFound => true,
      DriveAnswer.unknown => false,
    };
  }

  List<String> get _lines {
    final fault = verdict.mainFault;
    final value = verdict.temperatureValue;
    final heat = value == null
        ? null
        : verdict.temperature == DriveTemperature.oil
            ? 'حرارة زيت المحرك ${_degrees(value)}، وهي أعلى من الحد.'
            : 'حرارة المحرك ${_degrees(value)}، وهي أعلى من الحد.';
    switch (verdict.answer) {
      case DriveAnswer.stop:
        return [
          if (heat != null) ...[
            heat,
            'أوقف السيارة في مكان آمن وأطفئ المحرك. لا تفتح غطاء المبرّد '
                'والمحرك ساخن.',
          ],
          if (_faultIsReason) fault!.recommendation,
        ];
      case DriveAnswer.caution:
        return [
          if (heat != null) ...[
            heat,
            'خفّف السرعة وراقب المؤشر. إن استمرت الحرارة في الارتفاع، فتوقف.',
          ],
          if (_faultIsReason)
            isMisfireDtc(fault!.code)
                ? 'تجنب التسارع الحاد. إن كان ضوء المحرك يومض، فتوقف.'
                : fault.recommendation,
        ];
      case DriveAnswer.nothingFound:
        final coolant = verdict.coolant;
        return [
          if (fault == null)
            'لا أعطال مسجلة في المحرك.'
          else
            'عطل بسيط، افحصه في الصيانة القادمة.',
          coolant == null
              ? 'لم تُقرأ حرارة المحرك.'
              : 'حرارة المحرك ${_degrees(coolant)} ضمن الحد.',
        ];
      case DriveAnswer.unknown:
        return [
          switch (verdict.unknownReason) {
            DriveUnknownReason.cancelled =>
              'أُلغي الفحص قبل قراءة كل الأعطال، فغيابها هنا لا يعني سلامة '
                  'السيارة.',
            DriveUnknownReason.lampWithoutCode =>
              'السيارة تبلغ عن عطل، لكن الفحص لم يقرأ رمزه.',
            DriveUnknownReason.codesChanged =>
              'تغيّرت الأعطال بعد هذا الفحص. أعد الفحص لتعرف الحالة الآن.',
            DriveUnknownReason.expired =>
              'مر على الفحص أكثر من يوم. أعد الفحص لتعرف الحالة الآن.',
            _ => 'لم تُقرأ كل الأعطال من السيارة، فغيابها هنا لا يعني '
                'سلامتها.',
          },
          'إن ظهر ضوء أحمر في لوحة العدادات، فتوقف.',
        ];
    }
  }

  String get _scanTime {
    final scan = scannedAt.toLocal();
    final today = now.toLocal();
    final sameDay = scan.year == today.year &&
        scan.month == today.month &&
        scan.day == today.day;
    return sameDay
        ? 'حسب فحص اليوم ${kTimeFormatter.format(scan)}'
        : 'حسب فحص ${formatRecordTime(scan)}';
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final (Color fill, Color ink) = switch (verdict.answer) {
      DriveAnswer.stop => (palette.error, palette.onError),
      DriveAnswer.caution => (palette.tint(palette.warning), palette.text),
      DriveAnswer.nothingFound => (palette.tint(palette.success), palette.text),
      DriveAnswer.unknown => (palette.surface, palette.text),
    };
    final iconColor = switch (verdict.answer) {
      DriveAnswer.stop => palette.onError,
      DriveAnswer.caution => palette.warning,
      DriveAnswer.nothingFound => palette.success,
      DriveAnswer.unknown => palette.textMuted,
    };
    final fault = _faultIsReason ? verdict.mainFault : null;
    final others = verdict.faults.length - 1;
    final body =
        TextStyle(fontSize: AppFontSize.body, color: palette.text, height: 1.5);
    final muted = TextStyle(
        fontSize: AppFontSize.caption, color: palette.textMuted, height: 1.5);

    return Card(
      key: const ValueKey('drive-verdict'),
      margin: const EdgeInsets.only(bottom: AppSpace.md),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(
            color: fill,
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: MergeSemantics(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ExcludeSemantics(
                        child: Icon(_icon, color: iconColor, size: 28)),
                    const SizedBox(width: AppSpace.md),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'هل أقود السيارة؟',
                              style: TextStyle(
                                  fontSize: AppFontSize.caption, color: ink),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _title,
                              style: TextStyle(
                                fontSize: AppFontSize.titleLarge,
                                fontWeight: FontWeight.w800,
                                height: 1.35,
                                color: ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (fault != null) ...[
                  Text(
                    // عزل الرمز اللاتيني حتى لا ينقلب داخل السطر العربي.
                    '${_faultName(fault)} \u2066${fault.code}\u2069',
                    style: body.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: AppSpace.sm),
                ],
                for (final line in _lines) ...[
                  Text(line, style: body),
                  const SizedBox(height: AppSpace.sm),
                ],
                if (fault != null && others > 0) ...[
                  Text(_others(others),
                      style: body.copyWith(color: palette.textMuted)),
                  const SizedBox(height: AppSpace.sm),
                ],
                if (verdict.answer == DriveAnswer.unknown)
                  _button(OutlinedButton(
                    key: const ValueKey('drive-verdict-rescan'),
                    onPressed: onRescan,
                    child: const Text('إعادة الفحص'),
                  ))
                else if (fault != null)
                  _button(ElevatedButton(
                    key: const ValueKey('drive-verdict-fault'),
                    onPressed: () => onShowFault(fault.code, verdict.ecuId),
                    child: const Text('عرض تفاصيل العطل'),
                  )),
                Divider(height: AppSpace.xl, color: palette.border),
                Text(_scanTime, style: muted),
                if (verdict.answer == DriveAnswer.caution ||
                    verdict.answer == DriveAnswer.nothingFound)
                  Text('لم يُفحص: ${verdict.notChecked.join('، ')}',
                      style: muted),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static Widget _button(Widget child) => Padding(
        padding: const EdgeInsets.only(top: AppSpace.xs, bottom: AppSpace.xs),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
          child: child,
        ),
      );
}
