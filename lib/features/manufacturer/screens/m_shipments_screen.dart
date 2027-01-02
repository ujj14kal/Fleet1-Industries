import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/shipment_model.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/repositories/shipment_period.dart';
import '../../../core/services/auth_service.dart';
import '../../../design/design.dart';
import '../../../shared/paging/paged_list.dart';
import '../../../shared/widgets/fresh_when_seen.dart';
import '../../../shared/widgets/pick_one.dart';
import 'm_order_history.dart';
import 'm_shipment_parts.dart';
import '../../../core/errors/error_report.dart';

class MShipmentsTab extends StatefulWidget {
  final int initialTab;
  const MShipmentsTab({super.key, this.initialTab = 0});

  @override
  State<MShipmentsTab> createState() => _MShipmentsTabState();
}

class _MShipmentsTabState extends State<MShipmentsTab> with FreshWhenSeen {
  @override
  void refresh() => _refresh();

  /// The place in this list is the `?tab=` number that other screens use.
  static const _groups = [
    ShipmentGroup.all,
    ShipmentGroup.active,
    ShipmentGroup.delivered,
    ShipmentGroup.cancelled,
  ];

  final _chips = GlobalKey();
  final _searchCtrl = TextEditingController();
  final _scroll = ScrollController();
  String _search = '';
  ShipmentPeriod _period = ShipmentPeriod.any;
  late int _tab = _valid(widget.initialTab);
  DashboardSummary? _totals;
  int _totalsRun = 0;
  late final _list = PagedController<ShipmentModel>(
    (after) => shipmentsIn(
      _period,
      group: _groups[_tab],
      search: _search,
      after: after,
    ),
    size: kBookings,
  );

  static int _valid(int tab) => tab >= 0 && tab < _groups.length ? tab : 0;

  @override
  void initState() {
    super.initState();
    _refresh();
    _bringChipIntoView();
  }

  @override
  void didUpdateWidget(covariant MShipmentsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab) _show(widget.initialTab);
  }

  @override
  void dispose() {
    _list.dispose();
    _searchCtrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    unawaited(_loadTotals());
    await _list.refresh();
  }

  /// The numbers on the chips. The list works without them, so a failure only
  /// leaves the last known numbers, or none.
  Future<void> _loadTotals() async {
    final run = ++_totalsRun;
    try {
      final totals = await industryRepository.dashboardSummary();
      if (!mounted || run != _totalsRun) return;
      // The first numbers make the chips wider.
      if (_totals == null) _bringChipIntoView();
      setState(() => _totals = totals);
    } catch (e, s) {
      noteError(e, stack: s, what: 'shipment_totals');
    }
  }

  /// Keeps the address in step, so a link to a tab always opens that tab.
  void _pick(int tab) {
    if (tab == _tab) return;
    setState(() => _show(tab));
    context.go('/m/shipments?tab=$tab');
  }

  void _show(int tab) {
    if (_valid(tab) == _tab) return;
    _tab = _valid(tab);
    _reload();
    _bringChipIntoView();
  }

  /// A link may choose a chip that is off the edge of the row.
  void _bringChipIntoView() =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        void visit(Element e) {
          final w = e.widget;
          if (w is! F1ChoicePill) return e.visitChildren(visit);
          if (w.selected) {
            Scrollable.ensureVisible(
              e,
              alignment: .5,
              duration: F1Motion.of(e, F1Motion.quick),
            );
          }
        }

        if (mounted) _chips.currentContext?.visitChildElements(visit);
      });

  void _reload() {
    // May run while the tab is being changed from a rebuild.
    scheduleMicrotask(() {
      if (!mounted) return;
      if (_scroll.hasClients) _scroll.jumpTo(0);
      _list.refresh(clear: true);
    });
  }

  /// The server searches from 3 letters.
  void _onSearch(String text) {
    final search = text.length < 3 ? '' : text;
    if (search == _search) return;
    _search = search;
    _reload();
  }

  Future<void> _pickPeriod() async {
    final period = await pickOne(
      context,
      title: 'When it was booked',
      items: ShipmentPeriod.values,
      name: (p) => p.label,
      searchHint: 'Search',
      selected: _period,
    );
    if (period == null || period == _period || !mounted) return;
    setState(() => _period = period);
    _reload();
  }

  void _showAll() {
    _searchCtrl.clear();
    if (_period != ShipmentPeriod.any) {
      setState(() => _period = ShipmentPeriod.any);
      _reload();
    }
    _pick(0);
  }

  @override
  Widget build(BuildContext context) {
    final totals = _totals;
    return Scaffold(
      backgroundColor: F1Colors.background,
      body: Column(
        children: [
          F1Header.bar(
            title: 'Shipments',
            action: F1IconButton(
              F1Icons.fullTruck,
              label: 'Orders by transporter',
              onTap: () => context.push('/m/transporters'),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: F1Space.gutter,
                  ),
                  child: ShipmentSearch(
                    placeholder: 'Code, city or goods',
                    controller: _searchCtrl,
                    onSearch: _onSearch,
                  ),
                ),
                F1Chips<int>(
                  key: _chips,
                  selected: _tab,
                  onSelected: _pick,
                  chips: [
                    (value: 0, label: 'All', count: totals?.total),
                    (value: 1, label: 'Active', count: totals?.active),
                    (value: 2, label: 'Delivered', count: totals?.delivered),
                    (value: 3, label: 'Cancelled', count: null),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: F1Colors.navy,
              onRefresh: _refresh,
              child: ListenableBuilder(
                listenable: _list,
                builder: (_, _) => _rows(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _rows() {
    final items = _list.rows;
    // Below the rows, while there are others or something went wrong.
    final end = _list.error != null || _list.needsPages;
    final t = _totals;
    final total = _search.isNotEmpty || _period != ShipmentPeriod.any
        ? null
        : [t?.total, t?.active, t?.delivered, null][_tab];
    return ListView(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.all(F1Space.gutter),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: F1ChoicePill(
            label: 'Booked: ${_period.label}',
            selected: _period != ShipmentPeriod.any,
            onNavy: false,
            onTap: _pickPeriod,
          ),
        ),
        const SizedBox(height: 12),
        if (items.isEmpty) _noRows(),
        for (final (i, s) in items.indexed)
          PanelSlice(
            first: i == 0,
            last: !end && i == items.length - 1,
            child: OrderRow(s),
          ),
        if (items.isNotEmpty && end)
          PanelSlice(
            first: false,
            last: true,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
              child: PagedEnd(_list, total: total),
            ),
          ),
      ],
    );
  }

  /// In place of the first row.
  Widget _noRows() {
    if (_list.error case final error?) {
      return ShipmentLoadFailed(error: error, onRetry: _refresh);
    }
    if (!_list.loaded) {
      return F1Panel(
        padding: EdgeInsets.zero,
        zones: [for (var i = 0; i < kBookings; i++) const _RowSkeleton()],
      );
    }
    if (_tab == 0 && _search.isEmpty && _period == ShipmentPeriod.any) {
      final canBook = AuthService.profile.value?.canBook ?? true;
      return F1Empty(
        icon: F1Icons.shipments,
        title: 'No shipments yet',
        body: 'Every shipment you book shows here',
        action: canBook ? 'Create a shipment' : null,
        onAction: () => context.go('/m/create'),
      );
    }
    return F1Empty(
      icon: F1Icons.shipments,
      title: 'Nothing matches',
      body: 'Try another filter or search',
      action: 'Show all',
      onAction: _showAll,
    );
  }
}

/// The shape of an [F1ShipmentRow].
class _RowSkeleton extends StatelessWidget {
  const _RowSkeleton();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              F1Skeleton(width: 140, height: 16),
              F1Skeleton(width: 170, height: 14),
            ],
          ),
        ),
        SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: 8,
          children: [
            F1Skeleton(width: 80, height: 24),
            F1Skeleton(width: 64, height: 4),
          ],
        ),
      ],
    ),
  );
}
