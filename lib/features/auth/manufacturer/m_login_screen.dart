import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/app_config.dart';
import '../../../core/services/auth_service.dart';
import '../../../design/design.dart';
import '../../../shared/widgets/support_email.dart';
import '../widgets/auth_page.dart';
import '../widgets/boot_view.dart';
import '../widgets/google_sheet.dart';

class MLoginScreen extends StatefulWidget {
  const MLoginScreen({super.key});
  @override
  State<MLoginScreen> createState() => _MLoginScreenState();
}

class _MLoginScreenState extends State<MLoginScreen> {
  final _name = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;
  String? _error;
  int _tries = 0;

  @override
  void dispose() {
    _name.dispose();
    _password.dispose();
    super.dispose();
  }

  void _fail(String? error) => setState(() {
    _error = error;
    _tries++;
  });

  void _clearError([_]) {
    if (_error != null) setState(() => _error = null);
  }

  Future<void> _login() async {
    if (_loading) return;
    final name = _name.text.trim();
    // STATIC: needs phone numbers as logins in the backend. AuthService signs
    // people in by email only.
    if (RegExp(r'^\+?[\d\s-]{10,}$').hasMatch(name)) {
      return _fail(
        'Coming soon: signing in with a phone number. Use your email for now.',
      );
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    final res = await AuthService.signIn(name, _password.text);
    if (!mounted) return;
    setState(() => _loading = false);
    if (!res.isSuccess) return _fail(res.error);
    if (res.profile?.role != 'manufacturer') {
      return _fail('This login does not belong to a company account.');
    }
    context.go('/m/home');
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Scaffold(
        backgroundColor: F1Colors.background,
        body: SingleChildScrollView(
          child: Column(children: [_header(), _form()]),
        ),
      ),
      if (_loading) const Positioned.fill(child: BootView('Signing you in…')),
    ],
  );

  Widget _header() => F1Header(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: F1Space.gutter),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const F1Logo(),
          const SizedBox(height: 28),
          Semantics(
            header: true,
            child: Text(
              'Welcome back',
              style: F1Text.claim.copyWith(color: F1Colors.onNavy),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Sign in to book and track trucks',
            style: F1Text.sub.copyWith(color: F1Colors.onNavy),
          ),
        ],
      ),
    ),
  );

  Widget _form() => Padding(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
    child: Shake(
      tries: _tries,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            F1Button(
              'Sign in with Google',
              kind: F1ButtonKind.navy,
              leading: const GoogleMark(),
              onPressed: () => showGoogleSheet(context),
            ),
            const SizedBox(height: 16),
            Row(
              spacing: 12,
              children: [
                const Expanded(child: Divider(color: F1Colors.line)),
                F1AtMost(
                  share: .6,
                  child: Text(
                    'or use your password',
                    textAlign: TextAlign.center,
                    style: F1Text.fine.copyWith(
                      color: F1Colors.ink2,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ),
                const Expanded(child: Divider(color: F1Colors.line)),
              ],
            ),
            const SizedBox(height: 20),
            F1Field(
              label: 'Phone or email',
              placeholder: '98765 43210 or you@company.com',
              controller: _name,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username],
              onChanged: _clearError,
            ),
            const SizedBox(height: 16),
            F1PasswordField(
              placeholder: 'Your password',
              controller: _password,
              textInputAction: TextInputAction.done,
              onChanged: _clearError,
              onSubmitted: (_) => _login(),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: F1Link(
                'First login or forgot password?',
                onTap: () => context.push('/forgot-password'),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 4),
              AuthError(_error!),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 8),
            Stack(
              alignment: Alignment.center,
              children: [
                F1Button('Sign in', onPressed: _login),
                const Positioned(
                  right: 20,
                  child: IgnorePointer(
                    child: F1Icon(F1Icons.arrow, color: F1Colors.ink),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            F1Button(
              'Sign in with OTP',
              kind: F1ButtonKind.soft,
              onPressed: () => context.push('/sign-in/phone'),
            ),
            if (AppConfig.useSampleData) ...[
              const SizedBox(height: 16),
              const F1Notice(
                kind: F1NoticeKind.warn,
                title: 'Sample version',
                body:
                    'Any email and password will sign you in. Bookings are '
                    'cleared when the app restarts.',
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'New to Fleet1?',
                  style: F1Text.body.copyWith(color: F1Colors.ink2),
                ),
                F1Link('Create account', onTap: () => context.push('/signup')),
              ],
            ),
            Text(
              'For now, accounts are by invitation. Ask your company\'s owner '
              'to add you. If your company is new, email $kJoinEmail.',
              textAlign: TextAlign.center,
              style: F1Text.sub,
            ),
            Center(
              child: F1Link(
                'Need help? $kSupportEmail',
                onTap: () => writeEmail(context, kSupportEmail),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
