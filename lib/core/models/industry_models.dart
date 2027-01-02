import 'package:latlong2/latlong.dart';
import 'quotation_models.dart';

/// A pickup or delivery location the company uses often.
class SavedLocation {
  final String id, label, contactName, phone, address, city, pincode;

  /// 'pickup' or 'delivery'.
  final String type;

  /// Google's ID of the place. Null for one saved by an older version.
  final String? placeId;

  /// Gate, landmark or anything else the driver should know.
  final String? instructions;
  final String? state;

  const SavedLocation({
    required this.id,
    required this.label,
    required this.type,
    required this.contactName,
    required this.phone,
    required this.address,
    required this.city,
    required this.pincode,
    this.placeId,
    this.instructions,
    this.state,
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
    placeId: j['place_id'] as String?,
    instructions: j['instructions'] as String?,
    state: j['state'] as String?,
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
    'place_id': placeId,
    'instructions': instructions,
    'state': state,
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

/// Latest position of the truck, from its GPS device or the driver's phone.
class TruckPosition {
  final String truckNumber;
  final LatLng position;
  final double speedKmh;

  /// Degrees from north, clockwise. Null when it was not reported.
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

  Duration get age => DateTime.now().difference(recordedAt);

  /// Even a parked truck reports every 3 minutes, so this one lost contact.
  bool get isStale => age > const Duration(minutes: 5);
}

/// Six digits that the receiver tells the driver to complete a delivery.
class DeliveryCode {
  final String code;
  final DateTime expiresAt;
  const DeliveryCode({required this.code, required this.expiresAt});

  factory DeliveryCode.fromJson(Map<String, dynamic> j) => DeliveryCode(
    code: j['code'] as String,
    expiresAt: DateTime.parse(j['expires_at'] as String),
  );

  bool get works => expiresAt.isAfter(DateTime.now());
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

/// Goods the driver found damaged before loading. It arrives here only after
/// FLEET1 has checked it.
class DamageReport {
  final String id;
  final DateTime createdAt;

  /// The numbers on the labels.
  final List<int> packages;
  final List<String> photos;
  final String? note;

  const DamageReport({
    required this.id,
    required this.createdAt,
    required this.packages,
    required this.photos,
    this.note,
  });
}

enum BillStatus {
  unpaid('Due'),
  partPaid('Part paid'),
  overdue('Overdue'),
  checking('Payment being checked'),
  paid('Paid');

  const BillStatus(this.label);
  final String label;
}

/// One of the two companies named on a bill, as it was on the day of the bill.
class BillParty {
  final String name;
  final String? address, city, state, pincode, gstin, cin, email, phone;
  const BillParty({
    required this.name,
    this.address,
    this.city,
    this.state,
    this.pincode,
    this.gstin,
    this.cin,
    this.email,
    this.phone,
  });

  static BillParty? fromJson(Object? json) => json is! Map
      ? null
      : BillParty(
          name: json['name'] as String? ?? '',
          address: json['address'] as String?,
          city: json['city'] as String?,
          state: json['state'] as String?,
          pincode: json['pincode'] as String?,
          gstin: json['gstin'] as String?,
          cin: json['cin'] as String?,
          email: json['email'] as String?,
          phone: json['phone'] as String?,
        );

  /// Under the name on the bill. Only what is known.
  List<String> get lines => [
    ?address,
    if ([city, state].nonNulls.join(', ') case final place
        when place.isNotEmpty)
      [place, ?pincode].join(' '),
    if (gstin != null) 'GSTIN: $gstin',
    if (cin != null) 'CIN: $cin',
    if ([email, phone].nonNulls.join(' · ') case final contact
        when contact.isNotEmpty)
      contact,
  ];
}

class Invoice {
  final String id, number, shipmentId, shipmentCode;
  final DateTime issuedAt, dueAt;
  final int total;

  /// What the bank has confirmed so far.
  final int paidAmount;
  final DateTime? paidAt;

  /// Since when a bank reference given by the customer waits for the bank.
  final DateTime? checkingSince;

  /// Who sends the bill and who pays it.
  final BillParty? from, to;

  /// What this bill took from the company's quotation. Null when nothing.
  final FromQuotation? quotation;

  const Invoice({
    required this.id,
    required this.number,
    required this.shipmentId,
    required this.shipmentCode,
    required this.issuedAt,
    required this.dueAt,
    required this.total,
    this.paidAmount = 0,
    this.paidAt,
    this.checkingSince,
    this.from,
    this.to,
    this.quotation,
  });

  bool get isPaid => paidAt != null;
  int get left => isPaid ? 0 : total - paidAmount;
  bool get isOverdue => !isPaid && DateTime.now().isAfter(dueAt);
  BillStatus get status => isPaid
      ? BillStatus.paid
      : checkingSince != null
      ? BillStatus.checking
      : isOverdue
      ? BillStatus.overdue
      : paidAmount > 0
      ? BillStatus.partPaid
      : BillStatus.unpaid;
  String get statusLabel => status.label;

  Invoice change({
    int? paidAmount,
    DateTime? paidAt,
    DateTime? checkingSince,
  }) => Invoice(
    id: id,
    number: number,
    shipmentId: shipmentId,
    shipmentCode: shipmentCode,
    issuedAt: issuedAt,
    dueAt: dueAt,
    total: total,
    paidAmount: paidAmount ?? this.paidAmount,
    paidAt: paidAt ?? this.paidAt,
    checkingSince: checkingSince ?? this.checkingSince,
    from: from,
    to: to,
    quotation: quotation,
  );
}

class Payment {
  final String id, invoiceId, invoiceNumber, method, reference;

  /// Below zero when the bank took a payment back.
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

  /// 'booking', 'tracking', 'delivery', 'billing' or 'support'.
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
  /// [email] is empty for someone who signs in with a number only.
  final String userId, fullName, email;

  /// Ten digits to sign in with.
  final String? phone;

  /// Nobody used [phone] for 90 days: it opens nothing until saved again.
  final bool phoneRests;
  final TeamRole role;
  final bool invited;
  const TeamMember({
    required this.userId,
    required this.fullName,
    this.email = '',
    this.phone,
    this.phoneRests = false,
    required this.role,
    this.invited = false,
  });

  TeamMember withRole(TeamRole r) => TeamMember(
    userId: userId,
    fullName: fullName,
    email: email,
    phone: phone,
    phoneRests: phoneRests,
    role: r,
    invited: invited,
  );

  TeamMember withPhone(String? number) => TeamMember(
    userId: userId,
    fullName: fullName,
    email: email,
    phone: number,
    role: role,
    invited: invited,
  );
}
