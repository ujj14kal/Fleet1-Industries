import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design/design.dart';

bool isMobileNumber(String digits) => RegExp(r'^[6-9]\d{9}$').hasMatch(digits);

/// `98765 43210`, from `9876543210`.
String spacedNumber(String digits) =>
    '${digits.substring(0, 5)} ${digits.substring(5)}';

/// Ten digits, from the server's `+919876543210`.
String? tenDigits(String? phone) => phone?.replaceFirst('+91', '');

/// Why this cannot be a new login, or null. Empty means not given.
String? loginDetailsProblem(
  String number,
  String email, {
  bool emailNeeded = false,
}) {
  if (number.isNotEmpty && !isMobileNumber(number)) {
    return 'Enter a 10-digit mobile number.';
  }
  if (email.isNotEmpty &&
      !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
    return 'Enter a valid email address.';
  }
  if (email.isEmpty && emailNeeded) {
    return 'An owner needs an email address, because bills are sent there.';
  }
  return number.isEmpty && email.isEmpty
      ? 'Enter a mobile number or an email address.'
      : null;
}

class LoginNumberField extends StatelessWidget {
  const LoginNumberField({
    super.key,
    required this.controller,
    this.own = false,
    this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController controller;

  /// The person's own number, which the phone may fill in.
  final bool own;
  final VoidCallback? onChanged;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) => F1Field(
    label: 'Mobile number',
    placeholder: '98765 43210',
    prefix: '+91',
    controller: controller,
    keyboardType: TextInputType.phone,
    textInputAction: onSubmitted == null
        ? TextInputAction.next
        : TextInputAction.done,
    autofillHints: own ? const [AutofillHints.telephoneNumber] : null,
    inputFormatters: [IndianNumber()],
    onChanged: (_) => onChanged?.call(),
    onSubmitted: (_) => onSubmitted?.call(),
  );
}

/// In a sheet: the number someone in the team signs in with. Closes with true
/// once it is saved.
class LoginNumberForm extends StatefulWidget {
  const LoginNumberForm({
    super.key,
    required this.number,
    required this.rests,
    required this.canRemove,
    required this.onSave,
  });

  /// Ten digits, or null when they have none yet.
  final String? number;

  /// Nobody used it for 90 days, so it opens nothing until it is saved again.
  final bool rests;

  /// They can also sign in with an email.
  final bool canRemove;

  /// Gets null to take the number away. Returns what went wrong, or null.
  final Future<String?> Function(String? number) onSave;

  @override
  State<LoginNumberForm> createState() => _LoginNumberFormState();
}

class _LoginNumberFormState extends State<LoginNumberForm> {
  late final _number = TextEditingController(text: widget.number);
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  Future<void> _save(String? number) async {
    if (_saving) return;
    if (number != null && !isMobileNumber(number)) {
      return setState(() => _error = 'Enter a 10-digit mobile number.');
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await widget.onSave(number);
    if (!mounted) return;
    if (error == null) return Navigator.pop(context, true);
    setState(() {
      _saving = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 16,
    children: [
      if (widget.rests)
        const F1Notice(
          title: 'Not used for 90 days',
          body:
              'This number is switched off, because unused numbers are given '
              'to new people. If it is still theirs, save it again.',
        )
      else
        Text(
          widget.number == null
              ? 'They sign in with this number and a code by SMS.'
              : 'They sign in with this number and a code by SMS. A new number '
                    'signs them out on their phone.',
          style: F1Text.sub,
        ),
      LoginNumberField(
        controller: _number,
        onSubmitted: () => _save(_number.text),
      ),
      if (_error != null) F1Notice(title: _error!, kind: F1NoticeKind.error),
      F1Button(
        'Save number',
        loading: _saving,
        onPressed: () => _save(_number.text),
      ),
      if (widget.canRemove && widget.number != null)
        F1Button(
          'Remove number',
          kind: F1ButtonKind.danger,
          onPressed: _saving ? null : () => _save(null),
        ),
    ],
  );
}

/// Keeps the ten digits of an Indian number, also when it is pasted or filled
/// in as `+91 98765 43210` or `098765 43210`.
class IndianNumber extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue v) {
    var digits = v.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length > 10) {
      digits = digits.replaceFirst(RegExp(r'^(0|91)'), '');
    }
    if (digits.length > 10) digits = digits.substring(0, 10);
    if (digits == v.text) return v;
    return TextEditingValue(
      text: digits,
      selection: TextSelection.collapsed(offset: digits.length),
    );
  }
}
