import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as g;
import 'package:latlong2/latlong.dart';

import '../../core/config/app_config.dart';
import '../../core/constants/app_colors.dart';
import '../../core/models/industry_models.dart';
import '../../core/models/place.dart';
import '../../core/models/shipment_model.dart';
import '../../core/models/truck_motion.dart';
import '../../core/repositories/industry_repository.dart';
import '../../design/design.dart';
import '../constants/cities.dart';
import 'map_look.dart';

/// The trip on Google Maps: pickup, delivery, the line between them and the
/// truck's latest GPS position. Fills the space it is given.
class TruckMap extends StatefulWidget {
  final ShipmentModel shipment;

  /// Null until a truck is carrying the shipment and its GPS has reported.
  final TruckPosition? truck;

  /// Parts of the map that other widgets cover. The trip and Google's logo stay
  /// clear of them.
  final EdgeInsets covered;
  const TruckMap({
    super.key,
    required this.shipment,
    required this.truck,
    this.covered = EdgeInsets.zero,
  });

  @override
  State<TruckMap> createState() => _TruckMapState();
}

/// What the map is showing: following the truck, the whole trip, or wherever
/// the user has dragged it.
enum _View { truck, trip, free }

class _TruckMapState extends State<TruckMap>
    with SingleTickerProviderStateMixin {
  /// The road of a shipment does not change, so each is asked for once while
  /// the app is open. Google charges per request.
  static final _routes = <String, RoadRoute>{};
  static const _india = g.LatLng(22.5, 79);

  /// How near the map is when it follows the truck.
  static const _streets = 15.0;

  late RoadRoute? _route = _routes[widget.shipment.id];
  g.GoogleMapController? _map;
  MapPins? _pins;
  Size _size = Size.zero;
  _View _view = _View.truck;
  bool _noRoute = false;
  Timer? _settled;

  // The truck glides from report to report. Only its marker is sent to the map
  // for each step, 30 times a second, and only while it moves.
  static const _step = Duration(milliseconds: 33);
  final _motion = TruckMotion();
  final _clock = Stopwatch()..start();
  final _drawn = ValueNotifier<({LatLng position, double heading})?>(null);
  late final Ticker _ticker;
  Duration _lastStep = Duration.zero;
  LatLng? _center;

  /// Built once for each road: a long one has thousands of points.
  late Set<g.Polyline> _lines = _draw();

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_glide);
    if (!AppConfig.hasGoogleMap) return;
    _motion.road = _route?.points ?? const [];
    _report();
    MapPins.load().then((pins) {
      if (mounted) setState(() => _pins = pins);
    });
    if (_route == null) _loadRoute();
  }

  @override
  void didUpdateWidget(covariant TruckMap old) {
    super.didUpdateWidget(old);
    if (AppConfig.hasGoogleMap && old.truck != widget.truck) {
      _report();
      if (old.truck == null && _view == _View.truck) _aim();
    }
    // Fits the trip to the new space once whatever covers the map has stopped
    // moving, unless the user is looking elsewhere.
    if (old.covered != widget.covered && AppConfig.hasGoogleMap) {
      _settled?.cancel();
      _settled = Timer(const Duration(milliseconds: 120), () {
        if (_view != _View.free) _aim(glide: true);
      });
    }
  }

  void _report() {
    final truck = widget.truck;
    if (truck == null) return;
    _motion.report(truck, _clock.elapsed);
    _drawn.value ??= _motion.at(_clock.elapsed);
    if (!_ticker.isActive && _motion.isMoving(_clock.elapsed)) _ticker.start();
  }

  void _glide(Duration _) {
    final now = _clock.elapsed;
    if (now - _lastStep < _step) return;
    _lastStep = now;
    final next = _drawn.value = _motion.at(now);
    if (!_motion.isMoving(now)) _ticker.stop();
    if (_view == _View.truck && _leftMiddle(next.position)) _aim(glide: true);
  }

  /// The camera rests until the truck is well away from the middle, so the
  /// streets do not slide all the time.
  bool _leftMiddle(LatLng truck) {
    final center = _center;
    if (center == null || _size.isEmpty) return false;
    final open = widget.covered.deflateSize(_size);
    final perDegree = 256 * math.pow(2, _streets) / 360;
    final x = (truck.longitude - center.longitude) * perDegree;
    final y =
        (truck.latitude - center.latitude) *
        perDegree /
        math.cos(truck.latitudeInRad);
    return x.abs() > open.width * 0.2 || y.abs() > open.height * 0.2;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _drawn.dispose();
    _settled?.cancel();
    super.dispose();
  }

  Future<void> _loadRoute() async {
    try {
      final route = await industryRepository.roadRoute(widget.shipment.id);
      if (route.points.length < 2) return;
      _routes[widget.shipment.id] = route;
      if (!mounted) return;
      setState(() {
        _route = route;
        _motion.road = route.points;
        if (widget.truck != null) _drawn.value = _motion.at(_clock.elapsed);
        _lines = _draw();
      });
      if (_view != _View.free) _aim();
    } catch (_) {
      // The pins and the truck are still useful without the road.
      if (mounted) setState(() => _noRoute = true);
    }
  }

  LatLng? get _from =>
      _route?.points.first ?? kCities[widget.shipment.pickupCity]?.position;
  LatLng? get _to =>
      _route?.points.last ?? kCities[widget.shipment.receiverCity]?.position;

  static g.LatLng _point(LatLng p) => g.LatLng(p.latitude, p.longitude);

  void _show(_View view) {
    setState(() => _view = view);
    _aim(glide: true);
  }

  /// Points the map at the truck and the streets around it, or at the whole
  /// trip. A trip without a truck yet is shown whole.
  void _aim({bool glide = false}) {
    final truck = _drawn.value?.position;
    final close = _view == _View.truck && truck != null;
    _center = close ? truck : null;
    final all = close ? [truck] : [?_from, ?truck, ?_to, ...?_route?.points];
    if (all.isEmpty || _size.isEmpty) return;
    // Room for the pins, and for the label and button at the bottom.
    const side = 32.0, bottom = 84.0;
    final open = widget.covered.deflateSize(_size);
    final (center, zoom) = tripView(
      all,
      width: open.width - 2 * side,
      height: open.height - side - bottom,
      down: (bottom - side) / 2,
      closest: close ? _streets : 12,
    );
    final to = g.CameraUpdate.newLatLngZoom(_point(center), zoom);
    glide ? _map?.animateCamera(to) : _map?.moveCamera(to);
  }

  g.Marker _pin(
    String title,
    LatLng at,
    g.BitmapDescriptor icon,
    int layer, {
    double heading = 0,
  }) => g.Marker(
    markerId: g.MarkerId(title),
    position: _point(at),
    icon: icon,
    anchor: const Offset(0.5, 0.5),
    flat: true,
    rotation: heading,
    zIndexInt: layer,
    infoWindow: g.InfoWindow(title: title),
  );

  /// Only a real road is ever drawn, never a straight join between the stops.
  Set<g.Polyline> _draw() {
    final points = [for (final p in _route?.points ?? <LatLng>[]) _point(p)];
    if (points.isEmpty) return const {};
    return {
      _line('edge', points, AppColors.white, 10),
      _line('trip', points, AppColors.mapRoute, 6),
    };
  }

  g.Polyline _line(String id, List<g.LatLng> points, Color color, int width) =>
      g.Polyline(
        polylineId: g.PolylineId(id),
        points: points,
        color: color,
        width: width,
        zIndex: id == 'trip' ? 1 : 0,
        jointType: g.JointType.round,
        startCap: g.Cap.roundCap,
        endCap: g.Cap.roundCap,
      );

  @override
  Widget build(BuildContext context) {
    if (!AppConfig.hasGoogleMap) {
      return ColoredBox(
        color: const Color(0xFFE7ECEF),
        child: Padding(
          padding: widget.covered + const EdgeInsets.fromLTRB(16, 12, 16, 0),
          // Large letters may need more room than the panel leaves.
          child: const ClipRect(
            child: OverflowBox(
              alignment: Alignment.topCenter,
              minHeight: 0,
              maxHeight: double.infinity,
              child: F1Notice(
                title: 'The map is not switched on in this version yet.',
              ),
            ),
          ),
        ),
      );
    }
    final truck = widget.truck, route = _route, pins = _pins;
    final from = _from, to = _to;
    final toTruck = truck != null && _view != _View.truck;
    final about = route != null
        ? [
            '${route.km} km by road, ${route.driveTime} driving',
            ?route.credit,
          ].join('\n')
        : _noRoute
        ? 'The road route is not available right now'
        : 'Finding the road…';
    return LayoutBuilder(
      builder: (context, box) {
        _size = box.biggest;
        return Stack(
          children: [
            Listener(
              onPointerDown: (_) {
                if (_view != _View.free) setState(() => _view = _View.free);
              },
              child: ValueListenableBuilder(
                valueListenable: _drawn,
                builder: (context, drawn, _) => g.GoogleMap(
                  style: kMapStyle,
                  padding: widget.covered,
                  initialCameraPosition: const g.CameraPosition(
                    target: _india,
                    zoom: 4.5,
                  ),
                  onMapCreated: (map) {
                    _map = map;
                    _aim();
                  },
                  rotateGesturesEnabled: false,
                  tiltGesturesEnabled: false,
                  mapToolbarEnabled: false,
                  zoomControlsEnabled: false,
                  polylines: _lines,
                  markers: {
                    if (pins != null) ...{
                      if (from != null) _pin('Pickup', from, pins.pickup, 1),
                      if (to != null) _pin('Delivery', to, pins.delivery, 1),
                      if (truck != null && drawn != null)
                        _pin(
                          'Truck ${truck.truckNumber}',
                          drawn.position,
                          truck.isStale ? pins.staleTruck : pins.truck,
                          2,
                          heading: drawn.heading,
                        ),
                    },
                  },
                ),
              ),
            ),
            Positioned(
              left: 12,
              right: 12,
              bottom: widget.covered.bottom + 28,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Flexible(child: _Label(about)),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: toTruck
                        ? 'Go to the truck'
                        : 'Show the whole trip',
                    onPressed: () => _show(toTruck ? _View.truck : _View.trip),
                    icon: F1Icon(
                      toTruck ? F1Icons.location : F1Icons.tracking,
                      color: F1Colors.navy,
                      cargo: true,
                    ),
                    style: IconButton.styleFrom(
                      backgroundColor: F1Colors.surface,
                      minimumSize: const Size(48, 48),
                      elevation: 3,
                      shadowColor: Colors.black45,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);

  @override
  Widget build(BuildContext context) => Material(
    color: F1Colors.surface,
    elevation: 2,
    shadowColor: Colors.black45,
    borderRadius: const BorderRadius.all(Radius.circular(20)),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Text(text, style: F1Text.fine.copyWith(color: F1Colors.ink2)),
    ),
  );
}
