import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../design/design.dart';
import 'drive.dart';
import 'road.dart';
import 'settings.dart';

/// All three locations use the same page identity. Navigator updates the
/// existing scene in place, including on a zero-duration session restore.
class OpeningPage extends NoTransitionPage<void> {
  const OpeningPage(Widget child)
    : super(key: const ValueKey('opening'), child: child);
}

class Opening extends StatefulWidget {
  const Opening(this.message, {super.key, this.welcome = false, this.login});
  final String message;
  final bool welcome;
  final Widget? login;

  @override
  State<Opening> createState() => _OpeningState();
}

class _OpeningState extends State<Opening> with SingleTickerProviderStateMixin {
  late final _exit =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 640),
        value: widget.login == null ? 0 : 1,
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) setState(() {});
      });

  @override
  void didUpdateWidget(Opening oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.login == null) {
      _exit.reset();
    } else if (oldWidget.login == null) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _exit.value = 1;
      } else {
        _exit.forward();
      }
    }
  }

  @override
  void dispose() {
    _exit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const ColoredBox(color: F1Colors.background),
      if (!_exit.isCompleted)
        BootView(
          widget.message,
          welcome: widget.welcome || widget.login != null,
          leaving: widget.login != null,
          exit: _exit,
        ),
      if (widget.login != null)
        LoginEntrance(
          key: const ValueKey('login'),
          exit: _exit,
          child: IgnorePointer(
            ignoring: !_exit.isCompleted,
            child: widget.login,
          ),
        ),
    ],
  );
}

Animation<double> _portion(
  Animation<double> parent,
  double start,
  double end,
) => parent.drive(
  CurveTween(curve: Interval(start, end, curve: Curves.easeInOut)),
);

/// Share the existing 640 ms clock with the real login, without rebuilding
/// the form on a tick. Direct login and reduced motion start at the end.
class LoginEntrance extends InheritedWidget {
  const LoginEntrance({super.key, required this.exit, required super.child});
  final Animation<double> exit;

  static Animation<double> of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LoginEntrance>()?.exit ??
      kAlwaysCompleteAnimation;

  @override
  bool updateShouldNotify(LoginEntrance oldWidget) => oldWidget.exit != exit;

  // Waits for the scene to fade: the header is opaque and would cut it.
  static Widget greeting(BuildContext context, Widget child) =>
      FadeTransition(opacity: _portion(of(context), .46, .66), child: child);

  // The curved edge uncovers the solid sheet. The fields themselves
  // travel just the last 36 logical pixels, regardless of screen height.
  static Widget sheet(BuildContext context, Widget child) => _Move(
    _portion(of(context), .51, 1),
    travel: 36,
    child: RepaintBoundary(child: child),
  );
}

/// Also used independently, over an in-flight login.
class BootView extends StatefulWidget {
  const BootView.signIn({super.key})
    : message = 'Signing you in…',
      welcome = false,
      leaving = false,
      exit = kAlwaysDismissedAnimation,
      overlay = true;
  const BootView(
    this.message, {
    super.key,
    this.welcome = false,
    this.leaving = false,
    this.exit = kAlwaysDismissedAnimation,
  }) : overlay = false;
  final String message;
  final bool welcome, leaving, overlay;
  final Animation<double> exit;

  @override
  State<BootView> createState() => _BootViewState();
}

class _BootViewState extends State<BootView> with TickerProviderStateMixin {
  double _origin = 0;
  final _clock = ValueNotifier(0.0);
  late final Ticker _road = createTicker((elapsed) {
    _clock.value = _origin + elapsed.inMicroseconds / 1e6;
  });
  late final _launch = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 860),
  );
  late final _dusk = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 790),
  );
  late final _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1050),
  );
  late final _press = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 85),
  );
  RoadArt? _art;
  double _departure = double.infinity;
  bool _still = false;
  bool _fast = false;

  @override
  void initState() {
    super.initState();
    if (widget.overlay) _launch.value = 1;
    RoadArt.load().then((art) {
      if (!mounted) return art.dispose();
      setState(() => _art = art);
      if (!_still) {
        _road.start();
        _dusk.forward();
      }
    });
  }

  void _welcome() {
    _fast = _launch.value < .5;
    if (_fast) _reveal.duration = const Duration(milliseconds: 1330);
    if (_still) {
      _reveal.value = 1;
    } else {
      _reveal.forward();
    }
  }

  @override
  void didUpdateWidget(BootView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.welcome && !oldWidget.welcome) _welcome();
    if (widget.leaving && !oldWidget.leaving) _departure = _clock.value;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    if (_still) {
      _road.stop();
      _origin = _clock.value = 3;
      _dusk.value = 1;
      _launch.value = 1;
      _press.reset();
      if (widget.welcome) _reveal.value = 1;
    } else {
      if (_art != null && !_road.isActive) _road.start();
      if (_launch.isDismissed) _launch.forward();
    }
    if (widget.welcome && _reveal.isDismissed) _welcome();
  }

  @override
  void dispose() {
    _road.dispose();
    _clock.dispose();
    _launch.dispose();
    _dusk.dispose();
    _reveal.dispose();
    _press.dispose();
    _art?.dispose();
    super.dispose();
  }

  void _start() {
    if (widget.leaving) return;
    HapticFeedback.lightImpact();
    if (!_still) _press.forward();
    context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final top =
        padding.top + (MediaQuery.sizeOf(context).height >= 740 ? 28 : 16);
    final logo = Offset(padding.left + F1Space.gutter, top);
    return BlockSemantics(
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Material(
          color: F1Colors.navy,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = constraints.biggest;
              final wide = size.width > size.height * 1.12;
              final roadWidth = wide ? size.width * .5 : size.width;
              final compact = size.height < 715;
              final roadHeight =
                  size.height *
                  (wide
                      ? .9
                      : compact
                      ? .49
                      : .575);
              final messageTop = size.height * (wide ? .41 : .732);
              final opening = _portion(_launch, .32, .93);
              final scene = Stack(
                children: [
                  SizedBox.fromSize(size: size),
                  if (_art case final art?)
                    Positioned(
                      left: 0,
                      top: 0,
                      width: roadWidth,
                      height: size.height,
                      child: FadeTransition(
                        opacity: ReverseAnimation(
                          _portion(widget.exit, .23, .52),
                        ),
                        child: FadeTransition(
                          opacity: _portion(_dusk, widget.overlay ? 0 : .31, 1),
                          child: RepaintBoundary(
                            child: CustomPaint(
                              painter: RoadPainter(
                                art,
                                _clock,
                                _reveal.drive(
                                  Tween<double>(
                                    begin: _fast ? -.40 : 0,
                                    end: _fast ? .93 : 1.05,
                                  ),
                                ),
                                _departure,
                                roadHeight,
                              ),
                              willChange: !_still,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (wide)
                    Positioned(
                      left: roadWidth - 35,
                      top: 0,
                      width: 35,
                      height: size.height,
                      child: const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Color(0x001f2f58), F1Colors.navy],
                          ),
                        ),
                      ),
                    ),
                  if (!widget.welcome || !_reveal.isCompleted)
                    Positioned(
                      top: messageTop,
                      left: (wide ? roadWidth : 0) + 16,
                      width: size.width - (wide ? roadWidth : 0) - 32,
                      child: FadeTransition(
                        opacity: ReverseAnimation(_portion(_reveal, 0, .18)),
                        child: FadeTransition(
                          opacity: opening,
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              widget.message,
                              textAlign: TextAlign.center,
                              style: F1Text.button.copyWith(
                                color: F1Colors.navyTint,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (widget.welcome)
                    if (wide)
                      Positioned.fill(
                        top: padding.top,
                        left: roadWidth,
                        right: padding.right,
                        child: SingleChildScrollView(
                          child: _content(
                            true,
                            size.height - padding.top,
                            padding.bottom,
                          ),
                        ),
                      )
                    else
                      Padding(
                        padding: EdgeInsets.only(
                          top: roadHeight,
                          left: padding.left,
                          right: padding.right,
                        ),
                        child: _content(
                          false,
                          size.height - roadHeight,
                          padding.bottom,
                        ),
                      ),
                  Positioned(
                    left: logo.dx,
                    top: logo.dy,
                    child: FadeTransition(
                      opacity: _portion(_launch, .68, 1),
                      child: const RepaintBoundary(child: F1Logo()),
                    ),
                  ),
                  Positioned.fromRect(
                    rect: Offset.zero & size,
                    child: IgnorePointer(
                      child: RepaintBoundary(
                        child: CustomPaint(painter: _Mark(_launch, logo)),
                      ),
                    ),
                  ),
                ],
              );
              return wide ? scene : SingleChildScrollView(child: scene);
            },
          ),
        ),
      ),
    );
  }

  Widget _content(bool wide, double available, double bottom) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final inset = width < 350 ? 20.0 : 26.0;
      final large = MediaQuery.textScalerOf(context).scale(16) > 23;
      final font =
          (width *
                  (large
                      ? .09
                      : night
                      ? .121
                      : .109))
              .clamp(25.0, 54.0);
      final small = width < 350 || available < 314;
      final gap = small ? 14.0 : 24.0;
      final style = F1Text.claim.copyWith(
        height: 1.105,
        fontSize: font,
        letterSpacing: -font * .036,
        wordSpacing: font * .035,
        color: F1Colors.onNavy,
      );
      Widget arrive(double start, Widget child, {bool button = false}) {
        final begin = _fast ? .30 + start * .70 : start;
        final progress = _reveal.drive(
          CurveTween(curve: Interval(begin, begin + (_fast ? .27 : .38))),
        );
        return FadeTransition(
          opacity: ReverseAnimation(_portion(widget.exit, 0, .38)),
          child: FadeTransition(
            opacity: progress,
            child: _Move(
              progress,
              press: button ? _press : kAlwaysDismissedAnimation,
              child: RepaintBoundary(child: child),
            ),
          ),
        );
      }

      return Padding(
        padding: EdgeInsets.fromLTRB(inset, gap, inset, bottom + gap),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 550,
              minHeight: math.max(0, available - gap * 2 - bottom),
            ),
            child: Column(
              mainAxisAlignment: wide
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: gap,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    arrive(
                      .36,
                      Semantics(
                        header: true,
                        label: '$headline $accent',
                        excludeSemantics: true,
                        child: Text.rich(
                          TextSpan(
                            text: '$headline\n',
                            style: style,
                            children: [
                              TextSpan(
                                text: accent,
                                style: const TextStyle(color: F1Colors.amber),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: small ? 12 : 18),
                    arrive(
                      .48,
                      Text(
                        caption,
                        style: F1Text.body.copyWith(
                          fontSize: small ? 15 : 17,
                          height: 1.46,
                          color: F1Colors.line,
                        ),
                      ),
                    ),
                  ],
                ),
                arrive(
                  .60,
                  Listener(
                    onPointerDown: (_) {
                      if (!_still) _press.forward();
                    },
                    onPointerUp: (_) {
                      if (!_still) _press.reverse();
                    },
                    onPointerCancel: (_) => _press.reverse(),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: small ? 54 : 60),
                      child: F1Button.go('Get started', onPressed: _start),
                    ),
                  ),
                  button: true,
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// Paint the tile synchronously on frame zero, even before SVG decoding.
class _Mark extends CustomPainter {
  _Mark(this.animation, this.corner) : super(repaint: animation);
  final Animation<double> animation;
  final Offset corner;
  static final _symbol = Path()
    ..moveTo(187, 161)
    ..lineTo(434, 161)
    ..lineTo(434, 467)
    ..lineTo(326, 467)
    ..lineTo(326, 270)
    ..lineTo(187, 270)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    if (animation.isCompleted) return;
    final t = Drive.ease((animation.value - .06) / .62);
    final side = 72 - t * 44;
    final origin = Offset.lerp(
      size.center(Offset.zero) - const Offset(36, 36),
      corner,
      t,
    )!;
    canvas.translate(origin.dx, origin.dy);
    canvas.scale(side / 620);
    canvas.drawRRect(
      RRect.fromLTRBR(0, 0, 620, 620, const Radius.circular(62)),
      Paint()..color = F1Colors.onNavy,
    );
    canvas.drawPath(_symbol, Paint()..color = F1Colors.navy);
  }

  @override
  bool shouldRepaint(_Mark old) => corner != old.corner;
}

/// Drive the render transform directly. Even the button's hit testing follows
/// the spring, without rebuilding or laying out a line of type on a tick.
class _Move extends SingleChildRenderObjectWidget {
  const _Move(
    this.progress, {
    this.press = kAlwaysDismissedAnimation,
    this.travel,
    required super.child,
  });
  final double? travel;
  final Animation<double> progress, press;
  @override
  _Motion createRenderObject(BuildContext context) =>
      _Motion(progress, press, travel);
  @override
  void updateRenderObject(BuildContext context, _Motion renderObject) =>
      renderObject.bind(progress, press, travel);
}

class _Motion extends RenderTransform {
  _Motion(this.progress, this.press, this.travel)
    : super(transform: Matrix4.identity(), alignment: Alignment.center);
  Animation<double> progress, press;
  double? travel;
  static final _spring = SpringSimulation(
    const SpringDescription(mass: 1, stiffness: 245, damping: 27),
    0,
    1,
    0,
    snapToEnd: true,
  );

  void _paintOffset() {
    final t = progress.value;
    final y = travel == null
        ? (t == 1 ? 0.0 : 14 * (1 - _spring.x(t * .58)))
        : travel! * (1 - t);
    final scale = 1 - .034 * press.value;
    transform = Matrix4.translationValues(0, y, 0)
      ..scaleByDouble(scale, scale, 1, 1);
  }

  void bind(Animation<double> next, Animation<double> down, double? distance) {
    _stop();
    progress = next;
    press = down;
    travel = distance;
    if (attached) _listen();
  }

  void _listen() {
    progress.addListener(_paintOffset);
    press.addListener(_paintOffset);
    _paintOffset();
  }

  void _stop() {
    progress.removeListener(_paintOffset);
    press.removeListener(_paintOffset);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _listen();
  }

  @override
  void detach() {
    _stop();
    super.detach();
  }
}
