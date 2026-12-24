import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:fleet1_app/core/data/sample_store.dart';
import 'package:fleet1_app/core/models/place.dart';
import 'package:fleet1_app/core/repositories/industry_repository.dart';
import 'package:fleet1_app/core/repositories/sample_industry_repository.dart';
import 'package:fleet1_app/shared/constants/cities.dart';
import 'package:fleet1_app/shared/widgets/map_look.dart';
import 'package:latlong2/latlong.dart';

void main() {
  test('the map style is valid and every colour is a full hex colour', () {
    final rules = jsonDecode(kMapStyle) as List;
    expect(rules, isNotEmpty);
    for (final rule in rules) {
      for (final styler in rule['stylers'] as List) {
        final color = (styler as Map)['color'];
        if (color != null) expect(color, matches(r'^#[0-9a-f]{6}$'));
      }
    }
  });

  testWidgets('the truck fits its marker, amber cab first', (tester) async {
    await tester.runAsync(() async {
      Future<List<int>> draw({required bool stale}) async {
        final recorder = ui.PictureRecorder();
        // With room around it, to see anything drawn outside.
        paintTruck(ui.Canvas(recorder)..translate(10, 10), stale: stale);
        final image = await recorder.endRecording().toImage(42, 90);
        return (await image.toByteData())!.buffer.asUint8List();
      }

      final truck = await draw(stale: false);
      List<int> at(int x, int y) =>
          truck.sublist((y * 42 + x) * 4, (y * 42 + x) * 4 + 4);
      for (var y = 0; y < 90; y++) {
        for (var x = 0; x < 42; x++) {
          final inside =
              x >= 10 &&
              x < 10 + kTruckSize.width &&
              y >= 10 &&
              y < 10 + kTruckSize.height;
          if (!inside) expect(at(x, y)[3], 0, reason: 'drawn at $x, $y');
        }
      }
      final [red, _, blue, _] = at(21, 26);
      expect(red, greaterThan(blue + 100), reason: 'the cab is at the front');
      expect(await draw(stale: true), isNot(truck));
    });
  });

  test('every sample trip on the map follows a real road', () async {
    SampleStore.instance.seed();
    final repository = SampleIndustryRepository();
    final page = await repository.listShipments(group: ShipmentGroup.active);
    expect(page.items, isNotEmpty);
    for (final s in page.items) {
      final road = await repository.roadRoute(s.id);
      expect(road.points.length, greaterThan(100));
      expect(road.credit, isNotNull);
      const distance = Distance();
      final from = kCities[s.pickupCity]!.position;
      final to = kCities[s.receiverCity]!.position;
      expect(distance(road.points.first, from), lessThan(3000));
      expect(distance(road.points.last, to), lessThan(3000));
      if (!s.isTrackable) continue;
      // The truck is on the road, not beside it.
      final truck = (await repository.watchTruck(s).first).position;
      final gaps = [
        for (var i = 1; i < road.points.length; i++)
          distance(road.points[i - 1], truck) +
              distance(truck, road.points[i]) -
              distance(road.points[i - 1], road.points[i]),
      ];
      expect(gaps.reduce(min), lessThan(5));
    }
  });

  test('a thinned road keeps its ends and corners', () {
    const a = LatLng(20, 75), corner = LatLng(20, 76), b = LatLng(21, 76);
    final line = [
      for (var i = 0; i < 100; i++) LatLng(20, 75 + i / 100),
      corner,
      for (var i = 1; i <= 100; i++) LatLng(20 + i / 100, 76),
    ];
    expect(thinLine(line), [a, corner, b]);
    expect(pointAlong(const [a, corner], 0.5).longitude, closeTo(75.5, 1e-6));
  });

  test('the camera shows the whole trip', () {
    const pune = LatLng(18.52, 73.86), bengaluru = LatLng(12.97, 77.59);
    final (center, zoom) = tripView(
      const [pune, bengaluru],
      width: 300,
      height: 250,
    );
    expect(center.longitude, closeTo(75.725, 0.001));
    expect(center.latitude, closeTo(15.76, 0.05));
    // At this zoom the trip's height just fits: 250 = degrees x scale.
    expect(zoom, closeTo(5.92, 0.05));
    final (_, city) = tripView(const [pune, pune], width: 300, height: 250);
    expect(city, 12);
    final (at, street) = tripView(
      const [pune],
      width: 300,
      height: 250,
      closest: 14,
    );
    expect(street, 14);
    expect(at.latitude, closeTo(pune.latitude, 1e-6));
    final (lower, _) = tripView(
      const [pune, bengaluru],
      width: 300,
      height: 250,
      down: 20,
    );
    expect(lower.latitude, lessThan(center.latitude));
  });
}
