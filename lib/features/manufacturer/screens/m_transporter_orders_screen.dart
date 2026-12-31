import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/order_transporter.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../design/design.dart';
import '../../../shared/paging/paged_list.dart';
import '../../../shared/widgets/fresh_when_seen.dart';
import 'm_shipment_parts.dart';
import 'm_transporters_screen.dart';
import '../../../core/errors/error_report.dart';

/// The company's orders with one transporter: 500 or more, so they are searched
/// and loaded in parts.
class MTransporterOrdersScreen extends StatefulWidget {
  final String transporterId, search;
  const MTransporterOrdersScreen({
    super.key,
    required this.transporterId,
    this.search = '',
  });
  @override
  State<MTransporterOrdersScreen> createState() =>
      _MTransporterOrdersScreenState();
}

class _MTransporterOrdersScreenState extends State<MTransporterOrdersScreen>
    with FreshWhenSeen {
  late final _text = TextEditingController(text: widget.search);
  final _scroll = ScrollController();
  OrderTransporter? _transporter;
  OrderState? _state;
  late String _search = widget.search;
  late final _list = PagedController<TransporterOrder>(
    (after) => industryRepository.listTransporterOrders(
      widget.transporterId,
      state: _state,
      search: _search,
      after: after,
    ),
    size: kBookings,
  );

  @override
  void initState() {
    super.initState();
    refresh();
  }

  @override
  void dispose() {
    _list.dispose();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  void refresh() {
    unawaited(_loadCounts());
    unawaited(_list.refresh());
  }

  /// The list works without the numbers on the chips.
  Future<void> _loadCounts() async {
    try {
      final all = await industryRepository.listOrderTransporters();
      if (!mounted) return;
      setState(
        () => _transporter = all
            .where((t) => t.id == widget.transporterId)
            .firstOrNull,
      );
    } catch (e, s) {
      noteError(e, stack: s, what: 'transporter_counts');
    }
  }

  void _reload() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _list.refresh(clear: true);
  }

  /// The server searches from 3 letters.
  void _onSearch(String text) {
    final search = text.length < 3 ? '' : text;
    if (search == _search) return;
    _search = search;
    _reload();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _list,
    builder: (context, _) {
      final t = _transporter;
      return Scaffold(
        backgroundColor: F1Colors.background,
        body: Column(
          children: [
            F1Header.bar(
              title:
                  t?.name ??
                  _list.items.firstOrNull?.shipment.transporterName ??
                  'Transporter',
              onBack: () => context.canPop()
                  ? context.pop()
                  : context.go('/m/transporters'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 14,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: F1Space.gutter,
                    ),
                    child: ShipmentSearch(
                      placeholder: 'Code, city, receiver or truck',
                      controller: _text,
                      onSearch: _onSearch,
                    ),
                  ),
                  F1Chips<OrderState?>(
                    selected: _state,
                    onSelected: (state) {
                      if (state == _state) return;
                      setState(() => _state = state);
                      _reload();
                    },
                    chips: [
                      (value: null, label: 'All', count: t?.total),
                      for (final s in OrderState.values)
                        if (t == null || s == _state || t.counts[s] != null)
                          (value: s, label: s.label, count: t?.counts[s]),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: PagedListView(
                controller: _list,
                scroll: _scroll,
                total: _search.isNotEmpty
                    ? null
                    : _state == null
                    ? t?.total
                    : t?.counts[_state],
                emptyText: _search.isEmpty && _state == null
                    ? 'This transporter has none of your orders now.'
                    : 'Nothing matches. Try another filter or search.',
                itemBuilder: _OrderCard.new,
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _OrderCard extends StatelessWidget {
  const _OrderCard(this.order);
  final TransporterOrder order;

  @override
  Widget build(BuildContext context) {
    final s = order.shipment;
    final call = s.isActive && canCall(s.driverPhone);
    return F1Panel(
      padding: EdgeInsets.zero,
      zones: [
        InkWell(
          onTap: () => context.push('/m/shipment/${s.id}'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(s.displayCode, style: F1Text.rowName),
                    OrderStateBadge(order.state),
                  ],
                ),
                Text(
                  '${s.receiverName}, ${s.receiverCity} · '
                  '${s.goodsDescription}',
                  style: F1Text.sub,
                ),
                Text(
                  s.truckNumber == null
                      ? 'Truck not chosen yet'
                      : [s.truckNumber, ?s.driverName].join(' · '),
                  style: F1Text.sub,
                ),
                if (call || s.isTrackable)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (call)
                          CallButton(
                            s.driverName ?? 'the driver',
                            s.driverPhone!,
                          ),
                        if (s.isTrackable)
                          F1Button(
                            'Track',
                            kind: F1ButtonKind.navy,
                            small: true,
                            expand: false,
                            onPressed: () =>
                                context.go('/m/tracking?id=${s.id}'),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
