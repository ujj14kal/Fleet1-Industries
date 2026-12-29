import 'dart:math' as math;

/// The camera of the opening scene. Zoom is applied to the whole world.
class Drive {
  final double age, reveal;
  Drive(this.age, this.reveal);

  static double ease(double t) {
    final x = t.clamp(0.0, 1.0);
    return x * x * (3 - 2 * x);
  }

  // The pullback and the lift share one easing curve.
  double get pullback => ease(reveal / .84);
  double get zoom => 1 + .48 * (1 - pullback);

  double contactY(double height, double welcomeY) {
    final closeY = math.max(height * .605, welcomeY);
    return closeY + (welcomeY - closeY) * pullback;
  }

  // The camera eases to a calm walking pace. There is no loop boundary.
  double get road => 40 * age + 90 * (1 - math.exp(-2 * age));
}
