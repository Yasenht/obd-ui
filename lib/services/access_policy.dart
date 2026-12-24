/// ما يُسمح به للحساب الحالي على مركبة معيّنة.
///
/// طبقة عرض وحراسة داخل التطبيق فقط. الخادم يتحقق من كل طلب وحده، ولا يعتمد
/// على ما يرسله التطبيق عن الدور أو الصلاحية.
library;

import 'package:flutter/foundation.dart';

import '../models/account.dart';
import '../models/fleet.dart';

@immutable
class AccessPolicy {
  /// مركبة شخصية، أو بلا حساب: كما كان التطبيق دائماً.
  const AccessPolicy.unrestricted()
      : _permissions = null,
        membership = null;

  AccessPolicy.member(FleetMembership this.membership)
      : _permissions = membership.active
            ? membership.permissions
            : const <FleetPermission>{};

  /// مركبة لا تخص هذا الحساب.
  const AccessPolicy.denied()
      : _permissions = const <FleetPermission>{},
        membership = null;

  final Set<FleetPermission>? _permissions;
  final FleetMembership? membership;

  bool can(FleetPermission permission) =>
      _permissions?.contains(permission) ?? true;

  /// لا يصل الحساب إلى هذه المركبة إطلاقاً.
  bool get blocked => !can(FleetPermission.viewVehicle);

  /// [inFleet] تجيب عن عضويات «كل السيارات»: هل المركبة من هذا الأسطول؟
  /// null = غير معروف بعد.
  static AccessPolicy resolve(
    UserAccount? account,
    String? vehicleId, {
    bool? Function(String fleetId, String vehicleId)? inFleet,
  }) {
    if (account == null) return const AccessPolicy.unrestricted();
    final managed = account.type == AccountType.fleetManaged;
    final active = account.memberships.where((m) => m.active);
    final id = vehicleId?.replaceFirst('vehicle:', '').trim();
    if (id == null || id.isEmpty) {
      // بلا مركبة مختارة: حساب الأسطول يرى أدوات دوره، لا أكثر.
      if (!managed) return const AccessPolicy.unrestricted();
      final only = active.firstOrNull;
      return only == null
          ? const AccessPolicy.denied()
          : AccessPolicy.member(only);
    }
    for (final m in active) {
      if (m.vehicleIds?.contains(id) ?? false) return AccessPolicy.member(m);
    }
    for (final m in active) {
      if (m.vehicleIds != null) continue;
      final known = inFleet?.call(m.fleetId, id);
      if (known == true || (managed && known == null)) {
        return AccessPolicy.member(m);
      }
    }
    return managed
        ? const AccessPolicy.denied()
        : const AccessPolicy.unrestricted();
  }
}
