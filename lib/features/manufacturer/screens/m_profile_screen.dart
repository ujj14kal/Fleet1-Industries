import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/profile_model.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/services/auth_service.dart';
import '../../../design/design.dart';
import '../../../shared/widgets/support_email.dart';
import '../account/account_parts.dart';
import 'm_check_company_screen.dart';
import 'm_edit_profile_screen.dart';
import 'm_order_history.dart';
import '../../../core/errors/error_report.dart';

class MProfileTab extends StatefulWidget {
  const MProfileTab({super.key});
  @override
  State<MProfileTab> createState() => _MProfileTabState();
}

class _MProfileTabState extends State<MProfileTab> {
  ProfileModel? _profile;
  Object? _failed;
  bool _leaving = false, _usesApi = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final profile = await AuthService.getCurrentProfile();
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _failed = profile == null
            ? const RepositoryException(
                'SIGNED_OUT',
                'You are signed out. Please sign in again.',
              )
            : null;
      });
      if (profile != null && profile.canBook) await _askApi();
    } catch (e) {
      if (mounted) setState(() => _failed = e);
    }
  }

  /// Only a company with a key for the order API sees that row. Trouble here
  /// hides the row, nothing else.
  Future<void> _askApi() async {
    try {
      final used = await industryRepository.orderApi.used();
      if (mounted) setState(() => _usesApi = used);
    } catch (e, s) {
      noteError(e, stack: s, what: 'api_used');
    }
  }

  Future<void> _edit() async {
    final saved = await openProfileEditor(context, _profile!);
    if (saved == null || !mounted) return;
    setState(() => _profile = saved);
    showF1Toast(context, 'Profile updated');
  }

  Future<void> _signOut() async {
    final yes = await confirmSheet(
      context,
      title: 'Sign out?',
      stay: 'Stay',
      go: 'Sign out',
    );
    if (!yes || !mounted) return;
    setState(() => _leaving = true);
    await signOutTo(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = _profile;
    return Scaffold(
      backgroundColor: F1Colors.background,
      body: Column(
        children: [
          if (_failed == null)
            ProfileHeader(p)
          else
            const F1Header.bar(title: 'Profile'),
          Expanded(
            child: _failed != null
                ? _error()
                : p == null
                ? const LoadingCards(heights: [142, 189, 256])
                : _details(p),
          ),
        ],
      ),
    );
  }

  Widget get _signOutButton => F1Button(
    'Sign out',
    kind: F1ButtonKind.danger,
    loading: _leaving,
    onPressed: _signOut,
  );

  Widget _error() => Column(
    children: [
      Expanded(
        child: LoadFailed(
          _failed!,
          onRetry: () {
            setState(() => _failed = null);
            _load();
          },
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: _signOutButton,
      ),
    ],
  );

  Widget _details(ProfileModel p) {
    Widget facts(List<(String, String?)> rows) => F1Panel(
      padding: EdgeInsets.zero,
      zones: [
        for (final (label, value) in rows)
          F1Fact(label, value == null || value.isEmpty ? 'Not added' : value),
      ],
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!p.company.isComplete) ...[
            ProfileBanner(p, onOpen: p.isOwner ? _edit : null),
            const SizedBox(height: 18),
          ],
          const OrderHistory(),
          const SizedBox(height: 18),
          F1ListHead('Contact', link: 'Edit', onLink: _edit),
          facts([('Full name', p.fullName), ('Phone', _spaced(p.phone))]),
          const SizedBox(height: 9),
          F1ListHead(
            'Company on bills',
            link: p.isOwner ? 'Edit' : null,
            onLink: p.isOwner ? _edit : null,
          ),
          CompanyOnBills(p),
          const SizedBox(height: 18),
          F1Panel(
            padding: EdgeInsets.zero,
            zones: [
              _open(
                F1Icons.location,
                'Saved locations',
                'Pickup and delivery',
                () {
                  context.push('/m/locations');
                },
              ),
              if (p.isOwner)
                _open(F1Icons.profile, 'Team', 'Who can use this account', () {
                  context.push('/m/team');
                }),
              F1Row(
                leading: const _BillIcon(),
                title: 'Billing and payments',
                sub: 'Invoices to pay and past payments',
                onTap: () => context.push('/m/billing'),
              ),
              F1Row(
                leading: const _BillIcon(),
                title: 'Your quotation',
                sub: 'Agreed prices and the PDF',
                onTap: () => context.push('/m/quotation'),
              ),
              _open(
                F1Icons.bell,
                'Notifications',
                'News of your shipments',
                () {
                  context.push('/m/notifications');
                },
              ),
            ],
          ),
          const SizedBox(height: 18),
          F1Panel(
            padding: EdgeInsets.zero,
            zones: [
              _open(
                F1Icons.alert,
                'Report an issue',
                'Tell FLEET1 what is wrong',
                () => context.push('/m/support/new'),
              ),
              _open(
                F1Icons.settings,
                'Help and support',
                'Your issues, and the answers from FLEET1',
                () => context.push('/m/support'),
              ),
              if (_usesApi)
                _open(
                  F1Icons.units,
                  'API requests',
                  'What your own system sent, and what went wrong',
                  () => context.push('/m/api-requests'),
                ),
              _open(
                F1Icons.settings,
                'Terms of service',
                'Who is responsible for what',
                () => openTerms(context),
              ),
              _open(
                F1Icons.settings,
                'Privacy policy',
                'What is stored, and why',
                () => openPrivacyPolicy(context),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _signOutButton,
        ],
      ),
    );
  }

  Widget _open(F1Icons icon, String title, String sub, VoidCallback onTap) =>
      F1Row(
        leading: F1Icon(icon, size: 18, color: F1Colors.ink2),
        title: title,
        sub: sub,
        onTap: onTap,
      );
}

/// `+91 98765 43210`, or the number as it is when it has another shape.
String? _spaced(String? phone) {
  final ten = tenDigits(phone ?? '');
  return ten.length == 10
      ? '+91 ${ten.substring(0, 5)} ${ten.substring(5)}'
      : phone;
}

/// A bill, drawn like the kit's icons, which have none.
class _BillIcon extends StatelessWidget {
  const _BillIcon();

  @override
  Widget build(BuildContext context) => SvgPicture.string(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" '
    'stroke="#475569" stroke-width="1.75" stroke-linecap="round" '
    'stroke-linejoin="round">'
    '<path d="M5.5 3.5h13v17l-2.6-1.8-2.6 1.8-2.6-1.8-2.6 1.8-2.6-1.8z"/>'
    '<path d="M9 8.5h6M9 12.5h6"/></svg>',
    width: 18,
    height: 18,
    excludeFromSemantics: true,
  );
}
