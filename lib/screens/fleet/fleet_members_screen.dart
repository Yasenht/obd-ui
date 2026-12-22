import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../controllers/fleet_controller.dart';
import '../../models/credential_rules.dart';
import '../../models/fleet.dart';
import '../../services/health_backend_api.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_motion.dart';
import '../../widgets/auth/auth_form.dart';
import '../../widgets/auth/auth_strings.dart';
import '../../widgets/common.dart';
import '../../widgets/fleet/fleet_strings.dart';
import '../../widgets/fleet/fleet_widgets.dart';
import '../diagnostic_common.dart';
import 'fleet_vehicles_screen.dart' show pickFleetVehicles;

IconData fleetRoleIcon(FleetRole role) => switch (role) {
      FleetRole.owner => Icons.workspace_premium_rounded,
      FleetRole.manager => Icons.manage_accounts_rounded,
      FleetRole.driver => Icons.airline_seat_recline_normal_rounded,
      FleetRole.viewer => Icons.visibility_rounded,
    };

/// مستخدمو الأسطول: السائقون والمديرون والمشاهدون.
class FleetMembersScreen extends StatefulWidget {
  const FleetMembersScreen({super.key, required this.fleet});

  final FleetController fleet;

  @override
  State<FleetMembersScreen> createState() => _FleetMembersScreenState();
}

class _FleetMembersScreenState extends State<FleetMembersScreen> {
  String _search = '';

  @override
  void initState() {
    super.initState();
    unawaited(widget.fleet.loadMembers());
  }

  Future<void> _load({bool more = false}) =>
      widget.fleet.loadMembers(more: more, search: _search);

  Future<void> _toggle(FleetMember member, FleetStrings s) async {
    final active = member.status == FleetMemberStatus.suspended;
    if (!active) {
      final ok = await confirmAction(context,
          title: s.suspend,
          message: '${member.name}\n${s.suspendNote}',
          confirmLabel: s.suspend,
          cancelLabel: s.cancel,
          destructive: true);
      if (!ok) return;
    }
    if (!mounted) return;
    await runFleetAction(
        context, () => widget.fleet.setMemberActive(member, active),
        success: s.memberUpdated);
  }

  Future<void> _reset(FleetMember member, FleetStrings s) async {
    final ok = await confirmAction(context,
        title: s.resetAccess,
        message: '${member.name}\n${s.resetAccessNote}',
        confirmLabel: s.resetAccess,
        cancelLabel: s.cancel,
        destructive: true);
    if (!ok || !mounted) return;
    FleetInvitation? invitation;
    final done = await runFleetAction(context,
        () async => invitation = await widget.fleet.resetMemberAccess(member),
        success: s.memberUpdated);
    if (!done || !mounted) return;
    if (invitation case final invitation?) {
      await showInvitation(context,
          username: member.username, invitation: invitation);
    } else {
      showFeedback(context, s.noInvitation, tone: StatusTone.warning);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = FleetStrings.of(context);
    final fleet = widget.fleet;
    return Scaffold(
      appBar: AppBar(title: Text(s.members)),
      floatingActionButton: fleet.creatableRoles.isEmpty
          ? null
          : FloatingActionButton.extended(
              key: const ValueKey('fleet-add-member'),
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                      builder: (_) => DriverAccountScreen(fleet: fleet))),
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: Text(s.addMember),
            ),
      body: ListenableBuilder(
        listenable: fleet,
        builder: (context, _) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.lg, AppSpace.sm, AppSpace.lg, AppSpace.sm),
              child: FleetSearchField(
                hint: s.searchMembers,
                onSearch: (text) {
                  _search = text.trim();
                  unawaited(_load());
                },
              ),
            ),
            Expanded(
              child: FleetLoadView<FleetList<FleetMember>>(
                value: fleet.members,
                now: fleet.now,
                onRetry: () => unawaited(_load()),
                isEmpty: (list) => list.items.isEmpty,
                empty: EmptyState.kind(StateKind.empty,
                    title: _search.isEmpty ? s.noMembers : s.noMatch,
                    message: _search.isEmpty ? s.noMembersNote : s.noMatchNote),
                builder: (context, list) => RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(
                        AppSpace.lg, 0, AppSpace.lg, 96),
                    itemCount: list.items.length + (list.more ? 1 : 0),
                    itemBuilder: (context, i) => i == list.items.length
                        ? TextButton(
                            onPressed: () => unawaited(_load(more: true)),
                            child: Text(s.more))
                        : FleetMemberCard(
                            member: list.items[i],
                            now: fleet.now(),
                            onPermissions: fleet.canManage(list.items[i])
                                ? () => Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                        builder: (_) => FleetPermissionsScreen(
                                            fleet: fleet,
                                            member: list.items[i])))
                                : null,
                            onToggle: () =>
                                unawaited(_toggle(list.items[i], s)),
                            onReset: () => unawaited(_reset(list.items[i], s)),
                          ),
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

class FleetMemberCard extends StatelessWidget {
  const FleetMemberCard({
    super.key,
    required this.member,
    required this.now,
    required this.onPermissions,
    required this.onToggle,
    required this.onReset,
  });

  final FleetMember member;
  final DateTime now;

  /// null = لا يستطيع المستخدم الحالي إدارة هذا العضو.
  final VoidCallback? onPermissions;
  final VoidCallback onToggle;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final s = FleetStrings.of(context);
    final palette = Palette.of(context);
    final suspended = member.status == FleetMemberStatus.suspended;
    final tone = switch (member.status) {
      FleetMemberStatus.active => palette.success,
      FleetMemberStatus.pendingActivation => palette.warning,
      _ => palette.textMuted,
    };
    return Card(
      child: ListTile(
        key: ValueKey('member-${member.id}'),
        contentPadding: const EdgeInsetsDirectional.only(
            start: AppSpace.lg, end: AppSpace.xs),
        leading: Icon(fleetRoleIcon(member.role)),
        title: Text(member.name),
        subtitle: Text.rich(TextSpan(children: [
          TextSpan(
              text:
                  '${s.role(member.role)} • \u2066@${member.username}\u2069\n'),
          TextSpan(
              text: s.memberStatus(member.status),
              style: TextStyle(color: tone, fontWeight: FontWeight.w700)),
          if (member.vehicleIds != null)
            TextSpan(text: ' • ${s.vehiclesCount(member.vehicleIds!.length)}'),
          if (member.lastActiveAt != null)
            TextSpan(text: ' • ${s.ago(member.lastActiveAt, now)}'),
        ])),
        isThreeLine: true,
        onTap: onPermissions,
        trailing: onPermissions == null
            ? null
            : PopupMenuButton<VoidCallback>(
                key: ValueKey('member-menu-${member.id}'),
                tooltip: member.name,
                onSelected: (action) => action(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                      value: onPermissions, child: Text(s.permissions)),
                  PopupMenuItem(value: onReset, child: Text(s.resetAccess)),
                  PopupMenuItem(
                      value: onToggle,
                      child: Text(suspended ? s.activate : s.suspend)),
                ],
              ),
      ),
    );
  }
}

/// رمز الدعوة: يُعرض مرة واحدة ولا يُحفظ في أي مكان.
Future<void> showInvitation(BuildContext context,
        {required String username, required FleetInvitation invitation}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      builder: (context) =>
          InvitationSheet(username: username, invitation: invitation),
    );

class InvitationSheet extends StatelessWidget {
  const InvitationSheet(
      {super.key, required this.username, required this.invitation});

  final String username;
  final FleetInvitation invitation;

  @override
  Widget build(BuildContext context) {
    final s = FleetStrings.of(context);
    final palette = Palette.of(context);
    final accent = AppAccentColor.of(context);
    final expires = invitation.expiresAt?.toLocal();
    final small = TextStyle(
        fontSize: AppFontSize.caption, color: accent.accentForegroundColor);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpace.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(
                title: s.handOver,
                subtitle: s.handOverPrivate,
                icon: Icons.confirmation_number_rounded),
            const SizedBox(height: AppSpace.lg),
            Container(
              padding: const EdgeInsets.all(AppSpace.lg),
              decoration: BoxDecoration(
                  color: accent.accentContainerColor,
                  borderRadius: AppRadius.lgAll),
              child: Column(
                children: [
                  Text(s.invitationCode, style: small),
                  const SizedBox(height: AppSpace.xs),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SelectableText(invitation.code,
                        key: const ValueKey('invitation-code'),
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                            fontSize: AppFontSize.displayLarge,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1,
                            color: palette.text)),
                  ),
                  if (expires != null) ...[
                    const SizedBox(height: AppSpace.xs),
                    Text(
                        s.invitationUntil(DateFormat(
                                s.en
                                    ? 'EEEE d MMMM, HH:mm'
                                    : 'EEEE d MMMM، HH:mm',
                                s.en ? 'en' : 'ar')
                            .format(expires)),
                        textAlign: TextAlign.center,
                        style: small),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpace.md),
            Text(AuthStrings.of(context).username,
                style: TextStyle(
                    fontSize: AppFontSize.caption, color: palette.textMuted)),
            SelectableText(username,
                textDirection: TextDirection.ltr,
                style: TextStyle(
                    fontSize: AppFontSize.title,
                    fontWeight: FontWeight.w700,
                    color: palette.text)),
            const SizedBox(height: AppSpace.md),
            if (invitation.emailed) ...[
              DiagNotice(
                  message: s.invitationEmailed,
                  color: AppColors.info,
                  icon: Icons.mail_outline_rounded),
              const SizedBox(height: AppSpace.sm),
            ],
            DiagNotice(
                message: s.handOverNote,
                color: AppColors.warning,
                icon: Icons.warning_amber_rounded),
            const SizedBox(height: AppSpace.lg),
            OutlinedButton.icon(
              key: const ValueKey('invitation-copy'),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(
                    text: s.invitationText(username, invitation.code)));
                if (context.mounted) showFeedback(context, s.copied);
              },
              icon: const Icon(Icons.copy_rounded, size: 18),
              label: Text(s.copy),
            ),
            const SizedBox(height: AppSpace.sm),
            FilledButton(
              key: const ValueKey('invitation-done'),
              onPressed: () => Navigator.pop(context),
              child: Text(s.done),
            ),
          ],
        ),
      ),
    );
  }
}

/// إنشاء حساب سائق أو مستخدم بسيارات وصلاحيات. كلمة مروره يختارها بالدعوة.
class DriverAccountScreen extends StatefulWidget {
  const DriverAccountScreen({super.key, required this.fleet});

  final FleetController fleet;

  @override
  State<DriverAccountScreen> createState() => _DriverAccountScreenState();
}

class _DriverAccountScreenState extends State<DriverAccountScreen> {
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  DialCode _dial = kDialCodes.first;
  late FleetRole _role = widget.fleet.creatableRoles.first;
  late Set<FleetPermission> _permissions = _defaults(_role);

  /// null = كل السيارات.
  Set<String>? _vehicles = {};
  final String _requestId = FleetController.newRequestId('member');
  bool _checked = false;
  bool _busy = false;
  HealthApiException? _failure;

  Set<FleetPermission> _defaults(FleetRole role) =>
      FleetPermission.defaults(role).intersection(widget.fleet.grantable(role));

  @override
  void dispose() {
    for (final c in [_name, _username, _email, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _create(FleetStrings s) async {
    setState(() => _checked = true);
    final valid = _name.text.trim().isNotEmpty &&
        CredentialRules.checkUsername(_username.text) == null &&
        CredentialRules.checkEmail(_email.text, optional: true) == null &&
        CredentialRules.checkPhone(_dial.code, _phone.text) == null;
    if (!valid) return;
    if (!await confirmSensitivePermissions(context, _permissions)) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    final username = CredentialRules.username(_username.text);
    FleetInvitation? invitation;
    HealthApiException? failure;
    try {
      invitation = await widget.fleet.createMember(
          FleetMemberDraft(
            name: _name.text.trim(),
            username: username,
            phone: CredentialRules.phone(_dial.code, _phone.text),
            email: _email.text.trim().isEmpty ? null : _email.text.trim(),
            role: _role,
            permissions: _permissions,
            vehicleIds: _vehicles,
          ),
          _requestId);
    } on HealthApiException catch (error) {
      failure = error;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failure = failure;
    });
    if (failure != null) return;
    if (invitation == null) {
      showFeedback(context, FleetStrings.of(context).alreadyActive);
    } else {
      await showInvitation(context, username: username, invitation: invitation);
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = FleetStrings.of(context);
    final auth = AuthStrings.of(context);
    String? show(CredentialIssue? issue, String field) =>
        auth.fieldError(_failure, field) ??
        (_checked && issue != null ? auth.issue(issue) : null);
    void changed(String _) => setState(() {});
    return Scaffold(
      appBar: AppBar(title: Text(s.addMember)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: kScreenPadding,
          child: ContentConstraint(
            maxWidth: 560,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CredentialField(
                  key: const ValueKey('member-name'),
                  controller: _name,
                  label: s.fullName,
                  latin: false,
                  error: show(
                      _name.text.trim().isEmpty
                          ? CredentialIssue.required
                          : null,
                      'displayName'),
                  onChanged: changed,
                ),
                CredentialField(
                  key: const ValueKey('member-username'),
                  controller: _username,
                  label: auth.username,
                  helper: auth.usernameHelp,
                  error: show(CredentialRules.checkUsername(_username.text),
                      'username'),
                  onChanged: changed,
                ),
                PhoneField(
                  controller: _phone,
                  dial: _dial,
                  onDial: (dial) => setState(() => _dial = dial),
                  error: show(
                      CredentialRules.checkPhone(_dial.code, _phone.text),
                      'phone'),
                  onChanged: changed,
                ),
                CredentialField(
                  key: const ValueKey('member-email'),
                  controller: _email,
                  label: s.emailOptional,
                  helper: s.emailNote,
                  keyboard: TextInputType.emailAddress,
                  error: show(
                      CredentialRules.checkEmail(_email.text, optional: true),
                      'email'),
                  onChanged: changed,
                ),
                FleetAccessEditor(
                  fleet: widget.fleet,
                  role: _role,
                  permissions: _permissions,
                  vehicleIds: _vehicles,
                  onRole: (role) => setState(() {
                    _role = role;
                    _permissions = _defaults(role);
// السائق لسيارات محددة دائماً.
                    if (role == FleetRole.driver) _vehicles ??= {};
                  }),
                  onPermissions: (value) =>
                      setState(() => _permissions = value),
                  onVehicles: (value) => setState(() => _vehicles = value),
                ),
                const SizedBox(height: AppSpace.lg),
                FormMessage(_failure == null ||
                        auth.shownInFields(_failure!,
                            const {'displayName', 'username', 'phone', 'email'})
                    ? null
                    : s.error(_failure!)),
                SubmitButton(
                  key: const ValueKey('member-create'),
                  label: s.createMember,
                  busy: _busy,
                  onPressed: () => unawaited(_create(s)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// يسأل قبل منح صلاحية حساسة لم تكن ممنوحة.
Future<bool> confirmSensitivePermissions(
    BuildContext context, Set<FleetPermission> next,
    [Set<FleetPermission> before = const {}]) async {
  final added = next.difference(before).where((p) => p.sensitive).toList();
  if (added.isEmpty) return true;
  final s = FleetStrings.of(context);
  return confirmAction(context,
      title: s.confirmSensitive,
      message: added.map((p) => '• ${s.permission(p)}').join('\n'),
      confirmLabel: s.grant,
      cancelLabel: s.cancel,
      icon: Icons.shield_outlined);
}

/// الدور والسيارات والصلاحيات. يستخدمه إنشاء الحساب وتعديله.
class FleetAccessEditor extends StatelessWidget {
  const FleetAccessEditor({
    super.key,
    required this.fleet,
    required this.role,
    required this.permissions,
    required this.vehicleIds,
    required this.onRole,
    required this.onPermissions,
    required this.onVehicles,
  });

  final FleetController fleet;
  final FleetRole role;
  final Set<FleetPermission> permissions;
  final Set<String>? vehicleIds;
  final ValueChanged<FleetRole> onRole;
  final ValueChanged<Set<FleetPermission>> onPermissions;
  final ValueChanged<Set<String>?> onVehicles;

  @override
  Widget build(BuildContext context) {
    final s = FleetStrings.of(context);
    final palette = Palette.of(context);
    final grantable = fleet.grantable(role);

    /// من يدير سيارات محددة لا يمنح «كل السيارات».
    final mayGrantAll = fleet.membership?.vehicleIds == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: s.roleLabel, icon: Icons.badge_outlined),
        RadioGroup<FleetRole>(
          groupValue: role,
          onChanged: (value) {
            if (value != null) onRole(value);
          },
          child: Column(
            children: [
              for (final value in fleet.creatableRoles)
                RadioListTile<FleetRole>(
                  key: ValueKey('role-${value.name}'),
                  contentPadding: EdgeInsets.zero,
                  value: value,
                  title: Text(s.role(value)),
                  subtitle: Text(s.roleNote(value)),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.lg),
        SectionHeader(
            title: s.vehicleAccess, icon: Icons.directions_car_rounded),
        if (role != FleetRole.driver && mayGrantAll)
          SwitchListTile(
            key: const ValueKey('access-all-vehicles'),
            contentPadding: EdgeInsets.zero,
            title: Text(s.allVehicles),
            value: vehicleIds == null,
            onChanged: (all) => onVehicles(all ? null : {}),
          ),
        if (vehicleIds != null || role == FleetRole.driver)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              key: const ValueKey('access-choose-vehicles'),
              onPressed: () async {
                final picked = await pickFleetVehicles(context, fleet,
                    selected: vehicleIds ?? const {});
                if (picked != null) onVehicles(picked);
              },
              icon: const Icon(Icons.checklist_rounded, size: 18),
              label: Text((vehicleIds ?? const {}).isEmpty
                  ? s.chooseVehicles
                  : s.vehiclesCount(vehicleIds!.length)),
            ),
          ),
        const SizedBox(height: AppSpace.lg),
        SectionHeader(
            title: s.permissions,
            subtitle: s.permissionsNote,
            icon: Icons.shield_outlined),
        for (final group in FleetPermissionGroup.values)
          if (grantable.any((p) => p.group == group))
            MotionExpandable(
              key: ValueKey('permission-group-${group.name}'),
              title: s.group(group),
              subtitle: '${permissions.where((p) => p.group == group).length}'
                  ' / ${grantable.where((p) => p.group == group).length}',
              child: Column(
                children: [
                  for (final permission in FleetPermission.values)
                    if (permission.group == group &&
                        grantable.contains(permission))
                      SwitchListTile(
                        key: ValueKey('permission-${permission.name}'),
                        contentPadding: EdgeInsets.zero,
                        title: Text(s.permission(permission)),
                        subtitle: permission.sensitive
                            ? Text(s.sensitive,
                                style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: palette.warning))
                            : null,
                        value: permissions.contains(permission),
                        onChanged: (on) => onPermissions(on
                            ? {...permissions, permission}
                            : ({...permissions}..remove(permission))),
                      ),
                ],
              ),
            ),
      ],
    );
  }
}

/// دور مستخدم وصلاحياته وسياراته بعد إنشائه.
class FleetPermissionsScreen extends StatefulWidget {
  const FleetPermissionsScreen(
      {super.key, required this.fleet, required this.member});

  final FleetController fleet;
  final FleetMember member;

  @override
  State<FleetPermissionsScreen> createState() => _FleetPermissionsScreenState();
}

class _FleetPermissionsScreenState extends State<FleetPermissionsScreen> {
  late FleetRole _role = widget.member.role;
  late Set<FleetPermission> _permissions = widget.member.permissions;
  late Set<String>? _vehicles = widget.member.vehicleIds;

  Future<void> _save(FleetStrings s) async {
    if (!await confirmSensitivePermissions(
        context, _permissions, widget.member.permissions)) {
      return;
    }
    if (!mounted) return;
    final done = await runFleetAction(
        context,
        () => widget.fleet.updateMember(widget.member,
            role: _role,
            permissions: _permissions,
            vehicleIds:
                _role == FleetRole.driver ? _vehicles ?? {} : _vehicles),
        success: s.memberUpdated);
    if (done && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = FleetStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.member.name)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: kScreenPadding,
          child: ContentConstraint(
            maxWidth: 560,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FleetAccessEditor(
                  fleet: widget.fleet,
                  role: _role,
                  permissions: _permissions,
                  vehicleIds: _vehicles,
                  onRole: (role) => setState(() {
                    _role = role;
                    // الدور الجديد قد لا يسمح ببعض الصلاحيات السابقة.
                    _permissions =
                        _permissions.intersection(widget.fleet.grantable(role));
                  }),
                  onPermissions: (v) => setState(() => _permissions = v),
                  onVehicles: (v) => setState(() => _vehicles = v),
                ),
                const SizedBox(height: AppSpace.xl),
                SubmitButton(
                  key: const ValueKey('permissions-save'),
                  label: s.save,
                  onPressed: () => unawaited(_save(s)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
