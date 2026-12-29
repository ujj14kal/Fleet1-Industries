import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:vector_graphics/vector_graphics.dart';

import '../../../design/tokens.dart';
import 'drive.dart';
import 'settings.dart';

part 'art.dart';
part 'scenery.dart';

/// Only the road listens to the continuous clock. The horizon, road and
/// lights all pass through the same camera transform.
class RoadPainter extends CustomPainter with _Brush {
  RoadPainter(this.art, this.clock, this.reveal, this.welcomeHeight)
    : super(repaint: Listenable.merge([clock, reveal]));

  final RoadArt art;
  final ValueListenable<double> clock;
  final Animation<double> reveal;
  final double welcomeHeight;
  final _image = Paint()..filterQuality = FilterQuality.low;
  late double _half;

  @override
  bool shouldRepaint(RoadPainter old) => true;

  @override
  void paint(Canvas canvas, Size size) {
    final drive = Drive(clock.value, reveal.value);
    final unit = math.min(size.width / 1000, welcomeHeight / 960);
    final scale = unit * drive.zoom;
    final base = drive.contactY(size.height, welcomeHeight - unit * 162);
    _half = size.width / (2 * scale);
    _c = canvas;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(size.width / 2, base);
    canvas.scale(scale);
    _sky(base / scale, drive.road);
    _repeat(1520, drive.road * .052, _hills);
    _repeat(
      1650,
      drive.road * .115,
      () => _c.drawImage(art.skyline, const Offset(0, -480), _image),
    );
    _repeat(
      1800,
      drive.road * .25 - (night ? 0 : 120),
      () => _c.drawImage(art.wayside, const Offset(0, -520), _image),
    );
    _repeat(920, drive.road * .53, _lamp);
    _asphalt(drive, (size.height - base) / scale);
    canvas.restore();
  }

  void _repeat(double width, double distance, void Function() draw) {
    // Start a tile early for objects such as the arm of a street lamp.
    final first = -_half - (width / 2 + distance - _half) % width;
    for (var x = first; x < _half + 155; x += width) {
      _c.save();
      _c.translate(x, 0);
      draw();
      _c.restore();
    }
  }

  void _light(Rect rect, List<Color> fallback) {
    final shader = art.shader;
    _c.save();
    _c.translate(rect.left, rect.top);
    final area = Offset.zero & rect.size;
    final paint = Paint();
    if (shader != null) {
      shader
        ..setFloat(0, rect.width)
        ..setFloat(1, rect.height)
        ..setFloat(2, night ? 1 : 0)
        ..setFloat(3, 0);
      paint.shader = shader;
    } else {
      paint.shader = ui.Gradient.linear(
        Offset.zero,
        area.bottomLeft,
        fallback,
        const [0, .58, 1],
      );
    }
    _c.drawRect(area, paint);
    _c.restore();
  }

  void _sky(double top, double distance) {
    _light(Rect.fromLTRB(-_half, -top, _half, -182), const [
      F1Colors.navy,
      night ? Color(0xff101e3d) : Color(0xff748fae),
      night ? Color(0xff485d7b) : Color(0xffffd4a6),
    ]);
    _repeat(1200, distance * .018, () {
      if (night) {
        for (var i = 1; i < 54; i++) {
          final point = Offset(i * 457 % 1200.0, -405 - i * i * 13 % 302.0);
          _c.drawCircle(
            point,
            i % 4 == 1 ? 1.6 : .93,
            _ink..color = const Color(0x88d6e4f5),
          );
        }
      } else {
        for (var i = 1; i < 12; i++) {
          final x = i * 311 % 1200.0;
          final y = -396 - i * i * 29 % 186.0;
          _shape(
            Path()
              ..moveTo(x - 151, y + 6)
              ..quadraticBezierTo(x, y - 6, x + 43, y)
              ..lineTo(x + 142, y)
              ..lineTo(x + 60, y + 4)
              ..close(),
            0x32ffead7,
          );
        }
      }
    });
  }

  void _hills() {
    _shape(
      Path()
        ..moveTo(0, -330)
        ..lineTo(140, -380)
        ..lineTo(230, -352)
        ..lineTo(380, -412)
        ..lineTo(620, -324)
        ..lineTo(750, -355)
        ..lineTo(850, -336)
        ..lineTo(1080, -399)
        ..lineTo(1195, -359)
        ..lineTo(1305, -372)
        ..lineTo(1520, -330)
        ..lineTo(1520, -157)
        ..lineTo(0, -157)
        ..close(),
      night ? 0xff304364 : 0xffd7b29b,
    );
  }

  void _lamp() {
    final dark = night ? 0xff122039 : 0xff374e6a;
    _shape(
      Path()
        ..moveTo(102, -80)
        ..lineTo(105, -461)
        ..quadraticBezierTo(105, -486, 128, -488)
        ..lineTo(174, -494)
        ..lineTo(174, -490)
        ..lineTo(128, -483)
        ..quadraticBezierTo(111, -480, 111, -460)
        ..lineTo(114, -80)
        ..close(),
      dark,
    );
    _line(150, -490, 40, -4, dark, 10);
    _line(155, -486, 32, -3, 0xffffe6b4, 4);
    _rect(0, -107, 921, 56, night ? 0xff233656 : 0xff4a5970);
    _rect(0, -107, 921, 4, night ? 0xff7485a6 : 0xffbbaf9e);
    for (var x = 0.0; x < 920; x += 115) {
      _rect(x, -103, 3, 47, 0x66101b31);
      _rect(x + 12, -96, 11, 5, 0xffffc079);
    }
  }

  /// Stretch the falloff down through the copy. Foreground paint and grit
  /// are attached to the road, so they recede with it during the lift.
  void _asphalt(Drive d, double depth) {
    final p = d.pullback;
    final road = d.road;
    final dark = night ? const Color(0xff101c34) : const Color(0xff1b2943);
    _c.drawRect(
      Rect.fromLTRB(-_half, -60, _half, depth + 1),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, -60),
          Offset(0, depth),
          [
            night ? const Color(0xff2b3d5c) : const Color(0xff68768a),
            night ? const Color(0xff15243e) : const Color(0xff3e5068),
            dark,
            Color.lerp(const Color(0xff16243b), F1Colors.navy, p)!,
            Color.lerp(F1Colors.ink, F1Colors.navy, p)!,
          ],
          [0, .17 - .067 * p, .49 - .25 * p, .73, 1],
        ),
    );
    _rect(-_half, -54, _half * 2, 4, 0xa8bfcbda);
    for (var x = -_half - (road - _half) % 282; x < _half + 12; x += 282) {
      final dash = Path()
        ..moveTo(x, 45)
        ..relativeLineTo(160, 0)
        ..relativeLineTo(-12, 9)
        ..relativeLineTo(-160, 0)
        ..close();
      _shape(dash, 0xaaa8b9d2);
      _rect(x + 84, 17, 42, 1.8, 0x3b9fb0bf);
      _rect(x + 188, -21, 65, 1.5, 0x408594aa);
    }

    // The near lane moves faster and its marks are broader. Keep a quiet
    // strip of dark asphalt behind the loading message.
    for (var i = 0; i < 18; i++) {
      final y = 83.0 + i * 33;
      if (y > depth) break;
      final speed = 1 + y / 370;
      final width = 36 + i * 73 % 137.0;
      final period = 570 * speed;
      final alpha = (1 - p * (y / 290).clamp(0, 1)) * (i % 3 == 0 ? .17 : .075);
      final color = (i.isEven ? F1Colors.navyMid : F1Colors.ink).withValues(
        alpha: alpha,
      );
      for (
        var x = -_half - (road * speed - _half + i * 427) % period;
        x < _half;
        x += period
      ) {
        _c.drawRect(
          Rect.fromLTWH(x, y, width, 1.5 + i * .12),
          _ink..color = color,
        );
      }
    }
    if (p < 1) {
      const y = 402.0;
      for (
        var x = -_half - (road * 2.08 - _half) % 610;
        x < _half + 45;
        x += 610
      ) {
        _c.drawPath(
          Path()
            ..moveTo(x, y)
            ..relativeLineTo(348, 0)
            ..relativeLineTo(-37, 20)
            ..relativeLineTo(-348, 0)
            ..close(),
          _ink
            ..color = F1Colors.navyMid.withValues(
              alpha: .37 * (1 - Drive.ease(p / .78)),
            ),
        );
      }
    }
  }
}
