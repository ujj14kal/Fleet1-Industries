import 'dart:math' as math;

/// World units are those of the website drawing. Axles are at y=257, the
/// bottom of the tyres at y=291. Camera zoom is applied to the whole world.
class Drive {
  static const radius = 34.0;
  static const axles = [142.0, 220.0, 632.0];

  final double age, reveal, leaving;
  Drive(this.age, this.reveal, this.leaving);

  static double ease(double t) {
    final x = t.clamp(0.0, 1.0);
    return x * x * (3 - 2 * x);
  }

  // The pullback and the lift share one easing curve. Zoom around the
  // contact plane so the moving ground never separates from the tyres.
  double get pullback => ease(reveal / .84);
  double get zoom => 1 + .48 * (1 - pullback);

  double contactY(double height, double welcomeY) {
    final closeY = math.max(height * .605, welcomeY);
    return closeY + (welcomeY - closeY) * pullback;
  }

  // The tracking camera eases to cruising speed. There is no loop boundary.
  double get road => 66 * age + 226 * (1 - math.exp(-2 * age));
  double get _entry => (age / 1.12).clamp(0.0, 1.0);
  double get advance => 920 * (ease(_entry) - 1) + 2600 * leaving * leaving;

  // A wheel covers both the distance tracked by the camera and any motion
  // relative to it. Positive angles in canvas coordinates turn clockwise.
  double get radians => (road + advance) / radius;

  // Load transfers to the rear, then the front. One damped return to level.
  double get pitch {
    final t = _entry;
    final pull = ease(leaving / .22);
    return -.010 * math.sin(2 * math.pi * t) * (1 - t * .36) - .012 * pull;
  }
}
