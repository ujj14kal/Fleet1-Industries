import 'price_quote.dart';

class ShipmentModel {
  final String id;
  final String? shipmentCode;
  final String? manufacturerId;
  final String? currentTransporterId;
  final String goodsDescription;
  final int? quantity;
  final double? weight;
  final String? pickupAddress;
  final String pickupCity;
  final String? pickupState;
  final String? pickupPincode;
  final String receiverName;
  final String receiverPhone;
  final String? receiverAddress;
  final String receiverCity;
  final String? receiverState;
  final String? receiverPincode;
  final String status;
  final String? loadTypeRequired; // 'part_load' | 'full_load'
  final String? truckTypeRequired;
  final String? currentLocation;
  final String? pickupContactName;
  final String? pickupContactPhone;
  final String? pickupInstructions, receiverInstructions;

  /// Google's IDs of the two places.
  final String? pickupPlaceId, receiverPlaceId;
  final DateTime? pickupDate;

  /// When the driver set off to the pickup, and when they got there.
  final DateTime? pickupStartedAt, reachedPickupAt;

  /// In whole rupees, for the e-way bill and any claim.
  final int? goodsValue;
  final String? ewayBill;
  final String? packagingType;

  /// Null until FLEET1 has added it. Only shown on the bill.
  final PriceQuote? quote;

  /// When the company asked to cancel, while FLEET1 has not answered, and the
  /// conversation about it.
  final DateTime? cancelAskedAt;
  final String? cancelRequestId;

  /// False from an older server, which cannot take such a request.
  final bool takesCancelRequests;
  final String? truckNumber;
  final String? driverName;
  final String? driverPhone;

  /// Its name only, while the shipment is active and a week after delivery.
  final String? transporterName;
  final DateTime createdAt;
  final DateTime? updatedAt;

  /// When the company last changed the booking.
  final DateTime? editedAt;

  /// The server says so for this person: until a transporter has it. False
  /// from an older server.
  final bool canEdit;

  // Joined data
  final Map<String, dynamic>? transporter;

  ShipmentModel({
    required this.id,
    this.shipmentCode,
    this.manufacturerId,
    this.currentTransporterId,
    required this.goodsDescription,
    this.quantity,
    this.weight,
    this.pickupAddress,
    required this.pickupCity,
    this.pickupState,
    this.pickupPincode,
    required this.receiverName,
    required this.receiverPhone,
    this.receiverAddress,
    required this.receiverCity,
    this.receiverState,
    this.receiverPincode,
    required this.status,
    this.loadTypeRequired,
    this.truckTypeRequired,
    this.currentLocation,
    this.pickupContactName,
    this.pickupContactPhone,
    this.pickupInstructions,
    this.receiverInstructions,
    this.pickupDate,
    this.pickupStartedAt,
    this.reachedPickupAt,
    this.goodsValue,
    this.ewayBill,
    this.packagingType,
    this.quote,
    this.cancelAskedAt,
    this.cancelRequestId,
    this.takesCancelRequests = false,
    this.truckNumber,
    this.driverName,
    this.driverPhone,
    this.transporterName,
    required this.createdAt,
    this.updatedAt,
    this.editedAt,
    this.canEdit = false,
    this.pickupPlaceId,
    this.receiverPlaceId,
    this.transporter,
  });

  factory ShipmentModel.fromJson(Map<String, dynamic> json) => ShipmentModel(
    id: json['id'] as String,
    shipmentCode: json['shipment_code'] as String?,
    manufacturerId:
        (json['organisation_id'] ?? json['manufacturer_id']) as String?,
    currentTransporterId: json['current_transporter_id'] as String?,
    goodsDescription: json['goods_description'] as String? ?? 'Goods',
    quantity: (json['quantity'] as num?)?.toInt(),
    weight: (json['weight'] as num?)?.toDouble(),
    pickupAddress: json['pickup_address'] as String?,
    pickupCity: json['pickup_city'] as String? ?? '—',
    pickupState: json['pickup_state'] as String?,
    pickupPincode: json['pickup_pincode'] as String?,
    receiverName: json['receiver_name'] as String? ?? '—',
    receiverPhone: json['receiver_phone'] as String? ?? '—',
    receiverAddress: json['receiver_address'] as String?,
    receiverCity: json['receiver_city'] as String? ?? '—',
    receiverState: json['receiver_state'] as String?,
    receiverPincode: json['receiver_pincode'] as String?,
    status: json['status'] as String? ?? 'pending',
    loadTypeRequired: json['load_type_required'] as String?,
    truckTypeRequired: json['truck_type_required'] as String?,
    currentLocation: json['current_location'] as String?,
    pickupContactName: json['pickup_contact_name'] as String?,
    pickupContactPhone: json['pickup_contact_phone'] as String?,
    pickupInstructions: json['pickup_instructions'] as String?,
    receiverInstructions: json['receiver_instructions'] as String?,
    pickupDate: DateTime.tryParse(json['pickup_date']?.toString() ?? ''),
    pickupStartedAt: DateTime.tryParse(
      json['pickup_started_at']?.toString() ?? '',
    ),
    reachedPickupAt: DateTime.tryParse(
      json['reached_pickup_at']?.toString() ?? '',
    ),
    packagingType: json['packaging_type'] as String?,
    goodsValue: (json['goods_value'] as num?)?.toInt(),
    ewayBill: json['eway_bill'] as String?,
    quote: json['price_quote'] == null
        ? null
        : PriceQuote.fromJson(
            Map<String, dynamic>.from(json['price_quote'] as Map),
          ),
    cancelAskedAt: DateTime.tryParse(json['cancel_asked_at']?.toString() ?? ''),
    cancelRequestId: json['cancel_request_id'] as String?,
    takesCancelRequests: json.containsKey('cancel_asked_at'),
    truckNumber: json['truck_number'] as String?,
    driverName: json['driver_name'] as String?,
    driverPhone: json['driver_phone'] as String?,
    transporterName: json['transporter_name'] as String?,
    createdAt: DateTime.parse(json['created_at'] as String),
    updatedAt: json['updated_at'] != null
        ? DateTime.tryParse(json['updated_at'])
        : null,
    editedAt: DateTime.tryParse(json['edited_at']?.toString() ?? ''),
    canEdit: json['can_edit'] == true,
    pickupPlaceId: json['pickup_place_id'] as String?,
    receiverPlaceId: json['receiver_place_id'] as String?,
  );

  String get displayCode => shipmentCode ?? id.substring(0, 8).toUpperCase();

  String get route => '$pickupCity → $receiverCity';

  bool get isActive => status != 'delivered' && status != 'cancelled';

  bool get isDelivered => status == 'delivered';

  bool get _notPickedUp => status == 'pending' || status == 'assigned';
  bool get isAskedToCancel => _notPickedUp && cancelAskedAt != null;
  bool get canAskToCancel =>
      takesCancelRequests && _notPickedUp && cancelAskedAt == null;

  /// The truck is driving to the pickup.
  bool get isComing =>
      status == 'assigned' &&
      pickupStartedAt != null &&
      reachedPickupAt == null;

  /// The truck stands at the pickup and is being loaded.
  bool get isAtPickup => status == 'assigned' && reachedPickupAt != null;

  /// The truck is only shown on the map while it works for this shipment.
  bool get isTrackable =>
      truckNumber != null &&
      (isComing ||
          isAtPickup ||
          const {
            'picked_up',
            'in_transit_to_transporter',
            'in_transit_to_receiver',
          }.contains(status));

  String get loadTypeLabel {
    if (loadTypeRequired == 'part_load') return 'PTL';
    if (loadTypeRequired == 'full_load') return 'FTL';
    return '—';
  }

  String get loadTypeFullLabel {
    if (loadTypeRequired == 'part_load') return 'Part Load';
    if (loadTypeRequired == 'full_load') return 'Full Truck';
    return '—';
  }

  String get truckTypeLabel =>
      truckTypeRequired?.replaceAll('_', ' ').toUpperCase() ?? '—';
}

class StatusUpdate {
  final String id;
  final String shipmentId;
  final String status;
  final String? note;
  final String? city;
  final String? updatedBy;
  final DateTime createdAt;

  StatusUpdate({
    required this.id,
    required this.shipmentId,
    required this.status,
    this.note,
    this.city,
    this.updatedBy,
    required this.createdAt,
  });

  factory StatusUpdate.fromJson(Map<String, dynamic> json) => StatusUpdate(
    id: json['id'] as String,
    shipmentId: json['shipment_id'] as String,
    status: json['status'] as String,
    note: json['note'] as String?,
    city: json['city'] as String?,
    updatedBy: json['updated_by'] as String?,
    createdAt: DateTime.parse(json['created_at'] as String),
  );
}
