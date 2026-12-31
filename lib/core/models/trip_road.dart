import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import 'industry_models.dart';
import 'place.dart';

/// The roads of one trip: the one the truck has really taken, and the one that
/// is left. The road ahead is the planned one while the truck is on it. A truck
/// that comes another way, or is still driving to the pickup, gets its own road
/// from where it is ([wantsRoad]).
class TripRoad {
  /// The truck is still on its way to the pickup.
  final bool toPickup;
  TripRoad({required this.toPickup});

  /// From pickup to delivery.
  RoadRoute? planned;

  /// From where the truck was when it was asked for, to its next stop.
  RoadRoute? _own;
  DateTime? _asked;

  List<LatLng> _taken = const [];
  TruckPosition? _newest;
  LatLng? _passed;

  /// Further away than this, the truck is on another road.
  static const _off = 200.0; // metres

  /// Google charges for each road, so they are not asked for more often.
  static const _rest = Duration(minutes: 2);

  /// The road that the truck is on now. Null when it is not known.
  RoadRoute? get now => _own ?? (toPickup ? null : planned);

  /// Takes the newest report. True when part of the road taken is not known
  /// here, so that it must be loaded.
  bool report(TruckPosition p) {
    final before = _newest;
    if (before != null && !p.recordedAt.isAfter(before.recordedAt)) {
      return false;
    }
    _newest = p;
    final plan = planned;
    if (!toPickup && plan != null && _isOn(plan, p.position)) _own = null;
    // The truck is drawn on its way to the newest report, so the road up to
    // the one before has been passed.
    _passed = before?.position ?? p.position;
    if (before == null) return true;
    if (p.recordedAt.difference(before.recordedAt) > _rest &&
        metresBetween(before.position, p.position) > 300) {
      return true;
    }
    _taken = _join(_taken, before.position);
    return false;
  }

  /// The road taken so far, as the server has it.
  set taken(List<LatLng> points) {
    var line = <LatLng>[];
    for (final p in points) {
      line = _join(line, p);
    }
    _taken = thinLine(line);
  }

  List<LatLng> _join(List<LatLng> line, LatLng next) {
    if (line.isEmpty) return [next];
    if (metresBetween(line.last, next) < 25) return line;
    final roads = [?now?.points, if (_own != null) ?planned?.points];
    for (final road in roads) {
      final path = alongRoad(road, line.last, next);
      if (path != null) return line..addAll(path.skip(1));
    }
    return line..add(next);
  }

  /// Whether to ask for a road from where the truck is now.
  bool wantsRoad(DateTime at) {
    final p = _newest;
    if (p == null || at.difference(p.recordedAt).inMinutes >= 30) return false;
    if (_asked != null && at.difference(_asked!) < _rest) return false;
    final road = now;
    return road == null || !_isOn(road, p.position);
  }

  void asking(DateTime at) => _asked = at;
  set own(RoadRoute road) => _own = road;

  static bool _isOn(RoadRoute road, LatLng p) =>
      placeOnRoad(road.points, p, within: _off) != null;

  List<LatLng> get behind => [..._taken, ?_passed];

  /// What is left of the road, and the driving time for it. All of it when the
  /// truck is not known or is on another road.
  RoadRoute? get ahead {
    final road = now, at = _passed;
    if (road == null || at == null) return road;
    final on = placeOnRoad(road.points, at, within: _off);
    if (on == null) return road;
    final left = [on.point, ...road.points.skip(on.after)];
    final share = _length(left) / math.max(1, _length(road.points));
    return RoadRoute(
      left,
      (road.km * share).round(),
      math.max(1, (road.minutes * share).round()),
      credit: road.credit,
    );
  }

  /// Google's driving time from the truck to the end of its road, in minutes.
  /// Null while the truck is not on a road that is known, because the time of
  /// another road would promise a wrong arrival.
  int? get drivingLeft {
    final p = _newest, road = now;
    return p != null && road != null && _isOn(road, p.position)
        ? ahead!.minutes
        : null;
  }

  static double _length(List<LatLng> line) {
    var sum = 0.0;
    for (var i = 1; i < line.length; i++) {
      sum += metresBetween(line[i - 1], line[i]);
    }
    return sum;
  }
}

/// A place on a road: between points [after] - 1 and [after] of its line.
class OnRoad {
  final LatLng point;
  final int after;
  final double share;
  const OnRoad(this.point, this.after, this.share);
}

const _perDegree = 111195.0; // metres

LatLng mixPlaces(LatLng a, LatLng b, double t) => LatLng(
  a.latitude + (b.latitude - a.latitude) * t,
  a.longitude + (b.longitude - a.longitude) * t,
);

/// Flat sums are exact enough for the few kilometres between two reports.
double metresBetween(LatLng a, LatLng b) {
  final x = (b.longitude - a.longitude) * math.cos(a.latitudeInRad);
  final y = b.latitude - a.latitude;
  return math.sqrt(x * x + y * y) * _perDegree;
}

/// The nearest place on the road, or null when it is not [within] so many
/// metres.
OnRoad? placeOnRoad(List<LatLng> road, LatLng p, {double within = 60}) {
  OnRoad? best;
  var nearest = within * within;
  final shrink = math.cos(p.latitudeInRad);
  final reach = within / _perDegree;
  for (var i = 1; i < road.length; i++) {
    final a = road[i - 1], b = road[i];
    // Most of a long road is far away: no need to measure it.
    final south = a.latitude - p.latitude, north = b.latitude - p.latitude;
    if ((south > reach && north > reach) ||
        (south < -reach && north < -reach)) {
      continue;
    }
    final ax = (a.longitude - p.longitude) * shrink * _perDegree;
    final ay = south * _perDegree;
    final dx = (b.longitude - a.longitude) * shrink * _perDegree;
    final dy = (b.latitude - a.latitude) * _perDegree;
    final square = dx * dx + dy * dy;
    if (square == 0) continue;
    final t = (-(ax * dx + ay * dy) / square).clamp(0.0, 1.0);
    final x = ax + t * dx, y = ay + t * dy;
    final gap = x * x + y * y;
    if (gap < nearest) {
      nearest = gap;
      best = OnRoad(mixPlaces(a, b, t), i, t);
    }
  }
  return best;
}

/// The way [from] one place [to] another along the road. Null when one of them
/// is not on it, or when the road goes a long way round between them.
List<LatLng>? alongRoad(List<LatLng> road, LatLng from, LatLng to) {
  final end = placeOnRoad(road, to);
  final start = end == null ? null : placeOnRoad(road, from);
  if (start == null || end == null) return null;
  final forward =
      start.after < end.after ||
      (start.after == end.after && start.share <= end.share);
  final corners = forward
      ? road.sublist(start.after, end.after)
      : road.sublist(end.after, start.after).reversed;
  final path = [from, ...corners, to];
  // Roads that pass close to themselves can give a long way round.
  return TripRoad._length(path) > 3 * metresBetween(from, to) + 200
      ? null
      : path;
}
