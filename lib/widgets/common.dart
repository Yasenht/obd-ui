import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../ble_obd_service.dart';
import '../theme/app_colors.dart';
import 'app_motion.dart';

/// نصف قطر الزوايا الموحد (أسماء قديمة محفوظة، القيم من [AppRadius]).
const double kRadius = AppRadius.lg;
const double kRadiusSmall = AppRadius.md;
const EdgeInsets kScreenPadding = EdgeInsets.fromLTRB(
    AppSpace.screen, AppSpace.sm, AppSpace.screen, AppSpace.xxl);

// ============================================================
// ترويسة قسم موحدة
// ============================================================

class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    required this.icon,
    this.action,
    this.iconColor,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final Widget? action;

  /// لون الأيقونة (الافتراضي: اللون الأساسي). يُحوَّل لنسخته المقروءة.
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final accent = palette.readable(iconColor ?? palette.onPrimary);
    return Semantics(
      header: true,
      child: Row(
        children: [
          Container(
            width: AppSizes.iconBadge,
            height: AppSizes.iconBadge,
            decoration: BoxDecoration(
              color: palette.tint(accent),
              borderRadius: AppRadius.mdAll,
            ),
            child: Icon(icon, color: accent, size: AppSizes.iconMd),
          ),
          const SizedBox(width: AppSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: AppFontSize.title,
                    color: palette.text,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle != null && subtitle!.isNotEmpty)
                  Text(
                    subtitle!,
                    style: TextStyle(
                        fontSize: AppFontSize.caption,
                        color: palette.textMuted),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          if (action != null) ...[action!, const SizedBox(width: AppSpace.xs)],
        ],
      ),
    );
  }
}

// ============================================================
// شريحة حالة الاتصال
// ============================================================

class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.status,
    this.compact = false,
    this.label,
    this.color,
    this.semanticsLabel,
  });

  final ObdConnectionStatus status;
  final bool compact;

  /// تسمية بديلة (لغة الواجهة، أو حالة أدق مثل «تعذّر الاتصال»). null =
  /// [labelOf].
  final String? label;

  /// لون بديل للنبرة (مثل تحذير عند اتصال الجهاز دون تواصل مع المركبة).
  /// null = [colorOf].
  final Color? color;

  /// وصف قارئ الشاشة كاملاً. null = «حالة الاتصال: التسمية».
  final String? semanticsLabel;

  static Color colorOf(ObdConnectionStatus status, BuildContext context) {
    final palette = Palette.of(context);
    switch (status) {
      case ObdConnectionStatus.connected:
        return palette.success;
      case ObdConnectionStatus.connecting:
      case ObdConnectionStatus.scanning:
      case ObdConnectionStatus.reconnecting:
        return palette.warning;
      case ObdConnectionStatus.error:
        return palette.error;
      case ObdConnectionStatus.disconnected:
        return palette.textMuted;
    }
  }

  static String labelOf(ObdConnectionStatus status) => switch (status) {
        ObdConnectionStatus.connected => 'متصل',
        ObdConnectionStatus.connecting => 'جارٍ الاتصال',
        ObdConnectionStatus.scanning => 'جارٍ البحث',
        ObdConnectionStatus.reconnecting => 'إعادة الاتصال',
        ObdConnectionStatus.error => 'خطأ بالاتصال',
        ObdConnectionStatus.disconnected => 'غير متصل',
      };

  static IconData iconOf(ObdConnectionStatus status) => switch (status) {
        ObdConnectionStatus.connected => Icons.bluetooth_connected_rounded,
        ObdConnectionStatus.connecting ||
        ObdConnectionStatus.scanning ||
        ObdConnectionStatus.reconnecting =>
          Icons.bluetooth_searching_rounded,
        ObdConnectionStatus.error => Icons.bluetooth_disabled_rounded,
        ObdConnectionStatus.disconnected => Icons.bluetooth_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final color = this.color ?? colorOf(status, context);
    final label = this.label ?? labelOf(status);
    final busy = status == ObdConnectionStatus.connecting ||
        status == ObdConnectionStatus.scanning ||
        status == ObdConnectionStatus.reconnecting;
    return Semantics(
      label: semanticsLabel ?? 'حالة الاتصال: $label',
      liveRegion: true,
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: AppMotion.duration(context, AppMotion.short),
        curve: AppMotion.standard,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? AppSpace.sm + 2 : AppSpace.md,
          vertical: compact ? AppSpace.xs : AppSpace.sm - 2,
        ),
        decoration: BoxDecoration(
          color: palette.tint(color),
          borderRadius: AppRadius.pillAll,
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (busy || status == ObdConnectionStatus.connected)
              // نبض فقط أثناء عملية جارية فعلاً؛ نقطة ساكنة عند الاتصال.
              PulseDot(color: color, active: busy, size: compact ? 6 : 7)
            else
              Icon(iconOf(status),
                  color: color,
                  size: compact ? AppSizes.iconXs - 2 : AppSizes.iconXs),
            const SizedBox(width: AppSpace.xs),
            Flexible(
              child: AnimatedSwitcher(
                duration: AppMotion.duration(context, AppMotion.short),
                child: Text(
                  label,
                  key: ValueKey('$status|$label'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontSize: compact ? AppFontSize.micro : AppFontSize.caption,
                    fontWeight: FontWeight.w800,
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
// تحويل الأخطاء التقنية إلى رسائل مفهومة
// ============================================================

/// رسالة خطأ مفهومة للمستخدم + النص التقني الأصلي (لأدوات الاستكشاف).
class FriendlyError {
  const FriendlyError(this.message, [this.details]);

  /// ما يقرؤه المستخدم أولاً.
  final String message;

  /// النص التقني الأصلي (يُعرض فقط عند طلب «التفاصيل التقنية»)، أو null
  /// إن كانت الرسالة الأصلية مفهومة أصلاً.
  final String? details;

  static final RegExp _technical = RegExp(
    r'Exception|Error:|Errno|HTTP|https?://|/api/|status(Code)?[:=]|'
    r'\{|\}|stack|null check|type .* is not a subtype|GATT|Platform',
    caseSensitive: false,
  );

  /// يُرجع النص كما هو إن كان جملة عربية مفهومة، وإلا يحوّله لرسالة
  /// بلغة بسيطة ويحتفظ بالأصل في [details].
  static FriendlyError from(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return const FriendlyError('حدث خطأ غير متوقع.');
    if (!_technical.hasMatch(text)) return FriendlyError(text);

    final lower = text.toLowerCase();
    final String hint;
    if (lower.contains('socket') ||
        lower.contains('failed host lookup') ||
        lower.contains('connection refused') ||
        lower.contains('network') ||
        lower.contains('clientexception') ||
        lower.contains('no route')) {
      hint = 'تعذر الوصول إلى الخادم. تحقق من اتصال الإنترنت ثم أعد المحاولة.';
    } else if (lower.contains('timeout') || text.contains('المهلة')) {
      hint = 'انتهت مهلة الاستجابة. أعد المحاولة بعد قليل.';
    } else if (RegExp(r'\b(404|405|501)\b').hasMatch(text) ||
        lower.contains('not found') ||
        lower.contains('not implemented')) {
      hint = 'هذه الخدمة غير متاحة على الخادم بعد.';
    } else if (RegExp(r'\b(401|403)\b').hasMatch(text) ||
        lower.contains('unauthor') ||
        lower.contains('forbidden')) {
      hint = 'لا تملك صلاحية لهذا الإجراء، أو انتهت الجلسة.';
    } else if (RegExp(r'\b5\d\d\b').hasMatch(text)) {
      hint = 'حدث خطأ في الخادم. أعد المحاولة لاحقاً.';
    } else if (RegExp(r'\b4\d\d\b').hasMatch(text)) {
      hint = 'رفض الخادم الطلب. راجع البيانات ثم أعد المحاولة.';
    } else if (lower.contains('gatt') ||
        lower.contains('bluetooth') ||
        lower.contains('ble') ||
        lower.contains('platform')) {
      hint = 'تعذر التواصل مع جهاز التشخيص عبر Bluetooth.';
    } else if (lower.contains('format') || lower.contains('json')) {
      hint = 'وصلت بيانات غير متوقعة. أعد المحاولة.';
    } else {
      hint = 'حدث خطأ غير متوقع.';
    }

    // بادئة عربية مفهومة قبل النقطتين («تعذر تحميل السجل: …») تبقى.
    final colon = text.indexOf(':');
    if (colon > 0) {
      final prefix = text.substring(0, colon).trim();
      final arabic = RegExp(r'[؀-ۿ]').hasMatch(prefix);
      if (arabic && !_technical.hasMatch(prefix) && prefix.length < 90) {
        return FriendlyError('$prefix. $hint', text);
      }
    }
    return FriendlyError(hint, text);
  }
}

// ============================================================
// لافتة خطأ قابلة للإغلاق
// ============================================================

/// لافتة خطأ موحّدة: جملة مفهومة أولاً، والنص التقني (إن وُجد) خلف
/// «التفاصيل التقنية»، مع زر إعادة محاولة اختياري.
class ErrorBanner extends StatefulWidget {
  const ErrorBanner({
    super.key,
    required this.message,
    this.onDismiss,
    this.onRetry,
    this.details,
  });

  final String message;
  final VoidCallback? onDismiss;
  final VoidCallback? onRetry;

  /// تفاصيل تقنية إضافية. إن لم تُعطَ تُستخلص تلقائياً من [message]
  /// عندما يكون نصاً تقنياً.
  final String? details;

  @override
  State<ErrorBanner> createState() => _ErrorBannerState();
}

class _ErrorBannerState extends State<ErrorBanner> {
  bool _showDetails = false;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final color = palette.error;
    final friendly = FriendlyError.from(widget.message);
    final details = widget.details ?? friendly.details;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpace.md, AppSpace.sm + 2, AppSpace.xs, AppSpace.sm + 2),
        decoration: BoxDecoration(
          color: palette.tint(color, 0.08),
          borderRadius: AppRadius.mdAll,
          border: Border.all(color: color.withValues(alpha: 0.30)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(Icons.error_outline_rounded,
                      color: color, size: AppSizes.iconMd),
                ),
                const SizedBox(width: AppSpace.sm + 2),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      friendly.message,
                      style: TextStyle(
                        color: palette.text,
                        fontSize: AppFontSize.bodySmall,
                        fontWeight: FontWeight.w600,
                        height: 1.45,
                      ),
                    ),
                  ),
                ),
                if (widget.onDismiss != null)
                  IconButton(
                    tooltip: 'إغلاق',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.close_rounded,
                        size: AppSizes.iconSm + 2, color: palette.textMuted),
                    onPressed: widget.onDismiss,
                  ),
              ],
            ),
            if (widget.onRetry != null || details != null)
              Padding(
                padding: const EdgeInsetsDirectional.only(
                    start: AppSpace.xl + AppSpace.sm),
                child: Wrap(
                  spacing: AppSpace.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (widget.onRetry != null)
                      TextButton.icon(
                        onPressed: widget.onRetry,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('إعادة المحاولة'),
                      ),
                    if (details != null)
                      TextButton(
                        onPressed: () =>
                            setState(() => _showDetails = !_showDetails),
                        style: TextButton.styleFrom(
                            foregroundColor: palette.textMuted),
                        child: Text(_showDetails
                            ? 'إخفاء التفاصيل التقنية'
                            : 'التفاصيل التقنية'),
                      ),
                  ],
                ),
              ),
            if (details != null)
              AnimatedSize(
                duration: AppMotion.sizeDuration(context, AppMotion.card),
                curve: AppMotion.standard,
                alignment: AlignmentDirectional.topStart,
                child: _showDetails
                    ? Padding(
                        padding: const EdgeInsetsDirectional.only(
                            start: AppSpace.xl + AppSpace.sm,
                            end: AppSpace.sm,
                            bottom: AppSpace.xs),
                        child: SelectableText(
                          details,
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: AppFontSize.caption,
                            color: palette.textMuted,
                            height: 1.4,
                          ),
                        ),
                      )
                    : const SizedBox(width: double.infinity),
              ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// حالة فراغ / خطأ / عدم توفر موحدة
// ============================================================

/// نوع الحالة الموحدة: يحدد الأيقونة ولون النبرة الافتراضيين.
enum StateKind {
  empty,
  error,
  offline,
  bluetoothOff,
  vehicleDisconnected,
  backendUnavailable,
  unsupported,
  insufficientData,
  permissionRequired,
  success,
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
    this.compact = false,
    this.tone,
    this.onRetry,
    this.retryLabel = 'إعادة المحاولة',
  });

  /// حالة جاهزة بأيقونة ونبرة ثابتة لكل نوع.
  ///
  /// تُستخدم لتوحيد شكل حالات: الخطأ، عدم الاتصال، Bluetooth مغلق،
  /// الخادم غير متاح، غير مدعوم، بيانات غير كافية، إذن مطلوب، نجاح.
  factory EmptyState.kind(
    StateKind kind, {
    Key? key,
    required String title,
    required String message,
    Widget? action,
    VoidCallback? onRetry,
    String retryLabel = 'إعادة المحاولة',
    bool compact = false,
  }) {
    final (IconData icon, StatusTone tone) = switch (kind) {
      StateKind.empty => (Icons.inbox_outlined, StatusTone.info),
      StateKind.error => (Icons.error_outline_rounded, StatusTone.critical),
      StateKind.offline => (Icons.cloud_off_rounded, StatusTone.warning),
      StateKind.bluetoothOff => (
          Icons.bluetooth_disabled_rounded,
          StatusTone.warning
        ),
      StateKind.vehicleDisconnected => (
          Icons.link_off_rounded,
          StatusTone.neutral
        ),
      StateKind.backendUnavailable => (
          Icons.cloud_queue_rounded,
          StatusTone.neutral
        ),
      StateKind.unsupported => (Icons.block_rounded, StatusTone.neutral),
      StateKind.insufficientData => (
          Icons.hourglass_empty_rounded,
          StatusTone.info
        ),
      StateKind.permissionRequired => (
          Icons.lock_outline_rounded,
          StatusTone.warning
        ),
      StateKind.success => (Icons.check_circle_rounded, StatusTone.healthy),
    };
    return EmptyState(
      key: key,
      icon: icon,
      title: title,
      message: message,
      action: action,
      compact: compact,
      tone: tone,
      onRetry: onRetry,
      retryLabel: retryLabel,
    );
  }

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;
  final bool compact;

  /// نبرة دلالية اختيارية للأيقونة (الافتراضي: اللون الأساسي).
  final StatusTone? tone;

  /// يضيف زر «إعادة المحاولة» عند تمريره.
  final VoidCallback? onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final accent = tone?.color(palette) ?? palette.onPrimary;
    final reduced = AppMotion.reduced(context);
    final badge = Container(
      width: compact ? 48 : 68,
      height: compact ? 48 : 68,
      decoration: BoxDecoration(
        color: palette.tint(accent, 0.09),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, size: compact ? 24 : 32, color: accent),
    );
    return Semantics(
      container: true,
      child: Padding(
        padding: EdgeInsets.symmetric(
            vertical: compact ? AppSpace.md : AppSpace.xxxl - 4,
            horizontal: compact ? AppSpace.xs : AppSpace.xl),
        child: Column(
          children: [
            ExcludeSemantics(
              child: reduced
                  ? badge
                  : TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0.85, end: 1),
                      duration: AppMotion.emphasis,
                      curve: AppMotion.spring,
                      builder: (context, v, child) =>
                          Transform.scale(scale: v, child: child),
                      child: badge,
                    ),
            ),
            SizedBox(height: compact ? AppSpace.sm + 2 : AppSpace.lg),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: compact ? AppFontSize.body : AppFontSize.title,
                color: palette.text,
              ),
            ),
            const SizedBox(height: AppSpace.xs + 2),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: compact ? AppFontSize.caption : AppFontSize.bodySmall,
                color: palette.textMuted,
                height: 1.55,
              ),
            ),
            if (onRetry != null) ...[
              SizedBox(height: compact ? AppSpace.md : AppSpace.lg),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(retryLabel),
              ),
            ],
            if (action != null) ...[
              SizedBox(height: compact ? AppSpace.md : AppSpace.lg),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

// ============================================================
/// بطاقة مؤشر قراءة حية (RPM / سرعة / جهد)
// ============================================================

class MetricTile extends StatelessWidget {
  const MetricTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(
            vertical: AppSpace.md, horizontal: AppSpace.sm - 2),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: AppRadius.mdAll,
          border: Border.all(color: palette.border),
        ),
        child: Column(
          children: [
            Icon(icon, color: palette.readable(color), size: 22),
            const SizedBox(height: AppSpace.sm - 2),
            Semantics(
                label: '$label: $value',
                child: ExcludeSemantics(
                  child: AnimatedSwitcher(
                    duration: AppMotion.duration(context, AppMotion.quick),
                    layoutBuilder: (current, previous) =>
                        current ?? const SizedBox.shrink(),
                    child: FittedBox(
                      key: ValueKey(value),
                      fit: BoxFit.scaleDown,
                      child: Text(value,
                          maxLines: 1,
                          style: TextStyle(
                              fontSize: AppFontSize.title,
                              fontWeight: FontWeight.w800,
                              color: palette.text),
                          textDirection: TextDirection.rtl),
                    ),
                  ),
                )),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: AppFontSize.micro, color: palette.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
/// شبكة بلاطات متجاوبة بارتفاع يتبع المحتوى.
// ============================================================

/// شبكة تحسب عدد الأعمدة من العرض المتاح فعلاً ([minTileWidth])، وتجعل
/// بلاطات الصف الواحد بارتفاع متساوٍ يتبع أطول محتوى — بدل نسبة عرض/ارتفاع
/// ثابتة تقصّ النص مع تكبير الخط.
class AdaptiveTileGrid extends StatelessWidget {
  const AdaptiveTileGrid({
    super.key,
    required this.children,
    this.minTileWidth = 150,
    this.maxColumns = 4,
    this.spacing = AppSpace.sm + 2,
  });

  final List<Widget> children;
  final double minTileWidth;
  final int maxColumns;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final columns = AppBreakpoints.gridColumns(constraints.maxWidth,
          minTileWidth: minTileWidth, max: maxColumns);
      final rows = <Widget>[];
      for (var start = 0; start < children.length; start += columns) {
        final end = (start + columns).clamp(0, children.length);
        final cells = <Widget>[];
        for (var i = start; i < start + columns; i++) {
          if (i > start) cells.add(SizedBox(width: spacing));
          cells.add(
              Expanded(child: i < end ? children[i] : const SizedBox.shrink()));
        }
        if (rows.isNotEmpty) rows.add(SizedBox(height: spacing));
        rows.add(IntrinsicHeight(
          child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch, children: cells),
        ));
      }
      return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
    });
  }
}

/// بلاطة أداة/إجراء موحّدة: أيقونة + عنوان + وصف اختياري، مع ردّ فعل ضغط
/// وحالة تعطيل بسبب مقروء (لا تختفي البلاطة المعطّلة بصمت).
class ActionTile extends StatelessWidget {
  const ActionTile({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.enabled = true,
    this.disabledReason,
    this.accent,
    this.badge,
    this.centered = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final bool enabled;

  /// سبب التعطيل المعروض بدل الوصف (مثل «يتطلب اتصالاً»).
  final String? disabledReason;
  final Color? accent;

  /// شارة عددية اختيارية (تنبيهات غير مقروءة مثلاً).
  final int? badge;

  /// أيقونة وعنوان في المنتصف (شبكة أدوات) بدل المحاذاة لبداية السطر.
  final bool centered;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final tone = palette.readable(accent ?? palette.onPrimary);
    final iconTone = enabled ? tone : palette.disabled;
    final caption = enabled ? subtitle : (disabledReason ?? subtitle);
    final align =
        centered ? CrossAxisAlignment.center : CrossAxisAlignment.start;
    // أداة فعّالة بلا لون مخصص: مربع الأيقونة بلون الإبراز (#FFD369) والأيقونة
    // داكنة فوقه (10.43:1). المعطّلة تبقى رمادية خفيفة.
    final filled = enabled && accent == null;
    final accentColor = AppAccentColor.of(context);
    final iconBox = Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: filled ? accentColor.accentColor : palette.tint(iconTone),
        borderRadius: AppRadius.mdAll,
      ),
      child: Icon(icon,
          size: 22, color: filled ? accentColor.onAccentColor : iconTone),
    );
    return Semantics(
      button: true,
      enabled: enabled,
      label: [title, if (caption != null) caption].join('، '),
      excludeSemantics: true,
      child: MotionPress(
        child: Material(
          color: palette.card,
          shape: RoundedRectangleBorder(
            borderRadius: AppRadius.lgAll,
            side: BorderSide(color: palette.border),
          ),
          child: InkWell(
            onTap: enabled
                ? () {
                    AppHaptics.selection(context);
                    onTap();
                  }
                : null,
            borderRadius: AppRadius.lgAll,
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.md),
              child: Column(
                crossAxisAlignment: align,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  badge == null || badge == 0
                      ? iconBox
                      : Badge(label: Text('$badge'), child: iconBox),
                  const SizedBox(height: AppSpace.sm + 2),
                  Text(
                    title,
                    textAlign: centered ? TextAlign.center : TextAlign.start,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: AppFontSize.bodySmall,
                      color: enabled ? palette.text : palette.textMuted,
                      height: 1.3,
                    ),
                  ),
                  if (caption != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      caption,
                      textAlign: centered ? TextAlign.center : TextAlign.start,
                      style: TextStyle(
                        fontSize: AppFontSize.micro,
                        color: palette.textMuted,
                        height: 1.35,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================
/// شارة كود عطل احادية العرض (LTR مونّوسبيس) وقابلة للنسخ.
// ============================================================

class DtcCodeBadge extends StatelessWidget {
  const DtcCodeBadge({
    super.key,
    required this.code,
    this.compact = false,
  });

  final String code;
  final bool compact;

  void _copy(BuildContext context) {
    Clipboard.setData(ClipboardData(text: code));
    AppHaptics.selection(context);
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('تم نسخ الكود $code')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Semantics(
      button: true,
      label: 'كود العطل $code، اضغط للنسخ',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => _copy(context),
        borderRadius: AppRadius.smAll,
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? AppSpace.sm : AppSpace.sm + 2,
            vertical: compact ? 3 : AppSpace.xs + 1,
          ),
          decoration: BoxDecoration(
            color: palette.tint(palette.onPrimary),
            borderRadius: AppRadius.smAll,
            border:
                Border.all(color: palette.onPrimary.withValues(alpha: 0.18)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                code,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w800,
                  fontSize: compact ? AppFontSize.caption : AppFontSize.body,
                  color: palette.onPrimary,
                  letterSpacing: 0.5,
                ),
                textDirection: TextDirection.ltr,
              ),
              SizedBox(width: compact ? 3 : AppSpace.xs),
              Icon(
                Icons.copy_rounded,
                size: compact ? 11 : 13,
                color: palette.onPrimary.withValues(alpha: 0.7),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// تأكيد الإجراءات وملاحظات النتيجة
// ============================================================

/// حوار تأكيد موحّد قبل أي إجراء حساس أو لا يمكن التراجع عنه.
///
/// يُرجع true فقط عند الضغط الصريح على زر التأكيد. زر الإلغاء أولاً
/// ومحدد افتراضياً، وزر الإجراء الخطِر بلون الخطأ.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'إلغاء',
  bool destructive = false,
  IconData? icon,
}) async {
  final palette = Palette.of(context);
  final result = await showDialog<bool>(
    context: context,
    animationStyle: AppMotion.sheetStyle(context),
    builder: (context) => AlertDialog(
      icon: icon == null
          ? null
          : Icon(icon,
              color: destructive ? palette.error : palette.onPrimary, size: 28),
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          autofocus: true,
          onPressed: () => Navigator.pop(context, false),
          child: Text(cancelLabel),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: palette.error,
                  foregroundColor:
                      palette.isDark ? AppColors.oliveDark : Colors.white)
              : null,
          onPressed: () => Navigator.pop(context, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// تأكيد فصل جهاز التشخيص (يوقف البيانات الحية والتسجيل الجاري).
Future<bool> confirmDisconnect(BuildContext context) => confirmAction(
      context,
      title: 'فصل جهاز التشخيص؟',
      message: 'سيتوقف استقبال البيانات الحية وأي تسجيل جارٍ. '
          'يمكنك إعادة الاتصال في أي وقت.',
      confirmLabel: 'فصل الجهاز',
      destructive: true,
      icon: Icons.power_settings_new_rounded,
    );

/// رسالة نتيجة موحّدة أسفل الشاشة بأيقونة النبرة (لا تعتمد على اللون).
void showFeedback(
  BuildContext context,
  String message, {
  StatusTone tone = StatusTone.healthy,
  SnackBarAction? action,
}) {
  switch (tone) {
    case StatusTone.healthy:
      AppHaptics.success(context);
    case StatusTone.critical:
    case StatusTone.warning:
      AppHaptics.warning(context);
    case StatusTone.info:
    case StatusTone.maintenance:
    case StatusTone.neutral:
      break;
  }
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  final iconColor = switch (tone) {
    StatusTone.healthy => AppColors.successOnDark,
    StatusTone.critical => AppColors.errorOnDark,
    StatusTone.warning => AppColors.warningOnDark,
    StatusTone.maintenance => AppColors.maintenanceOnDark,
    StatusTone.info || StatusTone.neutral => AppColors.infoOnDark,
  };
  messenger.showSnackBar(
    SnackBar(
      action: action,
      content: Row(
        children: [
          Icon(tone.icon, color: iconColor, size: AppSizes.iconMd),
          const SizedBox(width: AppSpace.sm + 2),
          Expanded(child: Text(message)),
        ],
      ),
    ),
  );
}

// ============================================================
/// ورقة نتيجة موحّدة (ورقة سفلية) لأي فحص سريع.
// ============================================================

Future<void> showResultSheet(
  BuildContext context, {
  required String title,
  String? summary,
  String? raw,
  required bool success,
  String? note,
}) {
  final palette = Palette.of(context);
  if (success) {
    AppHaptics.success(context);
  } else {
    AppHaptics.warning(context);
  }
  final friendly =
      success || summary == null ? null : FriendlyError.from(summary);
  final shownSummary = friendly?.message ?? summary;
  // التفاصيل التقنية لملخص فاشل تُعرض مع الرد الخام لا بدلاً منه.
  final shownRaw = [
    if (friendly?.details != null && friendly!.details != raw)
      friendly.details!,
    if (raw != null && raw.isNotEmpty) raw,
  ].join('\n\n');
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    sheetAnimationStyle: AppMotion.sheetStyle(context),
    builder: (context) {
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.only(
            left: AppSpace.xl,
            right: AppSpace.xl,
            top: AppSpace.xs + 2,
            bottom: MediaQuery.viewInsetsOf(context).bottom + AppSpace.xxl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (success)
                    SuccessCheck(size: 36, color: palette.success)
                  else
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: palette.tint(palette.error, 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.priority_high_rounded,
                          color: palette.error, size: AppSizes.iconMd),
                    ),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: Semantics(
                      header: true,
                      liveRegion: true,
                      child: Text(
                        title,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: AppFontSize.title,
                          color: palette.text,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.lg - 2),
              if (shownSummary != null && shownSummary.isNotEmpty)
                Text(
                  shownSummary,
                  style: TextStyle(
                    fontSize: AppFontSize.body,
                    color: palette.text,
                    fontWeight: FontWeight.w600,
                    height: 1.5,
                  ),
                ),
              if (shownRaw.isNotEmpty) ...[
                const SizedBox(height: AppSpace.md),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpace.md),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: AppRadius.mdAll,
                    border: Border.all(color: palette.border),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: SelectableText(
                          shownRaw,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: AppFontSize.bodySmall,
                            color: palette.text,
                            height: 1.5,
                          ),
                          textDirection: TextDirection.ltr,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        tooltip: 'نسخ الرد الخام',
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: shownRaw));
                          ScaffoldMessenger.of(context).hideCurrentSnackBar();
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('تم النسخ')),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
              if (note != null && note.isNotEmpty) ...[
                const SizedBox(height: AppSpace.md),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline_rounded,
                        size: AppSizes.iconSm, color: palette.textMuted),
                    const SizedBox(width: AppSpace.sm - 2),
                    Expanded(
                      child: Text(
                        note,
                        style: TextStyle(
                          fontSize: AppFontSize.caption,
                          color: palette.textMuted,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

// ============================================================
/// تنسيق تاريخ/ساعة عربي موحّد.
// ============================================================

final DateFormat kDateFormatter = DateFormat('EEEE d MMMM yyyy', 'ar');
final DateFormat kTimeFormatter = DateFormat('HH:mm', 'ar');

String formatRecordTime(DateTime time) =>
    '${kDateFormatter.format(time)} • ${kTimeFormatter.format(time)}';
