part of 'road.dart';

/// One decode per opening. Rasterise the many small paths once at double
/// artwork resolution, never during a frame.
class RoadArt {
  RoadArt._(this.skyline, this.wayside, this.shader);
  final ui.Image skyline, wayside;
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
    final city = await vg.loadPicture(
      const AssetBytesLoader('assets/opening/mumbai.svg'),
      null,
    );
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder)
      ..scale(2)
      ..drawPicture(city.picture);
    final picture = recorder.endRecording();
    final buildings = await picture.toImage(
      city.size.width.round() * 2,
      city.size.height.round() * 2,
    );
    picture.dispose();
    city.picture.dispose();

    final scene = _Scenery();
    final skyline = await scene.skyline(buildings);
    buildings.dispose();
    return RoadArt._(skyline, await scene.wayside(), await light);
  }

  void dispose() {
    skyline.dispose();
    wayside.dispose();
    shader?.dispose();
  }
}
