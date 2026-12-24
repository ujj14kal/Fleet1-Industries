import 'package:flutter_test/flutter_test.dart';
import 'package:fleet1_app/core/models/industry_models.dart';
import 'package:fleet1_app/core/models/truck_motion.dart';
import 'package:latlong2/latlong.dart';

const _metre = 1 / 111195; // degrees of latitude

/// A place this many metres east and north of a fixed point on the equator.
LatLng at(double east, double north) =>
    LatLng(north * _metre, 77 + east * _metre);
double east(LatLng p) => (p.longitude - 77) / _metre;
double north(LatLng p) => p.latitude / _metre;
Duration sec(num s) => Duration(milliseconds: (s * 1000).round());

TruckPosition report(
  num second,
  LatLng p, {
  double speed = 40,
  double? heading,
}) => TruckPosition(
  truckNumber: 'XX 1',
  position: p,
  speedKmh: speed,
  heading: heading,
  remainingKm: null,
  recordedAt: DateTime.utc(2026).add(sec(second)),
);

void main() {
  late TruckMotion motion;
  setUp(() => motion = TruckMotion());

  /// The drawn places from [from] to [to], 30 in a second.
  List<({LatLng position, double heading})> film(num from, num to) => [
    for (var s = from.toDouble(); s < to; s += 1 / 30) motion.at(sec(s)),
  ];

  test('the first report is shown at once, facing the right way', () {
    motion.report(report(0, at(0, 0), heading: 90), sec(100));
    final now = motion.at(sec(100));
    expect((now.position, now.heading), (at(0, 0), 90));
    expect(motion.isMoving(sec(100)), isFalse);
  });

  test('glides without a jump or a stop when reports come unevenly', () {
    // 100 m in 10 s, seen 0 to 4 s late, as with a phone asking every 5 s.
    motion.report(report(0, at(0, 0)), sec(0));
    const late = [0, 1, 0.4, 1.4, 0.8, 0.2, 1.1];
    var last = 0.0, slowest = 99.0, fastest = 0.0, next = 1;
    for (var picture = 0; picture < 70 * 30; picture++) {
      final now = picture / 30;
      if (next < late.length && now >= next * 10 + late[next]) {
        motion.report(report(next * 10, at(0, next * 100)), sec(now));
        next++;
      }
      final place = north(motion.at(sec(now)).position);
      if (now > 12) {
        if (place - last < slowest) slowest = place - last;
        if (place - last > fastest) fastest = place - last;
      }
      last = place;
    }
    // The real speed is a third of a metre in each picture.
    expect(slowest, greaterThan(0.2));
    expect(fastest, lessThan(0.5));
  });

  test('a waiting truck turns along the road when the road is loaded', () {
    motion.report(report(0, at(200, 104), speed: 0), sec(0));
    expect(motion.at(sec(0)).heading, 0);
    motion.road = [at(0, 0), at(0, 100), at(500, 100)];
    expect(motion.at(sec(1)).heading, closeTo(90, 0.1));
    expect(north(motion.at(sec(1)).position), closeTo(100, 0.1));
  });

  test('follows the road round a corner and turns with it', () {
    motion.road = [at(0, -500), at(0, 100), at(500, 100)];
    motion.report(report(0, at(4, 0)), sec(0));
    expect(motion.at(sec(0)).heading, closeTo(0, 0.1));
    expect(east(motion.at(sec(0)).position), closeTo(0, 0.1), reason: 'on it');
    motion.report(report(10, at(100, 95)), sec(10));
    var before = motion.at(sec(10));
    for (final f in film(10, 24)) {
      final e = east(f.position), n = north(f.position);
      expect(e < 0.5 || n > 99.5, isTrue, reason: 'cut the corner: $e, $n');
      expect((f.heading - before.heading).abs(), lessThan(12));
      before = f;
    }
    expect(east(before.position), closeTo(100, 0.1));
    expect(before.heading, closeTo(90, 1));
    expect(motion.isMoving(sec(24)), isFalse);
  });

  test(
    'drives straight when it leaves the road, or the road goes far round',
    () {
      motion.road = [at(0, 0), at(0, 5000), at(100, 5000), at(100, 0)];
      motion.report(report(0, at(0, 100)), sec(0));
      motion.report(report(10, at(100, 100)), sec(10)); // the other side
      expect(film(10, 22).every((f) => north(f.position) < 101), isTrue);
      motion.report(report(20, at(400, 100)), sec(22));
      film(22, 40);
      expect(east(motion.at(sec(40)).position), closeTo(400, 0.1));
    },
  );

  test('turns the short way past north', () {
    motion.report(report(0, at(0, 0), heading: 350), sec(0));
    motion.report(report(10, at(20, 100)), sec(1)); // about 11 degrees
    final seen = [for (final f in film(1, 6)) f.heading];
    expect(seen.every((h) => h >= 349.9 || h <= 12), isTrue);
    expect(seen.last, closeTo(11.3, 0.5));
  });

  test('a truck that stands still does not tremble', () {
    motion.report(report(0, at(0, 0), heading: 45), sec(0));
    for (var i = 1; i < 8; i++) {
      final noise = at(i.isOdd ? 15 : -12, i * 2);
      motion.report(report(i * 30, noise, speed: 1), sec(i * 30));
      final now = motion.at(sec(i * 30 + 5));
      expect((now.position, now.heading), (at(0, 0), 45));
      expect(motion.isMoving(sec(i * 30 + 5)), isFalse);
    }
    motion.report(report(300, at(0, 40), speed: 1), sec(300));
    expect(motion.isMoving(sec(301)), isTrue, reason: 'it really moved');
  });

  test('old and repeated reports change nothing', () {
    motion.report(report(0, at(0, 0)), sec(0));
    motion.report(report(10, at(0, 100)), sec(10));
    final target = motion.target;
    motion.report(report(10, at(0, 100)), sec(12));
    motion.report(report(5, at(0, 50)), sec(13));
    expect(motion.target, target);
    film(10, 21);
    expect(north(motion.at(sec(21.5)).position), closeTo(100, 0.1));
  });

  test('after a long silence it catches up in 4 seconds', () {
    motion.report(report(0, at(0, 0)), sec(0));
    motion.report(report(900, at(0, 9000)), sec(900));
    expect(north(motion.at(sec(902)).position), closeTo(4500, 1));
    expect(north(motion.at(sec(904)).position), closeTo(9000, 1));
  });

  test('a road of 20,000 points is quick enough', () {
    motion.road = [for (var i = 0; i < 20000; i++) at(0, i * 50)];
    motion.report(report(0, at(0, 500000)), sec(0));
    final watch = Stopwatch()..start();
    for (var i = 1; i <= 20; i++) {
      motion.report(report(i * 10, at(0, 500000 + i * 100)), sec(i * 10));
    }
    expect(watch.elapsedMilliseconds, lessThan(1000));
  });
}
