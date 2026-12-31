import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/app_config.dart';
import '../../../core/models/order_transporter.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../design/design.dart';
import '../../../shared/paging/pages.dart';
import '../../../shared/widgets/fleet_map.dart';
import '../../../shared/widgets/fresh_when_seen.dart';
import '../../../shared/widgets/list_tools.dart' show matchesSearch;
import '../account/account_parts.dart' show AccountSearch;
import 'm_shipment_parts.dart';
import '../../../core/errors/error_report.dart';

/// `1 order`, `302 orders`
String ordersText(int n) => '$n ${n == 1 ? 'order' : 'orders'}';

/// Who carries the company's orders: every truck on one map, then each
/// transporter with its numbers.
class MTransportersScreen extends StatefulWidget {
  const MTransportersScreen({super.key});
  @override
  State<MTransportersScreen> createState() => _MTransportersScreenState();
}

class _MTransportersScreenState extends State<MTransportersScreen>
    with FreshWhenSeen {
  List<OrderTransporter>? _list;
  Object? _error;
  List<OrderTruck> _trucks = const [];
  bool _gpsFailed = false;
  String? _chosen;
  final _truckText = TextEditingController(), _text = TextEditingController();
  StreamSubscription<List<OrderTruck>>? _gps;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  @override
  void dispose() {
    _gps?.cancel();
    _truckText.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  void onSeenChanged() {
    _gps?.cancel();
    if (!seen) return;
    _gps = industryRepository.watchOrderTrucks().listen(
      (trucks) {
        if (!mounted) return;
        setState(() {
          _trucks = trucks;
          _gpsFailed = false;
        });
      },
      // The trucks already on the map stay when one question fails.
      onError: (Object e) {
        noteError(e, what: 'list_order_trucks');
        if (mounted) setState(() => _gpsFailed = true);
      },
    );
  }

  @override
  Future<void> refresh() async {
    try {
      final list = await industryRepository.listOrderTransporters();
      if (!mounted) return;
      setState(() {
        _list = list;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _choose(String id) =>
      setState(() => _chosen = id == _chosen ? null : id);

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: F1Colors.background,
    body: Column(
      children: [
        F1Header.bar(
          title: 'Orders by transporter',
          onBack: () =>
              context.canPop() ? context.pop() : context.go('/m/shipments'),
        ),
        Expanded(
          child: RefreshIndicator(
            color: F1Colors.navy,
            onRefresh: refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(F1Space.gutter),
              children: _body(),
            ),
          ),
        ),
      ],
    ),
  );

  List<Widget> _body() {
    final list = _list;
    if (list == null) {
      return [
        if (_error case final error?)
          ShipmentLoadFailed(error: error, onRetry: refresh)
        else ...const [
          F1Skeleton(height: 280, radius: F1Radius.card),
          SizedBox(height: 16),
          F1Skeleton(height: 120, radius: F1Radius.card),
        ],
      ];
    }
    if (list.isEmpty) {
      return const [
        F1Empty(
          icon: F1Icons.fullTruck,
          title: 'No transporter has your orders now',
          body:
              'Each transporter shows here as soon as FLEET1 has given it one '
              'of your orders.',
        ),
      ];
    }
    final chosen = _trucks.where((t) => t.id == _chosen).firstOrNull;
    return [
      if (_trucks.isNotEmpty) ...[
        if (AppConfig.hasGoogleMap) ...[
          SizedBox(
            height: 320,
            child: ClipRRect(
              borderRadius: F1Radius.card,
              child: FleetMap(
                trucks: _trucks,
                chosen: _chosen,
                onChoose: _choose,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'The number is how many of your orders a truck has.',
            style: F1Text.sub,
          ),
          const SizedBox(height: 12),
        ],
        if (_gpsFailed) ...[
          const F1Notice(
            kind: F1NoticeKind.warn,
            title: 'The newest locations are not available right now.',
          ),
          const SizedBox(height: 12),
        ],
        if (chosen != null) ...[
          _TruckPanel(chosen),
          const SizedBox(height: 12),
        ],
        ..._truckList(),
        const SizedBox(height: 24),
      ],
      Text('Transporters', style: F1Text.heading),
      const SizedBox(height: 12),
      if (list.length > kRows) ..._find(_text, 'Name of the transporter'),
      Pages(
        items: [
          for (final t in list)
            if (matchesSearch(_text.text, [t.name])) t,
        ],
        of: _text.text,
        builder: (rows) => rows.isEmpty
            ? _nothing
            : F1Panel(
                padding: EdgeInsets.zero,
                zones: [for (final t in rows) _TransporterRow(t)],
              ),
      ),
    ];
  }

  List<Widget> _find(TextEditingController text, String placeholder) => [
    AccountSearch(
      placeholder: placeholder,
      controller: text,
      onSearch: () => setState(() {}),
    ),
    const SizedBox(height: 12),
  ];

  static const _nothing = F1Empty(
    icon: F1Icons.search,
    title: 'Nothing matches',
    body: 'Try another word.',
  );

  /// The same trucks in words, also those that have sent no location, lie on
  /// top of each other on the map, or are in a build without a map.
  List<Widget> _truckList() => [
    if (_trucks.length > kBookings)
      ..._find(_truckText, 'Truck, driver, transporter or city'),
    Pages(
      items: [
        for (final t in _trucks)
          if (matchesSearch(_truckText.text, [
            t.number,
            t.driverName,
            t.transporterName,
            t.to,
          ]))
            t,
      ],
      size: kBookings,
      of: _truckText.text,
      builder: (rows) => rows.isEmpty
          ? _nothing
          : F1Panel(
              padding: EdgeInsets.zero,
              zones: [
                for (final t in rows)
                  Semantics(
                    selected: t.id == _chosen,
                    child: F1Row(
                      title: t.number,
                      sub: '${ordersText(t.orders)} · ${truckSeen(t)}',
                      trailing: t.id == _chosen
                          ? const F1Icon(F1Icons.check, color: F1Colors.navy)
                          : null,
                      onTap: () => _choose(t.id),
                    ),
                  ),
              ],
            ),
    ),
  ];
}

/// What a truck's GPS says, in a few words.
String truckSeen(OrderTruck t) {
  final age = t.age;
  if (age == null) return 'No location yet';
  if (t.isStale) {
    return 'Last seen ${age.inHours < 1
        ? '${age.inMinutes} min'
        : age.inDays < 1
        ? '${age.inHours} h'
        : '${age.inDays} d'} ago';
  }
  return t.isMoving ? 'Moving, ${t.speedKmh.round()} km/h' : 'Standing';
}

class _TruckPanel extends StatelessWidget {
  const _TruckPanel(this.truck);
  final OrderTruck truck;

  @override
  Widget build(BuildContext context) {
    final t = truck, one = t.shipmentId;
    return F1Panel(
      zones: [
        Row(
          spacing: 12,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text(
                    t.driverName ?? 'Driver not available yet',
                    style: F1Text.rowName,
                  ),
                  F1Plate(t.number),
                  Text(
                    '${t.transporterName} · ${ordersText(t.orders)} to ${t.to}',
                    style: F1Text.sub,
                  ),
                  Text(truckSeen(t), style: F1Text.sub),
                ],
              ),
            ),
            if (canCall(t.driverPhone))
              CallButton(t.driverName ?? 'the driver', t.driverPhone!),
          ],
        ),
        F1Button(
          one != null ? 'Track this order' : 'See its orders',
          kind: F1ButtonKind.navy,
          onPressed: () => one != null
              ? context.go('/m/tracking?id=$one')
              : context.push(
                  Uri(
                    path: '/m/transporters/${t.transporterId}',
                    queryParameters: {'q': t.number},
                  ).toString(),
                ),
        ),
      ],
    );
  }
}

class _TransporterRow extends StatelessWidget {
  const _TransporterRow(this.transporter);
  final OrderTransporter transporter;

  @override
  Widget build(BuildContext context) {
    final t = transporter;
    return InkWell(
      onTap: () =>
          context.push(Uri(path: '/m/transporters/${t.id}').toString()),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          spacing: 12,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  Text(t.name, style: F1Text.rowName),
                  Text(ordersText(t.total), style: F1Text.sub),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final MapEntry(key: state, :value)
                          in t.counts.entries)
                        OrderStateBadge(state, count: value),
                    ],
                  ),
                ],
              ),
            ),
            const F1Icon(F1Icons.chevron, size: 18, color: F1Colors.ink3),
          ],
        ),
      ),
    );
  }
}

class OrderStateBadge extends StatelessWidget {
  const OrderStateBadge(this.state, {super.key, this.count});
  final OrderState state;
  final int? count;

  @override
  Widget build(BuildContext context) => F1Badge(switch (state) {
    OrderState.waiting => F1Status.booked,
    OrderState.onTheWay => F1Status.moving,
    OrderState.outForDelivery => F1Status.pickedUp,
    OrderState.notDelivered => F1Status.cancelled,
    OrderState.delivered => F1Status.delivered,
  }, label: count == null ? state.label : '${state.label} $count');
}
