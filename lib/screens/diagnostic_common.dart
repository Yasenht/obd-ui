import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../widgets/common.dart';

/// عناصر واجهة مشتركة بين شاشات الفحص الشامل وأنظمة المركبة وإدارة الجهاز.
///
/// كلها عرض فقط: لا تحمل حالة ولا تختلق بيانات — القيم تأتي من المستدعي.

// ============================================================
// بطاقة قسم بترويسة أيقونة (نفس شكل بطاقات شاشة الأعطال)
// ============================================================

class DiagCard extends StatelessWidget {
  const DiagCard({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
    this.subtitle,
    this.iconColor,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final Color? iconColor;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final accent = iconColor ?? palette.onPrimary;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(icon, color: accent, size: 21),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                          color: palette.text,
                        ),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          subtitle!,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: palette.textMuted,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) ...[const SizedBox(width: 6), trailing!],
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

// ============================================================
// سطر «التسمية: القيمة»
// ============================================================

class DiagInfoRow extends StatelessWidget {
  const DiagInfoRow({
    super.key,
    required this.label,
    required this.value,
    this.ltr = false,
    this.valueColor,
    this.note,
    this.labelWidth = 120,
  });

  final String label;
  final String value;

  /// قيم تقنية (VIN، معرّفات، أوامر) تُعرض LTR بخط أحادي العرض.
  final bool ltr;
  final Color? valueColor;
  final String? note;
  final double labelWidth;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: labelWidth,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: palette.textMuted,
                fontWeight: FontWeight.w600,
                height: 1.45,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    value,
                    textDirection: ltr ? TextDirection.ltr : null,
                    style: TextStyle(
                      fontSize: ltr ? 11.5 : 12,
                      fontFamily: ltr ? 'monospace' : null,
                      fontWeight: FontWeight.w600,
                      color: valueColor ?? palette.text,
                      height: 1.45,
                    ),
                  ),
                ),
                if (note != null && note!.isNotEmpty)
                  Text(
                    note!,
                    style: TextStyle(
                      fontSize: 10,
                      color: palette.textMuted,
                      height: 1.4,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// شريحة حالة صغيرة
// ============================================================

class DiagTag extends StatelessWidget {
  const DiagTag({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// لافتة معلومات/تحذير (غير قابلة للإغلاق)
// ============================================================

class DiagNotice extends StatelessWidget {
  const DiagNotice({
    super.key,
    required this.message,
    this.title,
    this.color,
    this.icon = Icons.info_outline_rounded,
  });

  final String? title;
  final String message;
  final Color? color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final accent = color ?? palette.onPrimary;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(kRadiusSmall),
        border: Border.all(color: accent.withValues(alpha: 0.28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null && title!.isNotEmpty) ...[
                  Text(
                    title!,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                      color: accent,
                    ),
                  ),
                  const SizedBox(height: 3),
                ],
                Text(
                  message,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: palette.text,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// لافتة حدود فيرموير BLE v1 (القديم): فحص محدود.
class LegacyFirmwareNotice extends StatelessWidget {
  const LegacyFirmwareNotice({super.key});

  @override
  Widget build(BuildContext context) {
    return const DiagNotice(
      title: 'فيرموير قديم (بروتوكول BLE v1) — فحص محدود',
      icon: Icons.memory_rounded,
      color: AppColors.warning,
      message: 'هذا الفيرموير يتيح قراءة أكواد الأعطال المخزّنة من ذاكرة '
          'الجهاز فقط: لا أكواد معلّقة (Mode 07) ولا دائمة (Mode 0A)، ولا '
          'إطار تجميد حقيقي (Mode 02)، ولا اكتشاف وحدات التحكم (ECU) ولا '
          'تمرير أوامر OBD/UDS. لذلك لا يمكن تأكيد سلامة أي نظام. لتفعيل '
          'الفحص الكامل حدّث فيرموير جهاز Freematics وفق التعليمات في '
          'الملف FIRMWARE_MODIFICATIONS.md.',
    );
  }
}

// ============================================================
// تنسيقات مساعدة
// ============================================================

/// رقم بلا أصفار زائدة (12 → "12"، 12.345 → "12.35").
String formatDiagNumber(num value, {int decimals = 2}) {
  if (value is int || value == value.roundToDouble()) {
    return value.round().toString();
  }
  var text = value.toStringAsFixed(decimals);
  while (text.contains('.') && (text.endsWith('0') || text.endsWith('.'))) {
    text = text.substring(0, text.length - 1);
  }
  return text;
}

/// نعم/لا/غير معروف لقيمة منطقية اختيارية.
String formatDiagFlag(bool? value,
    {String yes = 'نعم', String no = 'لا', String unknown = 'غير معروف'}) {
  if (value == null) return unknown;
  return value ? yes : no;
}

/// مدة بالملّي ثانية → "2 س 5 د 10 ث".
String formatDiagUptime(int ms) {
  final total = Duration(milliseconds: ms);
  final days = total.inDays;
  final hours = total.inHours % 24;
  final minutes = total.inMinutes % 60;
  final seconds = total.inSeconds % 60;
  final parts = <String>[
    if (days > 0) '$days ي',
    if (hours > 0 || days > 0) '$hours س',
    if (minutes > 0 || hours > 0 || days > 0) '$minutes د',
    '$seconds ث',
  ];
  return parts.join(' ');
}

/// "قبل 5 ث" / "قبل 3 د" / وقت كامل للأقدم.
String formatDiagAgo(DateTime time, {DateTime? now}) {
  final current = now ?? DateTime.now();
  final diff = current.difference(time);
  if (diff.isNegative || diff.inSeconds < 60) {
    return 'قبل ${diff.isNegative ? 0 : diff.inSeconds} ث';
  }
  if (diff.inMinutes < 60) return 'قبل ${diff.inMinutes} د';
  return formatRecordTime(time.toLocal());
}
