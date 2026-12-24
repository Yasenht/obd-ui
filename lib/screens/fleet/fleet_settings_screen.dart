import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../controllers/app_controller.dart';
import '../../controllers/fleet_controller.dart';
import '../../models/fleet.dart';
import '../../theme/app_colors.dart';
import '../../widgets/common.dart';
import '../../widgets/fleet/fleet_strings.dart';
import '../../widgets/fleet/fleet_widgets.dart';
import '../diagnostic_common.dart';
import 'fleet_form_screen.dart';

/// إعدادات الأسطول: بياناته، وما يُرسل من هذا الهاتف، وسجل الإدارة.
class FleetSettingsScreen extends StatelessWidget {
  const FleetSettingsScreen(
      {super.key, required this.app, required this.fleet});

  final AppController app;
  final FleetController fleet;

  @override
  Widget build(BuildContext context) {
    final s = FleetStrings.of(context);
    final telemetry = app.fleetTelemetry;
    return Scaffold(
      appBar: AppBar(title: Text(s.settings)),
      body: ListenableBuilder(
        listenable: Listenable.merge([fleet, telemetry]),
        builder: (context, _) {
          final info = fleet.fleet.data;
          final owner = fleet.membership?.role == FleetRole.owner;
          return ListView(
            padding: kScreenPadding,
            children: [
              if (info != null)
                DiagCard(
                  title: info.name,
                  subtitle: s.business(info.businessType),
                  icon: Icons.garage_rounded,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final text in [
                        info.organization,
                        info.description,
                        info.contactEmail,
                        info.contactPhone,
                      ].nonNulls)
                        Padding(
                          padding: const EdgeInsets.only(top: AppSpace.sm),
                          child: Text(text,
                              style: TextStyle(
                                  color: Palette.of(context).textMuted)),
                        ),
                      if (owner)
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton(
                            key: const ValueKey('fleet-edit'),
                            onPressed: () => unawaited(FleetFormScreen.open(
                                context, fleet,
                                editing: info)),
                            child: Text(s.editFleet),
                          ),
                        ),
                    ],
                  ),
                )
              else if (fleet.fleet.error case final error?)
                FleetNotice(
                    icon: Icons.cloud_off_rounded, text: s.error(error)),
              const SizedBox(height: AppSpace.xl),
              SectionHeader(title: s.shareData, icon: Icons.sensors_rounded),
              const SizedBox(height: AppSpace.sm),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      title: Text(s.shareDataNote),
                      subtitle: Text(telemetry.lastSentAt == null
                          ? s.nothingSent
                          : s.lastSent(
                              s.ago(telemetry.lastSentAt, fleet.now()))),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      key: const ValueKey('share-location'),
                      title: Text(s.shareLocation),
                      subtitle: Text(s.shareLocationNote),
                      value: telemetry.shareLocation ?? false,
                      onChanged: (value) =>
                          unawaited(telemetry.setShareLocation(value)),
                    ),
                  ],
                ),
              ),
              if (fleet.can(FleetPermission.viewAudit)) ...[
                const SizedBox(height: AppSpace.xl),
                Card(
                  child: ListTile(
                    key: const ValueKey('fleet-audit'),
                    leading: const Icon(Icons.receipt_long_rounded),
                    title: Text(s.audit),
                    trailing: const Icon(Icons.chevron_left_rounded),
                    onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                            builder: (_) => FleetAuditScreen(fleet: fleet))),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// من فعل ماذا ومتى. يكتبه الخادم، ولا يحذفه أحد من التطبيق.
class FleetAuditScreen extends StatefulWidget {
  const FleetAuditScreen({super.key, required this.fleet});

  final FleetController fleet;

  @override
  State<FleetAuditScreen> createState() => _FleetAuditScreenState();
}

class _FleetAuditScreenState extends State<FleetAuditScreen> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.fleet.loadAudit());
  }

  @override
  Widget build(BuildContext context) {
    final s = FleetStrings.of(context);
    final palette = Palette.of(context);
    final fleet = widget.fleet;
    final format = DateFormat.yMMMd(s.en ? 'en' : 'ar').add_Hm();
    return Scaffold(
      appBar: AppBar(title: Text(s.audit)),
      body: ListenableBuilder(
        listenable: fleet,
        builder: (context, _) => FleetLoadView<FleetList<FleetAuditEntry>>(
          value: fleet.audit,
          now: fleet.now,
          onRetry: () => unawaited(fleet.loadAudit()),
          isEmpty: (list) => list.items.isEmpty,
          empty: EmptyState.kind(StateKind.empty,
              title: s.noAudit, message: s.audit),
          builder: (context, list) => RefreshIndicator(
            onRefresh: fleet.loadAudit,
            child: ListView.builder(
              itemCount: list.items.length + (list.more ? 1 : 0),
              itemBuilder: (context, i) {
                if (i == list.items.length) {
                  return TextButton(
                      onPressed: () => unawaited(fleet.loadAudit(more: true)),
                      child: Text(s.more));
                }
                final entry = list.items[i];
                return ListTile(
                  leading: Icon(
                      entry.success
                          ? Icons.check_circle_outline_rounded
                          : Icons.block_rounded,
                      color: entry.success ? palette.success : palette.error),
                  title: Text([
                    s.auditAction(entry.action),
                    if (entry.target != null) entry.target!,
                  ].join(': ')),
                  subtitle: Text([
                    entry.actor ?? s.system,
                    format.format(entry.at.toLocal()),
                    if (!entry.success) s.auditFailed,
                  ].join(' • ')),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
