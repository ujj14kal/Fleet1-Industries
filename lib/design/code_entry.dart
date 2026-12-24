import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'controls.dart';
import 'tokens.dart';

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
