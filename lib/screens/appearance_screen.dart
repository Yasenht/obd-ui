import 'dart:async';

import 'package:flutter/material.dart';

import '../controllers/app_controller.dart';
import '../controllers/app_scope.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/app_color_picker.dart';
import '../widgets/app_motion.dart';
import '../widgets/common.dart';
import '../widgets/health_chart.dart';
import '../widgets/live_gauge.dart';

class AppearanceStrings {
  const AppearanceStrings._(this.en);

  final bool en;

  static AppearanceStrings of(BuildContext context) => AppearanceStrings._(
      Localizations.maybeLocaleOf(context)?.languageCode == 'en');

  String _t(String ar, String english) => en ? english : ar;

  String get title => _t('المظهر والتخصيص', 'Appearance & customization');
  String get preview => _t('المعاينة', 'Preview');
  String get previewNote => _t('القيم هنا مثال للعرض، وليست من سيارتك',
      'Sample values, not readings from your car');
  String get mode => _t('وضع العرض', 'Display mode');
  String modeName(ThemeMode mode) => switch (mode) {
        ThemeMode.light => _t('فاتح', 'Light'),
        ThemeMode.dark => _t('داكن', 'Dark'),
        ThemeMode.system => _t('النظام', 'System'),
      };
  String get palettes => _t('أطقم الألوان', 'Color palettes');
  String presetName(AppThemePreset preset) =>
      en ? preset.nameEn : preset.nameAr;
  String get custom => _t('ألواني', 'My colors');
  String get customize => _t('تعديل الألوان', 'Edit colors');
  String get customizeNote => _t(
      'نفتّح اللون أو نغمّقه عند الحاجة ليبقى النص واضحاً. ألوان الأعطال '
          'والتحذيرات لا تتغير.',
      'We lighten or darken a color when needed to keep text clear. Fault and '
          'warning colors never change.');
  String role(ThemeColorRole role) => switch (role) {
        ThemeColorRole.primary => _t('الأساسي', 'Primary'),
        ThemeColorRole.secondary => _t('الثانوي', 'Secondary'),
        ThemeColorRole.accent => _t('الإبراز', 'Accent'),
      };
  String roleUse(ThemeColorRole role) => switch (role) {
        ThemeColorRole.primary =>
          _t('الأيقونات والمقاييس والرسوم', 'Icons, gauges and charts'),
        ThemeColorRole.secondary =>
          _t('الخلفيات والبطاقات', 'Backgrounds and cards'),
        ThemeColorRole.accent =>
          _t('الأزرار والتبويب المختار', 'Buttons and the selected tab'),
      };
  String get hue => _t('درجة اللون', 'Hue');
  String get shade => _t('التشبّع والسطوع', 'Saturation and brightness');
  String get hex => _t('رمز اللون', 'Color code');
  String get hexError => _t('اكتب ستة رموز مثل \u2066#1F6FEB\u2069',
      'Enter six characters, like #1F6FEB');
  String get reset => _t('استعادة الألوان الأصلية', 'Reset to default');
  String get apply => _t('تطبيق المظهر', 'Apply theme');
  String get cancel => _t('إلغاء', 'Cancel');
  String get applied => _t('طُبّق المظهر', 'Theme applied');
  String get discardTitle => _t('الخروج دون تطبيق؟', 'Leave without applying?');
  String get discardMessage => _t('لن تُحفظ الألوان التي اخترتها الآن.',
      'The colors you just picked will not be saved.');
  String get discard => _t('خروج دون حفظ', 'Leave');
  String get keepEditing => _t('متابعة التعديل', 'Keep editing');

  String get sampleAction => _t('فحص', 'Scan');
  String get sampleSecondary => _t('التفاصيل', 'Details');
  String get rpm => _t('دوران المحرك', 'Engine speed');
  String get chart => _t('حرارة سائل التبريد', 'Coolant temperature');
  String tone(StatusTone tone) => switch (tone) {
        StatusTone.critical => _t('حرج', 'Critical'),
        StatusTone.warning => _t('تحذير', 'Warning'),
        _ => _t('سليم', 'Healthy'),
      };
  List<(IconData, String)> get tabs => [
        (Icons.home_rounded, _t('الرئيسية', 'Home')),
        (Icons.speed_rounded, _t('القراءات', 'Live')),
        (Icons.route_rounded, _t('الرحلات', 'Trips')),
      ];
}

enum ThemeColorRole { primary, secondary, accent }

extension _RoleColor on AppThemeColors {
  Color of(ThemeColorRole role) => switch (role) {
        ThemeColorRole.primary => primary,
        ThemeColorRole.secondary => secondary,
        ThemeColorRole.accent => accent,
      };

  AppThemeColors withRole(ThemeColorRole role, Color color) => switch (role) {
        ThemeColorRole.primary => copyWith(primary: color),
        ThemeColorRole.secondary => copyWith(secondary: color),
        ThemeColorRole.accent => copyWith(accent: color),
      };
}

/// شاشة «المظهر والتخصيص».
///
/// الشاشة نفسها معاينة: تُرسم كلها بالألوان المختارة قبل تطبيقها، وبقية
/// التطبيق لا يتغير حتى يضغط المستخدم «تطبيق المظهر».
class AppearanceScreen extends StatefulWidget {
  const AppearanceScreen({super.key, required this.controller});

  final AppController controller;

  static Future<void> open(BuildContext context) {
    final controller = context.controller;
    return Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => AppearanceScreen(controller: controller)));
  }

  @override
  State<AppearanceScreen> createState() => _AppearanceScreenState();
}

class _AppearanceScreenState extends State<AppearanceScreen> {
  late ThemeMode _mode = widget.controller.themeMode;
  late AppThemeSettings _settings = widget.controller.themeSettings;
  ThemeColorRole _role = ThemeColorRole.accent;

  /// سحب منتقي الألوان يُرى فوراً؛ اختيار طقم ينتقل بنعومة.
  bool _instant = false;

  bool get _dirty =>
      _mode != widget.controller.themeMode ||
      _settings != widget.controller.themeSettings;

  void _selectPreset(AppThemePreset preset) => setState(() {
        _instant = false;
        // ألوان المستخدم الخاصة تبقى محفوظة ليعود إليها.
        _settings = AppThemeSettings.preset(preset, custom: _settings.custom);
      });

  void _selectCustom() => setState(() {
        _instant = false;
        _settings =
            AppThemeSettings.custom(_settings.custom ?? _settings.colors);
      });

  /// تعديل لون يبدأ دائماً من الألوان الظاهرة الآن.
  void _editColor(Color color) => setState(() {
        _instant = true;
        _settings =
            AppThemeSettings.custom(_settings.colors.withRole(_role, color));
      });

  void _apply(BuildContext context, AppearanceStrings s) {
    unawaited(
        widget.controller.applyAppearance(mode: _mode, settings: _settings));
    showFeedback(context, s.applied);
    Navigator.of(context).pop();
  }

  Future<void> _confirmLeave(BuildContext context, AppearanceStrings s) async {
    final leave = await confirmAction(
      context,
      title: s.discardTitle,
      message: s.discardMessage,
      confirmLabel: s.discard,
      cancelLabel: s.keepEditing,
    );
    if (leave && context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppearanceStrings.of(context);
    final brightness = switch (_mode) {
      ThemeMode.light => Brightness.light,
      ThemeMode.dark => Brightness.dark,
      ThemeMode.system => MediaQuery.platformBrightnessOf(context),
    };
    final colors = _settings.colors;
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_confirmLeave(context, s));
      },
      child: AnimatedTheme(
        data: brightness == Brightness.dark
            ? AppTheme.dark(colors)
            : AppTheme.light(colors),
        duration: _instant
            ? Duration.zero
            : AppMotion.duration(context, AppMotion.card),
        curve: AppMotion.standard,
        child: Builder(builder: (context) => _page(context, s, brightness)),
      ),
    );
  }

  Widget _page(BuildContext context, AppearanceStrings s, Brightness mode) {
    return Scaffold(
      appBar: AppBar(title: Text(s.title), centerTitle: false),
      bottomNavigationBar: _ActionBar(
        strings: s,
        onApply: _dirty ? () => _apply(context, s) : null,
        onCancel: () => Navigator.of(context).pop(),
      ),
      body: SingleChildScrollView(
        padding: kScreenPadding,
        child: ContentConstraint(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                title: s.preview,
                subtitle: s.previewNote,
                icon: Icons.visibility_rounded,
              ),
              const SizedBox(height: AppSpace.md),
              ThemePreviewCard(strings: s),
              const SizedBox(height: AppSpace.xl),
              SectionHeader(title: s.mode, icon: Icons.contrast_rounded),
              const SizedBox(height: AppSpace.md),
              SegmentedButton<ThemeMode>(
                showSelectedIcon: false,
                segments: [
                  for (final (mode, icon) in const [
                    (ThemeMode.light, Icons.light_mode_rounded),
                    (ThemeMode.dark, Icons.dark_mode_rounded),
                    (ThemeMode.system, Icons.brightness_auto_rounded),
                  ])
                    ButtonSegment(
                      value: mode,
                      icon: Icon(icon, size: 18),
                      label: Text(s.modeName(mode), maxLines: 1),
                    ),
                ],
                selected: {_mode},
                onSelectionChanged: (value) {
                  AppHaptics.selection(context);
                  setState(() {
                    _instant = false;
                    _mode = value.first;
                  });
                },
              ),
              const SizedBox(height: AppSpace.xl),
              SectionHeader(title: s.palettes, icon: Icons.palette_rounded),
              const SizedBox(height: AppSpace.md),
              _palettes(s, mode),
              const SizedBox(height: AppSpace.xl),
              SectionHeader(
                title: s.customize,
                icon: Icons.tune_rounded,
              ),
              const SizedBox(height: AppSpace.md),
              _editor(context, s),
              const SizedBox(height: AppSpace.lg),
              OutlinedButton.icon(
                onPressed: _settings.colors.isOriginal
                    ? null
                    : () => _selectPreset(AppThemePreset.original),
                icon: const Icon(Icons.restart_alt_rounded),
                label: Text(s.reset),
              ),
              const SizedBox(height: AppSpace.xxl),
            ],
          ),
        ),
      ),
    );
  }

  Widget _palettes(AppearanceStrings s, Brightness brightness) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = AppSpace.sm + 2;
        final columns = AppBreakpoints.gridColumns(constraints.maxWidth,
                minTileWidth: 140, max: 4)
            .clamp(2, 4);
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        Widget tile(String name, AppThemeColors colors, bool selected,
                VoidCallback onTap) =>
            SizedBox(
              width: width,
              child: PaletteCard(
                name: name,
                colors: colors,
                brightness: brightness,
                selected: selected,
                onTap: onTap,
              ),
            );
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final preset in AppThemePreset.values)
              tile(s.presetName(preset), preset.colors,
                  _settings.preset == preset, () => _selectPreset(preset)),
            tile(s.custom, _settings.custom ?? _settings.colors,
                _settings.isCustom, _selectCustom),
          ],
        );
      },
    );
  }

  Widget _editor(BuildContext context, AppearanceStrings s) {
    final palette = Palette.of(context);
    final colors = _settings.colors;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RadioGroup<ThemeColorRole>(
              groupValue: _role,
              onChanged: (role) {
                if (role == null) return;
                AppHaptics.selection(context);
                setState(() => _role = role);
              },
              child: Column(
                children: [
                  for (final role in ThemeColorRole.values)
                    RadioListTile<ThemeColorRole>(
                      value: role,
                      contentPadding: EdgeInsets.zero,
                      title: Text(s.role(role)),
                      subtitle: Text(s.roleUse(role)),
                      secondary: ColorDot(color: colors.of(role), size: 28),
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.md),
            AppColorPicker(
              key: ValueKey(_role),
              color: colors.of(_role),
              onChanged: _editColor,
              hueLabel: s.hue,
              shadeLabel: s.shade,
              hexLabel: s.hex,
              hexError: s.hexError,
            ),
            const SizedBox(height: AppSpace.md),
            Text(
              s.customizeNote,
              style: TextStyle(
                fontSize: AppFontSize.caption,
                height: 1.5,
                color: palette.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// «إلغاء» و«تطبيق المظهر» ثابتان أسفل الشاشة.
class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.strings,
    required this.onApply,
    required this.onCancel,
  });

  final AppearanceStrings strings;
  final VoidCallback? onApply;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.card,
        border: Border(top: BorderSide(color: palette.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.screen, vertical: AppSpace.md),
          child: Row(
            children: [
              TextButton(onPressed: onCancel, child: Text(strings.cancel)),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: FilledButton(
                  onPressed: onApply,
                  child: Text(strings.apply, textAlign: TextAlign.center),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// بطاقة طقم: لوحة عدّاد مصغّرة مرسومة بألوان الطقم نفسه.
class PaletteCard extends StatelessWidget {
  const PaletteCard({
    super.key,
    required this.name,
    required this.colors,
    required this.brightness,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final AppThemeColors colors;
  final Brightness brightness;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final page = Palette.of(context);
    final palette = Palette.resolve(colors, brightness);
    final accent = AppAccentColor.resolve(colors, palette);
    return Semantics(
      label: name,
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      excludeSemantics: true,
      onTap: onTap,
      child: MotionPress(
        scale: .98,
        child: AnimatedContainer(
          duration: AppMotion.duration(context, AppMotion.short),
          curve: AppMotion.standard,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: page.card,
            borderRadius: AppRadius.lgAll,
            border: Border.all(
              color: selected ? page.onPrimary : page.border,
              width: selected ? 2 : 1,
              strokeAlign: BorderSide.strokeAlignOutside,
            ),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: () {
                AppHaptics.selection(context);
                onTap();
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    height: 72,
                    color: palette.background,
                    padding: const EdgeInsets.all(AppSpace.md),
                    child: Row(
                      children: [
                        SizedBox.square(
                          dimension: 48,
                          child: CustomPaint(
                            painter: LiveGaugePainter(
                              value: 64,
                              min: 0,
                              max: 100,
                              color: palette.onPrimary,
                              trackColor: palette.border,
                              markerColor: palette.textMuted,
                              strokeWidth: 6,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpace.md),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _bar(palette.card, 16, palette.border),
                              const SizedBox(height: AppSpace.sm - 2),
                              _bar(accent.accentColor, 16),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.md, vertical: AppSpace.sm),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: AppFontSize.bodySmall,
                              fontWeight:
                                  selected ? FontWeight.w800 : FontWeight.w600,
                              color: page.text,
                            ),
                          ),
                        ),
                        Icon(
                          selected
                              ? Icons.check_circle_rounded
                              : Icons.circle_outlined,
                          size: 20,
                          color: selected ? page.onPrimary : page.textMuted,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bar(Color color, double height, [Color? border]) => Container(
        height: height,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(AppRadius.sm - 2),
          border: border == null ? null : Border.all(color: border),
        ),
      );
}

/// عيّنة من مكوّنات التطبيق الحقيقية بالألوان المختارة. لا تستجيب للمس.
class ThemePreviewCard extends StatelessWidget {
  const ThemePreviewCard({super.key, required this.strings});

  final AppearanceStrings strings;

  static const List<double> _samples = [82, 84, 83, 87, 89, 88, 91, 90, 92];

  @override
  Widget build(BuildContext context) {
    final s = strings;
    final palette = Palette.of(context);
    final caption =
        TextStyle(fontSize: AppFontSize.caption, color: palette.textMuted);
    return ExcludeSemantics(
      child: ExcludeFocus(
        child: IgnorePointer(
          child: Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.all(AppSpace.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              children: [
                                const LiveGauge(
                                  value: 2450,
                                  min: 0,
                                  max: 8000,
                                  valueText: '2450',
                                  unit: 'rpm',
                                ),
                                Text(s.rpm,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: caption),
                              ],
                            ),
                          ),
                          const SizedBox(width: AppSpace.lg),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const SensorSparkline(values: _samples),
                                const SizedBox(height: AppSpace.xs),
                                Text(s.chart,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: caption),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpace.md),
                      Wrap(
                        spacing: AppSpace.sm,
                        runSpacing: AppSpace.sm,
                        children: [
                          for (final tone in const [
                            StatusTone.healthy,
                            StatusTone.warning,
                            StatusTone.critical,
                          ])
                            _ToneChip(tone: tone, label: s.tone(tone)),
                        ],
                      ),
                      const SizedBox(height: AppSpace.md),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton(
                              onPressed: () {},
                              child: Text(s.sampleAction, maxLines: 1),
                            ),
                          ),
                          const SizedBox(width: AppSpace.sm),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () {},
                              child: Text(s.sampleSecondary, maxLines: 1),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: palette.border),
                MediaQuery.removePadding(
                  context: context,
                  removeBottom: true,
                  child: NavigationBar(
                    height: 64,
                    destinations: [
                      for (final (icon, label) in s.tabs)
                        NavigationDestination(icon: Icon(icon), label: label),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// شارة حالة: لون ثابت + أيقونة + نص، فلا يُعتمد على اللون وحده.
class _ToneChip extends StatelessWidget {
  const _ToneChip({required this.tone, required this.label});

  final StatusTone tone;
  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final color = tone.color(palette);
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.sm + 2, vertical: AppSpace.xs),
      decoration: BoxDecoration(
        color: palette.tint(color),
        borderRadius: AppRadius.pillAll,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(tone.icon, size: 16, color: color),
          const SizedBox(width: AppSpace.xs),
          Text(
            label,
            style: TextStyle(
              fontSize: AppFontSize.caption,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
