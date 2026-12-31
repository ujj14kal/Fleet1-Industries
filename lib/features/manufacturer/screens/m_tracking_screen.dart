import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/industry_models.dart';
import '../../../core/models/place.dart';
import '../../../core/models/shipment_model.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/services/auth_service.dart';
import '../../../design/design.dart';
import '../../../shared/paging/paged_list.dart';
import '../../../shared/widgets/fresh_when_seen.dart';
import '../../../shared/widgets/industry_widgets.dart' show formatKg;
import '../../../shared/widgets/truck_map.dart';
import 'm_shipment_parts.dart';
import '../../../core/errors/error_report.dart';

/// The live map of one shipment, with its details on a panel over it.
class MTrackingTab extends StatefulWidget {
  final String? shipmentId;
  const MTrackingTab({super.key, this.shipmentId});
  @override
  State<MTrackingTab> createState() => _MTrackingTabState();
}

class _MTrackingTabState extends State<MTrackingTab> with FreshWhenSeen {
  @override
  void refresh() => _load();

  @override
  void onSeenChanged() {
    if (!seen) {
      _gps?.cancel();
      // The server has a limited number of live links for all customers
      // together, so a hidden tab gives its link back.
      _changes?.cancel();
      _changes = null;
      markStale();
    } else if (_selected case final s?) {
      _watchChanges(s);
      _watchGps(s);
    }
  }

  List<ShipmentModel> _active = [];
  ShipmentModel? _selected;
  List<StatusUpdate> _updates = [];
  TruckPosition? _truck;
  StreamSubscription<TruckPosition>? _gps;
  PageCursor? _next;
  Object? _error;
  StreamSubscription<void>? _changes;
  String? _watched;
  final _panel = DraggableScrollableController();
  final _headKey = GlobalKey();
  double _headHeight = 84;
  ScrollController? _list;
  bool _loading = true, _loadingMore = false;
  Object? _gpsError;

  /// Google's driving time from the truck to its next stop.
  int? _minutes;

  @override
  void initState() {
    super.initState();
    _load(select: widget.shipmentId);
  }

  @override
  void didUpdateWidget(covariant MTrackingTab old) {
    super.didUpdateWidget(old);
    if (widget.shipmentId != null && widget.shipmentId != old.shipmentId) {
      _load(select: widget.shipmentId);
    }
  }

  @override
  void dispose() {
    _gps?.cancel();
    _changes?.cancel();
    _panel.dispose();
    super.dispose();
  }

  Future<void> _load({String? select}) async {
    try {
      final page = await industryRepository.listShipments(
        group: ShipmentGroup.active,
      );
      if (!mounted) return;
      final wanted = select ?? _selected?.id;
      // The chosen shipment may be older than the first page.
      final extra = wanted == null || page.items.any((s) => s.id == wanted)
          ? null
          : await industryRepository.getShipment(wanted);
      if (!mounted) return;
      // Trucks on the road first.
      final active = [
        if (extra != null && extra.isActive) extra,
        ...page.items.where((s) => s.isTrackable),
        ...page.items.where((s) => !s.isTrackable),
      ];
      final next =
          active.where((s) => s.id == wanted).firstOrNull ?? active.firstOrNull;
      setState(() {
        _active = active;
        _next = page.next;
        _error = null;
        _loading = false;
      });
      if (next == null) {
        _gps?.cancel();
        setState(() => _selected = null);
      } else if (next.id != _selected?.id ||
          next.status != _selected?.status ||
          next.isComing != _selected?.isComing ||
          next.isAtPickup != _selected?.isAtPickup ||
          next.truckNumber != _selected?.truckNumber) {
        await _track(next);
      }
    } catch (e, s) {
      noteError(e, stack: s);
      if (!mounted) return;
      setState(() {
        if (_active.isEmpty) _error = e;
        _loading = false;
      });
    }
  }

  void _retry() {
    setState(() {
      _error = null;
      _loading = true;
    });
    _load();
  }

  Future<void> _more() async {
    if (_loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final page = await industryRepository.listShipments(
        group: ShipmentGroup.active,
        after: _next,
      );
      if (!mounted) return;
      final shown = _active.map((s) => s.id).toSet();
      setState(() {
        _active.addAll(page.items.where((s) => !shown.contains(s.id)));
        _next = page.next;
      });
    } catch (e) {
      if (mounted) showF1Toast(context, errorMessage(e));
    }
    if (mounted) setState(() => _loadingMore = false);
  }

  Future<void> _track(ShipmentModel s) async {
    _gps?.cancel();
    _watchChanges(s);
    setState(() {
      _selected = s;
      _updates = [];
      _truck = null;
      _minutes = null;
      _gpsError = null;
    });
    _watchGps(s);
    try {
      final updates = await industryRepository.getStatusUpdates(s.id);
      // The user may have picked another shipment while this loaded.
      if (mounted && _selected?.id == s.id) setState(() => _updates = updates);
    } catch (e, s) {
      noteError(e, stack: s, what: 'tracking_history');
      // The map still works without the history.
    }
  }

  void _watchChanges(ShipmentModel s) {
    if (!seen || (_changes != null && _watched == s.id)) return;
    _watched = s.id;
    _changes?.cancel();
    _changes = industryRepository
        .shipmentChanges(s.id)
        .listen(
          (_) => industryDataChanged.value++,
          onError: (Object e) => noteError(e, what: 'live_updates'),
        );
  }

  void _watchGps(ShipmentModel s) {
    _gps?.cancel();
    if (!seen) return; // Starts when the tab is opened.
    _gps = industryRepository
        .watchTruck(s)
        .listen(
          (p) {
            if (mounted) {
              setState(() {
                _truck = p;
                _gpsError = null;
              });
            }
          },
          onError: (Object e) {
            noteError(e, what: 'get_truck_position', booking: s.id);
            if (mounted) setState(() => _gpsError = e);
          },
        );
  }

  // ── The page ─────────────────────────────────────────────
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: F1Colors.background,
    body: _loading
        ? const _Loading()
        : _error != null
        ? _plain(_failed(_error!))
        : _selected == null
        ? _plain(_empty())
        : AnnotatedRegion(
            // The map is pale, so the clock over it is dark.
            value: SystemUiOverlayStyle.dark,
            child: _body(_selected!),
          ),
  );

  Widget _plain(Widget child) => Column(
    children: [
      const F1Header.bar(title: 'Tracking'),
      Expanded(child: child),
    ],
  );

  Widget _failed(Object e) => e is RepositoryException
      ? F1LoadFailed(
          title: 'Could not load your trucks',
          body: e.message,
          onRetry: _retry,
        )
      : F1LoadFailed(onRetry: _retry);

  Widget _empty() {
    final canBook = AuthService.profile.value?.canBook ?? true;
    return ListView(
      padding: const EdgeInsets.all(F1Space.gutter),
      children: [
        F1Empty(
          icon: F1Icons.fullTruck,
          title: 'No active shipments to track',
          body: 'Your trucks show here on a map once they are on the way.',
          action: canBook ? 'Create a shipment' : null,
          onAction: () => context.go('/m/create'),
        ),
      ],
    );
  }

  double _resting = .35, _lowest = .1, _highest = .81;

  /// The map fills the screen and the details sit on a panel over it. The
  /// panel can be pulled up to read, or slid down until only its top is left
  /// and the map has the whole screen.
  Widget _body(ShipmentModel s) => LayoutBuilder(
    builder: (context, box) {
      final height = box.maxHeight;
      final chipsTop = MediaQuery.paddingOf(context).top + 7;
      // Below its top, the resting panel shows the start of the details.
      _resting = ((_headHeight + 172) / height).clamp(.2, .7);
      _lowest = math.min(_headHeight / height, _resting);
      _highest = math.max(.81, _resting + .1);
      _measureHead();
      return Stack(
        children: [
          Positioned.fill(
            // The map's logo and buttons move with the panel.
            child: ListenableBuilder(
              listenable: _panel,
              builder: (context, _) => TruckMap(
                key: ValueKey(s.id),
                shipment: s,
                truck: _truck,
                onDriving: (minutes) {
                  if (_selected?.id == s.id) {
                    setState(() => _minutes = minutes);
                  }
                },
                covered: EdgeInsets.only(
                  top: chipsTop + 48,
                  bottom: height * math.min(_panelSize, _resting) + 6,
                ),
              ),
            ),
          ),
          Positioned(top: chipsTop, left: 0, right: 0, child: _picker(s)),
          DraggableScrollableSheet(
            controller: _panel,
            initialChildSize: _resting,
            minChildSize: _lowest,
            maxChildSize: _highest,
            snap: true,
            snapSizes: [_resting],
            builder: (context, scroll) {
              _list = scroll;
              return DecoratedBox(
                decoration: const BoxDecoration(
                  borderRadius: F1Radius.sheet,
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x290F172A),
                      blurRadius: 24,
                      offset: Offset(0, -6),
                    ),
                  ],
                ),
                child: Material(
                  color: F1Colors.background,
                  borderRadius: F1Radius.sheet,
                  clipBehavior: Clip.antiAlias,
                  child: CustomScrollView(
                    controller: scroll,
                    slivers: [
                      PinnedHeaderSliver(child: _head(s)),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                        sliver: SliverList.list(children: _details(s)),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      );
    },
  );

  double get _panelSize => _panel.isAttached ? _panel.size : _resting;

  /// The panel's top is taller with large letters or long city names, and it
  /// must stay whole when the panel is down.
  void _measureHead() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final height = _headKey.currentContext?.size?.height;
    if (mounted && height != null && height != _headHeight) {
      setState(() => _headHeight = height);
    }
  });

  void _slide(double size) {
    // Otherwise the next pull would scroll the list, not lift the panel.
    final list = _list;
    if (list != null && list.hasClients && list.offset > 0) list.jumpTo(0);
    final time = F1Motion.of(context, const Duration(milliseconds: 350));
    if (time == Duration.zero) return _panel.jumpTo(size);
    _panel.animateTo(size, duration: time, curve: Curves.easeInOutCubic);
  }

  /// Always in view: the handle that slides the panel, and what is happening.
  Widget _head(ShipmentModel s) {
    return ListenableBuilder(
      key: _headKey,
      listenable: _panel,
      builder: (context, words) {
        final down = _panelSize < (_lowest + _resting) / 2;
        void slide() => _slide(down ? _resting : _lowest);
        return Material(
          color: F1Colors.background,
          child: InkWell(
            onTap: down ? slide : null,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Tooltip(
                  message: down ? 'Show the details' : 'Show the full map',
                  child: Semantics(
                    button: true,
                    child: InkWell(
                      onTap: slide,
                      child: const SizedBox(
                        height: 28,
                        width: double.infinity,
                        child: _Handle(),
                      ),
                    ),
                  ),
                ),
                words!,
              ],
            ),
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      shipmentPlace(s),
                      style: F1Text.heading.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(_progress(s), style: F1Text.sub),
                ],
              ),
            ),
            F1AtMost(share: .4, child: F1Badge(F1Status.of(s.status))),
          ],
        ),
      ),
    );
  }

  static final _chipWords = F1Text.sub.copyWith(fontWeight: FontWeight.w600);

  /// White, so the buttons stand out from the map behind them.
  Widget _chip(
    String label, {
    required bool on,
    required VoidCallback? onTap,
  }) => ChoiceChip(
    label: Text(label),
    labelStyle: _chipWords.copyWith(
      color: on ? F1Colors.onNavy : F1Colors.navy,
    ),
    selected: on,
    showCheckmark: false,
    elevation: 4,
    shadowColor: const Color(0x660F172A),
    selectedShadowColor: const Color(0x660F172A),
    color: WidgetStatePropertyAll(on ? F1Colors.navy : F1Colors.surface),
    shape: const StadiumBorder(),
    side: BorderSide.none,
    labelPadding: const EdgeInsets.symmetric(horizontal: 6),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
    onSelected: onTap == null ? null : (_) => onTap(),
  );

  Widget _findChip() => ActionChip(
    avatar: const F1Icon(F1Icons.search, size: 18, color: F1Colors.navy),
    label: const Text('Find'),
    labelStyle: _chipWords.copyWith(color: F1Colors.navy),
    color: const WidgetStatePropertyAll(F1Colors.surface),
    elevation: 4,
    shadowColor: const Color(0x660F172A),
    shape: const StadiumBorder(),
    side: BorderSide.none,
    labelPadding: const EdgeInsets.only(left: 2, right: 6),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
    onPressed: _find,
  );

  Future<void> _find() async {
    final picked = await showModalBottomSheet<ShipmentModel>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: F1Colors.background,
      barrierColor: F1Colors.scrim,
      builder: (_) => const _FindShipment(),
    );
    if (picked == null || !mounted) return;
    if (!_active.any((a) => a.id == picked.id)) {
      setState(() => _active = [picked, ..._active]);
    }
    await _track(picked);
  }

  /// Loads the next shipments by itself when the end of the row is near.
  Widget _picker(ShipmentModel s) => NotificationListener<ScrollNotification>(
    onNotification: (n) {
      if (_next != null && n.metrics.extentAfter < 200) _more();
      return false;
    },
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none, // The chips' shadows reach outside the row.
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        spacing: 8,
        children: [
          _findChip(),
          // The chosen one comes first, so it is always in view.
          for (final a in [s, ..._active.where((a) => a.id != s.id)])
            _chip(
              '${a.displayCode} · ${a.receiverCity}',
              on: a.id == s.id,
              onTap: () => _track(a),
            ),
          if (_next != null)
            _chip('More', on: false, onTap: _loadingMore ? null : _more),
        ],
      ),
    ),
  );

  // ── One shipment ─────────────────────────────────────────
  /// How far the truck still is, or why that cannot be said.
  String _progress(ShipmentModel s) {
    if (s.isDelivered) return 'This shipment was delivered';
    if (!s.isActive) return 'This shipment was cancelled';
    if (!s.isTrackable) {
      return s.status == 'pending' || s.status == 'assigned'
          ? 'The truck shows here when the driver starts'
          : 'The truck shows here when it moves again';
    }
    if (s.isAtPickup) return 'The goods are being loaded';
    final t = _truck;
    if (t == null) {
      return _gpsError == null
          ? 'Finding the truck…'
          : _noReport
          ? 'Waiting for the truck\'s first location'
          : 'Location not available right now';
    }
    if (t.isStale) return 'Last seen ${_ago(t.age)}';
    final left = t.remainingKm;
    return left == null
        ? 'Location updated ${_dayTime(t.recordedAt)}'
        : s.isComing
        ? 'About $left km to the pickup'
        : 'About $left km left';
  }

  List<Widget> _details(ShipmentModel s) {
    return [
      for (final part in [
        ?_arrival(s),
        if (s.truckNumber != null || s.driverName != null)
          _driver(s)
        else if (s.isActive)
          const _WaitingForTruck(),
        ?_location(s),
        _goods(s),
        F1Panel(
          zones: [
            Row(
              spacing: 12,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Receiver in ${s.receiverCity}', style: F1Text.sub),
                      Text(s.receiverName, style: F1Text.name),
                    ],
                  ),
                ),
                if (canCall(s.receiverPhone))
                  CallButton(s.receiverName, s.receiverPhone),
              ],
            ),
          ],
        ),
        _history(s),
      ])
        Padding(padding: const EdgeInsets.only(bottom: 12), child: part),
    ];
  }

  Widget _driver(ShipmentModel s) {
    final name = s.driverName;
    return _Card(
      children: [
        F1Avatar(name ?? '–', size: 44, navy: true),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 3,
            children: [
              Text(name ?? 'Driver not available yet', style: F1Text.rowName),
              if (s.truckNumber != null)
                F1Plate(s.truckNumber!)
              else
                Text('Number plate not available yet', style: F1Text.sub),
              if (s.transporterName case final transporter?)
                Text('With $transporter', style: F1Text.sub),
            ],
          ),
        ),
        if (canCall(s.driverPhone))
          CallButton(name ?? 'the driver', s.driverPhone!),
      ],
    );
  }

  /// Only with a fresh report and Google's time for the road the truck is on.
  Widget? _arrival(ShipmentModel s) {
    final t = _truck, minutes = _minutes;
    if (!s.isTrackable || s.isAtPickup || t == null) return null;
    if (t.isStale || minutes == null) return null;
    return ArrivalPanel(
      s.isComing ? 'Expected at the pickup' : 'Expected in ${s.receiverCity}',
      from: t.recordedAt,
      minutes: minutes,
    );
  }

  /// What the truck's GPS says, or why it says nothing.
  Widget? _location(ShipmentModel s) {
    if (!s.isTrackable) return null;
    final t = _truck;
    if (t == null && _gpsError != null) {
      return _noReport
          ? const F1Notice(
              title: 'Waiting for the truck\'s first location.',
              body: 'It appears here by itself.',
            )
          : const F1Notice(
              kind: F1NoticeKind.error,
              title: 'The truck\'s location is not available right now.',
            );
    }
    if (t == null) return const F1Skeleton(height: 64, radius: F1Radius.card);
    if (t.isStale) {
      return F1Notice(
        kind: F1NoticeKind.warn,
        title: 'Last seen ${_ago(t.age)}.',
        body:
            'The truck may have no network. The map shows where it was at '
            '${_dayTime(t.recordedAt)}.',
      );
    }
    return F1Panel(
      padding: EdgeInsets.zero,
      zones: [
        F1Specs([
          ('GPS updated', _dayTime(t.recordedAt)),
          if (t.remainingKm != null) ('Distance left', '${t.remainingKm} km'),
          ('Speed', '${t.speedKmh.round()} km/h'),
        ]),
      ],
    );
  }

  bool get _noReport => switch (_gpsError) {
    RepositoryException(:final code) => code == RepositoryException.noReport,
    _ => false,
  };

  static String _ago(Duration d) => d.inHours < 1
      ? '${d.inMinutes} min ago'
      : d.inDays < 1
      ? '${d.inHours} h ago'
      : '${d.inDays} day${d.inDays == 1 ? '' : 's'} ago';

  Widget _goods(ShipmentModel s) {
    final note = s.pickupInstructions?.trim() ?? '';
    return F1Panel(
      padding: EdgeInsets.zero,
      zones: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            spacing: 12,
            children: [
              Expanded(
                child: Text(
                  s.displayCode,
                  style: F1Text.name.copyWith(fontFeatures: F1Text.tabular),
                ),
              ),
              if (_updates.isNotEmpty)
                F1AtMost(
                  child: Text(
                    _dayTime(_updates.last.createdAt),
                    textAlign: TextAlign.end,
                    style: F1Text.sub,
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: _Path(
            from: s.pickupCity,
            to: s.receiverCity,
            pickup: note.isEmpty ? 'Pickup' : 'Pickup · $note',
          ),
        ),
        F1Specs([
          ('Goods', s.goodsDescription),
          if (s.quantity != null) ('Units', '${s.quantity}'),
          if (s.weight != null) ('Weight', formatKg(s.weight)),
        ]),
      ],
    );
  }

  Widget _history(ShipmentModel s) => F1Panel(
    zones: [
      Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text('Track history', style: F1Text.heading),
            ),
          ),
          if (_updates.isNotEmpty)
            Text(
              _updates.length == 1 ? '1 update' : '${_updates.length} updates',
              style: F1Text.sub,
            ),
        ],
      ),
      _updates.isEmpty
          ? Text('No status updates yet', style: F1Text.sub)
          : F1Timeline(shipmentEvents(s, _updates)),
    ],
  );
}

/// `22 Dec, 9:05 am`.
String _dayTime(DateTime d) => '${shipmentDay(d)}, ${shipmentTime(d)}';

/// When the truck should be there.
class ArrivalPanel extends StatelessWidget {
  const ArrivalPanel(
    this.title, {
    super.key,
    required this.from,
    required this.minutes,
  });
  final String title;

  /// The truck's last report, and the driving time after it.
  final DateTime from;
  final int minutes;

  @override
  Widget build(BuildContext context) => F1Panel(
    zones: [
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 2,
        children: [
          Text(title, style: F1Text.sub),
          Text(arrivalWords(from, minutes), style: F1Text.heading),
          Text(
            '${driveTimeOf(minutes)} of driving left, from Google Maps. '
            'Traffic and stops can make it later.',
            style: F1Text.sub,
          ),
        ],
      ),
    ],
  );
}

class _Handle extends StatelessWidget {
  const _Handle();

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 40,
      height: 5,
      decoration: const BoxDecoration(
        color: Color(0xFFCBD5E1),
        borderRadius: F1Radius.pill,
      ),
    ),
  );
}

/// The low card for the driver, or for the wait until there is one.
class _Card extends StatelessWidget {
  const _Card({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: F1Colors.surface,
      borderRadius: F1Radius.md,
      border: Border.all(color: F1Colors.line),
    ),
    child: Row(spacing: 12, children: children),
  );
}

class _WaitingForTruck extends StatelessWidget {
  const _WaitingForTruck();

  @override
  Widget build(BuildContext context) => _Card(
    children: [
      const SizedBox.square(
        dimension: 28,
        child: CircularProgressIndicator(
          strokeWidth: 3,
          color: F1Colors.amber,
          backgroundColor: F1Colors.line,
        ),
      ),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Waiting for a truck', style: F1Text.rowName),
            Text('You will see its number plate here', style: F1Text.sub),
          ],
        ),
      ),
    ],
  );
}

/// The two cities, one under the other, joined by a line.
class _Path extends StatelessWidget {
  const _Path({required this.from, required this.to, required this.pickup});
  final String from, to, pickup;

  @override
  Widget build(BuildContext context) {
    Widget stop(String city, String about) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        Expanded(child: Text(city, style: F1Text.title)),
        F1AtMost(
          share: .42,
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              about,
              textAlign: TextAlign.end,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: F1Text.sub,
            ),
          ),
        ),
      ],
    );
    return Stack(
      children: [
        const Positioned(
          left: 0,
          top: 9,
          bottom: 9,
          width: 10,
          child: F1RouteLine(),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 26),
          child: Column(
            spacing: 24,
            children: [stop(from, pickup), stop(to, 'Delivery')],
          ),
        ),
      ],
    );
  }
}

/// The shape of the page while the trucks load.
class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFFE7ECEF),
    child: Column(
      children: [
        SizedBox(height: MediaQuery.paddingOf(context).top + 13),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            spacing: 8,
            children: [
              F1Skeleton(width: 87, height: 36, radius: F1Radius.pill),
              F1Skeleton(width: 128, height: 36, radius: F1Radius.pill),
            ],
          ),
        ),
        const Spacer(),
        Container(
          decoration: const BoxDecoration(
            color: F1Colors.background,
            borderRadius: F1Radius.sheet,
          ),
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(height: 28, child: _Handle()),
              F1Skeleton(width: 190, height: 25),
              SizedBox(height: 8),
              F1Skeleton(width: 150, height: 14),
              SizedBox(height: 12),
              F1Skeleton(height: 151, radius: F1Radius.card),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Every active shipment, with search, to choose one for the map.
class _FindShipment extends StatefulWidget {
  const _FindShipment();
  @override
  State<_FindShipment> createState() => _FindShipmentState();
}

class _FindShipmentState extends State<_FindShipment> {
  final _text = TextEditingController();
  Timer? _typing;
  String _last = '';
  late final _list = PagedController<ShipmentModel>(
    (after) => industryRepository.listShipments(
      group: ShipmentGroup.active,
      // The server searches from 3 letters.
      search: _text.text.trim().length < 3 ? '' : _text.text,
      after: after,
    ),
    size: kBookings,
  );

  @override
  void initState() {
    super.initState();
    _list.refresh();
  }

  /// Searches once the user pauses, not on every letter.
  void _search() {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 350), () {
      final text = _text.text.trim();
      if (text == _last) return;
      _last = text;
      _list.refresh(clear: true);
    });
  }

  @override
  void dispose() {
    _typing?.cancel();
    _list.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: PagedListView(
      controller: _list,
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          const _Handle(),
          Text('Find a shipment', style: F1Text.heading),
          F1Search(
            placeholder: 'Search by ID, goods, city',
            controller: _text,
            onChanged: (_) => _search(),
          ),
        ],
      ),
      emptyText: 'No active shipment matches.',
      itemBuilder: (s) => F1Panel(
        padding: EdgeInsets.zero,
        zones: [
          F1Row(
            title: s.displayCode,
            sub: '${s.route} · ${s.goodsDescription}',
            onTap: () => Navigator.pop(context, s),
          ),
        ],
      ),
    ),
  );
}
