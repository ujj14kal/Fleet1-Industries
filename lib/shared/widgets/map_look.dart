import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../core/constants/app_colors.dart';

/// How Google Maps looks in FLEET1: a quiet map in the app's navy greys, so the
/// road and the truck stand out.
final String kMapStyle = jsonEncode([
  _rule(null, 'geometry', color: AppColors.background),
  _rule(null, 'labels.text.fill', color: AppColors.textSecondary),
  _rule(null, 'labels.text.stroke', color: AppColors.white),
  _rule('administrative', 'geometry', color: AppColors.borderMedium),
  _rule('administrative.land_parcel', null, visible: false),
  _rule('administrative.neighborhood', null, visible: false),
  _rule(
    'administrative.locality',
    'labels.text.fill',
    color: AppColors.primaryNavy,
  ),
  _rule('landscape.natural', 'geometry', color: AppColors.navyLight),
  _rule('poi', null, visible: false),
  _rule('transit', null, visible: false),
  _rule('road', 'geometry', color: AppColors.white),
  _rule('road', 'geometry.stroke', color: AppColors.border),
  _rule('road.highway', 'geometry', color: AppColors.borderMedium),
  _rule('road', 'labels.icon', visible: false),
  _rule('water', 'geometry', color: const Color(0xFFC5D0E6)),
  _rule('water', 'labels.text.fill', color: AppColors.navyMid),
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

/// The map's own pins. Drawn once and shared by every map.
class MapPins {
  final BitmapDescriptor pickup, delivery, truck, staleTruck;
  const MapPins._(this.pickup, this.delivery, this.truck, this.staleTruck);

  static Future<MapPins>? _pins;
  static Future<MapPins> load() => _pins ??= _draw();

  static Future<MapPins> _draw() async {
    return MapPins._(
      await _pin(const Size.square(26), (c) => _stop(c, round: true)),
      await _pin(const Size.square(26), (c) => _stop(c, round: false)),
      await _pin(kTruckSize, paintTruck),
      await _pin(kTruckSize, (c) => paintTruck(c, stale: true)),
    );
  }

  static final _fleet = <Object, Future<BitmapDescriptor>>{};

  /// One of many trucks on one map, with the number of [orders] on it. The
  /// picture is turned here, not by the map, so the number stays upright.
  static Future<BitmapDescriptor> fleet({
    required int orders,
    required double heading,
    required bool stale,
    required bool chosen,
  }) {
    final turned = (heading / 15).round() % 24;
    return _fleet[(orders, turned, stale, chosen)] ??= _pin(
      kFleetPinSize,
      (c) => paintFleetPin(
        c,
        orders: orders,
        heading: turned * 15.0,
        stale: stale,
        chosen: chosen,
      ),
    );
  }

  /// Drawn at three times its size, so it is sharp on every phone.
  static Future<BitmapDescriptor> _pin(
    Size size,
    void Function(Canvas) paint,
  ) async {
    const scale = 3.0;
    final recorder = ui.PictureRecorder();
    paint(Canvas(recorder)..scale(scale));
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      (size.width * scale).round(),
      (size.height * scale).round(),
    );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    picture.dispose();
    image.dispose();
    return BitmapDescriptor.bytes(
      bytes!.buffer.asUint8List(),
      width: size.width,
    );
  }

  static void _stop(Canvas canvas, {required bool round}) {
    void shape(double half, Color color) {
      final rect = Rect.fromCircle(center: const Offset(13, 13), radius: half);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(round ? half : 2)),
        Paint()..color = color,
      );
    }

    shape(12, AppColors.white);
    shape(10, AppColors.primaryNavy);
    shape(3.5, AppColors.white);
  }
}

/// The truck stands in a circle around the middle; the number is at its
/// upper right.
const kFleetPinSize = Size(96, 72);

void paintFleetPin(
  Canvas canvas, {
  required int orders,
  required double heading,
  bool stale = false,
  bool chosen = false,
}) {
  final middle = kFleetPinSize.center(Offset.zero);
  canvas
    ..drawCircle(middle, 25, Paint()..color = AppColors.white)
    ..drawCircle(
      middle,
      25,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = chosen ? 3 : 1
        ..color = chosen ? AppColors.primaryAmber : AppColors.borderMedium,
    )
    ..save()
    ..translate(middle.dx, middle.dy)
    ..rotate(heading * math.pi / 180)
    ..scale(.62)
    ..translate(-kTruckSize.width / 2, -kTruckSize.height / 2);
  paintTruck(canvas, stale: stale);
  canvas.restore();
  final number = TextPainter(
    textDirection: TextDirection.ltr,
    text: TextSpan(
      text: '$orders',
      style: const TextStyle(
        fontFamily: 'Inter',
        fontSize: 13,
        fontWeight: FontWeight.w800,
        color: AppColors.white,
      ),
    ),
  )..layout();
  final box = RRect.fromRectAndRadius(
    Rect.fromLTWH(
      middle.dx + 6,
      2,
      math.max(22, number.width + 12),
      number.height + 5,
    ),
    const Radius.circular(12),
  );
  canvas
    ..drawRRect(box.inflate(2), Paint()..color = AppColors.white)
    ..drawRRect(
      box,
      Paint()..color = stale ? AppColors.textSecondary : AppColors.primaryNavy,
    );
  number.paint(
    canvas,
    box.center - Offset(number.width / 2, number.height / 2),
  );
  number.dispose();
}

/// The truck on the map, seen from above and facing north, so turning the
/// marker by the truck's heading points it along the road.
const kTruckSize = Size(22, 70);

const _truckName = TextStyle(
  fontFamily: 'Inter',
  fontSize: 41,
  fontWeight: FontWeight.w800,
  letterSpacing: 1,
  color: AppColors.background,
);

/// Fills [kTruckSize]. Grey when the truck's location is [stale].
void paintTruck(Canvas canvas, {bool stale = false}) {
  // Drawn 110 wide and 350 long, from the front bumper down.
  canvas
    ..save()
    ..scale(kTruckSize.width / 110)
    ..translate(55, 178);
  const dark = AppColors.supportDark, light = AppColors.background;
  final cab = stale ? AppColors.borderMedium : AppColors.primaryAmber;
  final roof = stale ? AppColors.border : const Color(0xFFFFBE40);
  final edge = stale ? AppColors.textMuted : const Color(0xFFC77F00);
  final box = stale ? AppColors.textSecondary : AppColors.primaryNavy;
  final shine = stale ? AppColors.textMuted : const Color(0xFF5A6EA3);

  Paint line(Color color, double width) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = width;
  void rect(Color c, double x, double y, double w, double h, [double r = 0]) =>
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
        Paint()..color = c,
      );

  /// The same shape on the left and on the right.
  void both(Color c, double x, double y, double w, double h, [double r = 0]) {
    rect(c, x, y, w, h, r);
    rect(c, -x - w, y, w, h, r);
  }

  void bothSides(Color c, List<Offset> points) {
    for (final side in [1.0, -1.0]) {
      canvas.drawPath(
        Path()..addPolygon([
          for (final p in points) Offset(p.dx * side, p.dy),
        ], true),
        Paint()..color = c,
      );
    }
  }

  // Wheels, and the frame that joins the cab to the container.
  both(dark, -49, -140, 12, 30, 4);
  both(dark, -53, 78, 14, 29, 4);
  both(dark, -53, 112, 14, 29, 4);
  rect(dark, -24, -90, 48, 26);

  // The cab.
  final body = Path()
    ..moveTo(-41, -160)
    ..quadraticBezierTo(-40, -170, -30, -172)
    ..quadraticBezierTo(0, -178, 30, -172)
    ..quadraticBezierTo(40, -170, 41, -160)
    ..lineTo(41, -84)
    ..lineTo(-41, -84)
    ..close();
  canvas
    ..drawPath(body, line(light, 5))
    ..drawPath(body, Paint()..color = cab)
    ..drawPath(
      Path()
        ..moveTo(-37, -154)
        ..quadraticBezierTo(0, -167, 37, -154)
        ..lineTo(31, -133)
        ..quadraticBezierTo(0, -141, -31, -133)
        ..close(),
      Paint()..color = dark,
    );
  bothSides(light, const [
    Offset(38, -166),
    Offset(24, -169),
    Offset(25, -164),
    Offset(38, -160),
  ]);
  bothSides(dark, const [
    Offset(39, -147),
    Offset(34, -130),
    Offset(34, -108),
    Offset(39, -108),
  ]);
  rect(roof, -31, -130, 62, 40);
  final slope = Path()
    ..moveTo(-28, -109)
    ..quadraticBezierTo(0, -124, 28, -109)
    ..lineTo(31, -89)
    ..lineTo(-31, -89)
    ..close();
  canvas
    ..drawPath(slope, Paint()..color = cab)
    ..drawPath(slope, line(edge, 1.5));

  // The container: ribs, a lit and a shaded side, and the name.
  rect(light, -48.5, -70.5, 97, 235, 4);
  rect(box, -46, -68, 92, 230, 3);
  for (var y = -56.0; y < 152; y += 12) {
    rect(dark.withValues(alpha: 0.45), -42, y, 84, 2.2);
    rect(shine.withValues(alpha: 0.55), -42, y + 2.6, 84, 1.4);
  }
  rect(shine, -44, -66, 6, 226);
  rect(dark.withValues(alpha: 0.6), 38, -66, 6, 226);
  rect(shine, -44, -66, 88, 5);
  rect(box, -25, -36, 50, 168, 3);
  rect(cab, -44, 155, 88, 5);
  rect(dark, -42, 163, 84, 6, 2);
  both(AppColors.secondaryRed, -40, 163.5, 16, 5, 1.5);
  final name = TextPainter(
    textDirection: TextDirection.ltr,
    text: TextSpan(text: 'FLEET1', style: _truckName),
  )..layout();
  canvas
    ..translate(0, 48)
    ..rotate(-math.pi / 2);
  name.paint(canvas, Offset(-name.width / 2, -name.height / 2));
  name.dispose();
  canvas.restore();
}
