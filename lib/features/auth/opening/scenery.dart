part of 'road.dart';

mixin _Brush {
  late Canvas _c;
  final _ink = Paint();

  void _rect(double x, double y, double w, double h, int color) =>
      _c.drawRect(Rect.fromLTWH(x, y, w, h), _ink..color = Color(color));

  void _shape(Path path, int color) =>
      _c.drawPath(path, _ink..color = Color(color));

  void _line(
    double x,
    double y,
    double dx,
    double dy,
    int color,
    double width,
  ) => _c.drawLine(
    Offset(x, y),
    Offset(x + dx, y + dy),
    _ink
      ..color = Color(color)
      ..strokeWidth = width,
  );
}

/// Bake the buildings and gantries into two repeating strips at load time.
/// Each frame then needs only a few translated draws, even on a long wait.
class _Scenery with _Brush {
  Future<ui.Image> skyline(ui.Image city) =>
      _strip(1651, 480, () => _skyline(city));
  Future<ui.Image> wayside() => _strip(1801, 520, night ? _viaduct : _depot);

  Future<ui.Image> _strip(int width, int height, VoidCallback draw) async {
    final recorder = ui.PictureRecorder();
    _c = Canvas(recorder)..translate(0, height.toDouble());
    draw();
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height - 50);
    picture.dispose();
    return image;
  }

  final _city = Paint()
    ..filterQuality = FilterQuality.low
    ..colorFilter = const ColorFilter.mode(
      night ? Color(0xff384e71) : Color(0xffc6b7ae),
      BlendMode.modulate,
    );
  void _skyline(ui.Image city) {
    for (var i = 0; i < 42; i++) {
      final x = i * 39.4;
      final height = 32 + i * i * 37 % 120.0;
      _rect(x, -222 - height, 40, height + 12, night ? 0xff253856 : 0xffaf9d96);
      for (var j = 0; j < 3; j++) {
        _rect(
          x + 6 + j * 10,
          -220 - height + (i * j * 4) % 24,
          5,
          3,
          night ? 0xbefad8a8 : 0x77ffebce,
        );
      }
    }
    // At night use only Mumbai's high-rises, leaving the cables in silhouette.
    _c.drawImageRect(
      city,
      Rect.fromLTWH(0, 0, night ? 178 : 840, 440),
      Rect.fromLTWH(723, -470, night ? 106 : 500, 262),
      _city,
    );
    _rect(0, -212, 1651, 170, night ? 0xff1d3050 : 0xff777e8a);
    _c.drawRect(
      const Rect.fromLTWH(0, -419, 1650, 239),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, -419),
          const Offset(0, -180),
          const [
            Color(0x00000000),
            night ? Color(0x553f628d) : Color(0x88ffdfc0),
          ],
        ),
    );
  }

  void _depot() {
    // Sawtooth roof, clerestory, raised gate arm and a lit security booth.
    _rect(0, -162, 1801, 109, 0xff56667a);
    _rect(0, -310, 555, 178, 0xff435570);
    for (var i = 0; i < 4; i++) {
      final x = i * 138.0;
      _shape(
        Path()
          ..moveTo(x, -307)
          ..lineTo(x + 136, -376)
          ..lineTo(x + 136, -307)
          ..close(),
        0xff435570,
      );
      _line(x - 3, -309, 141, -70, 0xff324760, 7);
      _line(x - 3, -313, 141, -70, 0xffffd9ac, 2);
      for (var j = 0; j < 6; j++) {
        _rect(x + 6 + j * 21, -297, 18, 30, 0xff8d97a1);
      }
      _rect(x + 12, -246, 112, 102, 0xff273c55);
      _rect(x + 12, -246, 112, 4, 0xffa2a9ae);
    }
    for (final x in [564.0, 942.0]) {
      _rect(x, -331, 20, 212, 0xff354963);
      _rect(x, -331, 4, 212, 0xff8d929b);
      _rect(x - 7, -334, 34, 7, 0xff354963);
      _rect(x + 3, -345, 14, 10, 0xffffdfa4);
    }
    _rect(570, -325, 390, 9, 0xff354963);
    _rect(570, -300, 390, 5, 0xff354963);
    for (var i = 0; i < 16; i++) {
      _line(
        579 + i * 23,
        i.isEven ? -300 : -322,
        23,
        i.isEven ? -22 : 22,
        0xff354963,
        4,
      );
    }
    for (var i = 0; i < 6; i++) {
      _line(567, -207 + i * 15, 16, -9, 0xffd2af79, 6);
    }
    _line(621, -145, 44, -141, 0xffe5d3be, 6);
    for (var i = 0; i < 6; i++) {
      _line(621 + i * 7.0, -145 - i * 22.4, 3, -10, 0xffae654f, 6.5);
    }
    _rect(609, -173, 22, 47, 0xff293f5b);
    _rect(944, -243, 122, 119, 0xff314665);
    _rect(956, -225, 98, 42, 0xffedcd9c);
    _rect(1003, -225, 6, 42, 0xff354963);
    _rect(928, -250, 153, 12, 0xff263c59);
    for (var x = 1069.0; x < 1800; x += 18) {
      _rect(x, -209, 4, 68, 0xff415674);
    }
    _rect(1067, -205, 733, 5, 0xff415674);
  }

  void _viaduct() {
    // A second carriageway across the valley. Paired lamps recede into haze.
    for (final x in [370.0, 1094.0]) {
      for (var i = 0; i < 11; i++) {
        final y = -486 + i * 14.0;
        final reach = 342 - i * 29.0;
        _line(x, y, reach, -231 - y, 0x957588a4, 2);
        _line(x, y, -reach, -231 - y, 0x957588a4, 2);
      }
      _line(x, -500, -28, 326, 0xff1a2946, 13);
      _line(x, -500, 28, 326, 0xff192a47, 13);
      _line(x + 6, -492, 26, 295, 0xff7a899d, 2);
      _rect(x - 4, -511, 8, 6, 0xffed9770);
    }
    _rect(0, -230, 1801, 17, 0xff142540);
    _rect(0, -231, 1801, 3, 0xff7d8ea7);
    for (var i = 0; i < 30; i++) {
      final x = i * 60.0;
      _rect(x, -236, 7, 3, 0xffffd2a1);
      if (i % 3 == 1) _rect(x + 13, -236, 6, 3, 0xfff5dcbc);
    }
    for (var i = 0; i < 10; i++) {
      final x = 526 + 700 * math.pow(.72, i).toDouble();
      final height = 146 * math.pow(.81, i).toDouble();
      _line(x, -155, 0, -height, 0xff122641, 3);
      _line(x, -155 - height, -height * .15, 0, 0xfff9dcab, 2.6);
    }
    _rect(0, -159, 1801, 107, 0xff132440);
  }
}
