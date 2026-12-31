import 'package:fleet1_app/core/models/industry_models.dart';
import 'package:fleet1_app/core/models/place.dart';
import 'package:fleet1_app/core/models/trip_road.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

const _metre = 1 / 111195; // degrees of latitude
LatLng at(double east, double north) =>
    LatLng(north * _metre, 77 + east * _metre);
double north(LatLng p) => p.latitude / _metre;

final start = DateTime.utc(2026);
TruckPosition report(int second, LatLng p) => TruckPosition(
  truckNumber: 'XX 1',
  position: p,
  speedKmh: 40,
  remainingKm: null,
  recordedAt: start.add(Duration(seconds: second)),
);
DateTime clock(int second) => start.add(Duration(seconds: second));

/// Ten kilometres straight north, with a corner at every kilometre.
RoadRoute straight(double east) =>
    RoadRoute([for (var i = 0; i <= 10; i++) at(east, i * 1000)], 10, 20);

void main() {
  test('on the planned road nothing is asked, and the line gets shorter', () {
    final trip = TripRoad(toPickup: false)..planned = straight(0);
    expect(trip.report(report(0, at(20, 4000))), isTrue, reason: 'load it');
    expect(trip.wantsRoad(clock(0)), isFalse);
    expect(trip.ahead!.minutes, 12);
    expect(trip.drivingLeft, 12);
    expect(north(trip.ahead!.points.first), closeTo(4000, 1));
    trip.taken = [at(0, 0), at(5, 2500), at(20, 4000)];
    expect(trip.report(report(10, at(0, 4100))), isFalse);
    trip.report(report(20, at(0, 4200)));
    // The truck is still drawn on its way from the report before.
    expect(north(trip.behind.last), closeTo(4100, 1));
    expect(north(trip.ahead!.points.first), closeTo(4100, 1));
  });

  test('another road: asked for once in two minutes, then followed', () {
    final trip = TripRoad(toPickup: false)..planned = straight(0);
    trip.report(report(0, at(900, 4000)));
    expect(trip.wantsRoad(clock(1)), isTrue);
    expect(trip.drivingLeft, isNull, reason: 'the time would be wrong');
    trip.asking(clock(1));
    expect(trip.wantsRoad(clock(60)), isFalse);
    // No answer: the whole planned road stays.
    expect(trip.ahead!.km, 10);
    expect(trip.wantsRoad(clock(130)), isTrue);
    trip.own = straight(900);
    expect(trip.wantsRoad(clock(130)), isFalse);
    expect(trip.ahead!.points.last, at(900, 10000));
    // Back on the planned road, which costs nothing.
    trip.report(report(140, at(0, 6000)));
    expect(trip.ahead!.points.last, at(0, 10000));
    // A truck that is silent has no place to start from.
    trip.report(report(150, at(900, 6000)));
    expect(trip.wantsRoad(clock(150 + 31 * 60)), isFalse);
  });

  test('to the pickup there is no road until the truck has its own', () {
    final trip = TripRoad(toPickup: true)..planned = straight(0);
    trip.report(report(0, at(0, 100)));
    expect(trip.ahead, isNull);
    expect(trip.wantsRoad(clock(0)), isTrue);
  });

  test('the road taken follows the corners and is loaded after silence', () {
    final trip = TripRoad(toPickup: false)..planned = straight(0);
    const corner = LatLng(0, 77);
    final bent = [at(0, 1000), corner, at(1000, 0)];
    trip.planned = RoadRoute(bent, 2, 4);
    trip.report(report(0, at(0, 500)));
    trip.taken = [at(0, 500), at(500, 0)];
    expect(trip.behind, contains(corner));
    expect(trip.report(report(600, at(900, 0))), isTrue);
    expect(trip.report(report(1200, at(900, 5))), isFalse, reason: 'parked');
  });
}
