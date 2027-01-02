import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/shipment_model.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/services/auth_service.dart';
import '../../../design/design.dart';
import '../../../shared/widgets/async_load.dart';
import '../../../shared/widgets/fresh_when_seen.dart';
import 'm_rebook.dart';
import 'm_shipment_parts.dart';

/// One order: a tap opens its details, and it can be booked again.
class OrderRow extends StatelessWidget {
  const OrderRow(this.shipment, {super.key});
  final ShipmentModel shipment;

  @override
  Widget build(BuildContext context) {
    final s = shipment;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        F1ShipmentRow(
          from: s.pickupCity,
          to: s.receiverCity,
          sub:
              '${s.displayCode} · ${s.goodsDescription} · '
              '${shipmentWhen(s.createdAt)}',
          status: F1Status.of(s.status),
          onTap: () => context.push('/m/shipment/${s.id}'),
        ),
        if (AuthService.profile.value?.canBook ?? true)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: RebookButton(s, small: true),
          ),
      ],
    );
  }
}

/// The newest orders, for the profile. The whole list, with its filters and
/// search, is the Shipments tab.
class OrderHistory extends StatefulWidget {
  const OrderHistory({super.key});

  @override
  State<OrderHistory> createState() => _OrderHistoryState();
}

class _OrderHistoryState extends State<OrderHistory>
    with AsyncLoad<OrderHistory>, FreshWhenSeen {
  static const _latest = 2;
  List<ShipmentModel> _orders = const [];

  @override
  void refresh() => load();

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  Future<VoidCallback> fetch() async {
    final page = await industryRepository.listShipments(limit: _latest);
    return () => _orders = page.items;
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      F1ListHead(
        'Order history',
        link: 'See all orders',
        onLink: () => context.go('/m/shipments?tab=0'),
      ),
      if (loading)
        const F1Skeleton(height: 190)
      else if (error != null)
        ShipmentLoadFailed(error: error!, onRetry: load)
      else
        F1Panel(
          padding: EdgeInsets.zero,
          zones: [
            for (final s in _orders) OrderRow(s),
            if (_orders.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Every order you book shows here.',
                  style: F1Text.body.copyWith(color: F1Colors.ink2),
                ),
              ),
          ],
        ),
    ],
  );
}
