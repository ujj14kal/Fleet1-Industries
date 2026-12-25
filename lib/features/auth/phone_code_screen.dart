import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../design/design.dart';
import 'login_number.dart';
import 'opening/opening.dart';
import 'widgets/auth_page.dart';

/// Six boxes for the code of the SMS. It goes on by itself when the last digit
/// is typed, or when the phone has read the SMS.
class PhoneCodeScreen extends StatefulWidget {
  const PhoneCodeScreen({
    super.key,
    required this.number,
    required this.read,
    required this.onResend,
    required this.onCode,
    this.lead,
  });

  final String number;

  /// The code, once the phone has read it by itself.
  final ValueListenable<String?> read;

  /// Both return what went wrong, or null.
  final Future<String?> Function() onResend;
  final Future<String?> Function(String code) onCode;
  final String? lead;

  @override
  State<PhoneCodeScreen> createState() => _PhoneCodeScreenState();
}

class _PhoneCodeScreenState extends State<PhoneCodeScreen> {
  final _code = TextEditingController();
  bool _busy = false;
  bool _verifying = false;
  String? _error;
  int _tries = 0;

  @override
  void initState() {
    super.initState();
    widget.read.addListener(_onRead);
    // The SMS can be faster than this page.
    WidgetsBinding.instance.addPostFrameCallback((_) => _onRead());
  }

  @override
  void dispose() {
    widget.read.removeListener(_onRead);
    _code.dispose();
    super.dispose();
  }

  void _onRead() {
    final code = widget.read.value;
    if (!mounted || code == null) return;
    _code.text = code;
    _check(code);
  }

  Future<void> _run(Future<String?> Function() action, {String? done}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _verifying = done == null;
      _error = null;
    });
    final error = await action();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
      if (error != null) _tries++;
    });
    if (error == null && done != null) showF1Toast(context, done);
  }

  void _check(String code) => _run(() => widget.onCode(code));

  void _submit() => _code.text.length < 6
      ? setState(() {
          _error = 'Type all 6 digits of the code.';
          _tries++;
        })
      : _check(_code.text);

  void _typed() {
    if (_error != null) setState(() => _error = null);
    if (_code.text.length == 6) _submit();
  }

  void _back() {
    if (!_busy) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      _form(),
      if (_busy && _verifying) const Positioned.fill(child: BootView.signIn()),
    ],
  );

  Widget _form() => AuthPage(
    title: 'Verify number',
    onBack: _back,
    step: widget.number,
    ask: 'Enter the code',
    lead:
        widget.lead ??
        'If +91 ${spacedNumber(widget.number)} has a FLEET1 login, an SMS is '
            'on its way. No SMS? Ask your company to add this number.',
    error: _error,
    tries: _tries,
    children: [
      CodeEntry(
        controller: _code,
        onChanged: _typed,
        onResend: () => _run(
          widget.onResend,
          done: widget.lead == null ? 'A new code is on its way.' : null,
        ),
        changeLabel: 'Change number',
        onChange: _back,
      ),
      F1Button.go('Continue', loading: _busy, onPressed: _submit),
    ],
  );
}
