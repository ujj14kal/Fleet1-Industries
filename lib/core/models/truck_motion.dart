import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import 'industry_models.dart';

/// Where to draw the truck between two reports of its location. Reports come
/// every few seconds; the eye wants one steady movement. The truck is drawn a
/// few seconds late, gliding to the newest report along the road.
///
/// Times are readings of one running clock, so the phone's date does not matter.
class TruckMotion {
  /// The road of the trip. Empty until it is loaded.
  List<LatLng> get road => _road;
  List<LatLng> _road = const [];
  set road(List<LatLng> points) {
    _road = points;
    // A truck that has not moved yet is put on the road and turned along it.
    final first = _first;
    if (first != null) _place(first);
  }

  /// The first report, until a second one makes the truck move.
  TruckPosition? _first;

  /// Nearer to the road than this, the truck is taken to be on it.
  static const _onRoad = 60.0; // metres

  /// GPS wanders this much around a truck that stands still.
  static const _wander = 25.0; // metres
  static const _slow = 5.0; // km/h
  static const _turnTime = 0.35; // seconds

  DateTime? _reported;
  List<LatLng> _path = const [];
  List<double> _reached = const []; // metres from the start to each point
  Duration _start = Duration.zero, _length = Duration.zero;
  double? _heading, _goal;
  Duration _turned = Duration.zero;

  /// True until the truck has reached the newest report and stopped turning.
  bool isMoving(Duration now) =>
      _path.isNotEmpty &&
      (now < _start + _length || _turnLeft(_goal ?? 0).abs() > 1);

  LatLng? get target => _path.lastOrNull;

  /// Takes the newest report. An old or repeated one changes nothing.
  void report(TruckPosition p, Duration now) {
    final before = _reported;
    if (before != null && !p.recordedAt.isAfter(before)) return;
    _reported = p.recordedAt;

    if (before == null) {
      _first = p;
      _start = now;
      return _place(p);
    }
    final end = _snap(p.position);
    final to = end?.point ?? p.position;
    if (p.speedKmh < _slow && _metres(_path.last, to) < _wander) return;

    _first = null;
    final from = at(now).position;
    _path = _between(from, to, end);
    _reached = [0];
    for (var i = 1; i < _path.length; i++) {
      _reached.add(_reached.last + _metres(_path[i - 1], _path[i]));
    }
    // A little longer than the time between reports, so the truck is still on
    // its way when the next one comes and never stops in between. After a long
    // silence it only has to catch up.
    final gap = p.recordedAt.difference(before);
    _start = now;
    _length = gap > const Duration(minutes: 1)
        ? const Duration(seconds: 4)
        : Duration(
            milliseconds: (gap.inMilliseconds * 1.15).round().clamp(
              1000,
              20000,
            ),
          );
  }

  void _place(TruckPosition p) {
    final on = _snap(p.position);
    _path = [on?.point ?? p.position];
    _reached = const [0];
    _heading = _goal =
        p.heading ??
        (on == null ? 0 : _bearing(road[on.after - 1], road[on.after]));
  }

  /// The place and direction to draw at [now]. Direction is in degrees from
  /// north, clockwise.
  ({LatLng position, double heading}) at(Duration now) {
    if (_path.length < 2) {
      return (position: _path.first, heading: _turn(now));
    }
    final share = _length == Duration.zero
        ? 1.0
        : ((now - _start).inMicroseconds / _length.inMicroseconds).clamp(
            0.0,
            1.0,
          );
    final done = _reached.last * share;
    var i = 1;
    while (i < _path.length - 1 && _reached[i] <= done) {
      i++;
    }
    final a = _path[i - 1], b = _path[i], step = _reached[i] - _reached[i - 1];
    // A very short step has no clear direction.
    if (step > 3) _goal = _bearing(a, b);
    return (
      position: step == 0 ? b : _mix(a, b, (done - _reached[i - 1]) / step),
      heading: _turn(now),
    );
  }

  double _turnLeft(double goal) => ((goal - (_heading ?? 0) + 540) % 360) - 180;

  /// Turns towards the goal the short way, quickly at first and then softly.
  double _turn(Duration now) {
    final seconds = (now - _turned).inMicroseconds / 1e6;
    _turned = now;
    final left = _turnLeft(_goal ?? 0);
    if (seconds > 0) {
      _heading =
          ((_heading ?? 0) + left * (1 - math.exp(-seconds / _turnTime))) % 360;
    }
    return _heading ?? 0;
  }

  /// Along the road when both ends are on it, otherwise straight.
  List<LatLng> _between(LatLng from, LatLng to, _OnRoad? end) {
    final start = end == null ? null : _snap(from);
    if (start == null || end == null) return [from, to];
    final forward =
        start.after < end.after ||
        (start.after == end.after && start.share <= end.share);
    final corners = forward
        ? road.sublist(start.after, end.after)
        : road.sublist(end.after, start.after).reversed;
    final path = [from, ...corners, to];
    var length = 0.0;
    for (var i = 1; i < path.length; i++) {
      length += _metres(path[i - 1], path[i]);
    }
    // Roads that pass close to themselves can give a long way round.
    return length > 3 * _metres(from, to) + 200 ? [from, to] : path;
  }

  /// The nearest place on the road, or null when the truck is not on it.
  _OnRoad? _snap(LatLng p) {
    _OnRoad? best;
    var nearest = _onRoad * _onRoad;
    final shrink = math.cos(p.latitudeInRad);
    for (var i = 1; i < road.length; i++) {
      final a = road[i - 1], b = road[i];
      final ax = (a.longitude - p.longitude) * shrink * _perDegree;
      final ay = (a.latitude - p.latitude) * _perDegree;
      final dx = (b.longitude - a.longitude) * shrink * _perDegree;
      final dy = (b.latitude - a.latitude) * _perDegree;
      final square = dx * dx + dy * dy;
      if (square == 0) continue;
      final t = (-(ax * dx + ay * dy) / square).clamp(0.0, 1.0);
      final gap = math.pow(ax + t * dx, 2) + math.pow(ay + t * dy, 2);
      if (gap < nearest) {
        nearest = gap.toDouble();
        best = _OnRoad(_mix(a, b, t), i, t);
      }
    }
    return best;
  }

  static const _perDegree = 111195.0; // metres

  static LatLng _mix(LatLng a, LatLng b, double t) => LatLng(
    a.latitude + (b.latitude - a.latitude) * t,
    a.longitude + (b.longitude - a.longitude) * t,
  );

  /// Flat sums are exact enough for the few kilometres between two reports.
  static double _metres(LatLng a, LatLng b) {
    final x = (b.longitude - a.longitude) * math.cos(a.latitudeInRad);
    final y = b.latitude - a.latitude;
    return math.sqrt(x * x + y * y) * _perDegree;
  }

  static double _bearing(LatLng a, LatLng b) {
    final x = (b.longitude - a.longitude) * math.cos(a.latitudeInRad);
    final y = b.latitude - a.latitude;
    return math.atan2(x, y) * 180 / math.pi % 360;
  }
}

/// A place on the road: between points [after] - 1 and [after] of its line.
class _OnRoad {
  final LatLng point;
  final int after;
  final double share;
  const _OnRoad(this.point, this.after, this.share);
}
