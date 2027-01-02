import 'dart:math';

import '../models/industry_models.dart';
import '../models/payment_models.dart';
import '../models/profile_model.dart';
import '../models/quotation_models.dart';
import '../models/shipment_model.dart';
import '../services/pricing_service.dart';

/// In-memory stand-in for the backend. Everything here is invented and is
/// reset when the app restarts.
class SampleStore {
  SampleStore._();
  static final SampleStore instance = SampleStore._();

  ProfileModel? profile;
  final List<Map<String, dynamic>> _shipments = [];
  final Map<String, List<StatusUpdate>> updates = {};
  final Map<String, List<PackageTag>> tags = {};
  final Map<String, DeliveryProof> proofs = {};
  final Map<String, List<DamageReport>> damage = {};
  final List<Invoice> invoices = [];
  CompanyQuotation? quotation;
  final List<Payment> payments = [];

  /// Obviously invented. Null shows the app as it is before FLEET1 saves one.
  BankDetails? bank = _sampleBank;
  static const _sampleBank = BankDetails(
    accountName: 'SAMPLE ACCOUNT - DO NOT PAY',
    accountNumber: '000000000000',
    ifsc: 'TEST0000000',
    bankName: 'Sample Bank',
  );
  final Map<String, String> references = {};
  final List<(List<String>, PaymentClaim)> claims = [];
  final List<AppNotification> notifications = [];
  final List<TeamMember> members = [];
  final _random = Random.secure();
  int _nextCode = 240101;
  int _nextId = 1;

  String newId(String prefix) => 'sample-$prefix-${_nextId++}';

  bool _mayEdit(Map<String, dynamic> row) =>
      row['status'] == 'pending' &&
      row['cancel_asked_at'] == null &&
      (profile?.canBook ?? true);

  List<ShipmentModel> get shipments =>
      _shipments
          .map((r) => ShipmentModel.fromJson({...r, 'can_edit': _mayEdit(r)}))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  void signOut() {
    profile = null;
    _clear();
  }

  void _clear() {
    _shipments.clear();
    updates.clear();
    tags.clear();
    proofs.clear();
    damage.clear();
    invoices.clear();
    quotation = null;
    payments.clear();
    references.clear();
    claims.clear();
    bank = _sampleBank;
    notifications.clear();
    members.clear();
    _nextCode = 240101;
    _nextId = 1;
  }

  ShipmentModel addShipment(Map<String, dynamic> payload, {DateTime? at}) {
    final id = newId('shipment');
    final created = at ?? DateTime.now();
    final row = {
      ...payload,
      'id': id,
      'shipment_code': 'SHP-${_nextCode++}',
      'created_at': created.toIso8601String(),
    };
    _shipments.add(row);
    final shipment = ShipmentModel.fromJson(row);
    _makeTags(shipment);
    _log(id, 'pending', shipment.pickupCity, created, 'Booking confirmed');
    return shipment;
  }

  /// A package that had a tag keeps its code.
  void _makeTags(ShipmentModel shipment) {
    final total = shipment.quantity ?? 1;
    final before = tags[shipment.id] ?? const <PackageTag>[];
    tags[shipment.id] = List.generate(
      total,
      (i) => PackageTag(
        shipmentCode: shipment.displayCode,
        number: i + 1,
        total: total,
        token: i < before.length
            ? before[i].token
            : List.generate(
                8,
                (_) => 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'[_random.nextInt(32)],
              ).join(),
      ),
    );
  }

  ShipmentModel editShipment(String id, Map<String, dynamic> booking) {
    final now = DateTime.now();
    final row = _shipments.firstWhere((r) => r['id'] == id)
      ..addAll(booking)
      ..['updated_at'] = now.toIso8601String()
      ..['edited_at'] = now.toIso8601String();
    final shipment = ShipmentModel.fromJson(row);
    _makeTags(shipment);
    _log(id, 'pending', shipment.pickupCity, now, 'Booking changed');
    return shipment;
  }

  void notify(
    String type,
    String title,
    String body, {
    String? route,
    DateTime? at,
    bool read = false,
  }) => notifications.add(
    AppNotification(
      id: newId('notification'),
      type: type,
      title: title,
      body: body,
      route: route,
      createdAt: at ?? DateTime.now(),
      read: read,
    ),
  );

  void _log(
    String shipmentId,
    String status,
    String city,
    DateTime at, [
    String? note,
  ]) => updates
      .putIfAbsent(shipmentId, () => [])
      .add(
        StatusUpdate(
          id: newId('update'),
          shipmentId: shipmentId,
          status: status,
          city: city,
          note: note,
          createdAt: at,
        ),
      );

  /// Loads the sample company used after signing in.
  void seed() {
    _clear();
    final today = DateTime.now();
    quotation = CompanyQuotation(
      number: 'SAMPLE/001',
      quotedOn: today.subtract(const Duration(days: 60)),
      validUntil: today.add(const Duration(days: 300)),
      contactName: 'Asha Verma',
      filePath: 'sample',
      givesPrices: true,
      givesDetails: true,
      routes: const [
        QuotedRoute('Delhi', 'Mumbai', 'container_32ft', 60000),
        QuotedRoute('Delhi', 'Jaipur', 'open_14ft', 9000),
        QuotedRoute('Delhi', 'Mumbai', null, 4500),
      ],
    );
    profile = ProfileModel(
      id: 'sample-user',
      fullName: 'Asha Verma',
      companyName: 'Sample Industries Pvt. Ltd.',
      phone: '9000000001',
      email: 'asha@example.com',
      role: 'manufacturer',
      company: const CompanyProfile(
        address: 'Plot 12, Industrial Area Phase 1',
        city: 'Delhi',
        state: 'Delhi',
        pincode: '110020',
        gstRegistered: false,
      ),
    );
    members.addAll(const [
      TeamMember(
        userId: 'sample-user',
        fullName: 'Asha Verma',
        email: 'asha@example.com',
        role: TeamRole.owner,
      ),
      TeamMember(
        userId: 'sample-booker',
        fullName: 'Sample Booker',
        email: 'booker@example.com',
        role: TeamRole.booker,
      ),
    ]);
    final now = DateTime.now();
    DateTime ago(int days, [int hours = 0]) =>
        now.subtract(Duration(days: days, hours: hours));

    // Delivered: one paid, one overdue, one due.
    _delivered(
      'Delhi',
      'Lucknow',
      'Packaged foods',
      40,
      1200,
      null,
      ago(34),
      3,
      paidMethod: 'NEFT',
    );
    _delivered(
      'Delhi',
      'Ahmedabad',
      'Machine parts',
      18,
      4800,
      'container_19ft',
      ago(24),
      4,
    );
    _delivered(
      'Delhi',
      'Chandigarh',
      'Office furniture',
      25,
      900,
      null,
      ago(6),
      2,
    );

    // Moving, with a truck whose GPS is reporting.
    final moving = _booking(
      'Pune',
      'Bengaluru',
      'Electronic components',
      12,
      2800,
      'container_17ft',
      ago(1, 6),
    );
    _assign(moving, 'MH 12 XX 0001', 'in_transit_to_receiver');
    _log(moving.id, 'assigned', 'Pune', ago(1, 2), 'Truck MH 12 XX 0001');
    _log(moving.id, 'picked_up', 'Pune', ago(0, 20));
    _log(moving.id, 'in_transit_to_receiver', 'Pune', ago(0, 19));
    notify(
      'tracking',
      'Shipment on the way',
      '${moving.displayCode} has left Pune for Bengaluru.',
      route: '/m/shipment/${moving.id}',
      at: ago(0, 19),
    );

    // Moving, but the truck's GPS device has gone quiet.
    final quiet = _booking(
      'Gurgaon',
      'Jaipur',
      'Textile rolls',
      30,
      1500,
      null,
      ago(1),
    );
    _assign(
      quiet,
      'HR 55 XX 0002',
      'in_transit_to_receiver',
      transporter: 'Example Express',
    );
    _log(quiet.id, 'assigned', 'Gurgaon', ago(0, 20), 'Truck HR 55 XX 0002');
    _log(quiet.id, 'picked_up', 'Gurgaon', ago(0, 6));
    damage[quiet.id] = [
      DamageReport(
        id: 'sample-damage',
        createdAt: ago(0, 7),
        packages: const [4, 11],
        photos: const ['damage-1', 'damage-2'],
        note: 'Two rolls are torn and wet on one side.',
      ),
    ];
    _log(quiet.id, 'in_transit_to_receiver', 'Gurgaon', ago(0, 5));

    // Just booked.
    final fresh = _booking(
      'Delhi',
      'Mumbai',
      'Auto components',
      20,
      6800,
      'open_22ft',
      ago(0, 2),
    );
    notify(
      'booking',
      'Booking confirmed',
      '${fresh.displayCode} is waiting for a truck to be assigned.',
      route: '/m/shipment/${fresh.id}',
      at: ago(0, 2),
    );
  }

  /// As a big shop would see it: 300 more orders with one transporter and 200
  /// with another, on six trucks.
  void seedMany() {
    final now = DateTime.now();
    for (final (r, (transporter, truck, driver, to, count)) in const [
      ('Sample Roadlines', 'DL 01 XX 1001', 'Sample Driver A', 'Mumbai', 80),
      ('Sample Roadlines', 'DL 01 XX 1002', 'Sample Driver B', 'Jaipur', 70),
      ('Sample Roadlines', 'DL 01 XX 1003', 'Sample Driver C', 'Lucknow', 65),
      ('Sample Roadlines', null, '', 'Indore', 85),
      ('Example Express', 'HR 55 XX 2001', 'Example Driver D', 'Surat', 90),
      ('Example Express', 'HR 55 XX 2002', 'Example Driver E', 'Agra', 60),
      ('Example Express', 'HR 55 XX 2003', 'Example Driver F', 'Kolkata', 50),
    ].indexed) {
      for (var i = 0; i < count; i++) {
        final s = _booking(
          'Delhi',
          to,
          const ['Shirts', 'Shoes', 'Kurtas'][i % 3],
          1,
          1.0 + i % 4,
          null,
          now.subtract(Duration(days: 1, seconds: (r * 100 + i) * 20)),
        );
        _assign(
          s,
          truck,
          truck == null ? 'assigned' : 'in_transit_to_receiver',
          transporter: transporter,
          driver: driver,
        );
      }
    }
  }

  ShipmentModel _booking(
    String from,
    String to,
    String goods,
    int packages,
    double weight,
    String? truckType,
    DateTime at,
  ) {
    final loadType = truckType == null ? 'part_load' : 'full_load';
    return addShipment({
      'manufacturer_id': 'sample-user',
      'goods_description': goods,
      'quantity': packages,
      'weight': weight,
      'packaging_type': 'Box',
      'pickup_city': from,
      'pickup_address': 'Plot 12, Industrial Area',
      'pickup_pincode': '110020',
      'pickup_contact_name': 'Asha Verma',
      'pickup_contact_phone': '9000000001',
      'pickup_date': at.add(const Duration(days: 1)).toIso8601String(),
      'receiver_name': 'Sample Traders',
      'receiver_phone': '9000000002',
      'receiver_address': 'Shop 4, Main Market',
      'receiver_city': to,
      'receiver_pincode': '400001',
      'load_type_required': loadType,
      'truck_type_required': truckType,
      'status': 'pending',
      'price_quote': null,
      'cancel_asked_at': null,
    }, at: at);
  }

  void askToCancel(String shipmentId, String requestId) =>
      _shipments.firstWhere((r) => r['id'] == shipmentId)
        ..['cancel_asked_at'] = DateTime.now().toIso8601String()
        ..['cancel_request_id'] = requestId;

  void _assign(
    ShipmentModel s,
    String? truck,
    String status, {
    String transporter = 'Sample Roadlines',
    String driver = 'Sample Driver',
  }) {
    final row = _shipments.firstWhere((r) => r['id'] == s.id);
    row['truck_number'] = truck;
    row['driver_name'] = truck == null ? null : driver;
    row['driver_phone'] = truck == null ? null : '9000000003';
    row['status'] = status;
    row['transporter_name'] = transporter;
    row['current_transporter_id'] = 'sample-$transporter';
  }

  void _delivered(
    String from,
    String to,
    String goods,
    int packages,
    double weight,
    String? truckType,
    DateTime at,
    int days, {
    String? paidMethod,
  }) {
    final booked = _booking(from, to, goods, packages, weight, truckType, at);
    _shipments.last['price_quote'] = PricingService.quote(
      pickupCity: from,
      deliveryCity: to,
      loadType: truckType == null ? 'part_load' : 'full_load',
      weightKg: weight,
      packages: packages,
      truckTypeId: truckType,
    ).toJson();
    final s = shipments.firstWhere((s) => s.id == booked.id);
    final done = at.add(Duration(days: days));
    _assign(s, 'DL 01 XX 0003', 'delivered');
    _log(s.id, 'picked_up', from, at.add(const Duration(days: 1)));
    _log(
      s.id,
      'in_transit_to_receiver',
      from,
      at.add(const Duration(days: 1, hours: 1)),
    );
    _log(s.id, 'delivered', to, done, 'Receiver OTP verified');
    proofs[s.id] = DeliveryProof(
      shipmentId: s.id,
      receivedBy: s.receiverName,
      deliveredAt: done,
      packagesDelivered: packages,
      otpVerified: true,
      remarks: 'All packages received in good condition.',
    );
    var invoice = Invoice(
      id: newId('invoice'),
      number: 'INV-${s.displayCode.substring(4)}',
      shipmentId: s.id,
      shipmentCode: s.displayCode,
      issuedAt: done,
      dueAt: done.add(const Duration(days: 15)),
      total: s.quote!.total,
      from: const BillParty(
        name: 'Sample Seller Pvt. Ltd.',
        address: '1 Sample Road, Sample City 000000',
      ),
      to: BillParty(
        name: profile?.companyName ?? 'Sample customer',
        address: profile?.company.address,
        city: profile?.company.city,
        state: profile?.company.state,
        pincode: profile?.company.pincode,
      ),
      quotation: FromQuotation.of(
        number: quotation?.number,
        prices: quotation != null,
        details: quotation != null,
      ),
    );
    if (paidMethod != null) {
      invoice = invoice.change(
        paidAmount: invoice.total,
        paidAt: done.add(const Duration(days: 5)),
      );
      payments.add(_payment(invoice, paidMethod));
    }
    invoices.add(invoice);
    notify(
      'delivery',
      'Shipment delivered',
      '${s.displayCode} was delivered in $to. Delivery proof is ready.',
      route: '/m/shipment/${s.id}',
      at: done,
      read: true,
    );
    if (invoice.isOverdue) {
      notify(
        'billing',
        'Invoice overdue',
        '${invoice.number} was due on ${invoice.dueAt.day}/${invoice.dueAt.month}.',
        route: '/m/invoice/${invoice.id}',
        at: invoice.dueAt,
      );
    }
  }

  Payment _payment(Invoice i, String method) => Payment(
    id: newId('payment'),
    invoiceId: i.id,
    invoiceNumber: i.number,
    method: method,
    reference: 'SAMPLE-${i.number.substring(4)}',
    amount: i.total,
    paidAt: i.paidAt!,
  );
}
