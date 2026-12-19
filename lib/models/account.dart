/// الحساب والجلسة كما يعيدهما الخادم (العقد المقترح في
/// AUTHENTICATION_AND_FLEET_MANAGEMENT_BACKEND_REQUIREMENTS.md).
///
/// كل القراءة متسامحة مع الحقول الناقصة، وصارمة مع ما يمنح صلاحية: قيمة
/// مجهولة لحالة الحساب أو الدور أو الصلاحية لا تفتح شيئاً.
library;

import 'package:flutter/foundation.dart';

import 'fleet.dart';

String? textOrNull(Object? value) {
  final text = value?.toString().trim();
  return text == null || text.isEmpty ? null : text;
}

DateTime? utcOrNull(Object? value) =>
    value is String ? DateTime.tryParse(value)?.toUtc() : null;

int? intOrNull(Object? value) => value is num
    ? value.toInt()
    : value is String
        ? int.tryParse(value)
        : null;

double? doubleOrNull(Object? value) => value is num
    ? value.toDouble()
    : value is String
        ? double.tryParse(value)
        : null;

Map<String, dynamic>? mapOrNull(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : null;

/// الحساب الشخصي سجّله صاحبه، والحساب المُدار أنشأه مالك أسطول.
enum AccountType { personal, fleetManaged }

enum AccountStatus {
  active,

  /// مسجّل وبريده غير مؤكد: لا يصل إلى شيء محمي.
  pendingVerification,
  suspended,
  disabled;

  static AccountStatus parse(Object? raw) => switch (raw) {
        'active' => active,
        'pending_verification' => pendingVerification,
        'suspended' => suspended,
        // قيمة مجهولة لا تُعدّ حساباً نشطاً.
        _ => disabled,
      };
}

@immutable
class UserAccount {
  const UserAccount({
    required this.id,
    required this.username,
    required this.type,
    required this.status,
    this.displayName,
    this.email,
    this.emailVerified = false,
    this.phone,
    this.mustChangePassword = false,
    this.canCreateFleet = false,
    this.memberships = const [],
  });

  final String id;
  final String username;
  final AccountType type;
  final AccountStatus status;
  final String? displayName;
  final String? email;
  final bool emailVerified;
  final String? phone;

  /// كلمة مرور مؤقتة: يجب تغييرها قبل أي شيء آخر.
  final bool mustChangePassword;
  final bool canCreateFleet;
  final List<FleetMembership> memberships;

  String get name => displayName ?? username;

  FleetMembership? membershipOf(String? fleetId) =>
      memberships.where((m) => m.fleetId == fleetId).firstOrNull;

  static UserAccount? fromJson(Object? raw) {
    final json = mapOrNull(raw);
    final id = textOrNull(json?['id']);
    final username = textOrNull(json?['username']);
    if (json == null || id == null || username == null) return null;
    final memberships = json['memberships'];
    return UserAccount(
      id: id,
      username: username,
      type: json['accountType'] == 'fleet_managed'
          ? AccountType.fleetManaged
          : AccountType.personal,
      status: AccountStatus.parse(json['status']),
      displayName: textOrNull(json['displayName']),
      email: textOrNull(json['email']),
      emailVerified: json['emailVerified'] == true,
      phone: textOrNull(json['phone']),
      mustChangePassword: json['mustChangePassword'] == true,
      canCreateFleet: json['canCreateFleet'] == true,
      memberships: [
        if (memberships is List)
          ...memberships.map(FleetMembership.fromJson).nonNulls,
      ],
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'accountType':
            type == AccountType.fleetManaged ? 'fleet_managed' : 'personal',
        'status': switch (status) {
          AccountStatus.active => 'active',
          AccountStatus.pendingVerification => 'pending_verification',
          AccountStatus.suspended => 'suspended',
          AccountStatus.disabled => 'disabled',
        },
        if (displayName != null) 'displayName': displayName,
        if (email != null) 'email': email,
        'emailVerified': emailVerified,
        if (phone != null) 'phone': phone,
        'mustChangePassword': mustChangePassword,
        'canCreateFleet': canCreateFleet,
        'memberships': [for (final m in memberships) m.toJson()],
      };
}

/// رمزا الجلسة. لا يظهران في السجلات: [toString] لا يطبعهما.
@immutable
class AuthTokens {
  const AuthTokens({
    required this.access,
    required this.refresh,
    required this.accessExpiresAt,
  });

  final String access;
  final String refresh;
  final DateTime accessExpiresAt;

  /// [now] وقت الاستلام: المدة من الخادم نسبية، فلا تتأثر بساعة الهاتف.
  static AuthTokens? fromJson(Object? raw, DateTime now) {
    final json = mapOrNull(raw);
    final access = textOrNull(json?['accessToken']);
    final refresh = textOrNull(json?['refreshToken']);
    final seconds = intOrNull(json?['accessExpiresIn']);
    if (access == null || refresh == null || seconds == null || seconds <= 0) {
      return null;
    }
    return AuthTokens(
      access: access,
      refresh: refresh,
      accessExpiresAt: now.toUtc().add(Duration(seconds: seconds)),
    );
  }

  bool expiresWithin(Duration margin, DateTime now) =>
      !accessExpiresAt.isAfter(now.toUtc().add(margin));

  @override
  String toString() => 'AuthTokens(hidden)';
}

enum OtpPurpose {
  emailVerification('email_verification'),
  passwordReset('password_reset');

  const OtpPurpose(this.code);
  final String code;
}

/// رمز أُرسل إلى البريد وينتظر الإدخال. الرمز نفسه لا يصل إلى التطبيق.
@immutable
class OtpChallenge {
  const OtpChallenge({
    required this.id,
    required this.purpose,
    required this.maskedEmail,
    required this.expiresAt,
    required this.resendAt,
  });

  final String id;
  final OtpPurpose purpose;

  /// كما يعيده الخادم (`y•••@gmail.com`)، أو null في استعادة كلمة المرور
  /// حتى لا يُكشف وجود حساب.
  final String? maskedEmail;
  final DateTime expiresAt;
  final DateTime resendAt;

  static OtpChallenge? fromJson(Object? raw, OtpPurpose purpose, DateTime now) {
    final json = mapOrNull(raw);
    final id = textOrNull(json?['challengeId']);
    if (json == null || id == null) return null;
    DateTime after(String key, int fallback) =>
        now.toUtc().add(Duration(seconds: intOrNull(json[key]) ?? fallback));
    return OtpChallenge(
      id: id,
      purpose: purpose,
      maskedEmail: textOrNull(json['maskedEmail']),
      expiresAt: after('expiresIn', 300),
      resendAt: after('resendIn', 60),
    );
  }
}

/// جهاز مسجّل الدخول إلى الحساب.
@immutable
class AccountSession {
  const AccountSession({
    required this.id,
    required this.current,
    this.device,
    this.createdAt,
    this.lastActiveAt,
  });

  final String id;
  final bool current;
  final String? device;
  final DateTime? createdAt;
  final DateTime? lastActiveAt;

  static AccountSession? fromJson(Map<String, dynamic> json) {
    final id = textOrNull(json['id']);
    return id == null
        ? null
        : AccountSession(
            id: id,
            current: json['current'] == true,
            device: textOrNull(json['deviceName']),
            createdAt: utcOrNull(json['createdAt']),
            lastActiveAt: utcOrNull(json['lastActiveAt']),
          );
  }
}

/// ما يُرسل لإنشاء حساب شخصي.
@immutable
class RegistrationRequest {
  const RegistrationRequest({
    required this.username,
    required this.email,
    required this.phone,
    required this.password,
    required this.acceptedAt,
  });

  final String username;
  final String email;

  /// بصيغة E.164.
  final String phone;
  final String password;
  final DateTime acceptedAt;

  static const String termsVersion = '2026-12-17';

  Map<String, dynamic> toJson() => {
        'username': username,
        'email': email,
        'phone': phone,
        'password': password,
        'consent': {
          'termsVersion': termsVersion,
          'privacyVersion': termsVersion,
          'acceptedAt': acceptedAt.toUtc().toIso8601String(),
        },
      };
}
