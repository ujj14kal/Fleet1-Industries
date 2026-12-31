import 'package:flutter/material.dart';

import '../../../core/models/profile_model.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/services/auth_service.dart';
import '../../../design/design.dart';
import '../account/account_parts.dart';
import 'm_edit_profile_screen.dart';

/// The owner's one look at the billing details, before the first booking of the
/// company. True when the booking can go on: nothing to check, or checked now.
Future<bool> companyChecked(BuildContext context) async {
  final me = AuthService.profile.value;
  if (me == null ||
      !me.isOwner ||
      !me.company.isComplete ||
      me.company.reviewed) {
    return true;
  }
  final checked = await Navigator.of(
    context,
    rootNavigator: true,
  ).push<bool>(MaterialPageRoute(builder: (_) => const _CheckCompany()));
  return checked ?? false;
}

/// What the bills say about the company. Also what is missing.
class CompanyOnBills extends StatelessWidget {
  const CompanyOnBills(this.profile, {super.key});
  final ProfileModel profile;

  @override
  Widget build(BuildContext context) {
    final c = profile.company;
    return F1Panel(
      padding: EdgeInsets.zero,
      zones: [
        for (final (label, value) in [
          ('Company', profile.companyName),
          ('Billing address', c.address),
          ('City', c.city),
          ('State', c.state),
          ('PIN code', c.pincode),
          ('GSTIN', c.gstRegistered == false ? 'Not registered' : c.gstin),
        ])
          F1Fact(label, value == null || value.isEmpty ? 'Not added' : value),
      ],
    );
  }
}

class _CheckCompany extends StatefulWidget {
  const _CheckCompany();
  @override
  State<_CheckCompany> createState() => _CheckCompanyState();
}

class _CheckCompanyState extends State<_CheckCompany> {
  bool _saving = false;
  String? _error;

  Future<void> _continue() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await AuthService.reviewCompany();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = errorMessage(e);
      });
    }
  }

  Future<void> _edit() async {
    final saved = await openProfileEditor(context, AuthService.profile.value!);
    // Saving is checking.
    if (mounted && saved != null && saved.company.isComplete) {
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Scaffold(
      backgroundColor: F1Colors.background,
      bottomNavigationBar: F1ActionBar(
        action: ButtonPair(
          wide: 2,
          first: F1Button(
            'Edit',
            kind: F1ButtonKind.ghost,
            onPressed: _saving ? null : _edit,
          ),
          second: F1Button(
            'Correct, continue',
            loading: _saving,
            onPressed: _continue,
          ),
        ),
      ),
      body: Column(
        children: [
          F1Header.bar(
            title: 'Check your company details',
            subtitle: 'Only once, before your first booking',
            onBack: () {
              if (!_saving) Navigator.pop(context);
            },
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              children: [
                if (_error case final error?) ...[
                  F1Notice(title: error, kind: F1NoticeKind.error),
                  const SizedBox(height: 16),
                ],
                const F1Notice(
                  title: 'Your bills will carry these details',
                  body:
                      'Your booking is kept. You confirm it on the next page.',
                ),
                const SizedBox(height: 16),
                const F1ListHead('Company on bills'),
                ValueListenableBuilder(
                  valueListenable: AuthService.profile,
                  builder: (_, me, _) =>
                      me == null ? const SizedBox.shrink() : CompanyOnBills(me),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
