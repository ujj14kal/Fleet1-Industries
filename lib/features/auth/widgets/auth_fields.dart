import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../design/design.dart';

bool isEmail(String text) =>
    RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(text.trim());

/// "98765 43210" from ten digits.
String spacedPhone(String digits) => digits.length < 6
    ? digits
    : '${digits.substring(0, 5)} ${digits.substring(5)}';

/// Ten digits of an Indian mobile number, after a fixed +91.
class PhoneField extends StatelessWidget {
  const PhoneField({
    super.key,
    required this.controller,
    this.onChanged,
    this.onSubmitted,
  });
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) => F1Field(
    label: 'Phone',
    placeholder: '98765 43210',
    prefix: '+91',
    controller: controller,
    keyboardType: TextInputType.phone,
    autofillHints: const [AutofillHints.telephoneNumberNational],
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(10),
    ],
    onChanged: onChanged,
    onSubmitted: onSubmitted,
  );
}

/// Boxes for a code, with one unseen field over them that takes the typing.
/// Under them, the wait before a new code can be asked for.
class CodeEntry extends StatefulWidget {
  const CodeEntry({
    super.key,
    required this.controller,
    required this.onResend,
    required this.changeLabel,
    required this.onChange,
    this.onChanged,
    this.maxDigits = 6,
  });

  final TextEditingController controller;
  final VoidCallback onResend;

  /// "Change number" or "Change email".
  final String changeLabel;
  final VoidCallback onChange;
  final VoidCallback? onChanged;

  /// Six boxes show at first. More appear when a longer code is typed.
  final int maxDigits;

  @override
  State<CodeEntry> createState() => _CodeEntryState();
}

class _CodeEntryState extends State<CodeEntry> {
  static const _wait = 30;
  final _focus = FocusNode();
  Timer? _clock;
  int _left = _wait;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_redraw);
    _focus.addListener(_redraw);
    _start();
  }

  void _redraw() => setState(() {});

  void _start() {
    _clock?.cancel();
    _left = _wait;
    _clock = Timer.periodic(const Duration(seconds: 1), (t) {
      setState(() => _left--);
      if (_left <= 0) t.cancel();
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    widget.controller.removeListener(_redraw);
    _focus.dispose();
    super.dispose();
  }

  Widget _box(int i, String code) {
    final full = i < code.length;
    final current = i == code.length;
    return Expanded(
      child: Container(
        height: 58,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(
          color: full ? F1Colors.navyTint : F1Colors.surface,
          borderRadius: const BorderRadius.all(Radius.circular(16)),
          border: Border.all(
            color: full || current ? F1Colors.navy : F1Colors.lineStrong,
            width: current ? 2 : 1,
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            full ? code[i] : '',
            style: F1Text.title.copyWith(fontSize: 24, height: 1),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final code = widget.controller.text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 20,
      children: [
        Stack(
          children: [
            ExcludeSemantics(
              child: Row(
                spacing: 8,
                children: [
                  for (var i = 0; i < max(6, code.length); i++) _box(i, code),
                ],
              ),
            ),
            Positioned.fill(
              child: Semantics(
                label: 'Code',
                child: TextField(
                  controller: widget.controller,
                  focusNode: _focus,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(widget.maxDigits),
                  ],
                  onChanged: (_) => widget.onChanged?.call(),
                  showCursor: false,
                  style: const TextStyle(color: Colors.transparent),
                  decoration: const InputDecoration(
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(vertical: 18),
                  ),
                ),
              ),
            ),
          ],
        ),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (_left > 0)
              Text(
                'Resend code in 0:${'$_left'.padLeft(2, '0')}',
                style: F1Text.sub.copyWith(fontFeatures: F1Text.tabular),
              )
            else
              F1Link(
                'Resend code',
                onTap: () {
                  widget.controller.clear();
                  setState(_start);
                  widget.onResend();
                },
              ),
            F1Link(widget.changeLabel, onTap: widget.onChange),
          ],
        ),
      ],
    );
  }
}

/// Why a new password cannot be used yet, or null when it can.
String? passwordProblem(String password, String again) =>
    _rules.any((r) => !r.$2(password))
    ? 'Your password needs all four things in the list.'
    : password != again
    ? 'The two passwords do not match.'
    : null;

final _rules = <(String, bool Function(String))>[
  ('8 or more characters', (p) => p.length >= 8),
  ('1 capital letter', (p) => p.contains(RegExp('[A-Z]'))),
  ('1 number', (p) => p.contains(RegExp('[0-9]'))),
  ('1 symbol (like @ # !)', (p) => p.contains(RegExp('[^A-Za-z0-9]'))),
];

/// A new password, the rules it must meet, and the same password again.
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
    final rules = [
      for (final (text, ok) in _rules) _rule(text, ok(widget.password.text)),
    ];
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
        for (var i = 0; i < rules.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Expanded(child: rules[i]),
              Expanded(child: rules[i + 1]),
            ],
          ),
        ],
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
