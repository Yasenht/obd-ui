import 'dart:async';

import 'package:flutter/material.dart';

import '../../controllers/fleet_controller.dart';
import '../../models/credential_rules.dart';
import '../../models/fleet.dart';
import '../../services/health_backend_api.dart';
import '../../theme/app_colors.dart';
import '../../widgets/auth/auth_form.dart';
import '../../widgets/auth/auth_strings.dart';
import '../../widgets/common.dart';
import '../../widgets/fleet/fleet_strings.dart';

/// إنشاء أسطول، أو تعديل بياناته.
class FleetFormScreen extends StatefulWidget {
  const FleetFormScreen({super.key, required this.fleet, this.editing});

  final FleetController fleet;
  final Fleet? editing;

  static Future<void> open(BuildContext context, FleetController fleet,
          {Fleet? editing}) =>
      Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => FleetFormScreen(fleet: fleet, editing: editing)));

  @override
  State<FleetFormScreen> createState() => _FleetFormScreenState();
}

class _FleetFormScreenState extends State<FleetFormScreen> {
  late final _name = TextEditingController(text: widget.editing?.name);
  late final _organization =
      TextEditingController(text: widget.editing?.organization);
  late final _description =
      TextEditingController(text: widget.editing?.description);
  late final _email = TextEditingController(text: widget.editing?.contactEmail);
  late final _phone = TextEditingController(text: widget.editing?.contactPhone);
  late String _business = widget.editing?.businessType ?? 'personal';

  /// ثابت للنموذج كله: إعادة الإرسال بعد انقطاع لا تنشئ أسطولاً ثانياً.
  final String _requestId = FleetController.newRequestId('fleet');
  bool _checked = false;
  bool _busy = false;
  HealthApiException? _failure;

  @override
  void dispose() {
    for (final c in [_name, _organization, _description, _email, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save(FleetStrings s) async {
    setState(() => _checked = true);
    if (_name.text.trim().isEmpty ||
        CredentialRules.checkEmail(_email.text, optional: true) != null ||
        CredentialRules.checkPhone('', _phone.text, optional: true) != null) {
      return;
    }
    String? text(TextEditingController c) {
      final value = c.text.trim();
      return value.isEmpty ? null : value;
    }

    final draft = FleetDraft(
      name: _name.text.trim(),
      organization: text(_organization),
      description: text(_description),
      contactEmail: text(_email),
      contactPhone:
          text(_phone) == null ? null : CredentialRules.phone('', _phone.text),
      businessType: _business,
    );
    setState(() {
      _busy = true;
      _failure = null;
    });
    HealthApiException? failure;
    try {
      widget.editing == null
          ? await widget.fleet.create(draft, _requestId)
          : await widget.fleet.update(draft);
    } on HealthApiException catch (error) {
      failure = error;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failure = failure;
    });
    if (failure != null) return;
    showFeedback(context, widget.editing == null ? s.created : s.saved);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = FleetStrings.of(context);
    final auth = AuthStrings.of(context);
    String? issue(CredentialIssue? value) =>
        _checked && value != null ? auth.issue(value) : null;
    void changed(String _) => setState(() {});
    return Scaffold(
      appBar: AppBar(
          title: Text(widget.editing == null ? s.createFleet : s.editFleet)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: kScreenPadding,
          child: ContentConstraint(
            maxWidth: 520,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CredentialField(
                  key: const ValueKey('fleet-name'),
                  controller: _name,
                  label: s.fleetName,
                  latin: false,
                  icon: Icons.garage_rounded,
                  error:
                      _checked && _name.text.trim().isEmpty ? s.required : null,
                  onChanged: changed,
                ),
                CredentialField(
                    controller: _organization,
                    label: s.organization,
                    latin: false),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _business,
                  decoration: InputDecoration(labelText: s.businessType),
                  items: [
                    for (final type in FleetDraft.businessTypes)
                      DropdownMenuItem(
                          value: type, child: Text(s.business(type))),
                  ],
                  onChanged: (v) => setState(() => _business = v!),
                ),
                const SizedBox(height: AppSpace.lg),
                CredentialField(
                  controller: _email,
                  label: s.contactEmail,
                  keyboard: TextInputType.emailAddress,
                  error: issue(
                      CredentialRules.checkEmail(_email.text, optional: true)),
                  onChanged: changed,
                ),
                CredentialField(
                  controller: _phone,
                  label: s.contactPhone,
                  keyboard: TextInputType.phone,
                  helper: '\u2066+218 91 234 5678\u2069',
                  error: issue(CredentialRules.checkPhone('', _phone.text,
                      optional: true)),
                  onChanged: changed,
                ),
                CredentialField(
                    controller: _description,
                    label: s.description,
                    latin: false,
                    maxLines: 3),
                FormMessage(_failure == null ? null : s.error(_failure!)),
                SubmitButton(
                  key: const ValueKey('fleet-save'),
                  label: widget.editing == null ? s.createFleet : s.save,
                  busy: _busy,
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
