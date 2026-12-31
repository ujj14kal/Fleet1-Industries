import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import 'industry_models.dart';

/// One line of Google's address suggestions.
class PlaceMatch {
  final String id, title, detail;
  const PlaceMatch(this.id, this.title, this.detail);
}

/// The chosen place, ready for the form.
class PickedPlace {
  /// Google's ID of the place. Navigation uses it to find the exact spot.
  final String placeId;
  final String address;

  /// Empty when Google does not know it.
  final String pincode;

  /// The town or city, by FLEET1's name for it when it has one.
  final String? city;
  final String? state;

  /// The company's saved location it came from, with the person to contact.
  final SavedLocation? saved;

  /// Found on Google, but the company has this very place among its saved ones.
  final SavedLocation? known;
  const PickedPlace({
    required this.placeId,
    required this.address,
    required this.pincode,
    this.city,
    this.state,
    this.saved,
    this.known,
  });
}

/// The road from pickup to delivery. Google's terms do not allow saving it, so
/// it lives only while the app is open.
class RoadRoute {
  final List<LatLng> points;
  final int km, minutes;

  /// Who must be named beside the road, when it is not Google.
  final String? credit;
  const RoadRoute(this.points, this.km, this.minutes, {this.credit});

  /// Driving time without stops, such as "23 h 20 min".
  String get driveTime => driveTimeOf(minutes);
}

/// [line] without the points that sit within about 10 metres of it. A long road
/// from Google has tens of thousands of points and the eye sees no difference.
List<LatLng> thinLine(List<LatLng> line) {
  if (line.length < 3) return line;
  const slack = 9e-5; // degrees
  final shrink = math.cos(line.first.latitudeInRad);
  final keep = {0, line.length - 1};
  final parts = [(0, line.length - 1)];
  while (parts.isNotEmpty) {
    final (start, end) = parts.removeLast();
    final ax = line[start].longitude * shrink, ay = line[start].latitude;
    final dx = line[end].longitude * shrink - ax;
    final dy = line[end].latitude - ay;
    final length = dx * dx + dy * dy;
    var worst = slack * slack, at = -1;
    for (var i = start + 1; i < end; i++) {
      final x = line[i].longitude * shrink - ax, y = line[i].latitude - ay;
      final t = length == 0
          ? 0.0
          : ((x * dx + y * dy) / length).clamp(0.0, 1.0);
      final gap = math.pow(x - t * dx, 2) + math.pow(y - t * dy, 2);
      if (gap > worst) (worst, at) = (gap.toDouble(), i);
    }
    if (at < 0) continue;
    keep.add(at);
    parts.addAll([(start, at), (at, end)]);
  }
  return [for (final i in keep.toList()..sort()) line[i]];
}

/// The place that is [share] (0 to 1) of the way along [line].
LatLng pointAlong(List<LatLng> line, double share) {
  const distance = Distance();
  final steps = [
    for (var i = 1; i < line.length; i++) distance(line[i - 1], line[i]),
  ];
  var left = steps.fold(0.0, (sum, s) => sum + s) * share;
  for (var i = 0; i < steps.length; i++) {
    if (left <= steps[i] && steps[i] > 0) {
      final a = line[i], b = line[i + 1], t = left / steps[i];
      return LatLng(
        a.latitude + (b.latitude - a.latitude) * t,
        a.longitude + (b.longitude - a.longitude) * t,
      );
    }
    left -= steps[i];
  }
  return line.last;
}

/// The map centre and zoom that show all [points] in a space of [width] by
/// [height], with the trip moved up by [down] to leave room below it and never
/// nearer than zoom [closest].
(LatLng, double) tripView(
  List<LatLng> points, {
  required double width,
  required double height,
  double down = 0,
  double closest = 12,
}) {
  // Google's flat world: 256 wide and high at zoom 0, doubling at each zoom.
  double x(LatLng p) => (p.longitude + 180) / 360 * 256;
  double y(LatLng p) =>
      (1 - math.log(math.tan(math.pi / 4 + p.latitudeInRad / 2)) / math.pi) *
      128;
  final xs = points.map(x), ys = points.map(y);
  final left = xs.reduce(math.min), right = xs.reduce(math.max);
  final top = ys.reduce(math.min), bottom = ys.reduce(math.max);
  // A trip inside one city still shows the city around it.
  final scale = math.min(
    math.max(width, 1) / math.max(right - left, 1e-9),
    math.max(height, 1) / math.max(bottom - top, 1e-9),
  );
  final zoom = (math.log(scale) / math.ln2).clamp(3.0, closest);
  final middle = (top + bottom) / 2 + down / math.pow(2, zoom);
  final latitude =
      2 * math.atan(math.exp(math.pi * (1 - middle / 128))) - math.pi / 2;
  return (
    LatLng(latitude * 180 / math.pi, (left + right) / 2 / 256 * 360 - 180),
    zoom,
  );
}

/// Google's encoded polyline format.
List<LatLng> decodePolyline(String encoded) {
  final points = <LatLng>[];
  var at = 0, lat = 0, lng = 0;
  int next() {
    var shift = 0, result = 0, byte = 0x20;
    while (byte >= 0x20 && at < encoded.length) {
      byte = encoded.codeUnitAt(at++) - 63;
      result |= (byte & 0x1f) << shift;
      shift += 5;
    }
    return result.isOdd ? ~(result >> 1) : result >> 1;
  }

  while (at < encoded.length) {
    lat += next();
    lng += next();
    points.add(LatLng(lat / 1e5, lng / 1e5));
  }
  return points;
}

/// `2 h 10 min`
String driveTimeOf(int minutes) => minutes < 60
    ? '$minutes min'
    : '${minutes ~/ 60} h${minutes % 60 == 0 ? '' : ' ${minutes % 60} min'}';
