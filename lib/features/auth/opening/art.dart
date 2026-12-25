part of 'road.dart';

/// One decode per opening. Rasterise the many small paths (particularly the
/// wheel studs) once at double artwork resolution, never during a frame.
class RoadArt {
  RoadArt._(this.truck, this.wheel, this.skyline, this.wayside, this.shader);
  final ui.Image truck, wheel, skyline, wayside;
  final ui.FragmentShader? shader;

  static Future<ui.FragmentShader?> _light() async {
    try {
      final program = await ui.FragmentProgram.fromAsset('shaders/dusk.frag');
      return program.fragmentShader();
    } catch (_) {
      // A device without runtime effects still gets the painted sky and beam.
      return null;
    }
  }

  static Future<RoadArt> load() async {
    final light = _light();
    final [cab, box, wheel, city] = await Future.wait([
      for (final name in ['truck', 'container', 'wheel', 'mumbai'])
        vg.loadPicture(AssetBytesLoader('assets/opening/$name.svg'), null),
    ]);
    Future<ui.Image> raster(PictureInfo asset) async {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder)..scale(2);
      canvas.drawPicture(asset.picture);
      if (asset == cab) {
        canvas.save();
        canvas.translate(34, 24);
        canvas.drawPicture(box.picture);
        canvas.restore();
        if (night) {
          canvas.drawRRect(
            RRect.fromLTRBR(25, 206, 34, 217, const Radius.circular(1)),
            Paint()..color = const Color(0xffff6551),
          );
        } else {
          _morning(canvas);
        }
      }
      final picture = recorder.endRecording();
      final image = await picture.toImage(
        asset.size.width.round() * 2,
        asset.size.height.round() * 2,
      );
      picture.dispose();
      return image;
    }

    final scene = _Scenery();
    final [body, tyre, skyline, wayside] = await Future.wait([
      raster(cab),
      raster(wheel),
      raster(city).then((image) async {
        final skyline = await scene.skyline(image);
        image.dispose();
        return skyline;
      }),
      scene.wayside(),
    ]);
    for (final asset in [cab, box, wheel, city]) {
      asset.picture.dispose();
    }
    return RoadArt._(body, tyre, skyline, wayside, await light);
  }

  // The edge light follows the steel lip, deflector and cab outline in
  // truck.svg. Bake it into the body so it pitches with the suspension.
  static void _morning(Canvas canvas) {
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..shader = ui.Gradient.linear(
        const Offset(34, 0),
        const Offset(514, 0),
        const [Color(0x32ffce8a), Color(0xddffdfa3), Color(0xffffefc8)],
        const [0, .57, 1],
      );
    canvas.drawLine(const Offset(36, 25), const Offset(512, 25), edge);
    edge.shader = ui.Gradient.linear(
      const Offset(0, 27),
      const Offset(0, 223),
      const [
        Color(0x95ffda88),
        Color(0xfffff0cc),
        Color(0xeaffc779),
        Color(0x28ffb655),
      ],
      const [0, .31, .58, 1],
    );
    canvas.drawPath(
      Path()
        ..moveTo(555, 28)
        ..quadraticBezierTo(635, 34, 673, 82)
        ..moveTo(674, 83)
        ..quadraticBezierTo(686, 85, 689, 100)
        ..lineTo(706, 153)
        ..lineTo(715, 164)
        ..lineTo(719, 213),
      edge,
    );
  }

  void dispose() {
    truck.dispose();
    wheel.dispose();
    skyline.dispose();
    wayside.dispose();
    shader?.dispose();
  }
}
