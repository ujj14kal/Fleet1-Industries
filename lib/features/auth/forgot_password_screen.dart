import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/app_config.dart';
import '../../core/services/auth_service.dart';
import '../../design/design.dart';
import '../../shared/widgets/industry_widgets.dart' show goBack;
import 'widgets/auth_fields.dart';
import 'widgets/auth_page.dart';

enum _Step { email, code, password, done }

/// Sets a password with a code sent by email. Also the first login of someone
/// who was invited, because an invited person has no password yet.
///
/// The sample version has no email to send, so there it shows every page and
/// says that nothing was sent or saved.
class ForgotPasswordScreen extends StatefulWidget {
  /// What was typed on the login page, so that it is not asked again.
  final String email;
  const ForgotPasswordScreen({super.key, this.email = ''});
  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _again = TextEditingController();
  _Step _step = _Step.email;
  bool _busy = false;
  String? _error;
  int _tries = 0;

  @override
  void dispose() {
    for (final c in [_email, _code, _password, _again]) {
      c.dispose();
    }
    super.dispose();
  }

  void _fail(String? error) => setState(() {
    _error = error;
    _tries++;
  });

  void _clearError() {
    if (_error != null) setState(() => _error = null);
  }

  void _show(_Step step) => setState(() {
    _step = step;
    _error = null;
  });

  void _back() {
    if (_busy) return;
    switch (_step) {
      case _Step.email:
        goBack(context, '/login');
      case _Step.code:
        _show(_Step.email);
      case _Step.password:
        _show(_Step.code);
      case _Step.done:
        _finish();
    }
  }

  /// The real app is signed in by now. The sample version is not.
  void _finish() => context.go(AppConfig.useSampleData ? '/login' : '/m/home');

  /// Runs [action] with the button spinning. True when it had no error.
  Future<bool> _run(Future<String?> Function() action) async {
    if (_busy) return false;
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await action();
    if (!mounted) return false;
    setState(() => _busy = false);
    if (error != null) _fail(error);
    return error == null;
  }

  Future<void> _send() async {
    final email = _email.text.trim();
    if (!isEmail(email)) return _fail('Enter a valid email address.');
    if (await _run(() => AuthService.sendPasswordCode(email))) {
      _code.clear();
      _show(_Step.code);
    }
  }

  Future<void> _resend() async {
    final sent = await _run(
      () => AuthService.sendPasswordCode(_email.text.trim()),
    );
    if (sent && mounted) {
      showF1Toast(
        context,
        AppConfig.useSampleData
            ? 'Sample version: no email was sent.'
            : 'A new code is on its way.',
      );
    }
  }

  void _checkCode() => _code.text.length < 6
      ? _fail('Type all the digits of the code.')
      : _show(_Step.password);

  Future<void> _save() async {
    final problem = passwordProblem(_password.text, _again.text);
    if (problem != null) return _fail(problem);
    if (AppConfig.useSampleData) return _show(_Step.done);
    final saved = await _run(() async {
      final res = await AuthService.setPassword(
        _email.text.trim(),
        _code.text,
        _password.text,
      );
      return res.isSuccess ? null : res.error ?? 'Please try again.';
    });
    if (saved) _show(_Step.done);
  }

  @override
  Widget build(BuildContext context) => switch (_step) {
    _Step.email => AuthPage(
      title: 'Forgot password',
      onBack: _back,
      step: _step,
      ask: 'What is your email?',
      lead: 'First login or forgotten password: we will email you a code.',
      error: _error,
      tries: _tries,
      children: [
        F1Field(
          label: 'Email',
          placeholder: 'you@company.com',
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.email],
          onChanged: (_) => _clearError(),
          onSubmitted: (_) => _send(),
        ),
        F1Button.go('Send code', loading: _busy, onPressed: _send),
      ],
    ),
    _Step.code => AuthPage(
      title: 'Verify email',
      onBack: _back,
      step: _step,
      ask: 'Enter the code',
      lead: AppConfig.useSampleData
          ? 'Sample version: no email was sent. Type any 6 digits.'
          : 'If ${_email.text.trim()} has an account, a code is on its way. '
                'Check the spam folder too.',
      error: _error,
      tries: _tries,
      children: [
        CodeEntry(
          controller: _code,
          // How long the emailed code is, is a setting of the backend.
          maxDigits: 10,
          onChanged: _clearError,
          onResend: _resend,
          changeLabel: 'Change email',
          onChange: _back,
        ),
        F1Button.go('Continue', loading: _busy, onPressed: _checkCode),
      ],
    ),
    // The code is checked together with the new password, so a wrong code
    // shows here. The link leads back to it.
    _Step.password => AuthPage(
      title: 'New password',
      onBack: _back,
      step: _step,
      ask: 'Set a new password',
      lead: 'Pick one you have not used before.',
      error: _error,
      tries: _tries,
      children: [
        NewPasswordFields(
          password: _password,
          again: _again,
          onChanged: _clearError,
          onSubmitted: _save,
        ),
        F1Button.go('Save password', loading: _busy, onPressed: _save),
        if (_error != null)
          Center(child: F1Link('Change the code', onTap: _busy ? null : _back)),
      ],
    ),
    _Step.done when AppConfig.useSampleData => AuthEnd(
      onBack: _back,
      picture: const AuthMark(F1Icons.time),
      title: 'That was the last step',
      body: 'Sample version: no password was saved.',
      actions: [F1Button.go('Back to sign in', onPressed: _finish)],
    ),
    _Step.done => AuthEnd(
      onBack: _back,
      party: true,
      picture: const AuthMark(F1Icons.check, done: true),
      title: 'Password changed',
      body: 'You are signed in. Use the new password next time.',
      actions: [F1Button.go('Open Fleet1 Logistics', onPressed: _finish)],
    ),
  };
}
