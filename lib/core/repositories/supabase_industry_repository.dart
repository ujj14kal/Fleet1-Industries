import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/support/api_requests.dart';
import '../../features/support/support.dart';
import '../models/industry_models.dart';
import '../models/order_transporter.dart';
import '../models/payment_models.dart';
import '../models/place.dart';
import '../models/quotation_models.dart';
import '../models/shipment_model.dart';
import 'backend_call.dart';
import 'industry_repository.dart';
import '../errors/error_report.dart';

typedef _Json = Map<String, dynamic>;
typedef _Query = PostgrestFilterBuilder<PostgrestList>;

/// Calls the functions of Fleet-1/docs/ARCHITECTURE.md, section 5. The server
/// checks every permission and status again.
class SupabaseIndustryRepository implements IndustryRepository {
  SupabaseIndustryRepository(
    this._client, {
    this.timeout = kNetworkTimeout,
    this.gpsEvery = const Duration(seconds: 5),
  });
  final SupabaseClient _client;
  final Duration timeout, gpsEvery;
  static final _random = math.Random();

  static const _locationPage = 100, _mostLocations = 500;

  @override
  late final SupportDesk support = ServerSupport(_rpc);

  @override
  late final ApiDesk orderApi = ServerApiDesk(_rpc);

  void _changed() => industryDataChanged.value++;

  /// One call. [what] names it for FLEET1 when it fails, after the last try.
  Future<T> _call<T>(
    String what,
    Future<T> Function() call, {
    bool repeatable = false,
    Object? booking,
  }) {
    Future<T> once() => backendCall(call, timeout: timeout);
    return noted(
      what,
      () => repeatable ? withRetries(once) : once(),
      booking: booking as String?,
    );
  }

  Future<dynamic> _rpc(String name, [_Json? params]) {
    // Reading, and actions with a request key, which the server does only once.
    final repeatable =
        name.startsWith(RegExp('list_|get_|dashboard_|quote_')) ||
        (params?.containsKey('p_key') ?? false);
    return _call(
      name,
      () async => await _client.rpc(name, params: params),
      repeatable: repeatable,
      booking:
          params?['p_shipment_id'] ??
          (name == 'get_shipment' ? params!['p_id'] : null),
    );
  }

  static _Json _map(dynamic row) => _Json.from(row as Map);
  static List<_Json> _rows(dynamic data) =>
      (data as List? ?? const []).map(_map).toList();
  static DateTime _time(dynamic v) => DateTime.parse(v as String);
  static DateTime? _timeOrNull(dynamic v) => v == null ? null : _time(v);

  /// A full page may have more after it; a shorter one is the last.
  static PageOf<T> _page<T>(
    List<_Json> rows,
    T Function(_Json) read,
    int limit,
  ) => PageOf(
    rows.map(read).toList(),
    rows.length < limit
        ? null
        : PageCursor(_time(rows.last['created_at']), rows.last['id'] as String),
  );

  // ── Booking ──────────────────────────────────────────────
  @override
  Future<BookingQuote> quoteBooking(Map<String, dynamic> booking) async {
    // Checking twice is harmless.
    final q = _map(
      await _maps({'action': 'quote', 'booking': booking}, repeatable: true),
    );
    return BookingQuote(q['quote_id'] as String, _time(q['expires_at']));
  }

  @override
  Future<ShipmentModel> createBooking(String quoteId, String key) async {
    final s = ShipmentModel.fromJson(
      _map(await _rpc('create_booking', {'p_quote_id': quoteId, 'p_key': key})),
    );
    _changed();
    return s;
  }

  @override
  Future<ShipmentModel> editBooking(
    ShipmentModel seen,
    String quoteId,
    String key,
  ) async {
    final s = ShipmentModel.fromJson(
      _map(
        await _rpc('edit_booking', {
          'p_shipment_id': seen.id,
          'p_quote_id': quoteId,
          'p_seen': seen.updatedAt?.toUtc().toIso8601String(),
          'p_key': key,
        }),
      ),
    );
    _changed();
    return s;
  }

  // ── Shipments ────────────────────────────────────────────
  @override
  Future<PageOf<ShipmentModel>> listShipments({
    ShipmentGroup group = ShipmentGroup.all,
    String search = '',
    PageCursor? after,
    int limit = kPageSize,
  }) async {
    final text = search.trim();
    final rows = _rows(
      await _rpc('list_shipments', {
        'p_group': group.name,
        'p_search': text.isEmpty ? null : text,
        'p_before': after?.at.toUtc().toIso8601String(),
        'p_before_id': after?.id,
        'p_limit': limit,
      }),
    );
    return _page(rows, ShipmentModel.fromJson, limit);
  }

  @override
  Future<DashboardSummary> dashboardSummary() async {
    final d = _map(await _rpc('dashboard_summary'));
    int n(String key) => (d[key] as num?)?.toInt() ?? 0;
    return DashboardSummary(
      total: n('total'),
      active: n('active'),
      inTransit: n('in_transit'),
      delivered: n('delivered'),
      pending: n('pending'),
      unread: n('unread'),
      toPay: n('to_pay'),
      overdue: n('overdue'),
      credit: n('credit'),
    );
  }

  /// `get_shipment` answers with history and proof too. Screens ask for those
  /// separately but at the same moment, so they share one request.
  final _open = <String, Future<_Json?>>{};

  Future<_Json?> _shipment(String id) => _open[id] ??= () async {
    try {
      return _map(await _rpc('get_shipment', {'p_id': id}));
    } on RepositoryException catch (e) {
      if (e.code == 'NOT_FOUND') return null;
      rethrow;
    } finally {
      _open.remove(id);
    }
  }();

  @override
  Future<ShipmentModel?> getShipment(String id) async {
    final s = await _shipment(id);
    return s == null ? null : ShipmentModel.fromJson(s);
  }

  @override
  Future<List<StatusUpdate>> getStatusUpdates(String shipmentId) async => _rows(
    (await _shipment(shipmentId))?['history'],
  ).map(StatusUpdate.fromJson).toList();

  @override
  Future<void> savePushPhone(String token) =>
      _rpc('save_push_phone', {'p_token': token});
  @override
  Future<void> forgetPushPhone(String token) =>
      _rpc('forget_push_phone', {'p_token': token});

  @override
  Future<DeliveryCode?> getDeliveryCode(String shipmentId) async {
    final c = await _rpc('get_delivery_code', {'p_shipment_id': shipmentId});
    return c == null ? null : DeliveryCode.fromJson(Map.from(c as Map));
  }

  @override
  Future<DeliveryProof?> getProof(String shipmentId) async {
    final p = (await _shipment(shipmentId))?['proof'];
    return p == null
        ? null
        : DeliveryProof(
            shipmentId: shipmentId,
            receivedBy: p['received_by'] as String,
            deliveredAt: _time(p['created_at']),
            packagesDelivered: (p['packages_delivered'] as num).toInt(),
            otpVerified: p['otp_verified'] as bool,
            remarks: p['remarks'] as String?,
            photoPath: p['photo_path'] as String?,
          );
  }

  @override
  Future<Uint8List> proofPhoto(String path) => _call(
    'proof_photo',
    () => _client.storage.from('delivery-proofs').download(path),
  );

  @override
  Future<List<DamageReport>> getDamageReports(String shipmentId) async => [
    // An older server says nothing about it.
    for (final r in _rows(
      (await _shipment(shipmentId))?['damage_reports'] ?? const [],
    ))
      DamageReport(
        id: r['id'] as String,
        createdAt: _time(r['created_at']),
        packages: [for (final n in r['packages'] as List) (n as num).toInt()],
        photos: [...(r['photos'] as List).cast<String>()],
        note: r['note'] as String?,
      ),
  ];

  @override
  Future<Uint8List> damagePhoto(String path) => _call(
    'damage_photo',
    () => _client.storage.from('damage-photos').download(path),
  );

  @override
  Future<List<PackageTag>> getTags(String shipmentId) async => [
    for (final p in _rows(
      await _rpc('list_packages', {'p_shipment_id': shipmentId}),
    ))
      // FLEET1|<package code>|<total>|<token>
      if ((p['qr_data'] as String?)?.split('|') case [
        _,
        final code,
        _,
        final t,
      ])
        PackageTag(
          shipmentCode: code.substring(0, code.lastIndexOf('-')),
          number: (p['number'] as num).toInt(),
          total: (p['total'] as num).toInt(),
          token: t,
        ),
  ];

  @override
  Stream<void> shipmentChanges(String id) {
    var joined = false;
    late final RealtimeChannel channel;
    late final StreamController<void> out;
    // After a first password is set, the library does not hand the login to the
    // live link itself, and the server then sends nothing.
    unawaited(
      _client.realtime.setAuth(_client.auth.currentSession?.accessToken),
    );
    out = StreamController(
      onListen: () => channel = _client
          .channel('shipment-$id')
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'shipments',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'id',
              value: id,
            ),
            callback: (_) => out.add(null),
          )
          .subscribe((status, error) {
            // The page still asks by itself, only less often.
            if (error != null &&
                status == RealtimeSubscribeStatus.channelError) {
              noteError(error, what: 'live_updates', booking: id);
            }
            if (status != RealtimeSubscribeStatus.subscribed) return;
            // After a dropped link, something may have changed unseen.
            if (joined) out.add(null);
            joined = true;
          }),
      onCancel: () => _client.removeChannel(channel),
    );
    return out.stream;
  }

  /// Asks for the one latest row while the map is on screen. A truck that
  /// stands still is asked for less often. After failures the waits grow and are
  /// partly random, so that phones do not all come back together.
  @override
  Stream<TruckPosition> watchTruck(ShipmentModel s) {
    if (!s.isTrackable) return const Stream.empty();
    return _repeat(() async {
      final p = await _call(
        'get_truck_position',
        booking: s.id,
        () async => await _client.rpc(
          'get_truck_position',
          params: {'p_shipment_id': s.id},
        ),
      );
      if (p == null) {
        throw const RepositoryException(
          RepositoryException.noReport,
          'The truck has not reported yet.',
        );
      }
      return TruckPosition(
        truckNumber: p['truck_number'] as String,
        position: LatLng(
          (p['latitude'] as num).toDouble(),
          (p['longitude'] as num).toDouble(),
        ),
        speedKmh: (p['speed_kmh'] as num?)?.toDouble() ?? 0,
        heading: (p['heading'] as num?)?.toDouble(),
        remainingKm: (p['remaining_km'] as num?)?.toInt(),
        recordedAt: _time(p['recorded_at']),
      );
    }, (truck) => truck.speedKmh >= 5 && !truck.isStale);
  }

  @override
  Future<List<OrderTransporter>> listOrderTransporters() async => [
    for (final row in _rows(await _rpc('list_order_transporters')))
      OrderTransporter.fromJson(row),
  ];

  @override
  Future<PageOf<TransporterOrder>> listTransporterOrders(
    String transporterId, {
    OrderState? state,
    String search = '',
    PageCursor? after,
  }) async {
    final text = search.trim();
    final rows = _rows(
      await _rpc('list_transporter_orders', {
        'p_transporter_id': transporterId,
        'p_state': state?.code,
        'p_search': text.length < 3 ? null : text,
        'p_before': after?.at.toUtc().toIso8601String(),
        'p_before_id': after?.id,
        'p_limit': kPageSize,
      }),
    );
    return _page(
      rows,
      (row) => TransporterOrder(
        ShipmentModel.fromJson(row),
        OrderState.of(row['order_state'] as String?),
      ),
      kPageSize,
    );
  }

  @override
  Stream<List<OrderTruck>> watchOrderTrucks() => _repeat(
    () async => [
      for (final row in _rows(
        await _call(
          'list_order_trucks',
          () async => await _client.rpc('list_order_trucks'),
        ),
      ))
        OrderTruck.fromJson(row),
    ],
    (trucks) => trucks.any((t) => t.isMoving),
  );

  /// Asks again and again while someone listens: every [gpsEvery] when a truck
  /// is [moving], else less often. After failures the waits grow.
  Stream<T> _repeat<T>(Future<T> Function() question, bool Function(T) moving) {
    Timer? next;
    var failures = 0;
    late final StreamController<T> out;
    Future<void> ask() async {
      var wait = gpsEvery * 3;
      try {
        // Not repeated at once: the next question comes soon anyway.
        final answer = await question();
        failures = 0;
        if (out.isClosed) return;
        if (moving(answer)) wait = gpsEvery;
        out.add(answer);
      } catch (e) {
        if (out.isClosed) return;
        out.addError(e);
        if (e is! RepositoryException) {
          wait *= math.min(++failures, 4) * (0.5 + _random.nextDouble());
        } else {
          failures = 0;
        }
        if (e is RepositoryException && e.code == 'INVALID_STATUS') {
          // Delivered or at a hub since the screen opened.
          unawaited(out.close());
          return _changed();
        }
      }
      next = Timer(wait, ask);
    }

    out = StreamController(
      onListen: ask,
      onCancel: () {
        next?.cancel();
        unawaited(out.close());
      },
    );
    return out.stream;
  }

  // ── Billing and notifications: pages read from the tables ─
  String? _organisation, _organisationOf;

  Future<String> _organisationId() async {
    final user = _client.auth.currentUser?.id;
    if (user == null) {
      throw const RepositoryException('SIGNED_OUT', 'Please sign in again.');
    }
    if (_organisationOf != user) {
      final row = await _call(
        'my_company',
        () => _client
            .from('organisation_members')
            .select('organisation_id')
            .eq('user_id', user)
            .single(),
      );
      _organisation = row['organisation_id'] as String;
      _organisationOf = user;
    }
    return _organisation!;
  }

  Future<PageOf<T>> _table<T>(
    String table,
    String columns,
    T Function(_Json) read,
    PageCursor? after, {
    bool ofCompany = true,
    int limit = kPageSize,
    _Query Function(_Query)? where,
  }) async {
    var query = _client.from(table).select('id, created_at, $columns');
    if (where != null) query = where(query);
    // Access rules already limit the rows; naming the company is much faster.
    if (ofCompany) query = query.eq('organisation_id', await _organisationId());
    if (after != null) {
      final at = after.at.toUtc().toIso8601String();
      query = query.or(
        'created_at.lt."$at",and(created_at.eq."$at",id.lt.${after.id})',
      );
    }
    final rows = await _call(
      'list_$table',
      () async => await query
          .order('created_at', ascending: false)
          .order('id', ascending: false)
          .limit(limit),
    );
    return _page(rows, read, limit);
  }

  static const _invoiceColumns =
      'number, shipment_id, shipment_code, total, paid_amount, issued_at, '
      'due_at, paid_at, checking_since, bill_from, bill_to, '
      'quotation_gave, quotation:accepted_quotations(number)';

  static Invoice _invoice(_Json i) => Invoice(
    id: i['id'] as String,
    number: i['number'] as String,
    shipmentId: i['shipment_id'] as String,
    shipmentCode: i['shipment_code'] as String,
    issuedAt: _time(i['issued_at']),
    dueAt: _time(i['due_at']),
    total: (i['total'] as num).toInt(),
    paidAmount: (i['paid_amount'] as num?)?.toInt() ?? 0,
    paidAt: _timeOrNull(i['paid_at']),
    checkingSince: _timeOrNull(i['checking_since']),
    from: BillParty.fromJson(i['bill_from']),
    to: BillParty.fromJson(i['bill_to']),
    quotation: FromQuotation.of(
      number: (i['quotation'] as Map?)?['number'] as String?,
      prices: (i['quotation_gave'] as List?)?.contains('prices') ?? false,
      details: (i['quotation_gave'] as List?)?.contains('details') ?? false,
    ),
  );

  @override
  Future<CompanyQuotation?> getQuotation() async {
    final q = await _rpc('get_company_quotation');
    return q == null ? null : CompanyQuotation.fromJson(_map(q));
  }

  @override
  Future<Uint8List> quotationPdf(String path) => _call(
    'quotation_pdf',
    () => _client.storage.from('quotations').download(path),
  );

  @override
  Future<PageOf<Invoice>> listInvoices({
    InvoiceFilter filter = InvoiceFilter.all,
    String search = '',
    PageCursor? after,
  }) => _table(
    'invoices',
    _invoiceColumns,
    _invoice,
    after,
    where: (q) => _search(
      switch (filter) {
        InvoiceFilter.all => q,
        InvoiceFilter.unpaid => q.isFilter('paid_at', null),
        InvoiceFilter.overdue =>
          q
              .isFilter('paid_at', null)
              .lt('due_at', DateTime.now().toUtc().toIso8601String()),
        InvoiceFilter.paid => q.not('paid_at', 'is', null),
      },
      search,
      ['number', 'shipment_code'],
    ),
  );

  /// Only letters, numbers, spaces and hyphens, so that the text cannot change
  /// the filter.
  static _Query _search(_Query q, String search, List<String> columns) {
    final text = search
        .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N} -]', unicode: true), ' ')
        .trim();
    return text.isEmpty
        ? q
        : q.or([for (final c in columns) '$c.ilike."*$text*"'].join(','));
  }

  Future<Invoice?> _oneInvoice(String column, String value) async {
    final row = await _call(
      'get_invoice',
      () => _client
          .from('invoices')
          .select('id, $_invoiceColumns')
          .eq(column, value)
          .maybeSingle(),
    );
    return row == null ? null : _invoice(row);
  }

  @override
  Future<Invoice?> getInvoice(String id) => _oneInvoice('id', id);

  @override
  Future<Invoice?> getInvoiceForShipment(String shipmentId) =>
      _oneInvoice('shipment_id', shipmentId);

  @override
  Future<PageOf<Payment>> listPayments({
    String search = '',
    int? days,
    PageCursor? after,
  }) => _table(
    'payments',
    'invoice_id, invoice_number, amount, method, gateway_reference, paid_at',
    (p) => Payment(
      id: p['id'] as String,
      invoiceId: p['invoice_id'] as String,
      invoiceNumber: p['invoice_number'] as String,
      method: p['method'] as String? ?? 'Payment',
      reference: p['gateway_reference'] as String,
      amount: (p['amount'] as num).toInt(),
      paidAt: _time(p['paid_at']),
    ),
    after,
    where: (q) => _search(
      days == null
          ? q
          : q.gte(
              'paid_at',
              DateTime.now()
                  .toUtc()
                  .subtract(Duration(days: days))
                  .toIso8601String(),
            ),
      search,
      ['invoice_number', 'gateway_reference'],
    ),
  );

  @override
  Future<PaymentDetails> paymentDetails(List<String> invoiceIds) async {
    final d = _map(
      await _rpc('get_payment_details', {'p_invoice_ids': invoiceIds}),
    );
    final bank = d['bank'] == null ? null : _map(d['bank']);
    return PaymentDetails(
      bank: bank == null
          ? null
          : BankDetails(
              accountName: bank['account_name'] as String,
              accountNumber: bank['account_number'] as String,
              ifsc: bank['ifsc'] as String,
              bankName: bank['bank_name'] as String,
            ),
      reference: d['reference'] as String,
      amount: (d['amount'] as num).toInt(),
      canReport: d['can_pay'] == true,
      bills: [
        for (final b in _rows(d['bills']))
          BillToPay(
            id: b['id'] as String,
            number: b['number'] as String,
            shipmentCode: b['shipment_code'] as String,
            total: (b['total'] as num).toInt(),
            left: (b['left'] as num).toInt(),
          ),
      ],
      claims: [
        for (final c in _rows(d['claims']))
          PaymentClaim(
            id: c['id'] as String,
            utr: c['utr'] as String,
            amount: (c['amount'] as num).toInt(),
            status: switch (c['status']) {
              'received' => ClaimStatus.received,
              'not_received' => ClaimStatus.notReceived,
              'returned' => ClaimStatus.returned,
              'closed' => ClaimStatus.closed,
              _ => ClaimStatus.checking,
            },
            note: c['status_note'] as String?,
            createdAt: _time(c['created_at']),
          ),
      ],
    );
  }

  @override
  Future<void> reportPayment(
    List<String> invoiceIds, {
    required String utr,
    required int amount,
    required String key,
  }) async {
    await _rpc('submit_payment_claim', {
      'p_invoice_ids': invoiceIds,
      'p_utr': utr,
      'p_amount': amount,
      'p_key': key,
    });
    _changed();
  }

  @override
  Future<PageOf<AppNotification>> listNotifications({
    NoticeFilter filter = NoticeFilter.all,
    String search = '',
    PageCursor? after,
  }) => _table(
    'notifications',
    'type, title, body, route, read_at',
    (n) => AppNotification(
      id: n['id'] as String,
      title: n['title'] as String,
      body: n['body'] as String,
      type: n['type'] as String,
      createdAt: _time(n['created_at']),
      route: n['route'] as String?,
      read: n['read_at'] != null,
    ),
    after,
    ofCompany: false,
    where: (q) => _search(
      switch (filter) {
        NoticeFilter.all => q,
        NoticeFilter.unread => q.isFilter('read_at', null),
        _ => q.eq('type', filter.name),
      },
      search,
      ['title', 'body'],
    ),
  );

  @override
  Future<void> markRead([String? id]) async {
    await _rpc('mark_notifications_read', {
      'p_ids': id == null ? null : [id],
    });
    _changed();
  }

  // ── Saved locations ──────────────────────────────────────
  @override
  Future<List<SavedLocation>> listLocations() async {
    final all = <SavedLocation>[];
    PageCursor? after;
    do {
      final page = await _table(
        'locations',
        'type, label, contact_name, phone, address, city, pincode, place_id, '
            'instructions, state',
        SavedLocation.fromJson,
        after,
        limit: _locationPage,
      );
      all.addAll(page.items);
      after = page.next;
    } while (after != null && all.length < _mostLocations);
    return all;
  }

  @override
  Future<void> saveLocation(SavedLocation l) => _rpc('save_location', {
    'p_id': l.id,
    'p_location': l.toJson()..remove('id'),
  });

  @override
  Future<void> deleteLocation(String id) =>
      _rpc('delete_location', {'p_id': id});

  // ── Google Maps, through the `maps` function ─────────────
  Future<dynamic> _maps(Map<String, Object?> body, {bool repeatable = false}) =>
      _call(
        'maps',
        repeatable: repeatable,
        booking: body['shipment_id'],
        () async => (await _client.functions.invoke('maps', body: body)).data,
      );

  @override
  Future<List<PlaceMatch>> searchPlaces(String text, String session) async => [
    for (final p in _rows(
      await _maps({'action': 'search', 'text': text, 'session': session}),
    ))
      PlaceMatch(
        p['id'] as String,
        p['title'] as String,
        p['detail'] as String,
      ),
  ];

  @override
  Future<PickedPlace> getPlace(String id, String session) async {
    final p = await _maps({
      'action': 'place',
      'place_id': id,
      'session': session,
    });
    return PickedPlace(
      placeId: id,
      address: p['address'] as String,
      pincode: p['pincode'] as String,
      city: p['city'] as String?,
      state: p['state'] as String?,
    );
  }

  @override
  Future<RoadRoute> roadRoute(
    String shipmentId, {
    bool fromTruck = false,
  }) async {
    final r = await _maps({
      'action': 'route',
      'shipment_id': shipmentId,
      if (fromTruck) 'live': true,
    });
    return RoadRoute(
      thinLine(decodePolyline(r['polyline'] as String)),
      (r['km'] as num).toInt(),
      (r['minutes'] as num).toInt(),
    );
  }

  @override
  Future<List<LatLng>> roadTaken(String shipmentId) async => [
    for (final p
        in await _rpc('get_truck_trail', {'p_shipment_id': shipmentId}) as List)
      LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()),
  ];

  // ── Team ─────────────────────────────────────────────────
  @override
  Future<List<TeamMember>> listMembers() async => [
    for (final m in _rows(await _rpc('list_members')))
      TeamMember(
        userId: m['user_id'] as String,
        fullName: m['full_name'] as String? ?? m['email'] as String,
        email: m['email'] as String,
        phone: (m['login_phone'] as String?)?.replaceFirst('+91', ''),
        phoneRests: m['login_phone_rests'] == true,
        role: TeamRole.values.byName(m['role'] as String),
        invited: m['status'] == 'invited',
      ),
  ];

  @override
  Future<void> inviteMember({
    required String email,
    String phone = '',
    required String fullName,
    required TeamRole role,
    required String key,
  }) => _call(
    'invite_member',
    () => _client.functions.invoke(
      'invite_member',
      body: {
        'email': email.trim().toLowerCase(),
        if (phone.isNotEmpty) 'phone': phone,
        'full_name': fullName.trim(),
        'role': role.name,
        'key': key,
      },
    ),
  );

  @override
  Future<void> setMemberRole(String userId, TeamRole role, String key) => _rpc(
    'set_member_role',
    {'p_user_id': userId, 'p_role': role.name, 'p_key': key},
  );

  @override
  Future<void> setMemberPhone(String userId, String? phone, String key) => _rpc(
    'set_member_phone',
    {'p_user_id': userId, 'p_phone': phone, 'p_key': key},
  );

  @override
  Future<void> removeMember(String userId, String key) =>
      _rpc('remove_member', {'p_user_id': userId, 'p_key': key});
}
