import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../design/design.dart';
import '../../shared/widgets/industry_widgets.dart' show goBack;
import 'widgets/auth_fields.dart';
import 'widgets/auth_page.dart';

enum _Step { phone, code, end }

/// Signing in with a code sent to a phone. Only the pages: nothing is sent,
/// and nobody is signed in.
class PhoneLoginScreen extends StatefulWidget {
  const PhoneLoginScreen({super.key});
  @override
  State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends State<PhoneLoginScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  _Step _step = _Step.phone;
  String? _error;
  int _tries = 0;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  void _fail(String error) => setState(() {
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

  void _back() => switch (_step) {
    _Step.phone => goBack(context, '/login'),
    _Step.code => _show(_Step.phone),
    _Step.end => context.go('/login'),
  };

  void _send() {
    if (_phone.text.length != 10) {
      return _fail('Phone number must be 10 digits.');
    }
    // STATIC: needs text messages (an SMS provider) in the backend and a
    // "send phone code" function in AuthService.
    showF1Toast(context, 'Coming soon: no code was sent.');
    _show(_Step.code);
  }

  void _verify() {
    if (_code.text.length != 6) {
      return _fail('Type all 6 digits of the code.');
    }
    // STATIC: needs a "check phone code" function in AuthService that signs
    // the person in and opens /m/home.
    showF1Toast(context, 'Coming soon: the code was not checked.');
    _show(_Step.end);
  }

  @override
  Widget build(BuildContext context) => switch (_step) {
    _Step.phone => AuthPage(
      title: 'Sign in with OTP',
      onBack: _back,
      step: _step,
      ask: 'What is your phone number?',
      lead: 'Signing in with a 6-digit code is coming soon.',
      error: _error,
      tries: _tries,
      children: [
        PhoneField(
          controller: _phone,
          onChanged: (_) => _clearError(),
          onSubmitted: (_) => _send(),
        ),
        F1Button.go('Send OTP', onPressed: _send),
      ],
    ),
    _Step.code => AuthPage(
      title: 'Verify phone',
      onBack: _back,
      step: _step,
      ask: 'Enter the code',
      lead:
          'Coming soon: nothing was sent to +91 ${spacedPhone(_phone.text)}. '
          'Type any 6 digits.',
      error: _error,
      tries: _tries,
      children: [
        CodeEntry(
          controller: _code,
          onChanged: _clearError,
          // STATIC: needs the same "send phone code" function as above.
          onResend: () =>
              showF1Toast(context, 'Coming soon: no code was sent.'),
          changeLabel: 'Change number',
          onChange: _back,
        ),
        F1Button.go('Verify', onPressed: _verify),
      ],
    ),
    _Step.end => AuthEnd(
      onBack: _back,
      picture: const AuthMark(F1Icons.time),
      title: 'Coming soon',
      body:
          'Signing in with a phone code is not ready yet, so you are not '
          'signed in. Use your email and password for now.',
      actions: [F1Button.go('Back to sign in', onPressed: _back)],
    ),
  };
}
