import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/app_config.dart';
import '../../../core/services/auth_service.dart';
import '../../../design/design.dart';
import '../../../shared/widgets/support_email.dart';
import '../widgets/auth_page.dart';
import '../login_ways.dart';
import '../phone_code_screen.dart';
import '../opening/opening.dart';

class MLoginScreen extends StatefulWidget {
  const MLoginScreen({super.key});
  @override
  State<MLoginScreen> createState() => _MLoginScreenState();
}

class _MLoginScreenState extends State<MLoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;
  String? _error;
  int _tries = 0;

  @override
  void dispose() {
    _email.dispose();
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

  Future<void> _login() =>
      _signIn(() => AuthService.signIn(_email.text.trim(), _password.text));

  Future<void> _google() => _signIn(AuthService.signInWithGoogle);

  /// [way] gives null when the person changed their mind.
  Future<void> _signIn(Future<AuthResult?> Function() way) async {
    if (_loading) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    final res = await way();
    if (!mounted) return;
    setState(() => _loading = false);
    if (res == null) return;
    res.isSuccess ? context.go('/m/home') : _fail(res.error);
  }

  Future<void> _sendCode(String? number) async {
    if (number == null) return _fail('Enter a 10-digit mobile number.');
    setState(() => _error = null);
    final error = await AuthService.sendPhoneCode(number);
    if (!mounted) return;
    if (error != null) return _fail(error);
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (page) => PhoneCodeScreen(
          number: number,
          read: AuthService.readCode,
          lead: AppConfig.useSampleData
              ? 'Sample version: no SMS was sent. Type any 6 digits.'
              : null,
          onResend: () => AuthService.sendPhoneCode(number),
          onCode: (code) async {
            final res = await AuthService.signInWithPhone(code);
            if (res.isSuccess && page.mounted) page.go('/m/home');
            return res.error;
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      LoginPage(lead: 'Sign in to book and track trucks', form: _form()),
      if (_loading) const Positioned.fill(child: BootView.signIn()),
    ],
  );

  Widget _form() => Shake(
    tries: _tries,
    child: AutofillGroup(
      child: LoginWays(
        hasPhone: AppConfig.hasPhoneLogin,
        hasGoogle: AppConfig.hasGoogleLogin,
        emailForm: _emailForm(),
        onNumber: _sendCode,
        onGoogle: _google,
        onChanged: _clearError,
        phoneError: _error == null ? null : AuthError(_error!),
        foot: [
          if (AppConfig.useSampleData)
            const F1Notice(
              kind: F1NoticeKind.warn,
              title: 'Sample version',
              body:
                  'Any number, code, email or password will sign you in. '
                  'Bookings are cleared when the app restarts.',
            ),
          Column(
            children: [
              Text(
                'New to Fleet1?',
                textAlign: TextAlign.center,
                style: F1Text.body.copyWith(color: F1Colors.ink2),
              ),
              const SizedBox(height: 4),
              Text(
                'Accounts are by invitation. Ask your company\'s owner '
                'to add you. If your company is new, email $kJoinEmail.',
                textAlign: TextAlign.center,
                style: F1Text.sub,
              ),
              F1Link(
                'Need help? $kSupportEmail',
                onTap: () => writeEmail(context, kSupportEmail),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _emailForm() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      F1Field(
        label: 'Email',
        placeholder: 'you@company.com',
        controller: _email,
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
          onTap: () =>
              context.push('/forgot-password', extra: _email.text.trim()),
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
    ],
  );
}
