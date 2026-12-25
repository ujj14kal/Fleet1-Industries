import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../design/design.dart';
import 'login_number.dart';
import 'opening/opening.dart';

/// "Welcome back": the navy greeting and, over the whole height below it, the
/// form. On a small screen, or above the keyboard, the page scrolls instead.
class LoginPage extends StatelessWidget {
  const LoginPage({super.key, required this.lead, required this.form});
  final String lead;
  final Widget form;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.transparent,
    body: CustomScrollView(
      slivers: [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Column(
            children: [
              LoginEntrance.greeting(context, _header(context)),
              Expanded(
                child: LoginEntrance.sheet(
                  context,
                  ClipPath(
                    clipper: _Paper(LoginEntrance.of(context)),
                    child: Stack(
                      clipBehavior: Clip.none,
                      fit: StackFit.expand,
                      children: [
                        Positioned.fill(
                          top: -F1Radius.header.bottomLeft.y,
                          child: const ColoredBox(color: F1Colors.background),
                        ),
                        SafeArea(
                          top: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
                            child: form,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _header(BuildContext context) {
    final tall = MediaQuery.sizeOf(context).height >= 740;
    final padding = MediaQuery.paddingOf(context);
    return F1Header(
      rounded: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          F1Space.gutter + padding.left,
          tall ? 12 : 0,
          F1Space.gutter + padding.right,
          tall ? 16 : 0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const F1Logo(),
            SizedBox(height: tall ? 56 : 28),
            Semantics(
              header: true,
              child: Text(
                'Welcome back',
                style: F1Text.claim.copyWith(color: F1Colors.onNavy),
              ),
            ),
            const SizedBox(height: 4),
            Text(lead, style: F1Text.sub.copyWith(color: F1Colors.onNavy)),
          ],
        ),
      ),
    );
  }
}

/// Reveal the sheet from below, following the curve of the navy header.
/// A clip keeps both the paper and its type opaque throughout the move.
class _Paper extends CustomClipper<Path> {
  _Paper(this.exit) : super(reclip: exit);
  final Animation<double> exit;

  @override
  Path getClip(Size size) {
    const uncover = Interval(.48, .83, curve: Cubic(.35, 0, .28, 1));
    final r = F1Radius.header.bottomLeft;
    final top = (size.height + r.y) * (1 - uncover.transform(exit.value));
    return Path()
      ..moveTo(0, top - r.y)
      ..arcToPoint(Offset(r.x, top), radius: r, clockwise: false)
      ..lineTo(size.width - r.x, top)
      ..arcToPoint(Offset(size.width, top - r.y), radius: r, clockwise: false)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
  }

  @override
  bool shouldReclip(_Paper oldClipper) => exit != oldClipper.exit;
}

/// The ways to sign in: mobile number or email, and Google below both. Shares
/// out the height it gets between them.
class LoginWays extends StatefulWidget {
  const LoginWays({
    super.key,
    required this.hasPhone,
    required this.hasGoogle,
    required this.emailForm,
    required this.onNumber,
    required this.onGoogle,
    required this.onChanged,
    required this.phoneError,
    this.foot = const [],
  });

  final bool hasPhone;
  final bool hasGoogle;

  /// Shows its own errors. Those of the number stand in [phoneError].
  final Widget emailForm;

  /// Sends a code to these ten digits, or gets null when they are not a
  /// mobile number.
  final Future<void> Function(String? number) onNumber;
  final VoidCallback onGoogle;

  /// Something was typed or another way was chosen: an old error is over.
  final VoidCallback onChanged;
  final Widget? phoneError;

  /// Who gets a login, and help.
  final List<Widget> foot;

  @override
  State<LoginWays> createState() => _LoginWaysState();
}

class _LoginWaysState extends State<LoginWays> {
  final _number = TextEditingController();
  late bool _byPhone = widget.hasPhone;
  bool _sending = false;

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending) return;
    FocusScope.of(context).unfocus();
    final good = isMobileNumber(_number.text);
    setState(() => _sending = true);
    await widget.onNumber(good ? _number.text : null);
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    spacing: 20,
    children: [
      if (widget.hasPhone)
        F1Segments(
          labels: const ['Mobile number', 'Email'],
          index: _byPhone ? 0 : 1,
          onChanged: (i) {
            if (_sending) return;
            FocusScope.of(context).unfocus();
            setState(() => _byPhone = i == 0);
            widget.onChanged();
          },
        ),
      if (_byPhone)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _phoneForm(),
        )
      else
        widget.emailForm,
      if (widget.hasGoogle) ...[
        Row(
          spacing: 12,
          children: [
            const Expanded(child: Divider(color: F1Colors.line, height: 1)),
            Text('or', style: F1Text.sub),
            const Expanded(child: Divider(color: F1Colors.line, height: 1)),
          ],
        ),
        F1Button(
          'Continue with Google',
          kind: F1ButtonKind.ghost,
          leading: SvgPicture.string(_googleMark, width: 20, height: 20),
          onPressed: _sending ? null : widget.onGoogle,
        ),
      ],
      ...widget.foot,
    ],
  );

  List<Widget> _phoneForm() => [
    LoginNumberField(
      controller: _number,
      own: true,
      onChanged: widget.onChanged,
      onSubmitted: _send,
    ),
    if (widget.phoneError != null) ...[
      const SizedBox(height: 12),
      widget.phoneError!,
    ],
    const SizedBox(height: 16),
    F1Button.go('Get code by SMS', loading: _sending, onPressed: _send),
  ];
}

/// Google's own mark, as its rules for sign-in buttons ask.
const _googleMark =
    '<svg viewBox="0 0 48 48" xmlns="http://www.w3.org/2000/svg">'
    '<path fill="#EA4335" d="M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z"/>'
    '<path fill="#4285F4" d="M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z"/>'
    '<path fill="#FBBC05" d="M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z"/>'
    '<path fill="#34A853" d="M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z"/>'
    '</svg>';
