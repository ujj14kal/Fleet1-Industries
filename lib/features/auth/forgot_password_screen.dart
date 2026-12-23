import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/app_config.dart';
import '../../core/constants/app_colors.dart';
import '../../core/services/auth_service.dart';
import '../../shared/widgets/custom_text_field.dart';
import '../../shared/widgets/fleet1_app_bar.dart';
import '../../shared/widgets/industry_widgets.dart';
import '../../shared/widgets/primary_button.dart';

/// Sets a password with a code sent by email. Also the first login of someone
/// who was invited, because an invited person has no password yet.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});
  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false, _sent = false, _hidden = true;
  String? _error;

  @override
  void dispose() {
    for (final c in [_email, _code, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<String?> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await action();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  void _send() {
    final email = _email.text.trim();
    if (!RegExp(r'^\S+@\S+\.\S+$').hasMatch(email)) {
      return setState(() => _error = 'Enter a valid email address.');
    }
    _run(() async {
      final error = await AuthService.sendPasswordCode(email);
      _sent = _sent || error == null;
      return error;
    });
  }

  void _save() {
    final code = _code.text.trim();
    if (code.isEmpty) {
      return setState(() => _error = 'Enter the code from the email.');
    }
    if (_password.text.length < 8) {
      return setState(() => _error = 'Use at least 8 characters.');
    }
    _run(() async {
      final res = await AuthService.setPassword(
        _email.text.trim(),
        code,
        _password.text,
      );
      if (res.isSuccess && mounted) context.go('/m/home');
      return res.error;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: Fleet1AppBar(
      title: 'Set Password',
      onBack: () => goBack(context, '/login'),
    ),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        if (_sent && AppConfig.useSampleData)
          const Notice(
            'Sample version: no email was sent. The real app will email a '
            'code here.',
            kind: NoticeKind.success,
          )
        else ...[
          if (_sent)
            Notice(
              'If ${_email.text.trim()} has an account, a code is on its way. '
              'Check the spam folder too.',
              kind: NoticeKind.success,
            )
          else
            const Text(
              'First login or forgotten password: enter your email and we '
              'will send you a code.',
            ),
          const SizedBox(height: 20),
          if (!_sent)
            Fleet1TextField(
              label: 'Email Address',
              hint: 'your@company.com',
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              prefixIcon: Icons.email_outlined,
            )
          else ...[
            Fleet1TextField(
              label: 'Code from the email',
              hint: '',
              controller: _code,
              keyboardType: TextInputType.number,
              prefixIcon: Icons.pin_outlined,
            ),
            const SizedBox(height: 14),
            Fleet1TextField(
              label: 'New password',
              hint: 'At least 8 characters',
              controller: _password,
              obscureText: _hidden,
              prefixIcon: Icons.lock_outline_rounded,
              suffixIcon: _hidden
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
              onSuffixTap: () => setState(() => _hidden = !_hidden),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 14),
            Notice(_error!, kind: NoticeKind.error),
          ],
          const SizedBox(height: 24),
          PrimaryButton(
            label: _sent ? 'Save and Sign In' : 'Send Code',
            loading: _busy,
            onTap: _sent ? _save : _send,
          ),
          if (_sent)
            TextButton(
              onPressed: _busy ? null : _send,
              child: const Text('Send a new code'),
            ),
        ],
      ],
    ),
  );
}
