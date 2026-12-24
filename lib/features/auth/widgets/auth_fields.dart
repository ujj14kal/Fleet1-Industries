import 'package:flutter/material.dart';

import '../../../design/design.dart';

bool isEmail(String text) =>
    RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(text.trim());

/// Why a new password cannot be used yet, or null when it can. The server asks
/// for the same length.
String? passwordProblem(String password, String again) => !_longEnough(password)
    ? 'Use at least 8 characters.'
    : password != again
    ? 'The two passwords do not match.'
    : null;

bool _longEnough(String password) => password.length >= 8;

/// A new password, the rule it must meet, and the same password again.
class NewPasswordFields extends StatefulWidget {
  const NewPasswordFields({
    super.key,
    required this.password,
    required this.again,
    required this.onChanged,
    this.onSubmitted,
  });
  final TextEditingController password;
  final TextEditingController again;
  final VoidCallback onChanged;
  final VoidCallback? onSubmitted;

  @override
  State<NewPasswordFields> createState() => _NewPasswordFieldsState();
}

class _NewPasswordFieldsState extends State<NewPasswordFields> {
  bool _hidden = true;

  Widget _rule(String text, bool ok) => Semantics(
    label: '$text, ${ok ? 'done' : 'not yet'}',
    excludeSemantics: true,
    child: Row(
      spacing: 6,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: ok ? F1Colors.green : null,
            border: Border.all(
              color: ok ? F1Colors.green : F1Colors.lineStrong,
              width: 2,
            ),
          ),
        ),
        Expanded(
          child: Text(
            text,
            style: F1Text.fine.copyWith(
              color: ok ? F1Colors.ink : F1Colors.ink3,
              fontWeight: ok ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        F1Field(
          label: 'Password',
          placeholder: 'Create a password',
          controller: widget.password,
          obscure: _hidden,
          autofillHints: const [AutofillHints.newPassword],
          textInputAction: TextInputAction.next,
          onChanged: (_) {
            setState(() {});
            widget.onChanged();
          },
          trailing: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: F1Link(
              _hidden ? 'Show' : 'Hide',
              onTap: () => setState(() => _hidden = !_hidden),
            ),
          ),
        ),
        const SizedBox(height: 12),
        _rule('8 or more characters', _longEnough(widget.password.text)),
        const SizedBox(height: 16),
        F1Field(
          label: 'Type it again',
          placeholder: 'Same password',
          controller: widget.again,
          obscure: _hidden,
          autofillHints: const [AutofillHints.newPassword],
          textInputAction: TextInputAction.done,
          onChanged: (_) => widget.onChanged(),
          onSubmitted: (_) => widget.onSubmitted?.call(),
        ),
      ],
    );
  }
}
