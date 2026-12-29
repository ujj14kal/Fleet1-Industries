import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as g;
import 'package:latlong2/latlong.dart';

import '../../core/models/order_transporter.dart';
import '../../core/models/place.dart';
import '../../design/design.dart';
import 'map_look.dart';

/// Every truck once, with the number of the company's orders on it. Needs a
/// build with a Google Maps key.
class FleetMap extends StatefulWidget {
  final List<OrderTruck> trucks;
  final String? chosen;
  final ValueChanged<String> onChoose;
  const FleetMap({
    super.key,
    required this.trucks,
    required this.chosen,
    required this.onChoose,
  });

  @override
  State<FleetMap> createState() => _FleetMapState();
}

class _FleetMapState extends State<FleetMap> {
  static const _india = g.LatLng(22.5, 79);
  g.GoogleMapController? _map;
  Size _size = Size.zero;

  /// The user has dragged the map, so it no longer moves by itself.
  bool _free = false;
  final _icons = <String, g.BitmapDescriptor>{};
  final _before = <String, ({LatLng at, double heading})>{};
  int _run = 0;

  @override
  void initState() {
    super.initState();
    _draw();
  }

  @override
  void didUpdateWidget(covariant FleetMap old) {
    super.didUpdateWidget(old);
    if (old.trucks == widget.trucks && old.chosen == widget.chosen) return;
    _draw();
    if (!_free && old.trucks.length != widget.trucks.length) _fit();
  }

  /// The way it last moved, when the phone did not report one.
  double _heading(OrderTruck t) {
    final at = t.position!, old = _before[t.id];
    var heading = t.heading ?? old?.heading ?? 0;
    if (t.heading == null && old != null && old.at != at) {
      heading = const Distance().bearing(old.at, at);
    }
    _before[t.id] = (at: at, heading: heading);
    return heading;
  }

  Future<void> _draw() async {
    final run = ++_run;
    final shown = widget.trucks.where((t) => t.position != null).toList();
    final icons = await Future.wait([
      for (final t in shown)
        MapPins.fleet(
          orders: t.orders,
          heading: _heading(t),
          stale: t.isStale,
          chosen: t.id == widget.chosen,
        ),
    ]);
    if (!mounted || run != _run) return;
    setState(() {
      _icons.clear();
      for (final (i, t) in shown.indexed) {
        _icons[t.id] = icons[i];
      }
    });
  }

  void _fit() {
    final all = [for (final t in widget.trucks) ?t.position];
    if (all.isEmpty || _size.isEmpty) return;
    final (center, zoom) = tripView(
      all,
      width: math.max(1, _size.width - 112),
      height: math.max(1, _size.height - 112),
      closest: 10,
    );
    _map?.moveCamera(
      g.CameraUpdate.newLatLngZoom(
        g.LatLng(center.latitude, center.longitude),
        zoom,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      _size = box.biggest;
      return Stack(
        children: [
          Listener(
            onPointerDown: (_) => _free = true,
            child: g.GoogleMap(
              style: kMapStyle,
              initialCameraPosition: const g.CameraPosition(
                target: _india,
                zoom: 4.5,
              ),
              onMapCreated: (map) {
                _map = map;
                _fit();
              },
              // The page around the map scrolls; a drag on it moves the map.
              gestureRecognizers: const {
                Factory<OneSequenceGestureRecognizer>(
                  EagerGestureRecognizer.new,
                ),
              },
              rotateGesturesEnabled: false,
              tiltGesturesEnabled: false,
              mapToolbarEnabled: false,
              zoomControlsEnabled: false,
              markers: fleetMarkers(
                widget.trucks,
                _icons,
                widget.chosen,
                widget.onChoose,
              ),
            ),
          ),
          Positioned(
            right: 12,
            bottom: 28,
            child: IconButton(
              tooltip: 'Show all trucks',
              onPressed: () {
                _free = false;
                _fit();
              },
              icon: const F1Icon(F1Icons.tracking, color: F1Colors.navy),
              style: IconButton.styleFrom(
                backgroundColor: F1Colors.surface,
                minimumSize: const Size(48, 48),
                elevation: 3,
                shadowColor: Colors.black45,
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// One marker for one truck, however many orders it carries.
@visibleForTesting
Set<g.Marker> fleetMarkers(
  List<OrderTruck> trucks,
  Map<String, g.BitmapDescriptor> icons,
  String? chosen,
  ValueChanged<String> onChoose,
) => {
  for (final t in trucks)
    if ((t.position, icons[t.id]) case (final at?, final icon?))
      g.Marker(
        markerId: g.MarkerId(t.id),
        position: g.LatLng(at.latitude, at.longitude),
        icon: icon,
        anchor: const Offset(0.5, 0.5),
        zIndexInt: t.id == chosen ? 2 : 1,
        consumeTapEvents: true,
        onTap: () => onChoose(t.id),
      ),
};
