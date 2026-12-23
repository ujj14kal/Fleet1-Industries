import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/app_config.dart';
import '../../../core/models/profile_model.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/services/auth_service.dart';
import '../../../design/design.dart';
import '../account/account_parts.dart';

class MProfileTab extends StatefulWidget {
  const MProfileTab({super.key});
  @override
  State<MProfileTab> createState() => _MProfileTabState();
}

class _MProfileTabState extends State<MProfileTab> {
  ProfileModel? _profile;
  Object? _failed;
  bool _leaving = false;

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
    } catch (e) {
      if (mounted) setState(() => _failed = e);
    }
  }

  Future<void> _edit() async {
    // Above the tabs, so that the save bar takes their place.
    final saved = await Navigator.of(context, rootNavigator: true)
        .push<ProfileModel>(
          MaterialPageRoute(builder: (_) => _EditProfile(_profile!)),
        );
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
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
      children: [
        F1ListHead('Contact', link: 'Edit', onLink: _edit),
        facts([
          ('Full name', p.fullName),
          ('Company', p.companyName),
          ('Phone', _spaced(p.phone)),
        ]),
        const SizedBox(height: 9),
        F1ListHead('Address', link: 'Edit', onLink: _edit),
        facts([
          ('Street', p.street),
          ('City', p.city),
          ('State', p.state),
          ('PIN code', p.pincode),
        ]),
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
            _open(F1Icons.bell, 'Notifications', 'News of your shipments', () {
              context.push('/m/notifications');
            }),
          ],
        ),
        const SizedBox(height: 18),
        F1Panel(
          padding: EdgeInsets.zero,
          zones: [
            _open(
              F1Icons.settings,
              'Settings',
              'Alerts, shipments, privacy',
              () {
                context.push('/m/settings');
              },
            ),
          ],
        ),
        const SizedBox(height: 18),
        _signOutButton,
      ],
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
  final ten = _tenDigits(phone ?? '');
  return ten.length == 10
      ? '+91 ${ten.substring(0, 5)} ${ten.substring(5)}'
      : phone;
}

/// Without the `+91`, which the phone box shows by itself.
String _tenDigits(String phone) =>
    RegExp(
      r'^(?:\+91)?(\d{10})$',
    ).firstMatch(phone.replaceAll(RegExp(r'[\s-]'), ''))?.group(1) ??
    phone;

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

/// The same page with boxes to type in. Gives back the saved profile.
class _EditProfile extends StatefulWidget {
  const _EditProfile(this.profile);
  final ProfileModel profile;

  @override
  State<_EditProfile> createState() => _EditProfileState();
}

class _EditProfileState extends State<_EditProfile> {
  late final _old = widget.profile;
  late final _name = TextEditingController(text: _old.fullName);
  late final _company = TextEditingController(text: _old.companyName);
  late final _phone = TextEditingController(text: _tenDigits(_old.phone ?? ''));
  late final _street = TextEditingController(text: _old.street);
  late final _city = TextEditingController(text: _old.city);
  late final _state = TextEditingController(text: _old.state);
  late final _pincode = TextEditingController(text: _old.pincode);
  String? _nameError, _phoneError, _pincodeError;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [
      _name,
      _company,
      _phone,
      _street,
      _city,
      _state,
      _pincode,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final phone = _phone.text.trim(), pincode = _pincode.text.trim();
    // An old number of another shape may stay, but a new one must be right.
    final samePhone = phone == _tenDigits(_old.phone ?? '');
    setState(() {
      _nameError = _name.text.trim().isEmpty ? 'Enter your name.' : null;
      _phoneError = samePhone || RegExp(r'^\d{10}$').hasMatch(phone)
          ? null
          : 'Enter all 10 digits of the phone number.';
      _pincodeError =
          pincode.isEmpty ||
              pincode == _old.pincode ||
              RegExp(r'^\d{6}$').hasMatch(pincode)
          ? null
          : 'Enter all 6 digits of the PIN code.';
    });
    if ((_nameError ?? _phoneError ?? _pincodeError) != null) {
      return showF1Toast(context, 'Not saved. Check the red boxes.');
    }
    setState(() => _saving = true);
    final updated = ProfileModel(
      teamRole: _old.teamRole,
      id: _old.id,
      role: _old.role,
      isActive: _old.isActive,
      createdAt: _old.createdAt,
      fullName: _name.text.trim(),
      companyName: AppConfig.useSampleData
          ? _company.text.trim()
          : _old.companyName,
      phone: samePhone ? _old.phone : phone,
      city: _city.text.trim(),
      state: _state.text.trim(),
      pincode: pincode,
      street: _street.text.trim(),
    );
    try {
      await AuthService.updateProfile(updated);
      if (mounted) Navigator.pop(context, updated);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showF1Toast(context, 'Not saved. ${errorMessage(e)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final onlyDigits = [FilteringTextInputFormatter.digitsOnly];
    final large = MediaQuery.textScalerOf(context).scale(16) > 21;
    final city = F1Field(
      label: 'City',
      controller: _city,
      textInputAction: TextInputAction.next,
    );
    final state = F1Field(
      label: 'State',
      controller: _state,
      textInputAction: TextInputAction.next,
    );
    // Leaving while the server is answering would hide how it ended.
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        backgroundColor: F1Colors.background,
        bottomNavigationBar: F1ActionBar(
          action: ButtonPair(
            wide: 2,
            first: F1Button(
              'Cancel',
              kind: F1ButtonKind.ghost,
              onPressed: _saving ? null : () => Navigator.pop(context),
            ),
            second: F1Button(
              'Save changes',
              loading: _saving,
              onPressed: _save,
            ),
          ),
        ),
        body: Column(
          children: [
            ProfileHeader(_old),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const F1ListHead('Contact'),
                    F1Field(
                      label: 'Full name',
                      controller: _name,
                      error: _nameError,
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: 16),
                    // STATIC: with the real backend this box is read-only, because
                    // save_my_profile does not take a company name.
                    F1Field(
                      label: 'Company',
                      controller: _company,
                      readOnly: !AppConfig.useSampleData,
                      hint: AppConfig.useSampleData
                          ? null
                          : 'Only FLEET1 can change this.',
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: 16),
                    F1Field(
                      label: 'Phone',
                      prefix: '+91',
                      controller: _phone,
                      error: _phoneError,
                      keyboardType: TextInputType.phone,
                      inputFormatters: onlyDigits,
                      maxLength: 10,
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: 20),
                    const F1ListHead('Address'),
                    F1Field(
                      label: 'Street or area',
                      controller: _street,
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: 16),
                    if (large) ...[
                      city,
                      const SizedBox(height: 16),
                      state,
                    ] else
                      Row(
                        spacing: 12,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: city),
                          Expanded(child: state),
                        ],
                      ),
                    const SizedBox(height: 16),
                    F1Field(
                      label: 'PIN code',
                      controller: _pincode,
                      error: _pincodeError,
                      keyboardType: TextInputType.number,
                      inputFormatters: onlyDigits,
                      maxLength: 6,
                      textInputAction: TextInputAction.done,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
