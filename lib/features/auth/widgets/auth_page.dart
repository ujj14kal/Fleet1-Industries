import 'dart:math';

import 'package:flutter/material.dart';

import '../../../design/design.dart';

/// A page with a navy title bar, one question and its form.
class AuthPage extends StatelessWidget {
  const AuthPage({
    super.key,
    required this.title,
    required this.onBack,
    required this.step,
    required this.ask,
    required this.lead,
    required this.children,
    this.subtitle,
    this.header,
    this.dock,
    this.error,
    this.tries = 0,
  });

  final String title;
  final String? subtitle;
  final VoidCallback onBack;

  /// Tells pages in one flow apart, so that each one slides in at its top.
  final Object step;
  final String ask;
  final String lead;
  final List<Widget> children;

  /// Under the title, in the navy bar.
  final Widget? header;

  /// Stays at the bottom, above the keyboard.
  final Widget? dock;
  final String? error;

  /// Goes up with every failed try, which shakes the form.
  final int tries;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) onBack();
    },
    child: Scaffold(
      backgroundColor: F1Colors.background,
      bottomNavigationBar: dock == null
          ? null
          : Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: dock,
            ),
      body: Column(
        children: [
          F1Header.bar(
            title: title,
            subtitle: subtitle,
            onBack: onBack,
            child: header,
          ),
          Expanded(
            child: SingleChildScrollView(
              key: ValueKey(step),
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
              child: SlideIn(
                child: Shake(
                  tries: tries,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 20,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 6,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(ask, style: F1Text.ask),
                          ),
                          Text(
                            lead,
                            style: F1Text.sub.copyWith(
                              fontSize: 14,
                              height: 20 / 14,
                            ),
                          ),
                        ],
                      ),
                      ...children,
                      if (error != null) AuthError(error!),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// What went wrong, in words. Scrolls itself into sight.
class AuthError extends StatefulWidget {
  const AuthError(this.message, {super.key});
  final String message;

  @override
  State<AuthError> createState() => _AuthErrorState();
}

class _AuthErrorState extends State<AuthError> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Scrollable.ensureVisible(
        context,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        duration: F1Motion.of(context, F1Motion.quick),
      );
    });
  }

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: const BoxDecoration(
        color: F1Colors.redTint,
        borderRadius: F1Radius.md,
      ),
      child: Text(
        widget.message,
        style: F1Text.sub.copyWith(
          color: F1Colors.red,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}

/// Moves its child left and right once whenever [tries] goes up.
class Shake extends StatefulWidget {
  const Shake({super.key, required this.tries, required this.child});
  final int tries;
  final Widget child;

  @override
  State<Shake> createState() => _ShakeState();
}

class _ShakeState extends State<Shake> with SingleTickerProviderStateMixin {
  late final _move = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 400),
  );

  @override
  void didUpdateWidget(Shake old) {
    super.didUpdateWidget(old);
    if (widget.tries > old.tries && !MediaQuery.disableAnimationsOf(context)) {
      _move.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _move,
    builder: (_, child) => Transform.translate(
      offset: Offset(-7 * sin(_move.value * 4 * pi), 0),
      child: child,
    ),
    child: widget.child,
  );
}

/// Fades in and rises a little when it first appears.
class SlideIn extends StatelessWidget {
  const SlideIn({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: F1Motion.of(context, F1Motion.page),
    curve: F1Motion.curve,
    builder: (_, at, child) => Opacity(
      opacity: at,
      child: Transform.translate(
        offset: Offset(0, 14 * (1 - at)),
        child: child,
      ),
    ),
    child: child,
  );
}

/// The last page of a flow: a picture, what happened, and where to go next.
class AuthEnd extends StatelessWidget {
  const AuthEnd({
    super.key,
    required this.picture,
    required this.title,
    required this.body,
    required this.actions,
    required this.onBack,
    this.party = false,
  });

  final Widget picture;
  final String title;
  final String body;
  final List<Widget> actions;
  final VoidCallback onBack;

  /// Confetti. Only for something that has really happened.
  final bool party;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) onBack();
    },
    child: Scaffold(
      backgroundColor: F1Colors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 20,
              children: [
                Center(child: party ? _Confetti(child: picture) : picture),
                SlideIn(
                  child: Column(
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          title,
                          textAlign: TextAlign.center,
                          style: F1Text.claim,
                        ),
                      ),
                      Text(
                        body,
                        textAlign: TextAlign.center,
                        style: F1Text.body.copyWith(color: F1Colors.ink2),
                      ),
                    ],
                  ),
                ),
                ...actions,
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// The round mark on an [AuthEnd]. Green only for something that is done.
class AuthMark extends StatelessWidget {
  const AuthMark(this.icon, {super.key, this.done = false});
  final F1Icons icon;
  final bool done;

  @override
  Widget build(BuildContext context) => Container(
    width: 88,
    height: 88,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: done ? F1Colors.greenTint : F1Colors.navyTint,
    ),
    child: F1Icon(
      icon,
      size: 44,
      color: done ? F1Colors.greenInk : F1Colors.navy,
    ),
  );
}

class _Confetti extends StatelessWidget {
  const _Confetti({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery.disableAnimationsOf(context)
      ? child
      : TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 2100),
          builder: (_, at, child) =>
              CustomPaint(foregroundPainter: _Bits(at), child: child),
          child: child,
        );
}

class _Bits extends CustomPainter {
  const _Bits(this.at);
  final double at;

  static const _colours = [
    F1Colors.amber,
    F1Colors.navy,
    F1Colors.green,
    F1Colors.navyMid,
    F1Colors.red,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    // The same seed every time, so that each bit keeps its own path.
    final luck = Random(1);
    final fly = Curves.easeOutCubic.transform(min(1, at / .45));
    final fall = max(0.0, (at - .45) / .55);
    for (var i = 0; i < 36; i++) {
      final angle = i * 2 * pi / 36 + luck.nextDouble() * .3;
      final far = 90 + luck.nextDouble() * 110;
      final turn = luck.nextDouble() * 8;
      canvas
        ..save()
        ..translate(
          size.width / 2 + cos(angle) * far * fly,
          size.height / 2 + sin(angle) * far * fly + 240 * fall * fall,
        )
        ..rotate(turn * at)
        ..drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-4, -6, 8, 13),
            const Radius.circular(2),
          ),
          Paint()
            ..color = _colours[i % _colours.length].withValues(
              alpha: at == 0 ? 0 : 1 - fall,
            ),
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_Bits old) => old.at != at;
}
