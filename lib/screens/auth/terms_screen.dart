import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../widgets/auth/auth_strings.dart';
import '../../widgets/common.dart';
import '../diagnostic_common.dart';

/// ملخص الشروط والخصوصية كما يعمل التطبيق فعلاً.
///
/// **مسودة**: النص القانوني النهائي يعتمده المالك قبل النشر، ويتغير معه
/// `RegistrationRequest.termsVersion`.
class TermsScreen extends StatelessWidget {
  const TermsScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const TermsScreen()));

  static const _ar = [
    (
      'ما نحفظه لحسابك',
      'اسم المستخدم والبريد ورقم الهاتف، وسياراتك برقم هيكلها، وسجلات الفحص '
          'والصيانة والرحلات والعداد. كلمة المرور تُحفظ مشفّرة باتجاه واحد ولا '
          'يستطيع أحد قراءتها.'
    ),
    (
      'من يراها',
      'أنت فقط. إن أضفت سيارة إلى أسطول، يرى مالكه ومن يمنحهم الصلاحية '
          'بياناتها بحسب صلاحية كل واحد.'
    ),
    (
      'الموقع',
      'مسارات الرحلات تُحفظ على الهاتف. لا يُشارك موقعك مع أسطول إلا إذا '
          'وافقت، ويمكنك إيقاف المشاركة في أي وقت.'
    ),
    (
      'حدود التشخيص',
      'نتائج التطبيق والذكاء الاصطناعي تساعدك على الفهم، ولا تغني عن فحص فني '
          'مختص. لا تستخدم التطبيق وأنت تقود.'
    ),
    (
      'استخدام الحساب',
      'لا تشارك كلمة مرورك. أضف إلى الأسطول من يعلم بذلك، وأبلغ السائق بما '
          'يُسجَّل عن سيارته.'
    ),
  ];

  static const _en = [
    (
      'What we keep for your account',
      'Your username, email and phone number, your cars with their VIN, and '
          'your scans, maintenance, trips and odometer. Your password is stored '
          'as a one-way hash that nobody can read.'
    ),
    (
      'Who can see it',
      'Only you. If you add a car to a fleet, its owner and the people they '
          'authorise can see that car’s data, within each person’s permissions.'
    ),
    (
      'Location',
      'Trip routes stay on the phone. Your location is shared with a fleet '
          'only if you agree, and you can stop sharing at any time.'
    ),
    (
      'Limits of diagnosis',
      'App and AI results help you understand your car. They do not replace '
          'an inspection by a technician. Do not use the app while driving.'
    ),
    (
      'Using your account',
      'Don’t share your password. Only add people to a fleet with their '
          'knowledge, and tell drivers what is recorded about their car.'
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final s = AuthStrings.of(context);
    final palette = Palette.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.terms)),
      body: ListView(
        padding: kScreenPadding,
        children: [
          DiagNotice(
            message: s.en
                ? 'Draft summary. The final legal text will be published '
                    'before release.'
                : 'ملخص أولي. يُنشر النص القانوني النهائي قبل إطلاق التطبيق.',
          ),
          for (final (title, body) in s.en ? _en : _ar) ...[
            const SizedBox(height: AppSpace.xl),
            Semantics(
              header: true,
              child: Text(title,
                  style: TextStyle(
                      fontSize: AppFontSize.title,
                      fontWeight: FontWeight.w800,
                      color: palette.text)),
            ),
            const SizedBox(height: AppSpace.xs),
            Text(body,
                style: TextStyle(
                    fontSize: AppFontSize.body,
                    height: 1.7,
                    color: palette.textMuted)),
          ],
        ],
      ),
    );
  }
}
