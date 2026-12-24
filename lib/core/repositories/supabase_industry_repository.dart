import 'dart:async';
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/industry_models.dart';
import '../models/place.dart';
import '../models/price_quote.dart';
import '../models/shipment_model.dart';
import 'backend_call.dart';
import 'industry_repository.dart';

typedef _Json = Map<String, dynamic>;
typedef _Query = PostgrestFilterBuilder<PostgrestList>;

/// Calls the functions of Fleet-1/docs/ARCHITECTURE.md, section 5. The server
/// checks every permission, price and status again.
class SupabaseIndustryRepository implements IndustryRepository {
  SupabaseIndustryRepository(
    this._client, {
    this.timeout = kNetworkTimeout,
    this.gpsEvery = const Duration(seconds: 15),
  });
  final SupabaseClient _client;
  final Duration timeout, gpsEvery;

  static const _locationPage = 100, _mostLocations = 500;

  void _changed() => industryDataChanged.value++;

  Future<T> _call<T>(Future<T> Function() call) =>
      backendCall(call, timeout: timeout);

  Future<dynamic> _rpc(String name, [_Json? params]) =>
      _call(() async => await _client.rpc(name, params: params));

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
    final q = _map(await _rpc('quote_booking', {'p_booking': booking}));
    return BookingQuote(
      q['quote_id'] as String,
      PriceQuote.fromJson(_map(q['price_quote'])),
      _time(q['expires_at']),
    );
  }

  @override
  Future<ShipmentModel> createBooking(String quoteId, String key) async {
    final s = ShipmentModel.fromJson(
      _map(await _rpc('create_booking', {'p_quote_id': quoteId, 'p_key': key})),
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
      monthSpend: n('month_spend'),
      toPay: n('to_pay'),
      overdue: n('overdue'),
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
  Future<Uint8List> proofPhoto(String path) =>
      _call(() => _client.storage.from('delivery-proofs').download(path));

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
          .subscribe((status, _) {
            if (status != RealtimeSubscribeStatus.subscribed) return;
            // After a dropped link, something may have changed unseen.
            if (joined) out.add(null);
            joined = true;
          }),
      onCancel: () => _client.removeChannel(channel),
    );
    return out.stream;
  }

  @override
  Stream<TruckPosition> watchTruck(ShipmentModel s) {
    if (!s.isTrackable) return const Stream.empty();
    Timer? next;
    late final StreamController<TruckPosition> out;
    Future<void> ask() async {
      try {
        final p = await _rpc('get_truck_position', {'p_shipment_id': s.id});
        if (out.isClosed) return;
        if (p == null) throw const RepositoryException('NOT_FOUND', 'No GPS.');
        out.add(
          TruckPosition(
            truckNumber: p['truck_number'] as String,
            position: LatLng(
              (p['latitude'] as num).toDouble(),
              (p['longitude'] as num).toDouble(),
            ),
            speedKmh: (p['speed_kmh'] as num?)?.toDouble() ?? 0,
            heading: p['heading'] is num
                ? (p['heading'] as num).toDouble()
                : null,
            remainingKm: (p['remaining_km'] as num?)?.toInt(),
            recordedAt: _time(p['recorded_at']),
          ),
        );
      } catch (e) {
        if (out.isClosed) return;
        out.addError(e);
        if (e is RepositoryException && e.code == 'INVALID_STATUS') {
          // Delivered or at a hub since the screen opened.
          unawaited(out.close());
          return _changed();
        }
      }
      next = Timer(gpsEvery, ask);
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
      () async => await query
          .order('created_at', ascending: false)
          .order('id', ascending: false)
          .limit(limit),
    );
    return _page(rows, read, limit);
  }

  static const _invoiceColumns =
      'number, shipment_id, shipment_code, total, issued_at, due_at, paid_at';

  static Invoice _invoice(_Json i) => Invoice(
    id: i['id'] as String,
    number: i['number'] as String,
    shipmentId: i['shipment_id'] as String,
    shipmentCode: i['shipment_code'] as String,
    issuedAt: _time(i['issued_at']),
    dueAt: _time(i['due_at']),
    total: (i['total'] as num).toInt(),
    paidAt: _timeOrNull(i['paid_at']),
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
    where: (q) => _search(q, search, ['invoice_number', 'gateway_reference']),
  );

  /// Needs a payment gateway. Only its server may mark an invoice as paid.
  @override
  Future<Payment> payInvoice(String invoiceId, String method) async =>
      throw const RepositoryException(
        'NOT_ALLOWED',
        'Paying in the app is not available yet. Please contact FLEET1.',
      );

  @override
  Future<PageOf<AppNotification>> listNotifications({
    NoticeFilter filter = NoticeFilter.all,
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
    where: (q) => switch (filter) {
      NoticeFilter.all => q,
      NoticeFilter.unread => q.isFilter('read_at', null),
      _ => q.eq('type', filter.name),
    },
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
        'type, label, contact_name, phone, address, city, pincode',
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
  Future<dynamic> _maps(Map<String, Object?> body) => _call(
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
      address: p['address'] as String,
      pincode: p['pincode'] as String,
      city: p['city'] as String?,
    );
  }

  @override
  Future<RoadRoute> roadRoute(String shipmentId) async {
    final r = await _maps({'action': 'route', 'shipment_id': shipmentId});
    return RoadRoute(
      thinLine(decodePolyline(r['polyline'] as String)),
      (r['km'] as num).toInt(),
      (r['minutes'] as num).toInt(),
    );
  }

  // ── Team ─────────────────────────────────────────────────
  @override
  Future<List<TeamMember>> listMembers() async => [
    for (final m in _rows(await _rpc('list_members')))
      TeamMember(
        userId: m['user_id'] as String,
        fullName: m['full_name'] as String? ?? m['email'] as String,
        email: m['email'] as String,
        role: TeamRole.values.byName(m['role'] as String),
        invited: m['status'] == 'invited',
      ),
  ];

  @override
  Future<void> inviteMember({
    required String email,
    required String fullName,
    required TeamRole role,
    required String key,
  }) => _call(
    () => _client.functions.invoke(
      'invite_member',
      body: {
        'email': email.trim().toLowerCase(),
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
  Future<void> removeMember(String userId, String key) =>
      _rpc('remove_member', {'p_user_id': userId, 'p_key': key});
}
