/// قواعد إدخال الحساب في التطبيق. للمساعدة أثناء الكتابة فقط: الخادم يعيد
/// التحقق من كل شيء ويحسم التفرد.
library;

import 'dart:math';

enum CredentialIssue {
  required,
  usernameFormat,
  emailFormat,
  phoneFormat,
  passwordShort,
  passwordWeak,
  passwordMismatch,
  passwordSame,
}

enum PasswordStrength { weak, fair, good, strong }

abstract final class CredentialRules {
  static const int passwordMin = 10;
  static const int passwordMax = 128;
  static const int otpLength = 6;

  static final RegExp _username = RegExp(r'^[a-z][a-z0-9._]{2,29}$');
  static final RegExp _email =
      RegExp(r'^[^\s@<>,;:"()\[\]\\]+@([a-zA-Z0-9-]+\.)+[a-zA-Z]{2,}$');
  static final RegExp _phone = RegExp(r'^\+[1-9][0-9]{7,14}$');

  /// الأرقام العربية والفارسية إلى لاتينية.
  static String latinDigits(String text) => String.fromCharCodes([
        for (final c in text.runes)
          if (c >= 0x0660 && c <= 0x0669)
            c - 0x0660 + 0x30
          else if (c >= 0x06F0 && c <= 0x06F9)
            c - 0x06F0 + 0x30
          else
            c,
      ]);

  static String username(String text) => text.trim().toLowerCase();

  /// رقم E.164 من رمز الدولة والرقم المحلي (يُحذف صفر البداية).
  static String phone(String dialCode, String local) {
    final digits = latinDigits(local).replaceAll(RegExp(r'[\s\-().]'), '');
    if (digits.startsWith('+')) return digits;
    if (digits.startsWith('00')) return '+${digits.substring(2)}';
    return '$dialCode${digits.replaceFirst(RegExp(r'^0+'), '')}';
  }

  static CredentialIssue? checkUsername(String text) => text.trim().isEmpty
      ? CredentialIssue.required
      : _username.hasMatch(username(text))
          ? null
          : CredentialIssue.usernameFormat;

  static CredentialIssue? checkEmail(String text, {bool optional = false}) {
    final value = text.trim();
    if (value.isEmpty) return optional ? null : CredentialIssue.required;
    return value.length <= 254 && _email.hasMatch(value)
        ? null
        : CredentialIssue.emailFormat;
  }

  static CredentialIssue? checkPhone(String dialCode, String local,
      {bool optional = false}) {
    if (local.trim().isEmpty) {
      return optional ? null : CredentialIssue.required;
    }
    return _phone.hasMatch(phone(dialCode, local))
        ? null
        : CredentialIssue.phoneFormat;
  }

  static const Set<String> _common = {
    'password',
    'qwerty',
    'qwertyuiop',
    '123456',
    '1234567890',
    'iloveyou',
    'admin',
    'welcome',
    'drivescope',
    'letmein',
  };

  /// تقدير سريع: الطول أولاً، ثم التنوع. كلمة شائعة أو تكرار أو اسم المستخدم
  /// داخلها تُضعفها مهما طالت.
  static PasswordStrength strength(String password, {String username = ''}) {
    final lower = password.toLowerCase();
    final name = username.trim().toLowerCase();
    final base = lower.replaceAll(RegExp(r'[^a-z0-9]'), '');
    final unique = password.runes.toSet().length;
    if (password.length < passwordMin ||
        unique < 5 ||
        (name.length >= 3 && lower.contains(name)) ||
        _common.any(
            (word) => base.length - word.length <= 4 && base.contains(word))) {
      return PasswordStrength.weak;
    }
    final kinds = [
      RegExp(r'[a-z]'),
      RegExp(r'[A-Z]'),
      RegExp(r'[0-9]'),
      RegExp(r'[^a-zA-Z0-9]'),
    ].where((kind) => kind.hasMatch(password)).length;
    final score = password.length + kinds * 2 + min(unique, 12) ~/ 3;
    return score >= 26
        ? PasswordStrength.strong
        : score >= 20
            ? PasswordStrength.good
            : PasswordStrength.fair;
  }

  static CredentialIssue? checkNewPassword(String password,
      {String username = ''}) {
    if (password.isEmpty) return CredentialIssue.required;
    if (password.length < passwordMin) return CredentialIssue.passwordShort;
    return strength(password, username: username) == PasswordStrength.weak
        ? CredentialIssue.passwordWeak
        : null;
  }

  /// رمز دعوة عضو الأسطول، بلا شرطات وبأحرف كبيرة كما يحسبه الخادم.
  static String invitationCode(String input) =>
      latinDigits(input).toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');

  static const int invitationLength = 10;

  /// كلمة مرور مؤقتة عشوائية بلا أحرف تتشابه (0/O، 1/l/I).
  static String temporaryPassword([Random? random]) {
    final source = random ?? Random.secure();
    const letters = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKMNPQRSTUVWXYZ23456789';
    String part() =>
        List.generate(4, (_) => letters[source.nextInt(letters.length)]).join();
    return '${part()}-${part()}-${part()}';
  }
}

/// رمز دولة للهاتف.
typedef DialCode = ({String iso, String code, String ar, String en});

const List<DialCode> kDialCodes = [
  (iso: 'LY', code: '+218', ar: 'ليبيا', en: 'Libya'),
  (iso: 'SA', code: '+966', ar: 'السعودية', en: 'Saudi Arabia'),
  (iso: 'AE', code: '+971', ar: 'الإمارات', en: 'United Arab Emirates'),
  (iso: 'EG', code: '+20', ar: 'مصر', en: 'Egypt'),
  (iso: 'TN', code: '+216', ar: 'تونس', en: 'Tunisia'),
  (iso: 'DZ', code: '+213', ar: 'الجزائر', en: 'Algeria'),
  (iso: 'MA', code: '+212', ar: 'المغرب', en: 'Morocco'),
  (iso: 'SD', code: '+249', ar: 'السودان', en: 'Sudan'),
  (iso: 'JO', code: '+962', ar: 'الأردن', en: 'Jordan'),
  (iso: 'PS', code: '+970', ar: 'فلسطين', en: 'Palestine'),
  (iso: 'LB', code: '+961', ar: 'لبنان', en: 'Lebanon'),
  (iso: 'SY', code: '+963', ar: 'سوريا', en: 'Syria'),
  (iso: 'IQ', code: '+964', ar: 'العراق', en: 'Iraq'),
  (iso: 'KW', code: '+965', ar: 'الكويت', en: 'Kuwait'),
  (iso: 'QA', code: '+974', ar: 'قطر', en: 'Qatar'),
  (iso: 'BH', code: '+973', ar: 'البحرين', en: 'Bahrain'),
  (iso: 'OM', code: '+968', ar: 'عُمان', en: 'Oman'),
  (iso: 'YE', code: '+967', ar: 'اليمن', en: 'Yemen'),
  (iso: 'MR', code: '+222', ar: 'موريتانيا', en: 'Mauritania'),
  (iso: 'SO', code: '+252', ar: 'الصومال', en: 'Somalia'),
  (iso: 'DJ', code: '+253', ar: 'جيبوتي', en: 'Djibouti'),
  (iso: 'KM', code: '+269', ar: 'جزر القمر', en: 'Comoros'),
  (iso: 'TR', code: '+90', ar: 'تركيا', en: 'Türkiye'),
  (iso: 'IR', code: '+98', ar: 'إيران', en: 'Iran'),
  (iso: 'PK', code: '+92', ar: 'باكستان', en: 'Pakistan'),
  (iso: 'IN', code: '+91', ar: 'الهند', en: 'India'),
  (iso: 'BD', code: '+880', ar: 'بنغلاديش', en: 'Bangladesh'),
  (iso: 'PH', code: '+63', ar: 'الفلبين', en: 'Philippines'),
  (iso: 'ID', code: '+62', ar: 'إندونيسيا', en: 'Indonesia'),
  (iso: 'MY', code: '+60', ar: 'ماليزيا', en: 'Malaysia'),
  (iso: 'SG', code: '+65', ar: 'سنغافورة', en: 'Singapore'),
  (iso: 'CN', code: '+86', ar: 'الصين', en: 'China'),
  (iso: 'JP', code: '+81', ar: 'اليابان', en: 'Japan'),
  (iso: 'KR', code: '+82', ar: 'كوريا الجنوبية', en: 'South Korea'),
  (
    iso: 'US',
    code: '+1',
    ar: 'الولايات المتحدة وكندا',
    en: 'United States & Canada'
  ),
  (iso: 'GB', code: '+44', ar: 'بريطانيا', en: 'United Kingdom'),
  (iso: 'DE', code: '+49', ar: 'ألمانيا', en: 'Germany'),
  (iso: 'FR', code: '+33', ar: 'فرنسا', en: 'France'),
  (iso: 'IT', code: '+39', ar: 'إيطاليا', en: 'Italy'),
  (iso: 'ES', code: '+34', ar: 'إسبانيا', en: 'Spain'),
  (iso: 'PT', code: '+351', ar: 'البرتغال', en: 'Portugal'),
  (iso: 'NL', code: '+31', ar: 'هولندا', en: 'Netherlands'),
  (iso: 'BE', code: '+32', ar: 'بلجيكا', en: 'Belgium'),
  (iso: 'CH', code: '+41', ar: 'سويسرا', en: 'Switzerland'),
  (iso: 'AT', code: '+43', ar: 'النمسا', en: 'Austria'),
  (iso: 'SE', code: '+46', ar: 'السويد', en: 'Sweden'),
  (iso: 'NO', code: '+47', ar: 'النرويج', en: 'Norway'),
  (iso: 'DK', code: '+45', ar: 'الدنمارك', en: 'Denmark'),
  (iso: 'FI', code: '+358', ar: 'فنلندا', en: 'Finland'),
  (iso: 'IE', code: '+353', ar: 'أيرلندا', en: 'Ireland'),
  (iso: 'MT', code: '+356', ar: 'مالطا', en: 'Malta'),
  (iso: 'GR', code: '+30', ar: 'اليونان', en: 'Greece'),
  (iso: 'CY', code: '+357', ar: 'قبرص', en: 'Cyprus'),
  (iso: 'PL', code: '+48', ar: 'بولندا', en: 'Poland'),
  (iso: 'CZ', code: '+420', ar: 'التشيك', en: 'Czechia'),
  (iso: 'HU', code: '+36', ar: 'المجر', en: 'Hungary'),
  (iso: 'RO', code: '+40', ar: 'رومانيا', en: 'Romania'),
  (iso: 'BG', code: '+359', ar: 'بلغاريا', en: 'Bulgaria'),
  (iso: 'RS', code: '+381', ar: 'صربيا', en: 'Serbia'),
  (iso: 'BA', code: '+387', ar: 'البوسنة', en: 'Bosnia & Herzegovina'),
  (iso: 'UA', code: '+380', ar: 'أوكرانيا', en: 'Ukraine'),
  (iso: 'RU', code: '+7', ar: 'روسيا وكازاخستان', en: 'Russia & Kazakhstan'),
  (iso: 'NG', code: '+234', ar: 'نيجيريا', en: 'Nigeria'),
  (iso: 'GH', code: '+233', ar: 'غانا', en: 'Ghana'),
  (iso: 'NE', code: '+227', ar: 'النيجر', en: 'Niger'),
  (iso: 'TD', code: '+235', ar: 'تشاد', en: 'Chad'),
  (iso: 'ML', code: '+223', ar: 'مالي', en: 'Mali'),
  (iso: 'SN', code: '+221', ar: 'السنغال', en: 'Senegal'),
  (iso: 'ET', code: '+251', ar: 'إثيوبيا', en: 'Ethiopia'),
  (iso: 'ER', code: '+291', ar: 'إريتريا', en: 'Eritrea'),
  (iso: 'KE', code: '+254', ar: 'كينيا', en: 'Kenya'),
  (iso: 'ZA', code: '+27', ar: 'جنوب أفريقيا', en: 'South Africa'),
  (iso: 'BR', code: '+55', ar: 'البرازيل', en: 'Brazil'),
  (iso: 'AR', code: '+54', ar: 'الأرجنتين', en: 'Argentina'),
  (iso: 'MX', code: '+52', ar: 'المكسيك', en: 'Mexico'),
  (iso: 'AU', code: '+61', ar: 'أستراليا', en: 'Australia'),
  (iso: 'NZ', code: '+64', ar: 'نيوزيلندا', en: 'New Zealand'),
];
