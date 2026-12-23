import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/models/industry_models.dart';
import '../../../core/models/shipment_model.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../shared/paging/paged_list.dart';
import '../../../shared/widgets/async_load.dart';
import '../../../shared/widgets/fleet1_app_bar.dart';
import '../../../shared/widgets/industry_widgets.dart';
import '../../../shared/widgets/list_tools.dart';
import '../../../shared/widgets/shipment_timeline.dart';
import '../../../shared/widgets/stat_card.dart';
import '../../../shared/widgets/truck_map.dart';
import '../../../shared/widgets/fresh_when_seen.dart';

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
    final s = _selected;
    seen && s != null ? _watchGps(s) : _gps?.cancel();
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
  double _headHeight = 74;
  bool _loading = true, _gpsFailed = false, _loadingMore = false;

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
          next.truckNumber != _selected?.truckNumber) {
        await _track(next);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (_active.isEmpty) _error = e;
        _loading = false;
      });
    }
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
      if (mounted) showMessage(context, errorMessage(e));
    }
    if (mounted) setState(() => _loadingMore = false);
  }

  Future<void> _track(ShipmentModel s) async {
    _gps?.cancel();
    if (_watched != s.id) {
      _watched = s.id;
      _changes?.cancel();
      _changes = industryRepository
          .shipmentChanges(s.id)
          .listen((_) => industryDataChanged.value++, onError: (_) {});
    }
    setState(() {
      _selected = s;
      _updates = [];
      _truck = null;
      _gpsFailed = false;
    });
    _watchGps(s);
    try {
      final updates = await industryRepository.getStatusUpdates(s.id);
      // The user may have picked another shipment while this loaded.
      if (mounted && _selected?.id == s.id) setState(() => _updates = updates);
    } catch (_) {
      // The map still works without the history.
    }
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
                _gpsFailed = false;
              });
            }
          },
          onError: (_) {
            if (mounted) setState(() => _gpsFailed = true);
          },
        );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: const Fleet1AppBar(title: 'Track Shipments'),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : _error != null
        ? LoadError(error: _error!, onRetry: _load)
        : _selected == null
        ? const Center(child: Text('No active shipments to track'))
        : _body(_selected!),
  );

  /// The map fills the screen and the trip's details sit on a panel over it.
  /// The panel can be pulled up to read, or slid down until only its top is
  /// left and the map has the whole screen.
  Widget _body(ShipmentModel s) => LayoutBuilder(
    builder: (context, box) {
      final height = box.maxHeight;
      final lowest = math.min(_headHeight / height, _resting);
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
                covered: EdgeInsets.only(
                  top: 64,
                  bottom: height * math.min(_panelSize, _resting) + 6,
                ),
              ),
            ),
          ),
          Positioned(top: 8, left: 0, right: 0, child: _picker(s)),
          DraggableScrollableSheet(
            controller: _panel,
            initialChildSize: _resting,
            minChildSize: lowest,
            maxChildSize: 0.92,
            snap: true,
            snapSizes: const [_resting],
            builder: (context, scroll) => DecoratedBox(
              decoration: const BoxDecoration(
                borderRadius: _panelCorners,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.shadowMedium,
                    blurRadius: 16,
                    offset: Offset(0, -4),
                  ),
                ],
              ),
              child: Material(
                color: AppColors.white,
                borderRadius: _panelCorners,
                clipBehavior: Clip.antiAlias,
                child: CustomScrollView(
                  controller: scroll,
                  slivers: [
                    PinnedHeaderSliver(child: _head(s, lowest, scroll)),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
                      sliver: SliverList.list(children: _details(s)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    },
  );

  static const _resting = 0.42;
  static const _panelCorners = BorderRadius.vertical(top: Radius.circular(24));

  double get _panelSize => _panel.isAttached ? _panel.size : _resting;

  /// The panel's top is taller with large letters or long city names, and it
  /// must stay whole when the panel is down.
  void _measureHead() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final height = _headKey.currentContext?.size?.height;
    if (mounted && height != null && height != _headHeight) {
      setState(() => _headHeight = height);
    }
  });

  void _slide(double size, ScrollController scroll) {
    // Otherwise the next pull would scroll the list, not lift the panel.
    if (scroll.hasClients && scroll.offset > 0) scroll.jumpTo(0);
    _panel.animateTo(
      size,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOutCubic,
    );
  }

  /// Always in view: the route, and the button that slides the panel.
  Widget _head(ShipmentModel s, double lowest, ScrollController scroll) =>
      ListenableBuilder(
        key: _headKey,
        listenable: _panel,
        builder: (context, _) {
          final down = _panelSize < (lowest + _resting) / 2;
          void slide() => _slide(down ? _resting : lowest, scroll);
          return Material(
            color: AppColors.white,
            child: InkWell(
              onTap: down ? slide : null,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 8, 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.borderMedium,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            s.route,
                            style: GoogleFonts.inter(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusBadge(status: s.status),
                        IconButton(
                          tooltip: down
                              ? 'Show the details'
                              : 'Show the full map',
                          onPressed: slide,
                          color: AppColors.primaryNavy,
                          icon: AnimatedRotation(
                            turns: down ? 0.5 : 0,
                            duration: const Duration(milliseconds: 200),
                            child: const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 30,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );

  /// White, so the buttons stand out from the map behind them.
  static final _onMap = WidgetStateColor.resolveWith(
    (states) => states.contains(WidgetState.selected)
        ? AppColors.primaryNavy
        : AppColors.white,
  );

  Future<void> _find() async {
    final picked = await showModalBottomSheet<ShipmentModel>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.background,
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
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ActionChip(
              avatar: const Icon(Icons.search_rounded, size: 18),
              label: const Text('Find'),
              elevation: 2,
              color: _onMap,
              onPressed: _find,
            ),
          ),
          for (final a in _active)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(a.displayCode),
                selected: a.id == s.id,
                showCheckmark: false,
                elevation: 2,
                color: _onMap,
                onSelected: (_) => _track(a),
              ),
            ),
          if (_next != null)
            ActionChip(
              label: const Text('More'),
              elevation: 2,
              color: _onMap,
              onPressed: _loadingMore ? null : _more,
            ),
        ],
      ),
    ),
  );

  List<Widget> _details(ShipmentModel s) => [
    ..._location(s),
    const SizedBox(height: 24),
    const SectionLabel('Status history'),
    AppCard(child: ShipmentTimeline(updates: _updates)),
  ];

  List<Widget> _location(ShipmentModel s) {
    if (!s.isTrackable) {
      return const [
        Notice('The truck appears here once it is carrying this shipment.'),
      ];
    }
    if (_gpsFailed) {
      return const [
        Notice(
          'The truck\'s location is not available right now.',
          kind: NoticeKind.error,
        ),
      ];
    }
    final t = _truck;
    if (t == null) {
      return const [
        SizedBox(height: 96, child: Center(child: CircularProgressIndicator())),
      ];
    }
    final left = t.remainingKm;
    return [
      if (t.isStale) ...[
        const Notice(
          'The truck\'s GPS has stopped reporting. The map shows its last '
          'known location.',
          kind: NoticeKind.warning,
        ),
        const SizedBox(height: 12),
      ],
      InfoRow('Truck', t.truckNumber),
      if (left != null) InfoRow('Distance left', 'About $left km'),
      if (!t.isStale) InfoRow('Speed', '${t.speedKmh.round()} km/h'),
      InfoRow('GPS updated', formatDateTime(t.recordedAt)),
    ];
  }
}

/// Every active shipment, with search, to choose one for the map.
class _FindShipment extends StatefulWidget {
  const _FindShipment();
  @override
  State<_FindShipment> createState() => _FindShipmentState();
}

class _FindShipmentState extends State<_FindShipment> {
  final _text = TextEditingController();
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

  @override
  void dispose() {
    _list.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: PagedListView(
      controller: _list,
      header: SearchBox(
        hint: 'Search by ID, goods, city',
        controller: _text,
        onSearch: (_) => _list.refresh(clear: true),
      ),
      emptyText: 'No active shipment matches.',
      itemBuilder: (s) => ActionTile(
        icon: Icons.local_shipping_outlined,
        title: s.displayCode,
        subtitle: '${s.route} · ${s.goodsDescription}',
        onTap: () => Navigator.pop(context, s),
      ),
    ),
  );
}
