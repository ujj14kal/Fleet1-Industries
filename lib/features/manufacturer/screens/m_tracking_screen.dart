import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/app_config.dart';
import '../../../core/models/industry_models.dart';
import '../../../core/models/shipment_model.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/services/auth_service.dart';
import '../../../design/design.dart';
import '../../../shared/paging/paged_list.dart';
import '../../../shared/widgets/fresh_when_seen.dart';
import '../../../shared/widgets/industry_widgets.dart' show formatKg;
import '../../../shared/widgets/truck_map.dart';

/// The live map: every truck on the road, or the one shipment named by `?id=`
/// in the address. Picking a truck changes the address, so the two always
/// agree.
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
  void onSeenChanged() => _watchGps();

  /// The chosen shipment, or null for all trucks.
  String? _id;
  List<ShipmentModel> _active = [];
  List<StatusUpdate> _updates = [];
  PageCursor? _next;
  Object? _error;
  bool _loading = true, _loadingMore = false, _noHistory = false;

  /// GPS of the trucks on the map, all by shipment id.
  final _trucks = <String, TruckPosition>{};
  final _gpsFailed = <String>{};
  final _gps = <String, ({String of, StreamSubscription<TruckPosition> sub})>{};

  /// Tells when the chosen shipment changes on the server.
  StreamSubscription<void>? _changes;
  String? _watched;

  final _panel = DraggableScrollableController();
  final _chips = ScrollController();
  ScrollController? _list;
  final _headKey = GlobalKey();
  double _headHeight = 84;

  ShipmentModel? get _selected =>
      _id == null ? null : _active.where((s) => s.id == _id).firstOrNull;

  Iterable<ShipmentModel> get _moving => _active.where((s) => s.isTrackable);

  @override
  void initState() {
    super.initState();
    _id = widget.shipmentId;
    _load();
  }

  @override
  void didUpdateWidget(covariant MTrackingTab old) {
    super.didUpdateWidget(old);
    if (widget.shipmentId == old.shipmentId) return;
    _id = widget.shipmentId;
    _updates = [];
    _noHistory = false;
    if (_id != null && _selected == null) {
      _loading = true;
      _load();
    } else {
      _follow();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_chips.hasClients) _chips.jumpTo(0);
      if (_panel.isAttached) _slide(_resting);
    });
  }

  @override
  void dispose() {
    for (final g in _gps.values) {
      g.sub.cancel();
    }
    _changes?.cancel();
    _panel.dispose();
    _chips.dispose();
    super.dispose();
  }

  // ── Data ─────────────────────────────────────────────────
  Future<void> _load() async {
    final wanted = _id;
    try {
      final page = await industryRepository.listShipments(
        group: ShipmentGroup.active,
      );
      // The chosen shipment may be older than the first page, or delivered.
      final extra = wanted == null || page.items.any((s) => s.id == wanted)
          ? null
          : await industryRepository.getShipment(wanted);
      if (!mounted) return;
      // Another one was chosen meanwhile, and it may need its own lookup.
      if (wanted != _id) return await _load();
      setState(() {
        // Trucks on the road first.
        _active = [
          ?extra,
          ...page.items.where((s) => s.isTrackable),
          ...page.items.where((s) => !s.isTrackable),
        ];
        // It is no longer there.
        if (_selected == null) _id = null;
        _next = page.next;
        _error = null;
        _loading = false;
      });
      _follow();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (_active.isEmpty) {
          _error = e;
        } else if (_id != null && _selected == null) {
          // The trucks already here are still useful.
          _id = null;
          showF1Toast(context, errorMessage(e));
        }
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
      _watchGps();
    } catch (e) {
      if (mounted) showF1Toast(context, errorMessage(e));
    }
    if (mounted) setState(() => _loadingMore = false);
  }

  /// Brings everything about the chosen shipment up to date.
  void _follow() {
    _watchGps();
    if (_watched != _id) {
      _watched = _id;
      _changes?.cancel();
      _changes = _id == null
          ? null
          : industryRepository
                .shipmentChanges(_id!)
                .listen((_) => industryDataChanged.value++, onError: (_) {});
    }
    if (_id != null) _loadHistory(_id!);
  }

  Future<void> _loadHistory(String id) async {
    try {
      final updates = await industryRepository.getStatusUpdates(id);
      // The user may have picked another shipment while this loaded.
      if (!mounted || _id != id) return;
      setState(() {
        _updates = updates;
        _noHistory = false;
      });
    } catch (_) {
      // The map still works without the history.
      if (mounted && _id == id) setState(() => _noHistory = _updates.isEmpty);
    }
  }

  /// Listens to the trucks on the map and to no others, and to none at all
  /// while the tab is hidden.
  void _watchGps() {
    final s = _selected;
    final wanted = {
      if (seen)
        for (final t in _id == null ? _moving : [?s])
          if (t.isTrackable) t.id: t,
    };
    // A new truck or status starts afresh.
    String of(ShipmentModel t) => '${t.status} ${t.truckNumber}';
    _gps.removeWhere((id, g) {
      final t = wanted[id];
      if (t != null && of(t) == g.of) return false;
      g.sub.cancel();
      if (t != null) _trucks.remove(id);
      return true;
    });
    for (final t in wanted.values) {
      if (_gps.containsKey(t.id)) continue;
      _gpsFailed.remove(t.id);
      _gps[t.id] = (
        of: of(t),
        sub: industryRepository
            .watchTruck(t)
            .listen(
              (p) {
                if (!mounted) return;
                setState(() {
                  _trucks[t.id] = p;
                  _gpsFailed.remove(t.id);
                });
              },
              onError: (_) {
                if (mounted) setState(() => _gpsFailed.add(t.id));
              },
            ),
      );
    }
  }

  // ── Choosing ─────────────────────────────────────────────
  void _pick(String? id) {
    if (id == _id && id == widget.shipmentId) return;
    if (id == widget.shipmentId) {
      // The address already says so, for example after a link that failed.
      setState(() => _id = id);
      _follow();
    } else {
      context.go(id == null ? '/m/tracking' : '/m/tracking?id=$id');
    }
  }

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
    _pick(picked.id);
  }

  // ── The page ─────────────────────────────────────────────
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: F1Colors.background,
    body: _loading
        ? const _Loading()
        : _error != null
        ? _plain(_failed(_error!))
        : _active.isEmpty
        ? _plain(_empty())
        : AnnotatedRegion(
            // The map is pale, so the clock over it is dark.
            value: SystemUiOverlayStyle.dark,
            child: _body(_selected),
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
  Widget _body(ShipmentModel? s) => LayoutBuilder(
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
                key: ValueKey(s?.id),
                shipment: s,
                trucks: {
                  for (final t in s == null ? _moving : [s])
                    if (t.isTrackable) t.id: ?_trucks[t.id],
                },
                onPick: _pick,
                arrival: s != null && s.isTrackable ? arrivalTime() : null,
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
                        sliver: SliverList.list(
                          children: s == null ? _fleet() : _details(s),
                        ),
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
  Widget _head(ShipmentModel? s) {
    final (title, sub) = s == null ? _fleetTitle() : (_place(s), _progress(s));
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
                      title,
                      style: F1Text.heading.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(sub, style: F1Text.sub),
                ],
              ),
            ),
            if (s == null)
              ActionChip(
                avatar: const F1Icon(
                  F1Icons.search,
                  size: 18,
                  color: F1Colors.navy,
                ),
                label: const Text('Find'),
                labelStyle: _chipWords.copyWith(color: F1Colors.navy),
                color: const WidgetStatePropertyAll(F1Colors.navyTint),
                shape: const StadiumBorder(),
                side: BorderSide.none,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                labelPadding: const EdgeInsets.only(left: 2, right: 4),
                onPressed: _find,
              )
            else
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

  /// Loads the next shipments by itself when the end of the row is near.
  Widget _picker(ShipmentModel? s) => NotificationListener<ScrollNotification>(
    onNotification: (n) {
      if (_next != null && n.metrics.extentAfter < 200) _more();
      return false;
    },
    child: SingleChildScrollView(
      controller: _chips,
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none, // The chips' shadows reach outside the row.
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        spacing: 8,
        children: [
          _chip('All trucks', on: s == null, onTap: () => _pick(null)),
          // The chosen one comes first, so it is always in view.
          for (final a in [
            ?s,
            ..._active.where((a) => a.isActive && a.id != s?.id),
          ])
            _chip(
              '${a.displayCode} · ${a.receiverCity}',
              on: a.id == s?.id,
              onTap: () => _pick(a.id),
            ),
          if (_next != null)
            _chip('More', on: false, onTap: _loadingMore ? null : _more),
        ],
      ),
    ),
  );

  // ── All trucks ───────────────────────────────────────────
  (String, String) _fleetTitle() {
    // Two shipments may ride on one truck.
    final trucks = _moving.map((s) => s.truckNumber).toSet().length;
    final waiting = _active
        .where((s) => s.isActive && s.truckNumber == null)
        .length;
    // Not every page has been read yet, so a count would be too low.
    final all = _next == null;
    return (
      switch (trucks) {
        0 when all => 'No trucks on the road',
        1 when all => '1 truck on the road',
        _ when all => '$trucks trucks on the road',
        _ => 'Trucks on the road',
      },
      all && waiting > 0
          ? waiting == 1
                ? '1 shipment is waiting for a truck'
                : '$waiting shipments are waiting for a truck'
          : trucks > 0
          ? 'Tap a truck to follow it'
          : 'Pick a shipment above to see where it is',
    );
  }

  List<Widget> _fleet() => [
    if (_moving.isNotEmpty)
      F1Panel(
        padding: EdgeInsets.zero,
        zones: [
          for (final s in _moving)
            InkWell(
              onTap: () => _pick(s.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 11,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 12,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          F1Route(s.pickupCity, s.receiverCity),
                          Text(_progress(s, short: true), style: F1Text.sub),
                        ],
                      ),
                    ),
                    F1AtMost(share: .45, child: F1Plate(s.truckNumber!)),
                  ],
                ),
              ),
            ),
        ],
      ),
    if (_next != null)
      Center(child: F1Link('Show more', onTap: _loadingMore ? null : _more)),
  ];

  // ── One shipment ─────────────────────────────────────────
  static String _place(ShipmentModel s) => switch (F1Status.of(s.status)) {
    F1Status.booked || F1Status.assigned => 'Waiting in ${s.pickupCity}',
    F1Status.pickedUp => 'Picked up in ${s.pickupCity}',
    F1Status.toHub => 'On the way to a hub',
    F1Status.atHub => 'At a hub',
    F1Status.moving => 'On the way',
    F1Status.delivered => 'Reached ${s.receiverCity}',
    F1Status.cancelled => 'Cancelled',
  };

  /// When the truck arrives, or why that cannot be said.
  String _progress(ShipmentModel s, {bool short = false}) {
    if (s.isDelivered) return 'This shipment was delivered';
    if (!s.isActive) return 'This shipment was cancelled';
    if (!s.isTrackable) {
      return s.status == 'pending' || s.status == 'assigned'
          ? 'The truck shows here after pickup'
          : 'The truck shows here when it moves again';
    }
    if (_gpsFailed.contains(s.id)) return 'Location not available right now';
    final t = _trucks[s.id];
    if (t == null) return 'Finding the truck…';
    if (t.isStale) return 'Last seen ${_dayTime(t.recordedAt)}';
    final left = t.remainingKm;
    return arrivalText(short: short, km: left);
  }

  List<Widget> _details(ShipmentModel s) {
    return [
      for (final part in [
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
                _CallButton(s.receiverName, _dialable(s.receiverPhone)),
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
            ],
          ),
        ),
        _CallButton(name ?? 'the driver', _dialable(s.driverPhone)),
      ],
    );
  }

  /// What the truck's GPS says, or why it says nothing.
  Widget? _location(ShipmentModel s) {
    if (!s.isTrackable) return null;
    if (_gpsFailed.contains(s.id)) {
      return const F1Notice(
        kind: F1NoticeKind.error,
        title: 'The truck\'s location is not available right now.',
      );
    }
    final t = _trucks[s.id];
    if (t == null) return const F1Skeleton(height: 64, radius: F1Radius.card);
    if (t.isStale) {
      return F1Notice(
        kind: F1NoticeKind.warn,
        title: 'The truck\'s GPS has stopped reporting.',
        body:
            'The map shows its last known location, from '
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
          ? Text(
              _noHistory
                  ? 'The track history is not available right now'
                  : 'No status updates yet',
              style: F1Text.sub,
            )
          : F1Timeline(trackEvents(s, _updates)),
    ],
  );
}

String _time(DateTime d) =>
    DateFormat('h:mm a').format(d.toLocal()).toLowerCase();
String _day(DateTime d) => DateFormat('d MMM').format(d.toLocal());

/// `22 Dec, 9:05 am`.
String _dayTime(DateTime d) => '${_day(d)}, ${_time(d)}';

// STATIC: needs an arrival time for each shipment from the server, worked out
// from the GPS position and the road. Until then sample data shows the
// design's example and real users see that there is none.
String arrivalTime({bool sample = AppConfig.useSampleData}) =>
    sample ? '6:30 pm' : '—';

/// The line under a truck. [km] is what is known of the way that is left.
@visibleForTesting
String arrivalText({
  required bool short,
  int? km,
  bool sample = AppConfig.useSampleData,
}) => sample
    ? 'Arrives today, ${arrivalTime(sample: sample)}'
    : short
    ? ['Arrives —', if (km != null) '$km km left'].join(' · ')
    : 'Arrival time not available yet';

/// The number to dial, or null when there is none.
String? _dialable(String? phone) {
  final digits = phone?.replaceAll(RegExp(r'[^0-9+]'), '') ?? '';
  return digits.length < 3 ? null : digits;
}

/// What has happened to [s], oldest first, and the next step where the status
/// leaves no doubt about it. A load may skip the hub, so after the pickup
/// nothing is promised.
@visibleForTesting
List<F1Event> trackEvents(ShipmentModel s, List<StatusUpdate> updates) {
  final next = switch (s.status) {
    'pending' || 'assigned' => ('Picked up', s.pickupCity),
    'in_transit_to_transporter' => ('Arrived at hub', null),
    'at_hub' || 'arrived_at_hub' => ('In transit', null),
    'handed_to_transporter' ||
    'in_transit' ||
    'in_transit_to_receiver' => ('Delivered', s.receiverCity),
    _ => null,
  };
  return [
    for (final (i, u) in updates.indexed)
      (
        time: _time(u.createdAt),
        date: _day(u.createdAt),
        title: switch (u.status) {
          'pending' => 'Booked',
          'assigned' => 'Truck assigned',
          'picked_up' || 'picked_up_by_ops' => 'Picked up',
          'in_transit_to_transporter' => 'On the way to a hub',
          'at_hub' || 'arrived_at_hub' => 'Arrived at hub',
          'in_transit' || 'in_transit_to_receiver' => 'In transit',
          'delivered' => 'Delivered',
          'cancelled' => 'Cancelled',
          final other => toBeginningOfSentenceCase(other.replaceAll('_', ' ')),
        },
        body: switch ([?u.city, ?u.note].join(' · ')) {
          '' => null,
          final text => text,
        },
        when: i == updates.length - 1 && s.isActive ? F1When.now : F1When.done,
      ),
    if (next case (final title, final city))
      (time: '', date: 'Next', title: title, body: city, when: F1When.next),
  ];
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

/// Opens the phone's dialler, or says the number when there is no phone app.
class _CallButton extends StatelessWidget {
  const _CallButton(this.who, this.phone);
  final String who;
  final String? phone;

  Future<void> _call(BuildContext context) async {
    // STATIC: needs the phone number saved with the shipment. It is missing
    // when the server has none, and then nothing is dialled.
    if (phone == null) return showF1Toast(context, 'Coming soon');
    var opened = false;
    try {
      opened = await launchUrl(
        Uri(scheme: 'tel', path: phone),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      // Falls through to the message below.
    }
    if (!opened && context.mounted) {
      showF1Toast(context, 'No phone app was found. Call $phone.');
    }
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Call $who',
    excludeSemantics: true,
    onTap: () => _call(context),
    child: F1Button(
      'Call',
      kind: F1ButtonKind.ghost,
      small: true,
      expand: false,
      onPressed: () => _call(context),
    ),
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
