import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../design/design.dart';

// This page alone wears the yellow of its photo.
const _yellow = Color(0xFFF6DE4F);
const _black = Color(0xFF0A0A0A);
const _brown = Color(0xFF4D4518);

TextStyle _poppins(double size, double line, FontWeight weight) => TextStyle(
  fontFamily: 'Poppins',
  fontSize: size,
  height: line / size,
  fontWeight: weight,
  color: _black,
);

/// The first page for someone who is not signed in.
class IntroScreen extends StatelessWidget {
  const IntroScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    // The design is drawn on a 390 x 844 phone.
    final scale = max(size.width / 390, size.height / 844);
    // Large letters climb up the photo, so the yellow behind them does too.
    final large = MediaQuery.textScalerOf(context).scale(10) > 12;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: _yellow,
        body: Stack(
          children: [
            Positioned(
              left: -104 * scale,
              top: -52 * scale,
              width: 496 * scale,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 1.07, end: 1),
                duration: F1Motion.of(
                  context,
                  const Duration(milliseconds: 1400),
                ),
                curve: F1Motion.curve,
                builder: (_, zoom, photo) =>
                    Transform.scale(scale: zoom, child: photo),
                child: Image.asset(
                  'assets/images/auth/intro.webp',
                  fit: BoxFit.fitWidth,
                  semanticLabel: 'A yellow truck on the highway at sunset',
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      for (final a in [0.0, .45, .92, 1.0])
                        _yellow.withValues(alpha: a),
                    ],
                    stops: large
                        ? const [0, .1, .25, .4]
                        : const [.54, .68, .79, .86],
                  ),
                ),
              ),
            ),
            SafeArea(
              bottom: false,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: SingleChildScrollView(
                  reverse: true,
                  padding: EdgeInsets.fromLTRB(
                    20,
                    0,
                    20,
                    max(34, MediaQuery.paddingOf(context).bottom + 12),
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            'Easy Shipping,\nSmarter Business',
                            style: _poppins(
                              34,
                              45,
                              FontWeight.w600,
                            ).copyWith(letterSpacing: -.34),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Padding(
                          padding: const EdgeInsets.only(right: 30),
                          child: Text(
                            'Smart shipping saves time, cuts costs, and grows '
                            'businesses faster.',
                            style: _poppins(
                              14,
                              21,
                              FontWeight.w400,
                            ).copyWith(color: _brown),
                          ),
                        ),
                        const SizedBox(height: 26),
                        SlideToStart(onStart: () => context.go('/login')),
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
}

/// "Get Started": slide the knob across, or just tap.
class SlideToStart extends StatefulWidget {
  const SlideToStart({super.key, required this.onStart});
  final VoidCallback onStart;

  @override
  State<SlideToStart> createState() => _SlideToStartState();
}

class _SlideToStartState extends State<SlideToStart> {
  static const _travelTime = Duration(milliseconds: 350);
  double _at = 0;
  bool _dragging = false, _going = false;

  Future<void> _start(double travel) async {
    if (_going) return;
    setState(() {
      _going = true;
      _dragging = false;
      _at = travel;
    });
    await Future<void>.delayed(F1Motion.of(context, _travelTime));
    if (mounted) widget.onStart();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final travel = box.maxWidth - 58;
      return Semantics(
        button: true,
        label: 'Get Started',
        excludeSemantics: true,
        onTap: () => _start(travel),
        child: GestureDetector(
          onTap: () => _start(travel),
          onHorizontalDragUpdate: (d) {
            if (_going) return;
            setState(() {
              _dragging = true;
              _at = (_at + d.delta.dx).clamp(0, travel);
            });
          },
          onHorizontalDragEnd: (_) {
            if (_at > travel * .55) {
              _start(travel);
            } else if (!_going) {
              setState(() {
                _dragging = false;
                _at = 0;
              });
            }
          },
          child: Container(
            constraints: const BoxConstraints(minHeight: 58),
            decoration: const BoxDecoration(
              color: F1Colors.surface,
              borderRadius: F1Radius.pill,
              boxShadow: F1Shadow.floating,
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                AnimatedOpacity(
                  duration: F1Motion.of(context, F1Motion.quick),
                  opacity: _going ? 0 : 1,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 62),
                    child: Text(
                      'Get Started',
                      textAlign: TextAlign.center,
                      style: _poppins(16, 22, FontWeight.w500),
                    ),
                  ),
                ),
                Positioned(
                  right: 22,
                  child: AnimatedOpacity(
                    duration: F1Motion.of(context, F1Motion.quick),
                    opacity: _going ? 0 : 1,
                    child: SvgPicture.string(
                      '<svg xmlns="http://www.w3.org/2000/svg" '
                      'viewBox="0 0 34 14" fill="none" stroke="#0a0a0a" '
                      'stroke-width="2" stroke-linecap="round" '
                      'stroke-linejoin="round">'
                      '<path d="m2 2 5 5-5 5M14 2l5 5-5 5M26 2l5 5-5 5"/></svg>',
                      width: 34,
                      height: 14,
                    ),
                  ),
                ),
                AnimatedPositioned(
                  duration: _dragging
                      ? Duration.zero
                      : F1Motion.of(context, _travelTime),
                  curve: F1Motion.curve,
                  left: 4 + _at,
                  child: Container(
                    width: 50,
                    height: 50,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: _yellow,
                      shape: BoxShape.circle,
                    ),
                    child: SvgPicture.string(
                      '<svg xmlns="http://www.w3.org/2000/svg" '
                      'viewBox="0 0 24 24" fill="#0a0a0a">'
                      '<path d="M12 2.5 20.5 6.8 17.3 8.4 8.8 4.1zM7.2 4.9l8.5 '
                      '4.3-3.7 1.9-8.5-4.3zM3 8.3l8.3 4.2v9L3 17.3zM21 8.3v9l'
                      '-8.3 4.2v-9z"/></svg>',
                      width: 24,
                      height: 24,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
