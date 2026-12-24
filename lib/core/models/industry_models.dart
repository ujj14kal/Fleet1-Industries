import 'package:latlong2/latlong.dart';

/// A pickup or delivery location the company uses often.
class SavedLocation {
  final String id, label, contactName, phone, address, city, pincode;

  /// 'pickup' or 'delivery'.
  final String type;

  const SavedLocation({
    required this.id,
    required this.label,
    required this.type,
    required this.contactName,
    required this.phone,
    required this.address,
    required this.city,
    required this.pincode,
  });

  factory SavedLocation.fromJson(Map<String, dynamic> j) => SavedLocation(
    id: j['id'] as String,
    label: j['label'] as String? ?? '',
    type: j['type'] as String? ?? 'delivery',
    contactName: j['contact_name'] as String? ?? '',
    phone: j['phone'] as String? ?? '',
    address: j['address'] as String? ?? '',
    city: j['city'] as String? ?? '',
    pincode: j['pincode'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'type': type,
    'contact_name': contactName,
    'phone': phone,
    'address': address,
    'city': city,
    'pincode': pincode,
  };
}

/// One QR label. Every package or pallet in a booking gets its own.
class PackageTag {
  final String shipmentCode;
  final int number, total;
  final String token;

  const PackageTag({
    required this.shipmentCode,
    required this.number,
    required this.total,
    required this.token,
  });

  String get packageId => '$shipmentCode-${number.toString().padLeft(3, '0')}';

  /// What the QR code contains. The driver's scanner looks up the token.
  String get qrData => 'FLEET1|$packageId|$total|$token';

  /// Printed under the QR, so a driver can type it if the label is damaged.
  String get printedCode => token.length == 8
      ? 'Code ${token.substring(0, 4)}-${token.substring(4)}'
      : 'Code $token';
}

/// Latest position reported by the GPS device fitted in the truck.
class TruckPosition {
  final String truckNumber;
  final LatLng position;
  final double speedKmh;

  /// Degrees clockwise from north, when available.
  final double? heading;

  /// Null when the receiver's city is not in FLEET1's distance table.
  final int? remainingKm;
  final DateTime recordedAt;

  const TruckPosition({
    required this.truckNumber,
    required this.position,
    required this.speedKmh,
    this.heading,
    required this.remainingKm,
    required this.recordedAt,
  });

  bool get isStale =>
      DateTime.now().difference(recordedAt) > const Duration(minutes: 15);
}

class DeliveryProof {
  final String shipmentId, receivedBy;
  final DateTime deliveredAt;
  final int packagesDelivered;
  final bool otpVerified;
  final String? remarks, photoPath;

  const DeliveryProof({
    required this.shipmentId,
    required this.receivedBy,
    required this.deliveredAt,
    required this.packagesDelivered,
    required this.otpVerified,
    this.remarks,
    this.photoPath,
  });
}

class Invoice {
  final String id, number, shipmentId, shipmentCode;
  final DateTime issuedAt, dueAt;
  final int total;
  final DateTime? paidAt;

  const Invoice({
    required this.id,
    required this.number,
    required this.shipmentId,
    required this.shipmentCode,
    required this.issuedAt,
    required this.dueAt,
    required this.total,
    this.paidAt,
  });

  bool get isPaid => paidAt != null;
  bool get isOverdue => !isPaid && DateTime.now().isAfter(dueAt);
  String get statusLabel => isPaid
      ? 'Paid'
      : isOverdue
      ? 'Overdue'
      : 'Due';

  Invoice paid(DateTime at) => Invoice(
    id: id,
    number: number,
    shipmentId: shipmentId,
    shipmentCode: shipmentCode,
    issuedAt: issuedAt,
    dueAt: dueAt,
    total: total,
    paidAt: at,
  );
}

class Payment {
  final String id, invoiceId, invoiceNumber, method, reference;
  final int amount;
  final DateTime paidAt;

  const Payment({
    required this.id,
    required this.invoiceId,
    required this.invoiceNumber,
    required this.method,
    required this.reference,
    required this.amount,
    required this.paidAt,
  });
}

class AppNotification {
  final String id, title, body;

  /// 'booking', 'tracking', 'delivery' or 'billing'.
  final String type;
  final DateTime createdAt;

  /// Screen to open when tapped.
  final String? route;
  bool read;

  AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    required this.createdAt,
    this.route,
    this.read = false,
  });
}

enum TeamRole {
  owner('Owner', 'Can book, pay and manage the team'),
  booker('Booker', 'Can create and track bookings'),
  viewer('Viewer', 'Can only see bookings');

  final String label, description;
  const TeamRole(this.label, this.description);
}

/// Someone who can use the company's account with their own login.
class TeamMember {
  final String userId, fullName, email;
  final TeamRole role;
  final bool invited;
  const TeamMember({
    required this.userId,
    required this.fullName,
    required this.email,
    required this.role,
    this.invited = false,
  });

  TeamMember withRole(TeamRole r) => TeamMember(
    userId: userId,
    fullName: fullName,
    email: email,
    role: r,
    invited: invited,
  );
}
