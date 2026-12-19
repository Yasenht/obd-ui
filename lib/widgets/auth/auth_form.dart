import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/credential_rules.dart';
import '../../theme/app_colors.dart';
import '../app_motion.dart';
import '../vehicle_picker.dart';
import 'auth_strings.dart';

/// هيكل شاشات الحساب: علامة التطبيق، وعنوان، ونموذج بعرض مقروء.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.title,
    required this.children,
    this.note,
    this.onBack,
    this.brand = false,
    this.actions = const [],
  });

  final String title;
  final String? note;
  final List<Widget> children;

  /// null = بلا رجوع (الشاشة هي الجذر).
  final VoidCallback? onBack;

  /// علامة DriveScope فوق العنوان: شاشة الدخول فقط.
  final bool brand;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final s = AuthStrings.of(context);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: onBack == null
            ? null
            : IconButton(
                tooltip: s.back,
                onPressed: onBack,
                icon: const BackButtonIcon()),
        actions: actions,
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(
              AppSpace.xl, AppSpace.sm, AppSpace.xl, AppSpace.xxxl),
          child: ContentConstraint(
            maxWidth: 460,
            child: AutofillGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (brand) ...[
                    const Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: _BrandMark()),
                    const SizedBox(height: AppSpace.xxl),
                  ],
                  Semantics(
                    header: true,
                    child: Text(title,
                        style: TextStyle(
                            fontSize: AppFontSize.headline,
                            fontWeight: FontWeight.w800,
                            height: 1.25,
                            color: palette.text)),
                  ),
                  if (note != null) ...[
                    const SizedBox(height: AppSpace.sm),
                    Text(note!,
                        style: TextStyle(
                            fontSize: AppFontSize.body,
                            height: 1.6,
                            color: palette.textMuted)),
                  ],
                  const SizedBox(height: AppSpace.xxl),
                  ...children,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark();

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final accent = AppAccentColor.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
              color: accent.accentColor, borderRadius: AppRadius.mdAll),
          child: Icon(Icons.directions_car_filled_rounded,
              color: accent.onAccentColor, size: AppSizes.iconLg),
        ),
        const SizedBox(width: AppSpace.md),
        Flexible(
          child: Text('DriveScope',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: AppFontSize.title,
                  fontWeight: FontWeight.w800,
                  color: palette.text)),
        ),
      ],
    );
  }
}

/// زر الإجراء الأساسي: يتعطل ويعرض التقدم أثناء الإرسال، فلا يُرسل مرتين.
class SubmitButton extends StatelessWidget {
  const SubmitButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.busyLabel,
  });

  final String label;
  final String? busyLabel;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: busy ? null : onPressed,
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        child: busy
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2)),
                  if (busyLabel != null) ...[
                    const SizedBox(width: AppSpace.md),
                    Flexible(child: Text(busyLabel!)),
                  ],
                ],
              )
            : Text(label, textAlign: TextAlign.center),
      );
}

/// رسالة خطأ أو نجاح فوق الزر، يقرؤها قارئ الشاشة عند ظهورها.
class FormMessage extends StatelessWidget {
  const FormMessage(this.text, {super.key, this.tone = StatusTone.critical});

  final String? text;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final color = tone.color(palette);
    final text = this.text;
    return AnimatedSize(
      duration: AppMotion.sizeDuration(context, AppMotion.short),
      curve: AppMotion.standard,
      alignment: Alignment.topCenter,
      child: text == null
          ? const SizedBox(width: double.infinity)
          : Semantics(
              liveRegion: true,
              child: Container(
                margin: const EdgeInsets.only(bottom: AppSpace.lg),
                padding: const EdgeInsets.all(AppSpace.md),
                decoration: BoxDecoration(
                  color: palette.tint(color, .08),
                  borderRadius: AppRadius.mdAll,
                  border: Border.all(color: color.withValues(alpha: .28)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(tone.icon, size: 18, color: color),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Text(text,
                          style: TextStyle(
                              fontSize: AppFontSize.bodySmall,
                              height: 1.5,
                              color: palette.text)),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

/// «جارٍ الاتصال بالخادم…» حين يطول استيقاظه. لا خطأ قبل انتهاء المهلة.
class ServerWakeNotice extends StatelessWidget {
  const ServerWakeNotice(this.waking, {super.key});

  final ValueListenable<bool> waking;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: waking,
        builder: (context, slow, _) => FormMessage(
            slow ? AuthStrings.of(context).waking : null,
            tone: StatusTone.info),
      );
}

/// حقل نص لاتيني (اسم مستخدم، بريد): من اليسار في اللغتين.
class CredentialField extends StatelessWidget {
  const CredentialField({
    super.key,
    required this.controller,
    required this.label,
    this.error,
    this.helper,
    this.icon,
    this.suffix,
    this.keyboard,
    this.autofill = const [],
    this.action = TextInputAction.next,
    this.onChanged,
    this.onSubmitted,
    this.latin = true,
    this.maxLines = 1,
    this.enabled = true,
  });

  final TextEditingController controller;
  final String label;
  final String? error;
  final String? helper;
  final IconData? icon;
  final Widget? suffix;
  final TextInputType? keyboard;
  final List<String> autofill;
  final TextInputAction action;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onSubmitted;
  final bool latin;
  final int maxLines;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.lg),
        child: TextField(
          controller: controller,
          enabled: enabled,
          keyboardType: keyboard,
          textDirection: latin ? TextDirection.ltr : null,
          textInputAction: maxLines > 1 ? TextInputAction.newline : action,
          maxLines: maxLines,
          autocorrect: !latin,
          enableSuggestions: !latin,
          autofillHints: autofill,
          onChanged: onChanged,
          onSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
          decoration: InputDecoration(
            labelText: label,
            errorText: error,
            errorMaxLines: 3,
            helperText: helper,
            helperMaxLines: 3,
            prefixIcon: icon == null ? null : Icon(icon, size: 20),
            suffixIcon: suffix,
          ),
        ),
      );
}

/// حقل كلمة مرور بإظهار وإخفاء. لا اقتراحات ولا تصحيح ولا حفظ في الحالة.
class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    required this.label,
    this.error,
    this.isNew = false,
    this.action = TextInputAction.next,
    this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final String? error;
  final bool isNew;
  final TextInputAction action;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onSubmitted;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    final s = AuthStrings.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.lg),
      child: TextField(
        controller: widget.controller,
        obscureText: _hidden,
        textDirection: TextDirection.ltr,
        autocorrect: false,
        enableSuggestions: false,
        keyboardType: TextInputType.visiblePassword,
        textInputAction: widget.action,
        inputFormatters: [
          LengthLimitingTextInputFormatter(CredentialRules.passwordMax),
        ],
        autofillHints: [
          widget.isNew ? AutofillHints.newPassword : AutofillHints.password,
        ],
        onChanged: widget.onChanged,
        onSubmitted:
            widget.onSubmitted == null ? null : (_) => widget.onSubmitted!(),
        decoration: InputDecoration(
          labelText: widget.label,
          errorText: widget.error,
          errorMaxLines: 3,
          prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
          suffixIcon: IconButton(
            tooltip: _hidden ? s.showPassword : s.hidePassword,
            onPressed: () => setState(() => _hidden = !_hidden),
            icon: Icon(
                _hidden
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                size: 20),
          ),
        ),
      ),
    );
  }
}

/// قوة كلمة المرور: أربع خانات ونص، لا لون وحده.
class PasswordStrengthMeter extends StatelessWidget {
  const PasswordStrengthMeter(
      {super.key, required this.password, this.username = ''});

  final String password;
  final String username;

  @override
  Widget build(BuildContext context) {
    final s = AuthStrings.of(context);
    final palette = Palette.of(context);
    final value = CredentialRules.strength(password, username: username);
    final tone = switch (value) {
      PasswordStrength.weak => palette.error,
      PasswordStrength.fair => palette.warning,
      _ => palette.success,
    };
    final empty = password.isEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.lg),
      child: Semantics(
        label: s.strengthLabel,
        value: empty ? null : s.strength(value),
        excludeSemantics: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                for (final step in PasswordStrength.values) ...[
                  if (step.index > 0) const SizedBox(width: AppSpace.xs),
                  Expanded(
                    child: AnimatedContainer(
                      duration: AppMotion.duration(context, AppMotion.short),
                      height: 4,
                      decoration: BoxDecoration(
                        color: !empty && step.index <= value.index
                            ? tone
                            : palette.border,
                        borderRadius: AppRadius.pillAll,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: AppSpace.xs + 2),
            Text(
              empty ? s.strengthTip : s.strength(value),
              style: TextStyle(
                  fontSize: AppFontSize.caption,
                  fontWeight: empty ? FontWeight.w400 : FontWeight.w700,
                  color: empty ? palette.textMuted : tone),
            ),
          ],
        ),
      ),
    );
  }
}

/// رقم هاتف دولي: رمز الدولة من قائمة قابلة للبحث، والرقم المحلي.
class PhoneField extends StatelessWidget {
  const PhoneField({
    super.key,
    required this.controller,
    required this.dial,
    required this.onDial,
    this.error,
    this.onChanged,
  });

  final TextEditingController controller;
  final DialCode dial;
  final ValueChanged<DialCode> onDial;
  final String? error;
  final ValueChanged<String>? onChanged;

  Future<void> _pick(BuildContext context) async {
    final s = AuthStrings.of(context);
    final outcome = await showVehicleItemPickerSheet<DialCode>(
      context,
      title: s.countryCode,
      icon: Icons.public_rounded,
      selected: dial,
      sections: [
        VehiclePickerSection(items: [
          for (final item in kDialCodes)
            VehiclePickerItem(
              value: item,
              label: s.en ? item.en : item.ar,
              subtitle: '\u2066${item.code}\u2069',
              searchTerms: [item.en, item.ar, item.iso, item.code],
            ),
        ]),
      ],
    );
    if (outcome?.value case final value?) onDial(value);
  }

  @override
  Widget build(BuildContext context) {
    final s = AuthStrings.of(context);
    final palette = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.lg),
      // الرقم الدولي يُقرأ من اليسار في اللغتين.
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: TextField(
          controller: controller,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.telephoneNumberNational],
          onChanged: onChanged,
          decoration: InputDecoration(
            label: Directionality(
                textDirection: s.en ? TextDirection.ltr : TextDirection.rtl,
                child: Text(s.phone)),
            error: error == null
                ? null
                : Text(error!,
                    textDirection: s.en ? TextDirection.ltr : TextDirection.rtl,
                    style: TextStyle(
                        color: palette.error,
                        fontSize: AppFontSize.caption,
                        fontWeight: FontWeight.w600)),
            prefixIcon: Semantics(
              button: true,
              label: '${s.countryCode}: ${s.en ? dial.en : dial.ar}',
              excludeSemantics: true,
              child: InkWell(
                key: const ValueKey('phone-country'),
                borderRadius: AppRadius.mdAll,
                onTap: () => unawaited(_pick(context)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(dial.code,
                          style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: palette.text)),
                      Icon(Icons.arrow_drop_down_rounded,
                          color: palette.textMuted),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// ست خانات لرمز التحقق فوق حقل واحد حقيقي.
///
/// حقل واحد لا ستة: اللصق والتعبئة التلقائية من النظام وقارئ الشاشة تعمل كما
/// هي، والانتقال بين الخانات نتيجة طبيعية للكتابة.
class OtpCodeField extends StatefulWidget {
  const OtpCodeField({
    super.key,
    required this.controller,
    required this.onCompleted,
    this.enabled = true,
    this.hasError = false,
  });

  final TextEditingController controller;
  final ValueChanged<String> onCompleted;
  final bool enabled;
  final bool hasError;

  @override
  State<OtpCodeField> createState() => _OtpCodeFieldState();
}

class _OtpCodeFieldState extends State<OtpCodeField> {
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_changed);
    widget.controller.addListener(_changed);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _focus.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final accent = AppAccentColor.of(context);
    final code = widget.controller.text;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Stack(
        alignment: Alignment.center,
        children: [
          ExcludeSemantics(
            child: Row(
              children: [
                for (var i = 0; i < CredentialRules.otpLength; i++) ...[
                  if (i > 0)
                    SizedBox(width: i == 3 ? AppSpace.lg : AppSpace.sm),
                  Expanded(
                    child: AnimatedContainer(
                      duration: AppMotion.duration(context, AppMotion.quick),
                      height: 58,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: palette.surface,
                        borderRadius: AppRadius.mdAll,
                        border: Border.all(
                          width: _focus.hasFocus && i == code.length ? 2 : 1,
                          color: widget.hasError
                              ? palette.error
                              : _focus.hasFocus && i == code.length
                                  ? accent.accentForegroundColor
                                  : palette.border,
                        ),
                      ),
                      child: Text(
                        i < code.length ? code[i] : '',
                        textScaler: MediaQuery.textScalerOf(context)
                            .clamp(maxScaleFactor: 1.3),
                        style: TextStyle(
                            fontSize: AppFontSize.headline,
                            fontWeight: FontWeight.w800,
                            color: palette.text),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Positioned.fill(
            child: TextField(
              key: const ValueKey('otp-input'),
              controller: widget.controller,
              focusNode: _focus,
              autofocus: true,
              enabled: widget.enabled,
              showCursor: false,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              enableInteractiveSelection: true,
              style: const TextStyle(color: Colors.transparent),
              inputFormatters: [const _OtpFormatter()],
              onChanged: (value) {
                if (value.length == CredentialRules.otpLength) {
                  widget.onCompleted(value);
                }
              },
              decoration: InputDecoration(
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                labelText: AuthStrings.of(context).codeLabel,
                labelStyle: const TextStyle(color: Colors.transparent),
                floatingLabelStyle: const TextStyle(color: Colors.transparent),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// أرقام فقط، عربية أو لاتينية، ويقبل لصق نص فيه الرمز («رمزك 583 921»).
class _OtpFormatter extends TextInputFormatter {
  const _OtpFormatter();

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = CredentialRules.latinDigits(newValue.text)
        .replaceAll(RegExp(r'[^0-9]'), '');
    final code = digits.length > CredentialRules.otpLength
        ? digits.substring(0, CredentialRules.otpLength)
        : digits;
    return TextEditingValue(
        text: code, selection: TextSelection.collapsed(offset: code.length));
  }
}
