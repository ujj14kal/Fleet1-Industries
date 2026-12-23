import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' hide LatLng;
import 'package:latlong2/latlong.dart' hide Path;

import '../../design/tokens.dart';

/// How Google Maps looks in FLEET1: a quiet map in the app's navy greys, so the
/// road and the truck stand out.
final String kMapStyle = jsonEncode([
  _rule(null, 'geometry', color: F1Colors.background),
  _rule(null, 'labels.text.fill', color: F1Colors.ink2),
  _rule(null, 'labels.text.stroke', color: F1Colors.surface),
  _rule('administrative', 'geometry', color: F1Colors.line),
  _rule('administrative.land_parcel', null, visible: false),
  _rule('administrative.neighborhood', null, visible: false),
  _rule('administrative.locality', 'labels.text.fill', color: F1Colors.navy),
  _rule('landscape.natural', 'geometry', color: F1Colors.navyTint),
  _rule('poi', null, visible: false),
  _rule('transit', null, visible: false),
  _rule('road', 'geometry', color: F1Colors.surface),
  _rule('road', 'geometry.stroke', color: F1Colors.line),
  _rule('road.highway', 'geometry', color: const Color(0xFFCBD5E1)),
  _rule('road', 'labels.icon', visible: false),
  _rule('water', 'geometry', color: const Color(0xFFC5D0E6)),
  _rule('water', 'labels.text.fill', color: F1Colors.navyMid),
]);

Map<String, Object> _rule(
  String? feature,
  String? element, {
  Color? color,
  bool? visible,
}) => {
  'featureType': ?feature,
  'elementType': ?element,
  'stylers': [
    if (color != null)
      {
        'color':
            '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}',
      },
    if (visible != null) {'visibility': visible ? 'on' : 'off'},
  ],
};

/// A picture on the map, and the spot of it that marks the place.
typedef MapPin = ({BitmapDescriptor icon, Offset anchor});

/// The map's own pins. Each is drawn once and shared by every map.
abstract final class MapPins {
  static final _drawn = <String, Future<MapPin>>{};

  /// The truck in a white disc with its number plate under it. Grey when its
  /// GPS has gone quiet.
  static Future<MapPin> truck(String plate, {bool quiet = false}) =>
      _drawn['$plate/$quiet'] ??= () {
        final number = _words(plate, F1Colors.ink, 11);
        final width = math.max(48.0, number.width + 34);
        return _pin(
          Size(width, 72),
          Offset(width / 2, 24),
          (c) => paintTruck(c, Offset(width / 2, 24), number, quiet: quiet),
        );
      }();

  /// Where the trip starts or ends, with the city's name.
  static Future<MapPin> stop(String city, {required bool pickup}) =>
      _drawn['$city>$pickup'] ??= () {
        final name = _words(
          city,
          pickup ? F1Colors.ink : F1Colors.onNavy,
          12,
          family: F1Text.text,
        );
        final width = name.width + 28;
        final at = Offset(width / 2, pickup ? 14 : 48);
        return _pin(
          Size(width, 62),
          at,
          (c) => paintStop(c, at, name, pickup: pickup),
        );
      }();

  /// The hub on the way, with its name beside it.
  static Future<MapPin> hub() => _drawn['hub'] ??= () {
    final name = _words('Hub', F1Colors.ink, 11, family: F1Text.text);
    const at = Offset(12, 14);
    return _pin(Size(name.width + 48, 30), at, (c) {
      final tag = RRect.fromLTRBR(
        26,
        4,
        name.width + 42,
        24,
        const Radius.circular(10),
      );
      _shadow(c, tag);
      c
        ..drawRRect(tag, Paint()..color = F1Colors.surface)
        ..drawCircle(at, 9, Paint()..color = const Color(0xFF8FA0C4))
        ..drawCircle(at, 6, Paint()..color = F1Colors.surface);
      name.paint(c, Offset(34, 14 - name.height / 2));
    });
  }();

  /// Drawn at three times its size, so it is sharp on every phone.
  static Future<MapPin> _pin(
    Size size,
    Offset at,
    void Function(Canvas) paint,
  ) async {
    const scale = 3.0;
    final recorder = ui.PictureRecorder();
    paint(Canvas(recorder)..scale(scale));
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      (size.width * scale).ceil(),
      (size.height * scale).ceil(),
    );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    picture.dispose();
    image.dispose();
    return (
      icon: BitmapDescriptor.bytes(
        bytes!.buffer.asUint8List(),
        width: size.width,
      ),
      anchor: Offset(at.dx / size.width, at.dy / size.height),
    );
  }

  static TextPainter _words(
    String text,
    Color color,
    double size, {
    String family = F1Text.display,
  }) => TextPainter(
    textDirection: TextDirection.ltr,
    maxLines: 1,
    ellipsis: '…',
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: family,
        fontSize: size,
        height: 1.3,
        fontWeight: FontWeight.w700,
        color: color,
      ),
    ),
  )..layout(maxWidth: 150);

  static void _shadow(Canvas canvas, RRect shape) => canvas.drawRRect(
    shape.shift(const Offset(0, 2)),
    Paint()
      ..color = const Color(0x40000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
  );

  static void paintStop(
    Canvas canvas,
    Offset at,
    TextPainter name, {
    required bool pickup,
  }) {
    if (pickup) {
      canvas
        ..drawCircle(at, 14, Paint()..color = F1Colors.navy)
        ..drawCircle(at, 9, Paint()..color = F1Colors.surface);
    } else {
      RRect square(double half) => RRect.fromRectAndRadius(
        Rect.fromCircle(center: at, radius: half),
        Radius.circular(half / 4),
      );
      canvas
        ..drawRRect(square(14), Paint()..color = F1Colors.ink)
        ..drawRRect(square(9), Paint()..color = F1Colors.amber);
    }
    final tag = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: at.translate(0, pickup ? 30 : -34),
        width: name.width + 20,
        height: 23,
      ),
      const Radius.circular(12),
    );
    _shadow(canvas, tag);
    canvas.drawRRect(
      tag,
      Paint()..color = pickup ? F1Colors.surface : F1Colors.ink,
    );
    name.paint(canvas, tag.center - Offset(name.width / 2, name.height / 2));
  }

  static void paintTruck(
    Canvas canvas,
    Offset middle,
    TextPainter number, {
    required bool quiet,
  }) {
    final disc = RRect.fromRectAndRadius(
      Rect.fromCircle(center: middle, radius: 22),
      const Radius.circular(22),
    );
    _shadow(canvas, disc);
    canvas
      ..drawRRect(disc, Paint()..color = F1Colors.navy)
      ..drawCircle(middle, 20, Paint()..color = F1Colors.surface)
      ..save()
      // The lorry of `F1Rig`, 56 by 32, made 34 wide.
      ..translate(middle.dx - 17, middle.dy - 10)
      ..scale(34 / 56);
    final navy = Paint()..color = F1Colors.navy;
    canvas
      ..drawRRect(
        RRect.fromLTRBR(1, 2, 34, 22, const Radius.circular(3)),
        Paint()..color = quiet ? F1Colors.ink3 : F1Colors.amber,
      )
      ..drawPath(
        Path()..addPolygon(const [
          Offset(36, 8),
          Offset(47, 8),
          Offset(54, 19),
          Offset(54, 25),
          Offset(36, 25),
        ], true),
        navy,
      )
      ..drawPath(
        Path()..addPolygon(const [
          Offset(39, 11),
          Offset(45, 11),
          Offset(49.6, 18),
          Offset(39, 18),
        ], true),
        Paint()..color = const Color(0xFFCBD5E1),
      )
      ..drawRect(const Rect.fromLTRB(1, 22, 54, 25), navy);
    for (final x in const [9.0, 21.0, 46.0]) {
      canvas
        ..drawCircle(Offset(x, 26), 5, Paint()..color = F1Colors.ink)
        ..drawCircle(Offset(x, 26), 1.8, Paint()..color = F1Colors.surface);
    }
    canvas.restore();

    final plate = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: middle.translate(0, 35),
        width: number.width + 32,
        height: 20,
      ),
      const Radius.circular(6),
    );
    canvas
      ..drawRRect(plate, Paint()..color = F1Colors.ink)
      ..drawRRect(plate.deflate(1.2), Paint()..color = F1Colors.plate)
      ..drawRRect(
        RRect.fromLTRBR(
          plate.left + 3,
          plate.top + 3.5,
          plate.left + 21,
          plate.bottom - 3.5,
          const Radius.circular(3),
        ),
        navy,
      );
    final country = _words('IND', F1Colors.onNavy, 7);
    country.paint(
      canvas,
      Offset(plate.left + 12, plate.center.dy) -
          Offset(country.width / 2, country.height / 2),
    );
    number.paint(
      canvas,
      Offset(plate.left + 25, plate.center.dy - number.height / 2),
    );
  }
}

/// Cuts the road where the truck is: what it has driven, and what is ahead.
/// The cut is the spot on the road nearest to [truck].
(List<LatLng> driven, List<LatLng> ahead) splitRoad(
  List<LatLng> road,
  LatLng truck,
) {
  if (road.length < 2) return (const [], road);
  final shrink = math.cos(truck.latitudeInRad);
  var least = double.infinity, at = 0;
  var spot = road.first;
  for (var i = 0; i < road.length - 1; i++) {
    final a = road[i], b = road[i + 1];
    final dx = (b.longitude - a.longitude) * shrink;
    final dy = b.latitude - a.latitude;
    final x = (truck.longitude - a.longitude) * shrink;
    final y = truck.latitude - a.latitude;
    final length = dx * dx + dy * dy;
    final t = length == 0 ? 0.0 : ((x * dx + y * dy) / length).clamp(0.0, 1.0);
    final gx = x - t * dx, gy = y - t * dy;
    final gap = gx * gx + gy * gy;
    if (gap >= least) continue;
    least = gap;
    at = i;
    spot = LatLng(
      a.latitude + dy * t,
      a.longitude + (b.longitude - a.longitude) * t,
    );
  }
  return ([...road.take(at + 1), spot], [spot, ...road.skip(at + 1)]);
}
