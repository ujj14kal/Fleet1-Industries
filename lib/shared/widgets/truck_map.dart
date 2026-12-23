import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as g;
import 'package:latlong2/latlong.dart';

import '../../core/config/app_config.dart';
import '../../core/models/industry_models.dart';
import '../../core/models/place.dart';
import '../../core/models/shipment_model.dart';
import '../../core/repositories/industry_repository.dart';
import '../../design/design.dart';
import '../constants/cities.dart';
import 'map_look.dart';

/// Google Maps with either one trip (pickup, delivery, the road between them
/// and the truck) or, without a [shipment], every truck in [trucks]. Fills the
/// space it is given.
class TruckMap extends StatefulWidget {
  final ShipmentModel? shipment;

  /// The latest GPS position of each truck, by shipment id. A truck is missing
  /// until its GPS has reported.
  final Map<String, TruckPosition> trucks;

  /// Shown after the delivery city: `Mumbai · 6:30 pm`.
  final String? arrival;

  /// A truck was tapped. Gives the shipment's id.
  final ValueChanged<String>? onPick;

  /// Parts of the map that other widgets cover. The trip and Google's logo stay
  /// clear of them.
  final EdgeInsets covered;
  const TruckMap({
    super.key,
    this.shipment,
    required this.trucks,
    this.onPick,
    this.arrival,
    this.covered = EdgeInsets.zero,
  });

  TruckPosition? get truck => trucks[shipment?.id];

  @override
  State<TruckMap> createState() => _TruckMapState();
}

/// What the map is showing: following the truck, everything there is to see,
/// or wherever the user has dragged it.
enum _View { truck, all, free }

class _TruckMapState extends State<TruckMap> {
  /// The road of a shipment does not change, so each is asked for once while
  /// the app is open. Google charges per request.
  static final _routes = <String, RoadRoute>{};
  static const _india = g.LatLng(22.5, 79);

  late RoadRoute? _route = _routes[widget.shipment?.id];
  g.GoogleMapController? _map;
  final _pins = <Future<MapPin>, MapPin?>{};
  Size _size = Size.zero;
  late _View _view = widget.shipment == null ? _View.all : _View.truck;
  bool _noRoute = false;
  Timer? _settled;

  /// Built once for each position: a long road has thousands of points.
  late Set<g.Polyline> _lines = _draw();

  @override
  void initState() {
    super.initState();
    if (!AppConfig.hasGoogleMap) return;
    if (widget.shipment != null && _route == null) _loadRoute();
  }

  @override
  void didUpdateWidget(covariant TruckMap old) {
    super.didUpdateWidget(old);
    if (!AppConfig.hasGoogleMap) return;
    if (old.truck?.position != widget.truck?.position) {
      _lines = _draw();
      // Keeps up with the truck, unless the user is looking elsewhere.
      if (_view == _View.truck) _aim(glide: old.truck != null);
    }
    // One more truck has reported: make room for it.
    if (widget.shipment == null &&
        _view == _View.all &&
        old.trucks.length != widget.trucks.length) {
      _aim(glide: old.trucks.isNotEmpty);
    }
    // Fits the trip to the new space once whatever covers the map has stopped
    // moving, unless the user is looking elsewhere.
    if (old.covered != widget.covered) {
      _settled?.cancel();
      _settled = Timer(const Duration(milliseconds: 120), () {
        if (_view != _View.free) _aim(glide: true);
      });
    }
  }

  @override
  void dispose() {
    _settled?.cancel();
    super.dispose();
  }

  Future<void> _loadRoute() async {
    final id = widget.shipment!.id;
    try {
      final route = await industryRepository.roadRoute(id);
      if (route.points.length < 2) return;
      _routes[id] = route;
      if (!mounted) return;
      setState(() {
        _route = route;
        _hub = _findHub();
        _lines = _draw();
      });
      if (_view != _View.free) _aim();
    } catch (_) {
      // The pins and the truck are still useful without the road.
      if (mounted) setState(() => _noRoute = true);
    }
  }

  LatLng? get _from =>
      _route?.points.first ?? kCities[widget.shipment?.pickupCity]?.position;
  LatLng? get _to =>
      _route?.points.last ?? kCities[widget.shipment?.receiverCity]?.position;

  late LatLng? _hub = _findHub();
  LatLng? _findHub() => _route == null ? null : pointAlong(_route!.points, .3);

  static g.LatLng _point(LatLng p) => g.LatLng(p.latitude, p.longitude);

  void _show(_View view) {
    setState(() => _view = view);
    _aim(glide: true);
  }

  /// Points the map at the truck and the streets around it, or at everything.
  /// A trip without a truck yet is shown whole.
  void _aim({bool glide = false}) {
    final truck = widget.truck?.position;
    final close = _view == _View.truck && truck != null;
    final all = close
        ? [truck]
        : widget.shipment == null
        ? [for (final t in widget.trucks.values) t.position]
        : [?_from, ?truck, ?_to, ...?_route?.points];
    if (all.isEmpty || _size.isEmpty) return;
    // Room for the pins, and for the label and button at the bottom.
    const side = 56.0, bottom = 96.0;
    final open = widget.covered.deflateSize(_size);
    final (center, zoom) = tripView(
      all,
      width: open.width - 2 * side,
      height: open.height - side - bottom,
      down: (bottom - side) / 2,
      closest: close ? 14 : 12,
    );
    final to = g.CameraUpdate.newLatLngZoom(_point(center), zoom);
    glide ? _map?.animateCamera(to) : _map?.moveCamera(to);
  }

  /// Null until the picture is drawn.
  g.Marker? _pin(
    String id,
    LatLng at,
    Future<MapPin> picture,
    int layer, {
    required String title,
    VoidCallback? onTap,
  }) {
    if (!_pins.containsKey(picture)) {
      _pins[picture] = null;
      picture.then((pin) {
        if (mounted) setState(() => _pins[picture] = pin);
      });
    }
    final pin = _pins[picture];
    if (pin == null) return null;
    return g.Marker(
      markerId: g.MarkerId(id),
      position: _point(at),
      icon: pin.icon,
      anchor: pin.anchor,
      zIndexInt: layer,
      consumeTapEvents: onTap != null,
      onTap: onTap,
      infoWindow: onTap == null
          ? g.InfoWindow(title: title)
          : g.InfoWindow.noText,
    );
  }

  Set<g.Marker> _markers() {
    final s = widget.shipment, from = _from, to = _to;
    // Two shipments may ride on one truck.
    final shown = <String>{};
    return {
      if (s != null) ...{
        if (from != null)
          ?_pin(
            'Pickup',
            from,
            MapPins.stop(s.pickupCity, pickup: true),
            1,
            title: 'Pickup',
          ),
        if (to != null)
          ?_pin(
            'Delivery',
            to,
            MapPins.stop(
              [s.receiverCity, ?widget.arrival].join(' · '),
              pickup: false,
            ),
            1,
            title: 'Delivery',
          ),
        // STATIC: needs the hub's name and position with the shipment. Sample
        // data shows one on the road; real users never see a made-up place.
        if (AppConfig.useSampleData && _hub != null)
          ?_pin('Hub', _hub!, MapPins.hub(), 1, title: 'Hub'),
      },
      for (final MapEntry(key: id, value: truck) in widget.trucks.entries)
        if ((s == null || s.id == id) && shown.add(truck.truckNumber))
          ?_pin(
            truck.truckNumber,
            truck.position,
            MapPins.truck(truck.truckNumber, quiet: truck.isStale),
            2,
            title: 'Truck ${truck.truckNumber}',
            onTap: s == null ? () => widget.onPick?.call(id) : null,
          ),
    };
  }

  /// Only a real road is ever drawn, never a straight join between the stops.
  /// The part the truck has driven is dark, the part ahead is pale.
  Set<g.Polyline> _draw() {
    final road = _route?.points ?? const <LatLng>[];
    if (road.isEmpty) return const {};
    final truck = widget.truck?.position;
    final (driven, ahead) = truck == null
        ? (const <LatLng>[], road)
        : splitRoad(road, truck);
    return {
      _line('edge', road, F1Colors.surface, 10, 0),
      _line('ahead', ahead, const Color(0xFF8FA0C4), 6, 1),
      if (driven.length > 1) _line('driven', driven, F1Colors.navy, 6, 2),
    };
  }

  g.Polyline _line(
    String id,
    List<LatLng> points,
    Color color,
    int width,
    int layer,
  ) => g.Polyline(
    polylineId: g.PolylineId(id),
    points: [for (final p in points) _point(p)],
    color: color,
    width: width,
    zIndex: layer,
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
    final route = _route;
    final toTruck = widget.truck != null && _view != _View.truck;
    final about = widget.shipment == null
        ? null
        : route != null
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
              child: g.GoogleMap(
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
                markers: _markers(),
              ),
            ),
            Positioned(
              left: 12,
              right: 12,
              bottom: widget.covered.bottom + 28,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (about != null) Flexible(child: _Label(about)),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: toTruck
                        ? 'Go to the truck'
                        : widget.shipment == null
                        ? 'Show all trucks'
                        : 'Show the whole trip',
                    onPressed: () => _show(toTruck ? _View.truck : _View.all),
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
