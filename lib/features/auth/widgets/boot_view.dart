import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../design/design.dart';

/// The navy "please wait" page: logo, a lorry on the road and a sliding bar.
/// The app starts with it, and signing in shows it over the form.
class BootView extends StatefulWidget {
  const BootView(this.message, {super.key});
  final String message;

  @override
  State<BootView> createState() => _BootViewState();
}

class _BootViewState extends State<BootView>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _clock
        ..stop()
        ..value = .5;
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: Material(
      color: F1Colors.navy,
      child: SizedBox.expand(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(F1Space.gutter),
            child: Column(
              spacing: 22,
              children: [
                const F1Logo(height: 40),
                SizedBox(
                  width: 200,
                  height: 66,
                  child: AnimatedBuilder(
                    animation: _clock,
                    builder: (_, rig) => CustomPaint(
                      painter: _Road(_clock.value),
                      child: Align(alignment: Alignment.topCenter, child: rig),
                    ),
                    child: const F1Rig(width: 106, onNavy: true),
                  ),
                ),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    widget.message,
                    textAlign: TextAlign.center,
                    style: F1Text.link.copyWith(
                      color: F1Colors.onNavy.withValues(alpha: .85),
                    ),
                  ),
                ),
                ClipRRect(
                  borderRadius: F1Radius.pill,
                  child: Container(
                    width: 150,
                    height: 5,
                    color: F1Colors.onNavy.withValues(alpha: .18),
                    alignment: Alignment.centerLeft,
                    child: AnimatedBuilder(
                      animation: _clock,
                      builder: (_, bar) => FractionalTranslation(
                        translation: Offset(
                          -1 + 3.4 * Curves.easeInOut.transform(_clock.value),
                          0,
                        ),
                        child: bar,
                      ),
                      child: Container(
                        width: 67,
                        decoration: const BoxDecoration(
                          color: F1Colors.amber,
                          borderRadius: F1Radius.pill,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Dashes that run to the left under the lorry.
class _Road extends CustomPainter {
  const _Road(this.at);
  final double at;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final paint = Paint()..color = F1Colors.lineStrong;
    // Three dashes a turn, so that the end of a turn meets its start.
    for (var x = -at * 48 * 3 % 48 - 48; x < size.width; x += 48) {
      canvas.drawRect(Rect.fromLTWH(x, size.height - 4, 24, 4), paint);
    }
  }

  @override
  bool shouldRepaint(_Road old) => old.at != at;
}
