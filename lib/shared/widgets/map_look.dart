import 'dart:convert';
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

  static Future<MapPins> _draw() async => MapPins._(
    await _pin(26, (c) => _stop(c, round: true)),
    await _pin(26, (c) => _stop(c, round: false)),
    await _pin(48, (c) => _truck(c, AppColors.primaryAmber)),
    await _pin(48, (c) => _truck(c, AppColors.borderMedium)),
  );

  /// Drawn at three times its size, so it is sharp on every phone.
  static Future<BitmapDescriptor> _pin(
    double size,
    void Function(Canvas) paint,
  ) async {
    const scale = 3.0;
    final recorder = ui.PictureRecorder();
    paint(Canvas(recorder)..scale(scale));
    final picture = recorder.endRecording();
    final pixels = (size * scale).round();
    final image = await picture.toImage(pixels, pixels);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    picture.dispose();
    image.dispose();
    return BitmapDescriptor.bytes(bytes!.buffer.asUint8List(), width: size);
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

  static void _truck(Canvas canvas, Color color) {
    const middle = Offset(24, 24);
    canvas
      ..drawCircle(
        middle.translate(0, 1.5),
        20,
        Paint()
          ..color = const Color(0x40000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
      )
      ..drawCircle(middle, 20, Paint()..color = AppColors.white)
      ..drawCircle(middle, 17, Paint()..color = color);
    const icon = Icons.local_shipping_rounded;
    final text = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontSize: 20,
          fontFamily: icon.fontFamily,
          color: AppColors.primaryNavy,
        ),
      ),
    )..layout();
    text.paint(canvas, middle - Offset(text.width / 2, text.height / 2));
    text.dispose();
  }
}
