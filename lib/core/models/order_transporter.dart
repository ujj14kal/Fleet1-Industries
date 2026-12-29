import 'package:latlong2/latlong.dart';

import 'shipment_model.dart';

/// Where an order is, as the list by transporter counts it, in the order it
/// goes through them. [code] is the server's name.
enum OrderState {
  waiting('waiting', 'Waiting for pickup'),
  onTheWay('on_the_way', 'On the way'),
  outForDelivery('out_for_delivery', 'Out for delivery'),
  notDelivered('not_delivered', 'Not delivered'),
  delivered('delivered', 'Delivered');

  const OrderState(this.code, this.label);
  final String code, label;

  static OrderState of(String? code) =>
      values.where((s) => s.code == code).firstOrNull ?? onTheWay;
}

/// One transporter and how many of this company's orders it has. There is no
/// phone number: the customer calls the driver.
class OrderTransporter {
  final String id, name;
  final int total;
  final Map<OrderState, int> counts;
  const OrderTransporter({
    required this.id,
    required this.name,
    required this.total,
    required this.counts,
  });

  factory OrderTransporter.fromJson(Map<String, dynamic> json) {
    final counts = Map<String, dynamic>.from(json['counts'] as Map? ?? {});
    return OrderTransporter(
      id: json['id'] as String,
      name: json['transporter_name'] as String? ?? 'Transporter',
      total: (json['total'] as num).toInt(),
      counts: {
        for (final state in OrderState.values)
          if (counts[state.code] case final num n when n > 0) state: n.toInt(),
      },
    );
  }
}

class TransporterOrder {
  final ShipmentModel shipment;
  final OrderState state;
  const TransporterOrder(this.shipment, this.state);
}

/// One truck with this company's goods. [orders] counts only its own.
class OrderTruck {
  final String id, number, transporterId, transporterName, to;
  final String? driverName, driverPhone;
  final int orders;

  /// When it carries one order only.
  final String? shipmentId;

  /// Null until its GPS has reported, as is [recordedAt].
  final LatLng? position;
  final double speedKmh;
  final double? heading;
  final DateTime? recordedAt;

  const OrderTruck({
    required this.id,
    required this.number,
    required this.transporterId,
    required this.transporterName,
    required this.to,
    required this.orders,
    this.driverName,
    this.driverPhone,
    this.shipmentId,
    this.position,
    this.speedKmh = 0,
    this.heading,
    this.recordedAt,
  });

  factory OrderTruck.fromJson(Map<String, dynamic> json) {
    final at = json['recorded_at'] as String?;
    return OrderTruck(
      id: json['truck_id'] as String,
      number: json['truck_number'] as String,
      transporterId: json['transporter_id'] as String,
      transporterName: json['transporter_name'] as String? ?? 'Transporter',
      to: json['to'] as String? ?? '',
      orders: (json['orders'] as num).toInt(),
      driverName: json['driver_name'] as String?,
      driverPhone: json['driver_phone'] as String?,
      shipmentId: json['shipment_id'] as String?,
      position: at == null
          ? null
          : LatLng(
              (json['latitude'] as num).toDouble(),
              (json['longitude'] as num).toDouble(),
            ),
      speedKmh: (json['speed_kmh'] as num?)?.toDouble() ?? 0,
      heading: (json['heading'] as num?)?.toDouble(),
      recordedAt: at == null ? null : DateTime.parse(at),
    );
  }

  Duration? get age =>
      recordedAt == null ? null : DateTime.now().difference(recordedAt!);

  /// Even a parked truck reports every 3 minutes, so this one lost contact.
  bool get isStale => (age ?? Duration.zero) > const Duration(minutes: 5);
  bool get isMoving => position != null && speedKmh >= 5 && !isStale;
}
