import 'package:flutter/widgets.dart';

import '../../controllers/auth_controller.dart'
    show SignOutReason, kAuthRequired;
import '../../models/credential_rules.dart';
import '../../services/health_backend_api.dart';
import '../../services/vehicle_claim_service.dart' show VehicleClaimState;

/// نصوص الحساب بالعربية والإنجليزية.
class AuthStrings {
  const AuthStrings._(this.en);

  final bool en;

  static AuthStrings of(BuildContext context) =>
      AuthStrings._(Localizations.maybeLocaleOf(context)?.languageCode == 'en');

  String _t(String ar, String english) => en ? english : ar;

  // ---- الترحيب ----
  String get welcomeTitle => _t('أضاءت لمبة المحرك؟\nاعرف العطل قبل الورشة',
      'Check-engine light on?\nKnow the fault first');
  String get welcomeNote => _t(
      'يقرأ DriveScope أكواد الأعطال من سيارتك ويشرحها لك بالعربية.',
      'DriveScope reads the fault codes from your car and explains them.');
  String get welcomeDrag => _t('اسحب للبدء', 'Drag to start');
  String get welcomeStart => _t('ابدأ', 'Start');
  String get welcomeHow =>
      _t('اسحب السيارة إلى اليسار', 'Drag the car to the left');
  String get partEngine => _t('المحرك', 'Engine');
  String get partGearbox => _t('ناقل الحركة', 'Gearbox');
  String get partBrakes => _t('المكابح', 'Brakes');
  String get partExhaust => _t('الانبعاثات', 'Emissions');

  // ---- الدخول ----
  String get login => _t('تسجيل الدخول', 'Sign in');
  String get loginNote => _t('سياراتك وأسطولك في حساب واحد.',
      'Your cars and your fleet in one account.');
  String get username => _t('اسم المستخدم', 'Username');
  String get usernameHelp => _t('أحرف إنجليزية صغيرة وأرقام، من 3 إلى 30.',
      '3 to 30 lowercase letters and digits.');
  String get password => _t('كلمة المرور', 'Password');
  String get showPassword => _t('إظهار كلمة المرور', 'Show password');
  String get hidePassword => _t('إخفاء كلمة المرور', 'Hide password');
  String get remember => _t('أبقني مسجّل الدخول', 'Keep me signed in');
  String get rememberNote => _t('على هذا الهاتف فقط. لا تُحفظ كلمة المرور.',
      'On this phone only. Your password is never saved.');
  String get waking => _t('جارٍ الاتصال بالخادم… قد يستغرق دقيقة.',
      'Connecting to the server… this can take a minute.');
  String retryIn(String time) =>
      _t('أعد المحاولة بعد $time', 'Try again in $time');
  String get forgot => _t('نسيت كلمة المرور؟', 'Forgot password?');
  String get createAccount => _t('إنشاء حساب', 'Create account');
  String get noAccount => _t('ليس لديك حساب؟', 'No account yet?');
  String get haveAccount => _t('لديك حساب؟', 'Already have an account?');
  String get verifiedNow => _t('تم تأكيد بريدك. سجّل الدخول الآن.',
      'Your email is confirmed. Sign in now.');
  String get passwordResetNow => _t('تم تغيير كلمة المرور. سجّل الدخول بها.',
      'Your password was changed. Sign in with it.');

  // ---- إنشاء الحساب ----
  String get registerNote => _t('حساب شخصي لسياراتك، ويمكنك إنشاء أسطول منه.',
      'A personal account for your cars. You can create a fleet from it.');
  String get email => _t('البريد الإلكتروني', 'Email');
  String get phone => _t('رقم الهاتف', 'Phone number');
  String get countryCode => _t('رمز الدولة', 'Country code');
  String get confirmPassword => _t('تأكيد كلمة المرور', 'Confirm password');
  String get usernameFree => _t('اسم المستخدم متاح', 'Username is available');
  String get usernameTaken => _t('اسم المستخدم مستخدم', 'Username is taken');
  String get checking => _t('جارٍ التحقق…', 'Checking…');
  String get accept => _t('أوافق على شروط الخدمة وسياسة الخصوصية',
      'I accept the Terms of Service and Privacy Policy');
  String get read => _t('قراءة', 'Read');
  String get terms => _t('الشروط والخصوصية', 'Terms and privacy');
  String get mustAccept => _t('يلزم قبول الشروط لإنشاء الحساب.',
      'You must accept the terms to create an account.');
  String strength(PasswordStrength value) => switch (value) {
        PasswordStrength.weak => _t('ضعيفة', 'Weak'),
        PasswordStrength.fair => _t('مقبولة', 'Fair'),
        PasswordStrength.good => _t('جيدة', 'Good'),
        PasswordStrength.strong => _t('قوية', 'Strong'),
      };
  String get strengthLabel => _t('قوة كلمة المرور', 'Password strength');
  String get strengthTip => _t('جملة قصيرة تتذكرها أقوى من رموز كثيرة.',
      'A short phrase you remember beats a few odd symbols.');

  // ---- رمز التحقق ----
  String get verifyTitle => _t('أدخل رمز التحقق', 'Enter the code');
  String sentTo(String? email) => email == null
      ? _t(
          'إن كان الحساب موجوداً وبريده مؤكداً، فستصلك رسالة فيها رمز من 6 أرقام.',
          'If the account exists and its email is confirmed, a 6-digit code is '
              'on its way.')
      : _t('أرسلنا رمزاً من 6 أرقام إلى', 'We sent a 6-digit code to');
  String get codeLabel => _t('رمز التحقق من 6 أرقام', '6-digit code');
  String get verify => _t('تأكيد', 'Confirm');
  String get verifying => _t('جارٍ التحقق…', 'Checking…');
  String get resend => _t('إرسال رمز جديد', 'Send a new code');
  String resendIn(String time) => _t('رمز جديد بعد $time', 'New code in $time');
  String get codeSent => _t('أُرسل رمز جديد. الرمز السابق لم يعد صالحاً.',
      'A new code was sent. The old one no longer works.');
  String get codeExpired => _t('انتهت صلاحية الرمز. اطلب رمزاً جديداً.',
      'The code has expired. Ask for a new one.');
  String get wrongEmail => _t('تعديل البريد الإلكتروني', 'Change the email');
  String get newEmail => _t('البريد الصحيح', 'Correct email');
  String get sendCode => _t('إرسال الرمز', 'Send code');
  String get checkSpam => _t('لم تصل؟ راجع مجلد الرسائل غير المرغوبة.',
      'Not there? Check your spam folder.');
  String get codeTomorrow => _t('إن لم يصل الرمز، حاول مجدداً غداً.',
      'If the code does not arrive, try again tomorrow.');
  String get verified => _t('تم التأكيد', 'Confirmed');

  // ---- الاستعادة ----
  String get recoverTitle => _t('استعادة كلمة المرور', 'Reset your password');
  String get recoverNote => _t(
      'اكتب اسم المستخدم أو بريدك المؤكد. حسابات السائقين بلا بريد يعيد ضبطها '
          'مالك الأسطول.',
      'Enter your username or confirmed email. A driver account without email '
          'is reset by the fleet owner.');
  String get identifier => _t('اسم المستخدم أو البريد', 'Username or email');
  String get newPassword => _t('كلمة مرور جديدة', 'New password');
  String get newPasswordNote => _t('سيُسجَّل خروج حسابك من كل الأجهزة الأخرى.',
      'Your other devices will be signed out.');
  String get savePassword => _t('حفظ كلمة المرور', 'Save password');
  String get currentPassword => _t('كلمة المرور الحالية', 'Current password');
  String get temporaryPassword =>
      _t('كلمة المرور المؤقتة', 'Temporary password');
  String get firstLoginTitle => _t('اختر كلمة مرورك', 'Choose your password');
  String get firstLoginNote => _t(
      'دخلت بكلمة مرور مؤقتة. اختر كلمة لا يعرفها غيرك، ولا حتى مالك الأسطول.',
      'You signed in with a temporary password. Choose one nobody else knows, '
          'not even the fleet owner.');

  // ---- الدعوة ----
  String get haveInvitation => _t(
      'لدي دعوة من مدير الأسطول', 'I have an invitation from my fleet manager');
  String get invitationTitle => _t('لدي دعوة', 'I have an invitation');
  String get invitationNote => _t(
      'اكتب اسم المستخدم والرمز اللذين أعطاك إياهما المدير، ثم اختر كلمة مرورك.',
      'Enter the username and code your manager gave you, then choose your '
          'password.');
  String get invitationCode => _t('رمز الدعوة', 'Invitation code');
  String get invitationCodeLength => _t(
      'الرمز ${CredentialRules.invitationLength} أحرف وأرقام',
      'The code has ${CredentialRules.invitationLength} letters and digits');
  String get activateAccount =>
      _t('تفعيل الحساب والدخول', 'Activate and sign in');
  String invitationError(HealthApiException error) =>
      error.isEndpointUnavailable
          ? _t(
              'الدعوات غير متاحة على الخادم بعد. أعد المحاولة لاحقاً.',
              'Invitations are not available on the server yet. Try again '
                  'later.')
          : this.error(error);

  String get changePassword => _t('تغيير كلمة المرور', 'Change password');
  String get passwordChanged => _t('تم تغيير كلمة المرور', 'Password changed');

  // ---- الحساب ----
  String get account => _t('الحساب', 'Account');
  String get accountSignedOut => _t('سجّل الدخول لإدارة حسابك وأسطولك',
      'Sign in to manage your account and fleet');
  String get profile => _t('بياناتي', 'My details');
  String get displayName => _t('الاسم', 'Name');
  String get save => _t('حفظ', 'Save');
  String get saved => _t('حُفظت التغييرات', 'Changes saved');
  String get emailConfirmed => _t('مؤكد', 'Confirmed');
  String get emailUnconfirmed => _t('غير مؤكد', 'Not confirmed');
  String get noEmail => _t('لا بريد مسجّل', 'No email on file');
  String get security => _t('الأمان', 'Security');
  String get sessions => _t('الأجهزة المسجّل دخولها', 'Signed-in devices');
  String get sessionsNote => _t(
      'أنهِ دخول أي جهاز لا تعرفه، ثم غيّر كلمة المرور.',
      'Sign out any device you don’t recognise, then change your password.');
  String get thisDevice => _t('هذا الجهاز', 'This device');
  String get unknownDevice => _t('جهاز غير معروف', 'Unknown device');
  String lastActive(String when) => _t('آخر نشاط: $when', 'Last active: $when');
  String get endSession => _t('إنهاء الدخول', 'Sign out');
  String get endSessionAsk =>
      _t('إنهاء دخول هذا الجهاز؟', 'Sign out this device?');
  String get sessionEnded => _t('أُنهي دخول الجهاز', 'Device signed out');
  String get logout => _t('تسجيل الخروج', 'Sign out');
  String get logoutAsk => _t('تسجيل الخروج؟', 'Sign out?');
  String logoutMessage(int pending) => pending == 0
      ? _t(
          'تبقى بياناتك محفوظة لحسابك، ولا تظهر حتى تسجّل الدخول من جديد.',
          'Your data stays with your account and is hidden until you sign in '
              'again.')
      : _t(
          'لم يصل $pending من سجلاتك إلى الخادم بعد. تبقى محفوظة لحسابك على '
              'هذا الهاتف وتُرسل عند دخولك التالي.',
          '$pending of your records have not reached the server yet. They stay '
              'on this phone for your account and are sent when you sign in '
              'again.');
  String get eraseOnLogout =>
      _t('امسح بياناتي من هذا الهاتف', 'Erase my data from this phone');
  String get eraseOnLogoutNote => _t(
      'السيارات والرحلات ومساراتها والسجلات. ما وصل منها إلى الخادم يبقى في '
          'حسابك. مسارات الرحلات محفوظة على هذا الهاتف فقط ولا تعود.',
      'Cars, trips, their routes and records. What reached the server stays in '
          'your account. Trip routes exist only on this phone and can’t be '
          'brought back.');
  String erasePending(int pending) => _t(
      'سجلات لم تصل إلى الخادم بعد: $pending. إن مسحتها الآن ضاعت نهائياً.',
      'Records not on the server yet: $pending. Erasing now loses them for '
          'good.');
  String get logoutAll => _t('الخروج من كل الأجهزة', 'Sign out everywhere');
  String get logoutAllMessage => _t(
      'سيُسجَّل خروجك من هذا الهاتف ومن كل جهاز آخر.',
      'You will be signed out on this phone and every other device.');
  String get deleteAccount => _t('حذف الحساب', 'Delete account');
  String get deleteAccountAsk =>
      _t('حذف حسابك نهائياً؟', 'Delete your account for good?');
  String get deleteAccountMessage => _t(
      'يُحذف حسابك وسياراتك الشخصية وسجلاتها ورحلاتها من الخادم، وتُمسح بيانات '
          'حسابك من هذا الهاتف. لا يمكن التراجع. سجلات سيارات الأسطول تبقى '
          'لمالك الأسطول.',
      'Your account, your own cars, their records and trips are deleted from '
          'the server, and your account data is erased from this phone. This '
          'can’t be undone. Records of fleet cars stay with the fleet owner.');
  String get deleteAccountPassword =>
      _t('اكتب كلمة المرور لتأكيد الحذف', 'Enter your password to confirm');
  String deleteAccountError(HealthApiException error) => switch (error.code) {
        'ACCOUNT_OWNS_FLEET' => _t(
            'أنت مالك أسطول. لا يُحذف الحساب قبل إغلاق الأسطول أو نقل ملكيته.',
            'You own a fleet. Close it or transfer it before deleting your '
                'account.'),
        _ when error.isEndpointUnavailable => _t(
            'حذف الحساب غير متاح على الخادم بعد. لم يُحذف شيء.',
            'Deleting accounts is not available on the server yet. Nothing was '
                'deleted.'),
        _ => this.error(error),
      };
  String get cancel => _t('إلغاء', 'Cancel');
  String get retry => _t('إعادة المحاولة', 'Try again');
  String get back => _t('رجوع', 'Back');

  // ---- بيانات الهاتف قبل الحساب ----
  String get deviceDataTitle =>
      _t('هل بيانات هذا الهاتف لك؟', 'Is the data on this phone yours?');
  String get deviceDataMessage => _t(
      'على هذا الهاتف مركبة وسجلات حُفظت قبل تسجيل الدخول. إن كانت لك فانقلها '
          'إلى حسابك. وإلا فلن تظهر في حسابك، وتبقى كما هي.',
      'This phone holds a vehicle and records saved before you signed in. If '
          'they are yours, move them to your account. If not, they stay where '
          'they are and do not appear in it.');
  String get deviceCars => _t('أي هذه السيارات لك؟ اختر سياراتك فقط.',
      'Which of these cars are yours? Choose only your own.');
  String claim(VehicleClaimState state) => switch (state) {
        VehicleClaimState.pending => _t(
            'تُربط هذه السيارة بحسابك عند توفر الاتصال. سجلاتها محفوظة على الهاتف.',
            'This car will be linked to your account when you are online. Its '
                'records are safe on the phone.'),
        VehicleClaimState.linked => _t(
            'رُبطت السيارة بحسابك. سجلاتك الأقدم على الخادم قيد المراجعة، وما على '
                'هاتفك ظاهر كالمعتاد.',
            'The car is linked to your account. Older records on the server are '
                'being reviewed. What is on your phone still shows.'),
        VehicleClaimState.separate => _t(
            'أُضيفت هذه السيارة إلى حسابك كسيارة جديدة. سجلات الهاتف السابقة '
                'محفوظة عليه ولن تُرفع. ابحث عن السيارة برقم هيكلها لتبدأ بها.',
            'This car was added to your account as a new one. Earlier records '
                'stay on this phone and are not uploaded. Find the car by its VIN '
                'to start using it.'),
        VehicleClaimState.rejected => _t(
            'تعذّر ربط السيارة بحسابك. أضفها من جديد من «إضافة مركبة».',
            'The car could not be linked to your account. Add it again.'),
      };
  String get signInToSync => _t(
      'سجّل الدخول لمزامنة سيارتك واستخدام خدمات الخادم. بياناتك محفوظة على هذا '
          'الهاتف.',
      'Sign in to sync your car and use online features. Your data is safe on '
          'this phone.');
  String get deviceDataSafe => _t(
      'صار التطبيق يتطلب حساباً. سيارتك وسجلاتها محفوظة على هذا الهاتف، وتنقلها '
          'إلى حسابك بعد الدخول. لا تحذف التطبيق.',
      'The app now needs an account. Your car and its records are safe on this '
          'phone, and you can move them to your account after signing in. Do not '
          'delete the app.');
  String get understood => _t('فهمت', 'Got it');
  String get deviceDataMove => _t('نعم، انقلها', 'Yes, move them');
  String get deviceDataKeep => _t('ليست لي', 'Not mine');
  String get deviceDataMoved =>
      _t('انتقلت البيانات إلى حسابك', 'The data is now in your account');

  String signedOut(SignOutReason reason) => switch (reason) {
        SignOutReason.expired => _t('انتهت جلستك. سجّل الدخول من جديد.',
            'Your session has ended. Sign in again.'),
        SignOutReason.revoked => _t('أُنهي دخول هذا الجهاز من جهاز آخر.',
            'This device was signed out from another one.'),
        SignOutReason.suspended => _t(
            'الحساب موقوف. راجع مالك الأسطول أو الدعم.',
            'This account is suspended. Contact the fleet owner or support.'),
        SignOutReason.disabled =>
          _t('هذا الحساب غير نشط.', 'This account is not active.'),
        SignOutReason.deleted => _t('حُذف حسابك ومُسحت بياناته من هذا الهاتف.',
            'Your account was deleted and its data erased from this phone.'),
        SignOutReason.offlineTooLong => _t(
            'مضت مدة طويلة دون اتصال. سجّل الدخول لتأكيد حسابك.',
            'It has been too long without a connection. Sign in to confirm '
                'your account.'),
      };

  // ---- الأخطاء ----
  String issue(CredentialIssue value) => switch (value) {
        CredentialIssue.required => _t('هذا الحقل مطلوب', 'Required'),
        CredentialIssue.usernameFormat => _t(
            'يبدأ بحرف إنجليزي، ثم أحرف صغيرة أو أرقام أو . أو _',
            'Start with a letter, then lowercase letters, digits, . or _'),
        CredentialIssue.emailFormat =>
          _t('البريد غير صحيح', 'Enter a valid email'),
        CredentialIssue.phoneFormat =>
          _t('رقم الهاتف غير صحيح', 'Enter a valid phone number'),
        CredentialIssue.passwordShort => _t(
            '${CredentialRules.passwordMin} أحرف على الأقل',
            'At least ${CredentialRules.passwordMin} characters'),
        CredentialIssue.passwordWeak => _t(
            'سهلة التخمين. أطلها أو غيّر كلماتها.',
            'Easy to guess. Make it longer or change the words.'),
        CredentialIssue.passwordMismatch =>
          _t('كلمتا المرور غير متطابقتين', 'Passwords don’t match'),
        CredentialIssue.passwordSame => _t('اختر كلمة مختلفة عن الحالية',
            'Choose one different from the current password'),
      };

  String _minutes(Duration? wait) {
    final minutes = wait == null ? 0 : (wait.inSeconds / 60).ceil();
    return minutes <= 0
        ? _t('بعد قليل', 'in a moment')
        : _t('بعد $minutes دقيقة', 'in $minutes min');
  }

  /// رسالة مفهومة لخطأ الخادم. لا يظهر نص تقني ولا سبب يكشف وجود حساب.
  String error(HealthApiException error) {
    final left = error.details['attemptsLeft'];
    return switch (error.code) {
      'INVALID_CREDENTIALS' => _t('اسم المستخدم أو كلمة المرور غير صحيحة.',
          'The username or password is incorrect.'),
      'WRONG_PASSWORD' => _t('كلمة المرور الحالية غير صحيحة.',
          'The current password is incorrect.'),
      'ACCOUNT_SUSPENDED' => signedOut(SignOutReason.suspended),
      'ACCOUNT_DISABLED' => signedOut(SignOutReason.disabled),
      'USERNAME_TAKEN' => usernameTaken,
      'EMAIL_TAKEN' => _t('لا يمكن استخدام هذا البريد لحساب جديد.',
          'This email can’t be used for a new account.'),
      'WEAK_PASSWORD' => issue(CredentialIssue.passwordWeak),
      'PASSWORD_REUSED' => issue(CredentialIssue.passwordSame),
      'OTP_INVALID' => left is num
          ? _t('الرمز غير صحيح. بقيت ${left.toInt()} محاولات.',
              'That code is wrong. ${left.toInt()} tries left.')
          : _t('الرمز غير صحيح.', 'That code is wrong.'),
      'OTP_EXPIRED' => codeExpired,
      'OTP_LOCKED' => _t('محاولات كثيرة. اطلب رمزاً جديداً.',
          'Too many tries. Ask for a new code.'),
      'CHALLENGE_NOT_FOUND' || 'RESET_TOKEN_INVALID' => _t(
          'انتهت صلاحية الطلب. ارجع وابدأ من جديد.',
          'This request has expired. Go back and start again.'),
      'INVITATION_INVALID' => _t(
          'الدعوة غير صحيحة أو انتهت. اطلب رمزاً جديداً من المدير.',
          'This invitation is wrong or has expired. Ask your manager for a new '
              'code.'),
      'OTP_COOLDOWN' => _t('انتظر قليلاً قبل طلب رمز جديد.',
          'Wait a little before asking for a new code.'),
      _ when error.statusCode == 429 => _t(
          'محاولات كثيرة. أعد المحاولة ${_minutes(error.retryAfter)}.',
          'Too many attempts. Try again ${_minutes(error.retryAfter)}.'),
      _ => switch (error.kind) {
          HealthApiErrorKind.endpointUnavailable when kAuthRequired => _t(
              'الحسابات غير متاحة على الخادم الآن. أعد المحاولة لاحقاً.',
              'Accounts are not available on the server now. Try again later.'),
          HealthApiErrorKind.endpointUnavailable => _t(
              'الحسابات غير متاحة على الخادم بعد. التطبيق يعمل بدون حساب كالمعتاد.',
              'Accounts are not available on the server yet. The app works '
                  'without one as usual.'),
          HealthApiErrorKind.network || HealthApiErrorKind.timeout => _t(
              'تعذّر الاتصال بالخادم. تحقق من الإنترنت ثم أعد المحاولة.',
              'Could not reach the server. Check your connection and try '
                  'again.'),
          HealthApiErrorKind.unauthorized => _t('لا تملك صلاحية هذه العملية.',
              'You don’t have permission to do this.'),
          // رمز لا يعرفه التطبيق: رسالة الخادم مكتوبة للمستخدم بالعربية.
          HealthApiErrorKind.validation
              when !en &&
                  error.code != null &&
                  error.serverMessages.isNotEmpty =>
            error.serverMessages.join('\n'),
          _ => _t('لم تكتمل العملية. أعد المحاولة لاحقاً.',
              'That didn’t go through. Try again later.'),
        },
    };
  }

  /// هل ظهر الخطأ كله عند حقول هذا النموذج؟ وإلا تُعرض رسالة عامة: خطأ بلا
  /// أثر على الشاشة أسوأ من رسالة زائدة.
  bool shownInFields(HealthApiException error, Set<String> fields) =>
      error.fieldErrors.isNotEmpty &&
      error.fieldErrors.keys.every(fields.contains);

  /// خطأ حقل من الخادم، أو null إن لم يخصه.
  String? fieldError(HealthApiException? error, String field) =>
      switch (error?.fieldErrors[field]) {
        null => null,
        'USERNAME_TAKEN' => usernameTaken,
        'INVALID_USERNAME' => issue(CredentialIssue.usernameFormat),
        'EMAIL_TAKEN' => _t('لا يمكن استخدام هذا البريد لحساب جديد.',
            'This email can’t be used for a new account.'),
        'INVALID_EMAIL' => issue(CredentialIssue.emailFormat),
        'INVALID_PHONE' => issue(CredentialIssue.phoneFormat),
        'WEAK_PASSWORD' => issue(CredentialIssue.passwordWeak),
        'REQUIRED' => issue(CredentialIssue.required),
        _ => _t('راجع هذا الحقل', 'Check this field'),
      };
}
