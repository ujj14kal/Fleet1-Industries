import 'dart:async';
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';

import '../../features/support/api_requests.dart';
import '../../features/support/support.dart';
import '../../shared/constants/cities.dart';
import '../data/sample_roads.dart';
import '../data/sample_store.dart';
import '../models/industry_models.dart';
import '../models/order_transporter.dart';
import '../models/payment_models.dart';
import '../models/place.dart';
import '../models/quotation_models.dart';
import '../models/shipment_model.dart';
import '../services/location_book_service.dart';
import '../services/pdf_service.dart';
import '../services/pricing_service.dart';
import 'industry_repository.dart';

/// Runs the app on [SampleStore], following the same rules as the backend.
class SampleIndustryRepository implements IndustryRepository {
  SampleStore get _store => SampleStore.instance;

  final _quotes = <String, (BookingQuote, Map<String, dynamic>)>{};
  final _done = <String, ShipmentModel>{};

  @override
  final SampleSupport support = SampleSupport();

  @override
  late final ApiDesk orderApi = SampleApiDesk(support);

  void _changed() => industryDataChanged.value++;

  PageOf<T> _page<T>(
    Iterable<T> rows,
    DateTime Function(T) at,
    String Function(T) id,
    PageCursor? after,
    int limit,
  ) {
    int compare(DateTime a, String aId, DateTime b, String bId) {
      final byTime = b.compareTo(a);
      return byTime != 0 ? byTime : bId.compareTo(aId);
    }

    final sorted = rows.toList()
      ..sort((a, b) => compare(at(a), id(a), at(b), id(b)));
    final left = after == null
        ? sorted
        : sorted
              .where((r) => compare(at(r), id(r), after.at, after.id) > 0)
              .toList();
    final items = left.take(limit).toList();
    return PageOf(
      items,
      left.length > limit ? PageCursor(at(items.last), id(items.last)) : null,
    );
  }

  // ── Booking ──────────────────────────────────────────────
  @override
  Future<BookingQuote> quoteBooking(Map<String, dynamic> booking) async {
    try {
      // Refuses what is too heavy.
      PricingService.quote(
        pickupCity: booking['pickup_city'] as String,
        deliveryCity: booking['receiver_city'] as String,
        loadType: booking['load_type_required'] as String,
        weightKg: (booking['weight'] as num).toDouble(),
        packages: booking['quantity'] as int,
        truckTypeId: booking['truck_type_required'] as String?,
      );
      final quote = BookingQuote(
        _store.newId('quote'),
        DateTime.now().add(const Duration(minutes: 30)),
      );
      _quotes[quote.id] = (quote, Map.of(booking));
      return quote;
    } on OverweightError catch (e) {
      throw RepositoryException(
        RepositoryException.overWeight,
        e.message.toString(),
      );
    } on ArgumentError catch (e) {
      throw RepositoryException('INVALID_INPUT', e.message.toString());
    }
  }

  @override
  Future<ShipmentModel> createBooking(String quoteId, String key) async {
    final earlier = _done[key];
    if (earlier != null) return earlier;
    final saved = _quotes[quoteId];
    if (saved == null || DateTime.now().isAfter(saved.$1.expiresAt)) {
      throw const RepositoryException(
        RepositoryException.quoteExpired,
        'This took too long. Please try again.',
      );
    }
    final shipment = _store.addShipment({
      ...saved.$2,
      'status': 'pending',
      'price_quote': null,
      'cancel_asked_at': null,
    });
    _done[key] = shipment;
    _store.notify(
      'booking',
      'Booking confirmed',
      '${shipment.displayCode} is waiting for a truck to be assigned.',
      route: '/m/shipment/${shipment.id}',
    );
    _changed();
    return shipment;
  }

  @override
  Future<ShipmentModel> editBooking(
    ShipmentModel seen,
    String quoteId,
    String key,
  ) async {
    final earlier = _done[key];
    if (earlier != null) return earlier;
    final s = await getShipment(seen.id);
    if (s == null || !s.canEdit) {
      throw const RepositoryException(
        RepositoryException.invalidStatus,
        'This shipment has already moved on. Refresh to see it.',
      );
    }
    if (s.editedAt != seen.editedAt) {
      throw const RepositoryException(
        RepositoryException.changed,
        'This booking was changed after you opened it. Please look at the '
        'new details first.',
      );
    }
    final saved = _quotes[quoteId];
    if (saved == null || DateTime.now().isAfter(saved.$1.expiresAt)) {
      throw const RepositoryException(
        RepositoryException.quoteExpired,
        'This took too long. Please try again.',
      );
    }
    _done[key] = _store.editShipment(s.id, saved.$2);
    _changed();
    return _done[key]!;
  }

  @override
  Future<void> requestCancellation(
    String shipmentId,
    String reason,
    String key,
  ) async {
    final s = await getShipment(shipmentId);
    if (s == null || !(s.canAskToCancel || s.isAskedToCancel)) {
      throw const RepositoryException(
        'INVALID_STATUS',
        'This shipment has already moved on. Refresh to see it.',
      );
    }
    if (s.isAskedToCancel) return;
    final request = await support.open(
      SupportTopic.booking,
      'Please cancel ${s.displayCode}. $reason',
      shipmentId: shipmentId,
      key: key,
    );
    _store.askToCancel(shipmentId, request.id);
    _changed();
  }

  // ── Shipments ────────────────────────────────────────────
  @override
  Future<PageOf<ShipmentModel>> listShipments({
    ShipmentGroup group = ShipmentGroup.all,
    String search = '',
    PageCursor? after,
    int limit = kPageSize,
  }) async {
    final q = search.trim().toLowerCase();
    final rows = _store.shipments.where(
      (s) =>
          switch (group) {
            ShipmentGroup.all => true,
            ShipmentGroup.active => s.isActive,
            ShipmentGroup.delivered => s.isDelivered,
            ShipmentGroup.cancelled => s.status == 'cancelled',
          } &&
          (q.isEmpty ||
              [
                s.displayCode,
                s.goodsDescription,
                s.pickupCity,
                s.receiverCity,
              ].any((v) => v.toLowerCase().contains(q))),
    );
    return _page(rows, (s) => s.createdAt, (s) => s.id, after, limit);
  }

  @override
  Future<DashboardSummary> dashboardSummary() async {
    final all = _store.shipments;
    final open = _store.invoices.where((i) => !i.isPaid);
    return DashboardSummary(
      total: all.length,
      active: all.where((s) => s.isActive).length,
      inTransit: all
          .where(
            (s) => const {
              'picked_up',
              'in_transit_to_transporter',
              'at_hub',
              'handed_to_transporter',
              'in_transit_to_receiver',
            }.contains(s.status),
          )
          .length,
      delivered: all.where((s) => s.isDelivered).length,
      pending: all.where((s) => s.status == 'pending').length,
      unread: _store.notifications.where((n) => !n.read).length,
      toPay: open.fold(0, (sum, i) => sum + i.left),
      overdue: open.where((i) => i.isOverdue).fold(0, (sum, i) => sum + i.left),
    );
  }

  @override
  Future<ShipmentModel?> getShipment(String id) async =>
      _store.shipments.where((s) => s.id == id).firstOrNull;

  @override
  Future<List<StatusUpdate>> getStatusUpdates(String shipmentId) async =>
      List.of(_store.updates[shipmentId] ?? const []);

  @override
  Future<List<PackageTag>> getTags(String shipmentId) async =>
      List.of(_store.tags[shipmentId] ?? const []);

  @override
  Future<void> savePushPhone(String token) async {}
  @override
  Future<void> forgetPushPhone(String token) async {}

  @override
  Future<DeliveryCode?> getDeliveryCode(String shipmentId) async => null;

  @override
  Future<DeliveryProof?> getProof(String shipmentId) async =>
      _store.proofs[shipmentId];

  @override
  Future<Uint8List> proofPhoto(String path) async => Uint8List(0);

  /// Nothing changes by itself in the sample version.
  @override
  Stream<void> shipmentChanges(String id) => const Stream.empty();

  // ── Truck GPS ────────────────────────────────────────────
  @override
  Stream<TruckPosition> watchTruck(ShipmentModel s) async* {
    if (!s.isTrackable) return;
    final start = DateTime.now();
    final offline = s.truckNumber == 'HR 55 XX 0002';
    while (true) {
      final seconds = DateTime.now().difference(start).inSeconds;
      yield _position(s, offline ? 0 : seconds, offline, start);
      if (offline) return;
      await Future<void>.delayed(const Duration(seconds: 5));
    }
  }

  TruckPosition _position(
    ShipmentModel s,
    int seconds,
    bool offline,
    DateTime start,
  ) {
    final road = kSampleRoads['${s.pickupCity}>${s.receiverCity}'];
    final line =
        road?.points ??
        [kCities[s.pickupCity]!.position, kCities[s.receiverCity]!.position];
    final km = road?.km ?? estimatedRoadKm(s.pickupCity, s.receiverCity);
    final progress = (0.45 + seconds * 0.0005).clamp(0.0, 0.98);
    return TruckPosition(
      truckNumber: s.truckNumber!,
      position: pointAlong(line, progress),
      speedKmh: offline ? 0 : 52,
      remainingKm: (km * (1 - progress)).round(),
      recordedAt: offline
          ? start.subtract(const Duration(minutes: 47))
          : DateTime.now(),
    );
  }

  // ── Orders by transporter ────────────────────────────────
  /// Active, or delivered in the last week.
  Iterable<ShipmentModel> get _shared => _store.shipments.where((s) {
    if (s.currentTransporterId == null || s.status == 'cancelled') return false;
    final proof = _store.proofs[s.id];
    return s.isActive ||
        proof != null &&
            DateTime.now().difference(proof.deliveredAt).inDays < 7;
  });

  static OrderState _state(ShipmentModel s) => switch (s.status) {
    'assigned' || 'handed_to_transporter' => OrderState.waiting,
    'delivered' => OrderState.delivered,
    _ => OrderState.onTheWay,
  };

  static Map<K, List<ShipmentModel>> _by<K>(
    Iterable<ShipmentModel> rows,
    K Function(ShipmentModel) key,
  ) {
    final groups = <K, List<ShipmentModel>>{};
    for (final s in rows) {
      (groups[key(s)] ??= []).add(s);
    }
    return groups;
  }

  @override
  Future<List<OrderTransporter>> listOrderTransporters() async => [
    for (final MapEntry(:key, value: orders) in _by(
      _shared,
      (s) => s.currentTransporterId!,
    ).entries)
      OrderTransporter(
        id: key,
        name: orders.first.transporterName!,
        total: orders.length,
        counts: {
          for (final MapEntry(key: state, :value) in _by(
            orders,
            _state,
          ).entries)
            state: value.length,
        },
      ),
  ]..sort((a, b) => b.total - a.total);

  @override
  Future<PageOf<TransporterOrder>> listTransporterOrders(
    String transporterId, {
    OrderState? state,
    String search = '',
    PageCursor? after,
  }) async => _page(
    _shared
        .where(
          (s) =>
              s.currentTransporterId == transporterId &&
              (state == null || _state(s) == state) &&
              _has(search, [
                s.displayCode,
                s.goodsDescription,
                s.receiverCity,
                s.receiverName,
                s.truckNumber ?? '',
              ]),
        )
        .map((s) => TransporterOrder(s, _state(s))),
    (o) => o.shipment.createdAt,
    (o) => o.shipment.id,
    after,
    kPageSize,
  );

  @override
  Stream<List<OrderTruck>> watchOrderTrucks() async* {
    final start = DateTime.now();
    while (true) {
      final seconds = DateTime.now().difference(start).inSeconds;
      yield [
        for (final orders in _by(
          _shared.where((s) => s.isTrackable),
          (s) => s.truckNumber!,
        ).values)
          _truck(orders, seconds, start),
      ];
      await Future<void>.delayed(const Duration(seconds: 5));
    }
  }

  OrderTruck _truck(List<ShipmentModel> orders, int seconds, DateTime start) {
    final s = orders.first;
    final offline = s.truckNumber == 'HR 55 XX 0002';
    final at = _position(s, offline ? 0 : seconds, offline, start);
    return OrderTruck(
      id: s.truckNumber!,
      number: s.truckNumber!,
      transporterId: s.currentTransporterId!,
      transporterName: s.transporterName!,
      driverName: s.driverName,
      driverPhone: s.driverPhone,
      orders: orders.length,
      shipmentId: orders.length == 1 ? s.id : null,
      to: s.receiverCity,
      position: at.position,
      speedKmh: at.speedKmh,
      recordedAt: at.recordedAt,
    );
  }

  // ── Google Maps: invented answers, nothing is sent ───────
  @override
  Future<List<PlaceMatch>> searchPlaces(String text, String session) async => [
    for (final city in kCities.keys)
      if (city.toLowerCase().contains(text.trim().toLowerCase()))
        PlaceMatch(city, 'Sample address, $city', kCities[city]!.state),
  ];

  @override
  Future<PickedPlace> getPlace(String id, String session) async => PickedPlace(
    placeId: id,
    address: '1 Sample Road',
    pincode: '110001',
    city: id,
    state: kCities[id]?.state,
  );

  @override
  Future<RoadRoute> roadRoute(
    String shipmentId, {
    bool fromTruck = false,
  }) async {
    final s = await getShipment(shipmentId);
    return kSampleRoads['${s?.pickupCity}>${s?.receiverCity}'] ??
        (throw const RepositoryException('NOT_FOUND', 'No sample road route.'));
  }

  @override
  Future<List<LatLng>> roadTaken(String shipmentId) async => const [];

  // ── Billing ──────────────────────────────────────────────
  @override
  Future<PageOf<Invoice>> listInvoices({
    InvoiceFilter filter = InvoiceFilter.all,
    String search = '',
    PageCursor? after,
  }) async => _page(
    _store.invoices.where(
      (i) =>
          switch (filter) {
            InvoiceFilter.all => true,
            InvoiceFilter.unpaid => !i.isPaid,
            InvoiceFilter.overdue => i.isOverdue,
            InvoiceFilter.paid => i.isPaid,
          } &&
          _has(search, [i.number, i.shipmentCode]),
    ),
    (i) => i.issuedAt,
    (i) => i.id,
    after,
    kPageSize,
  );

  static bool _has(String search, List<String> texts) =>
      texts.any((t) => t.toLowerCase().contains(search.trim().toLowerCase()));

  @override
  Future<PageOf<Payment>> listPayments({
    String search = '',
    int? days,
    PageCursor? after,
  }) async => _page(
    _store.payments.where(
      (p) =>
          _has(search, [p.invoiceNumber, p.reference]) &&
          (days == null || DateTime.now().difference(p.paidAt).inDays < days),
    ),
    (p) => p.paidAt,
    (p) => p.id,
    after,
    kPageSize,
  );

  @override
  Future<Invoice?> getInvoice(String id) async =>
      _store.invoices.where((i) => i.id == id).firstOrNull;

  @override
  Future<Invoice?> getInvoiceForShipment(String shipmentId) async =>
      _store.invoices.where((i) => i.shipmentId == shipmentId).firstOrNull;

  @override
  Future<CompanyQuotation?> getQuotation() async => _store.quotation;

  @override
  Future<Uint8List> quotationPdf(String path) =>
      PdfService.sampleQuotation(_store.quotation!);

  List<Invoice> _bills(List<String> ids) => ids.toSet().map((id) {
    final found = _store.invoices.where((i) => i.id == id).firstOrNull;
    return found ??
        (throw const RepositoryException('NOT_FOUND', 'Bill not found.'));
  }).toList();

  @override
  Future<PaymentDetails> paymentDetails(List<String> invoiceIds) async {
    final bills = _bills(invoiceIds);
    final set = bills.map((b) => b.id).toList()..sort();
    return PaymentDetails(
      bank: _store.bank,
      reference: _store.references.putIfAbsent(
        set.join(' '),
        () => 'F1SAMPLE${_store.references.length + 101}',
      ),
      amount: bills.fold(0, (sum, b) => sum + b.left),
      canReport: _store.profile?.isOwner ?? true,
      bills: [
        for (final b in bills)
          BillToPay(
            id: b.id,
            number: b.number,
            shipmentCode: b.shipmentCode,
            total: b.total,
            left: b.left,
          ),
      ],
      claims: [
        for (final (ids, claim) in _store.claims.reversed)
          if (ids.any(set.contains)) claim,
      ],
    );
  }

  /// Nobody checks a sample payment, so the bill stays "being checked".
  @override
  Future<void> reportPayment(
    List<String> invoiceIds, {
    required String utr,
    required int amount,
    required String key,
  }) async {
    final bills = _bills(invoiceIds);
    if (_store.claims.any((c) => c.$2.id == key)) return;
    if (bills.every((b) => b.isPaid)) {
      throw const RepositoryException(
        'INVALID_STATUS',
        'This is already paid.',
      );
    }
    if (_store.claims.any((c) => c.$2.utr == utr)) {
      throw const RepositoryException(
        'INVALID_STATUS',
        'You already gave this bank reference.',
      );
    }
    final now = DateTime.now();
    _store.claims.add((
      [for (final b in bills) b.id],
      PaymentClaim(
        id: key,
        utr: utr,
        amount: amount,
        status: ClaimStatus.checking,
        createdAt: now,
      ),
    ));
    for (final b in bills.where((b) => !b.isPaid)) {
      _store.invoices[_store.invoices.indexWhere((i) => i.id == b.id)] = b
          .change(checkingSince: now);
    }
    _changed();
  }

  // ── Notifications ────────────────────────────────────────
  @override
  Future<PageOf<AppNotification>> listNotifications({
    NoticeFilter filter = NoticeFilter.all,
    String search = '',
    PageCursor? after,
  }) async => _page(
    _store.notifications.where(
      (n) =>
          _has(search, [n.title, n.body]) &&
          switch (filter) {
            NoticeFilter.all => true,
            NoticeFilter.unread => !n.read,
            _ => n.type == filter.name,
          },
    ),
    (n) => n.createdAt,
    (n) => n.id,
    after,
    kPageSize,
  );

  @override
  Future<void> markRead([String? id]) async {
    for (final n in _store.notifications) {
      if (id == null || n.id == id) n.read = true;
    }
    _changed();
  }

  // ── Saved locations: on this phone ───────────────────────
  @override
  Future<List<SavedLocation>> listLocations() => LocationBookService.getAll();
  @override
  Future<void> saveLocation(SavedLocation location) =>
      LocationBookService.save(location);
  @override
  Future<void> deleteLocation(String id) => LocationBookService.delete(id);

  // ── Team ─────────────────────────────────────────────────
  @override
  Future<List<TeamMember>> listMembers() async => List.of(_store.members);

  @override
  Future<void> inviteMember({
    required String email,
    String phone = '',
    required String fullName,
    required TeamRole role,
    required String key,
  }) async {
    final address = email.trim().toLowerCase();
    if (address.isNotEmpty && _store.members.any((m) => m.email == address)) {
      throw const RepositoryException(
        'INVALID_INPUT',
        'This person is already in your team.',
      );
    }
    _freeNumber(phone);
    _store.members.add(
      TeamMember(
        userId: _store.newId('member'),
        fullName: fullName.trim(),
        email: address,
        phone: phone.isEmpty ? null : phone,
        role: role,
        invited: true,
      ),
    );
  }

  void _freeNumber(String? phone, {String? exceptFor}) {
    if (_store.members.any(
      (m) => m.phone != null && m.phone == phone && m.userId != exceptFor,
    )) {
      throw const RepositoryException(
        'INVALID_INPUT',
        'This mobile number already belongs to another login.',
      );
    }
  }

  int _find(String userId) {
    final i = _store.members.indexWhere((m) => m.userId == userId);
    if (i < 0) {
      throw const RepositoryException('NOT_FOUND', 'Team member not found.');
    }
    return i;
  }

  void _keepAnOwner(TeamMember m) {
    final owners = _store.members.where(
      (x) => x.role == TeamRole.owner && !x.invited,
    );
    if (owners.length == 1 && owners.first.userId == m.userId) {
      throw const RepositoryException(
        'NOT_ALLOWED',
        'Your company needs at least one owner.',
      );
    }
  }

  @override
  Future<void> setMemberRole(String userId, TeamRole role, String key) async {
    final i = _find(userId);
    if (role != TeamRole.owner) _keepAnOwner(_store.members[i]);
    if (role == TeamRole.owner && _store.members[i].email.isEmpty) {
      throw const RepositoryException(
        'INVALID_INPUT',
        'An owner needs an email address, because bills are sent there. '
            'Remove this person and add them again with an email.',
      );
    }
    _store.members[i] = _store.members[i].withRole(role);
  }

  @override
  Future<void> setMemberPhone(String userId, String? phone, String key) async {
    final i = _find(userId);
    _freeNumber(phone, exceptFor: userId);
    _store.members[i] = _store.members[i].withPhone(phone);
  }

  @override
  Future<void> removeMember(String userId, String key) async {
    final i = _find(userId);
    _keepAnOwner(_store.members[i]);
    _store.members.removeAt(i);
  }
}
