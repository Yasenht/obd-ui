import 'package:flutter/material.dart';

import '../models/fault_insight.dart';
import '../obd_protocol.dart';

import '../theme/app_colors.dart';
import '../widgets/app_motion.dart';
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
    this.onTap,
    this.semanticsLabel,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final Color? iconColor;
  final Widget? trailing;
  final Widget child;

  /// يجعل البطاقة كلها قابلة للضغط (مع ردّ فعل ضغط وموجة).
  final VoidCallback? onTap;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final accent = palette.readable(iconColor ?? palette.onPrimary);
    final content = Padding(
      padding: const EdgeInsets.all(AppSpace.lg - 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: AppSizes.iconBadge,
                height: AppSizes.iconBadge,
                decoration: BoxDecoration(
                  color: palette.tint(accent),
                  borderRadius: AppRadius.mdAll,
                ),
                child: Icon(icon, color: accent, size: 21),
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: AppFontSize.body,
                          color: palette.text,
                        ),
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle!,
                        style: TextStyle(
                          fontSize: AppFontSize.caption,
                          color: palette.textMuted,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: AppSpace.sm - 2),
                trailing!
              ],
            ],
          ),
          const SizedBox(height: AppSpace.md),
          child,
        ],
      ),
    );
    final card = Card(
      margin: const EdgeInsets.only(bottom: AppSpace.md),
      child: onTap == null
          ? content
          : InkWell(
              onTap: () {
                AppHaptics.selection(context);
                onTap!();
              },
              child: content,
            ),
    );
    if (onTap == null) return card;
    return Semantics(
      button: true,
      label: semanticsLabel,
      child: MotionPress(scale: .985, child: card),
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
    final labelText = Text(
      label,
      style: TextStyle(
        fontSize: AppFontSize.caption,
        color: palette.textMuted,
        fontWeight: FontWeight.w600,
        height: 1.45,
      ),
    );
    final valueColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            value,
            textDirection: ltr ? TextDirection.ltr : null,
            style: TextStyle(
              fontSize: ltr ? AppFontSize.caption : AppFontSize.bodySmall,
              fontFamily: ltr ? 'monospace' : null,
              fontWeight: FontWeight.w600,
              color: valueColor == null
                  ? palette.text
                  : palette.readable(valueColor!),
              height: 1.45,
            ),
          ),
        ),
        if (note != null && note!.isNotEmpty)
          Text(
            note!,
            style: TextStyle(
              fontSize: AppFontSize.micro,
              color: palette.textMuted,
              height: 1.4,
            ),
          ),
      ],
    );
    return Semantics(
      container: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.sm - 2),
        child: LayoutBuilder(builder: (context, constraints) {
          // على الشاشات الضيقة أو مع تكبير الخط: التسمية فوق القيمة بدل
          // عمود تسمية ثابت يضغط القيمة أو يقصّها.
          final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
          final stacked =
              constraints.maxWidth < labelWidth * 2.2 || scale > 1.3;
          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [labelText, valueColumn],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: labelWidth, child: labelText),
              const SizedBox(width: AppSpace.sm - 2),
              Expanded(child: valueColumn),
            ],
          );
        }),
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
    final palette = Palette.of(context);
    final tone = palette.readable(color);
    return AnimatedContainer(
      duration: AppMotion.duration(context, AppMotion.short),
      curve: AppMotion.standard,
      padding:
          const EdgeInsets.symmetric(horizontal: AppSpace.sm + 1, vertical: 3),
      decoration: BoxDecoration(
        color: palette.tint(tone),
        borderRadius: AppRadius.pillAll,
        border: Border.all(color: tone.withValues(alpha: 0.32)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: tone),
            const SizedBox(width: AppSpace.xs),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: tone,
                fontSize: AppFontSize.micro,
                fontWeight: FontWeight.w800,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// لافتة معلومات/تحذير
// ============================================================

class DiagNotice extends StatelessWidget {
  const DiagNotice({
    super.key,
    required this.message,
    this.title,
    this.color,
    this.icon = Icons.info_outline_rounded,
    this.onDismiss,
    this.action,
  });

  final String? title;
  final String message;
  final Color? color;
  final IconData icon;

  /// يضيف زر إغلاق (✕) بتلميح مقروء.
  final VoidCallback? onDismiss;

  /// إجراء اختياري أسفل الرسالة (زر استرداد/إصلاح).
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final accent = palette.readable(color ?? palette.onPrimary);
    return Semantics(
      container: true,
      child: Container(
        padding: EdgeInsetsDirectional.fromSTEB(AppSpace.md, AppSpace.sm + 2,
            onDismiss == null ? AppSpace.md : AppSpace.xs, AppSpace.sm + 2),
        decoration: BoxDecoration(
          color: palette.tint(accent, 0.08),
          borderRadius: AppRadius.mdAll,
          border: Border.all(color: accent.withValues(alpha: 0.28)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(icon, size: 18, color: accent),
            ),
            const SizedBox(width: AppSpace.sm + 2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title != null && title!.isNotEmpty) ...[
                    Text(
                      title!,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: AppFontSize.bodySmall,
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: 3),
                  ],
                  Text(
                    message,
                    style: TextStyle(
                      fontSize: AppFontSize.caption,
                      color: palette.text,
                      height: 1.55,
                    ),
                  ),
                  if (action != null) ...[
                    const SizedBox(height: AppSpace.xs),
                    action!,
                  ],
                ],
              ),
            ),
            if (onDismiss != null)
              IconButton(
                tooltip: 'إخفاء',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.close_rounded,
                    size: 18, color: palette.textMuted),
                onPressed: onDismiss,
              ),
          ],
        ),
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
// خطورة العطل → نبرة دلالية موحدة
// ============================================================

/// يحوّل خطورة العطل كما وردت من خدمة التحليل (نص و/أو نسبة) إلى نبرة
/// دلالية موحدة. لا يخترع خطورة: بلا بيانات تُرجع [StatusTone.neutral].
StatusTone severityToneOf(String? severity, [double? percentage]) =>
    faultSeverityTone(faultSeverityOf(severity, percentage));

/// لون الرتبة: الحرج والمرتفع أحمر، والتحذير كهرماني، والباقي معلومة/محايد.
StatusTone faultSeverityTone(FaultSeverityLevel level) => switch (level) {
      FaultSeverityLevel.critical ||
      FaultSeverityLevel.high =>
        StatusTone.critical,
      FaultSeverityLevel.warning => StatusTone.warning,
      FaultSeverityLevel.info => StatusTone.info,
      FaultSeverityLevel.unknown => StatusTone.neutral,
    };

/// شارة خطورة بأيقونة ونص (لا تعتمد على اللون وحده).
class SeverityTag extends StatelessWidget {
  const SeverityTag({super.key, this.severity, this.percentage});

  final String? severity;
  final double? percentage;

  @override
  Widget build(BuildContext context) {
    final tone = severityToneOf(severity, percentage);
    if (tone == StatusTone.neutral &&
        (severity == null || severity!.trim().isEmpty)) {
      return const SizedBox.shrink();
    }
    final palette = Palette.of(context);
    final text = severity?.trim().isNotEmpty == true
        ? severity!.trim()
        : '${percentage!.toStringAsFixed(0)}%';
    return Semantics(
      label: 'الخطورة: $text',
      excludeSemantics: true,
      child: DiagTag(
        label: text,
        color: tone.color(palette),
        icon: tone.icon,
      ),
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

/// ما الذي حاول المستخدم قراءته من المركبة في قراءة مفردة.
enum VehicleReadTarget { vin, odometer }

/// رسالة مفهومة لفشل قراءة رقم الهيكل أو العداد من المركبة، تشرح السبب
/// والخطوة التالية (ومنها الإدخال اليدوي) بدل "تعذرت القراءة" العامة.
String vehicleReadFailureMessage(ObdErrorKind? kind, VehicleReadTarget target) {
  final isVin = target == VehicleReadTarget.vin;
  final manual =
      isVin ? 'أو أدخل رقم الهيكل يدوياً.' : 'أو أدخل قراءة العداد يدوياً.';
  switch (kind) {
    case ObdErrorKind.bluetoothUnavailable:
    case ObdErrorKind.bluetoothPermission:
    case ObdErrorKind.bluetoothConnection:
      return 'الهاتف غير متصل بجهاز التشخيص عبر البلوتوث. اتصل بالجهاز أولاً، '
          '$manual';
    case ObdErrorKind.busy:
      return 'الجهاز مشغول بعملية أخرى (فحص أو بيانات حية). انتظر انتهاءها '
          'ثم أعد المحاولة.';
    case ObdErrorKind.obdConnection:
    case ObdErrorKind.ecuCommunication:
      return 'الجهاز غير متصل بكمبيوتر السيارة الآن. شغّل مفتاح السيارة وانتظر '
          'حتى تظهر «متصل بالمركبة» في إدارة الجهاز، ثم أعد المحاولة — $manual';
    case ObdErrorKind.unsupportedPid:
    case ObdErrorKind.unsupportedCommand:
      return isVin
          ? 'سيارتك لا توفر رقم الهيكل عبر منفذ OBD (شائع في السيارات الأقدم). '
              'أدخله يدوياً: تجده في استمارة السيارة أو أسفل الزجاج الأمامي.'
          : 'سيارتك لا توفر قراءة العداد عبر منفذ OBD (تدعمها غالباً السيارات '
              'الحديثة فقط). أدخل القراءة يدوياً كما تظهر في لوحة العدادات.';
    case ObdErrorKind.timeout:
      return 'انتهت مهلة القراءة دون رد. تأكد أن مفتاح السيارة مشغّل ثم أعد '
          'المحاولة، $manual';
    case ObdErrorKind.firmwareCompatibility:
      return isVin
          ? 'فيرموير الجهاز لا يدعم طلب رقم الهيكل من السيارة مباشرة. '
              'أدخله يدوياً.'
          : 'قراءة العداد تتطلب فيرموير أحدث على الجهاز. أدخل القراءة يدوياً.';
    case ObdErrorKind.invalidResponse:
      return isVin
          ? 'وصل رد غير صالح لرقم الهيكل. أعد المحاولة $manual'
          : 'وصل رد غير صالح لقراءة العداد. أعد المحاولة $manual';
    case null:
      return isVin
          ? 'تعذرت قراءة رقم الهيكل تلقائياً. أعد المحاولة $manual'
          : 'تعذرت قراءة العداد تلقائياً. أعد المحاولة $manual';
    default:
      return '${kind.userMessage} $manual';
  }
}
