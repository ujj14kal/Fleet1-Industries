import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/shipment_model.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/services/auth_service.dart';
import '../../../design/design.dart';
import '../../../shared/paging/paged_list.dart';
import '../../../shared/widgets/fresh_when_seen.dart';
import 'm_shipment_parts.dart';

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

  /// Filters of the design that cannot filter yet. Their numbers come after
  /// the ones other screens link to.
  // STATIC: needs these groups in `list_shipments`, and a total for each.
  static const _soon = {4: 'Booked', 5: 'Picked up', 6: 'At hub', 7: 'Moving'};

  final _chips = GlobalKey();
  final _searchCtrl = TextEditingController();
  final _scroll = ScrollController();
  String _search = '';
  late int _tab = _valid(widget.initialTab);
  DashboardSummary? _totals;
  int _totalsRun = 0;
  late final _list = PagedController<ShipmentModel>(
    (after) => industryRepository.listShipments(
      group: _groups[_tab],
      search: _search,
      after: after,
    ),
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
    } catch (_) {}
  }

  /// Keeps the address in step, so a link to a tab always opens that tab.
  void _pick(int tab) {
    if (_soon[tab] case final name?) {
      return showF1Toast(context, 'The $name filter is coming soon');
    }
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

  void _showAll() {
    _searchCtrl.clear();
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
                    for (final MapEntry(:key, :value) in _soon.entries)
                      (value: key, label: value, count: null),
                    (value: 2, label: 'Delivered', count: totals?.delivered),
                    // STATIC: needs a total of cancelled shipments.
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
    final items = _list.items;
    // Below the rows, while there is more to come or something went wrong.
    final end = items.isEmpty || _list.error != null || _list.hasMore;
    final top =
        showDesignExamples && items.isNotEmpty && _tab == 0 && _search.isEmpty
        ? 1
        : 0;
    return ListView.builder(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.all(F1Space.gutter),
      itemCount: top + items.length + (end ? 1 : 0),
      itemBuilder: (context, at) {
        if (at < top) return const _DraftCard();
        final i = at - top;
        // Five rows before the end, so scrolling does not have to wait.
        if (i >= items.length - 5) _more();
        if (i == items.length) return items.isEmpty ? _noRows() : _end();
        final s = items[i];
        return PanelSlice(
          first: i == 0,
          last: !end && i == items.length - 1,
          child: F1ShipmentRow(
            from: s.pickupCity,
            to: s.receiverCity,
            sub:
                '${s.displayCode} · ${s.goodsDescription} · '
                '${shipmentWhen(s.createdAt)}',
            status: F1Status.of(s.status),
            onTap: () => context.push('/m/shipment/${s.id}'),
          ),
        );
      },
    );
  }

  void _more() {
    // After an error, wait for the person to press Try again.
    if (!_list.hasMore || _list.loading || _list.error != null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _list.loadMore());
  }

  /// In place of the first row.
  Widget _noRows() {
    if (_list.error case final error?) {
      return ShipmentLoadFailed(error: error, onRetry: _refresh);
    }
    if (!_list.loaded) {
      return F1Panel(
        padding: EdgeInsets.zero,
        zones: [for (var i = 0; i < 6; i++) const _RowSkeleton()],
      );
    }
    if (_tab == 0 && _search.isEmpty) {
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

  /// Closes the panel under the last row.
  Widget _end() => PanelSlice(
    first: false,
    last: true,
    child: _list.error == null
        ? const _RowSkeleton()
        : Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
            child: Row(
              spacing: 12,
              children: [
                Expanded(
                  child: Text(errorMessage(_list.error!), style: F1Text.sub),
                ),
                F1Link(
                  'Try again',
                  onTap: _list.hasMore ? _list.loadMore : _refresh,
                ),
              ],
            ),
          ),
  );
}

/// A shipment that was started and not booked. A real company has no drafts
/// yet, so this shows only among the sample data.
// STATIC: needs a place to save a half-filled booking.
class _DraftCard extends StatelessWidget {
  const _DraftCard();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: F1Space.s12),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: F1Colors.surface,
        borderRadius: F1Radius.md,
        border: Border.all(color: F1Colors.amber, width: 1.5),
      ),
      child: Row(
        spacing: 12,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: const BoxDecoration(
                    color: F1Colors.amber,
                    borderRadius: F1Radius.pill,
                  ),
                  child: Text(
                    'Draft',
                    style: F1Text.fine.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                const F1Route('Bengaluru', 'Mumbai'),
                Text('Electronics · Step 2 of 4', style: F1Text.sub),
              ],
            ),
          ),
          F1AtMost(
            share: .4,
            child: F1Button(
              'Resume',
              small: true,
              expand: false,
              onPressed: () => showF1Toast(context, 'Drafts are coming soon'),
            ),
          ),
        ],
      ),
    ),
  );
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
