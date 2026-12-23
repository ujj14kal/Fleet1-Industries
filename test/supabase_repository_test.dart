import 'dart:async';
import 'dart:convert';

import 'package:fleet1_app/core/models/industry_models.dart';
import 'package:fleet1_app/core/models/shipment_model.dart';
import 'package:fleet1_app/core/repositories/industry_repository.dart';
import 'package:fleet1_app/core/repositories/supabase_industry_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Checks the requests against section 5 of the contract. Nothing leaves the
/// computer: the web client is a stand-in.
void main() {
  final requests = <http.Request>[];
  late FutureOr<http.Response> Function(http.Request) answer;

  http.Response json(Object? body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );
  http.Response refusal(String code, String details) =>
      json({'code': 'P0001', 'message': code, 'details': details}, 400);

  Map<String, dynamic> row([Map<String, dynamic> more = const {}]) => {
    'id': 's1',
    'shipment_code': 'SHP-1',
    'organisation_id': 'o1',
    'status': 'in_transit_to_receiver',
    'truck_number': 'XX 1',
    'quantity': 3,
    'created_at': '2026-01-02T03:04:05.123456+00:00',
    ...more,
  };

  SupabaseIndustryRepository build({
    Duration? timeout,
    Duration? gpsEvery,
    bool signedIn = false,
  }) {
    final client = SupabaseClient(
      'http://localhost',
      'test-key',
      httpClient: MockClient((r) async {
        requests.add(r);
        final reply = await answer(r);
        return http.Response.bytes(
          reply.bodyBytes,
          reply.statusCode,
          headers: reply.headers,
          request: r,
        );
      }),
    );
    addTearDown(client.dispose);
    if (signedIn) {
      String part(Object o) =>
          base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
      client.auth.recoverSession(
        jsonEncode({
          'access_token':
              '${part({'alg': 'none'})}.${part({'exp': 4102444800, 'sub': 'u1'})}.x',
          'token_type': 'bearer',
          'refresh_token': 'invented',
          'user': {
            'id': 'u1',
            'aud': 'authenticated',
            'app_metadata': <String, dynamic>{},
            'user_metadata': <String, dynamic>{},
            'created_at': '2026-01-01T00:00:00Z',
          },
        }),
      );
    }
    return SupabaseIndustryRepository(
      client,
      timeout: timeout ?? const Duration(seconds: 15),
      gpsEvery: gpsEvery ?? const Duration(seconds: 15),
    );
  }

  setUp(() {
    requests.clear();
    answer = (_) => json(row());
  });

  Matcher refused(String code, [Object? message]) => throwsA(
    isA<RepositoryException>()
        .having((e) => e.code, 'code', code)
        .having((e) => e.message, 'message', message ?? isNotEmpty),
  );

  test('a list page continues after the exact last row', () async {
    answer = (_) => json([
      row(),
      row({'id': 's2'}),
    ]);
    final repo = build();
    final first = await repo.listShipments(limit: 2, search: ' abc ');
    expect(first.items, hasLength(2));
    await repo.listShipments(limit: 2, after: first.next);
    expect(jsonDecode(requests.first.body)['p_search'], 'abc');
    expect(jsonDecode(requests.last.body), {
      'p_group': 'all',
      'p_search': null,
      'p_before': '2026-01-02T03:04:05.123456Z',
      'p_before_id': 's2',
      'p_limit': 2,
    });
    expect((await repo.listShipments(limit: 3)).next, isNull);
  });

  test('a retry sends the same key; a lost reply is not a refusal', () async {
    final repo = build();
    answer = (_) => throw http.ClientException('gone');
    await expectLater(
      repo.createBooking('q1', 'k1'),
      throwsA(isNot(isA<RepositoryException>())),
    );
    answer = (_) => json(row());
    expect((await repo.createBooking('q1', 'k1')).id, 's1');
    expect(requests.map((r) => r.body).toSet(), hasLength(1));
  });

  test('refusals are shown in words, faults and timeouts are not', () async {
    final repo = build(timeout: const Duration(milliseconds: 50));
    answer = (_) => refusal('INVALID_INPUT', 'Say it better.');
    await expectLater(
      repo.quoteBooking({}),
      refused('INVALID_INPUT', 'Say it better.'),
    );
    answer = (_) => refusal('NO_RATE', 'internal words');
    await expectLater(
      repo.quoteBooking({}),
      refused('NO_RATE', contains('contact FLEET1')),
    );
    answer = (_) => json({'message': 'boom', 'code': 'XX000'}, 500);
    await expectLater(
      repo.dashboardSummary(),
      throwsA(isA<PostgrestException>()),
    );
    answer = (_) => Completer<http.Response>().future;
    await expectLater(
      repo.dashboardSummary(),
      throwsA(isA<TimeoutException>()),
    );
  });

  test('one request serves a shipment, its history and its proof', () async {
    answer = (_) => json(
      row({
        'history': [
          {
            'id': 'h',
            'shipment_id': 's1',
            'status': 'pending',
            'note': null,
            'city': null,
            'updated_by': null,
            'created_at': '2026-01-02T03:04:05+00:00',
          },
        ],
        'proof': {
          'received_by': 'R',
          'packages_delivered': 3,
          'otp_verified': true,
          'remarks': null,
          'photo_path': 's1/p.jpg',
          'created_at': '2026-01-02T03:04:05+00:00',
        },
      }),
    );
    final repo = build();
    final (s, h, p) = await (
      repo.getShipment('s1'),
      repo.getStatusUpdates('s1'),
      repo.getProof('s1'),
    ).wait;
    expect((s!.manufacturerId, h.length, p!.photoPath), ('o1', 1, 's1/p.jpg'));
    expect(requests, hasLength(1));
    await repo.getShipment('s1');
    expect(requests, hasLength(2), reason: 'nothing old is kept');
    answer = (_) => refusal('NOT_FOUND', 'Shipment not found.');
    expect(await repo.getShipment('s1'), isNull);
  });

  test('QR labels are the ones the server made', () async {
    const qr = 'FLEET1|SHP-ZST7XR8Z-001|2|7KQM2XHD';
    answer = (_) => json([
      {'number': 1, 'total': 2, 'qr_data': qr},
    ]);
    final tag = (await build().getTags('s1')).single;
    expect((tag.qrData, tag.printedCode), (qr, 'Code 7KQM-2XHD'));
  });

  test('GPS: asks again, survives a gap, stops when it has arrived', () async {
    final replies = [
      json({
        'truck_number': 'XX 1',
        'latitude': 23,
        'longitude': 72.5,
        'speed_kmh': null,
        'remaining_km': null,
        'recorded_at': '2026-01-02T03:04:05+00:00',
      }),
      json(null),
      refusal('INVALID_STATUS', 'Arrived.'),
    ];
    answer = (_) => replies.removeAt(0);
    final before = industryDataChanged.value;
    final seen = <Object>[];
    final done = Completer<void>();
    build(gpsEvery: const Duration(milliseconds: 5))
        .watchTruck(ShipmentModel.fromJson(row()))
        .listen(seen.add, onError: seen.add, onDone: done.complete);
    await done.future;
    expect(seen.map((e) => e is TruckPosition), [true, false, false]);
    expect((seen.first as TruckPosition).remainingKm, isNull);
    expect(industryDataChanged.value, before + 1);
    expect(requests, hasLength(3));
    final hub = ShipmentModel.fromJson(row({'status': 'at_hub'}));
    expect(await build().watchTruck(hub).isEmpty, isTrue);
  });

  test('GPS: leaving the map stops the requests', () async {
    answer = (_) => json(null);
    final sub = build(
      gpsEvery: const Duration(milliseconds: 5),
    ).watchTruck(ShipmentModel.fromJson(row())).listen((_) {}, onError: (_) {});
    await Future<void>.delayed(const Duration(milliseconds: 30));
    await sub.cancel();
    // One request may already have been on its way.
    await Future<void>.delayed(const Duration(milliseconds: 10));
    final count = requests.length;
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(requests, hasLength(count));
  });

  test('locations, team and payment', () async {
    final repo = build();
    answer = (_) => json({});
    await repo.saveLocation(
      const SavedLocation(
        id: 'l1',
        label: 'L',
        type: 'pickup',
        contactName: 'C',
        phone: '9000000001',
        address: 'A',
        city: 'Delhi',
        pincode: '',
      ),
    );
    final sent = jsonDecode(requests.single.body);
    expect(sent['p_id'], 'l1');
    expect(sent['p_location'], isNot(contains('id')));

    await repo.inviteMember(
      email: ' New@Example.test ',
      fullName: ' N ',
      role: TeamRole.viewer,
      key: 'k',
    );
    expect(requests.last.url.path, '/functions/v1/invite_member');
    expect(jsonDecode(requests.last.body), {
      'email': 'new@example.test',
      'full_name': 'N',
      'role': 'viewer',
      'key': 'k',
    });
    answer = (_) => refusal('INVALID_INPUT', 'Already there.');
    await expectLater(
      repo.inviteMember(
        email: 'a@b.c',
        fullName: 'N',
        role: TeamRole.viewer,
        key: 'k',
      ),
      refused('INVALID_INPUT', 'Already there.'),
    );
    answer = (_) => json([
      {'id': 'p', 'title': 'Plot 5', 'detail': 'Gurugram'},
    ]);
    expect((await repo.searchPlaces('plot', 'k')).single.title, 'Plot 5');
    expect(requests.last.url.path, '/functions/v1/maps');
    expect(jsonDecode(requests.last.body), {
      'action': 'search',
      'text': 'plot',
      'session': 'k',
    });
    answer = (_) => json({
      'polyline': r'_p~iF~ps|U_ulLnnqC_mqNvxq`@',
      'km': 1400,
      'minutes': 1405,
    });
    final road = await repo.roadRoute('s1');
    expect(road.driveTime, '23 h 25 min');
    expect(
      [for (final p in road.points) (p.latitude, p.longitude)],
      [(38.5, -120.2), (40.7, -120.95), (43.252, -126.453)],
    );
    answer = (_) => refusal('INVALID_INPUT', 'Already there.');
    final count = requests.length;
    await expectLater(repo.payInvoice('i', 'UPI'), refused('NOT_ALLOWED'));
    await expectLater(repo.listInvoices(), refused('SIGNED_OUT'));
    expect(requests, hasLength(count), reason: 'the app never marks as paid');
  });

  test('filters and searches are done by the server', () async {
    answer = (r) => json(
      r.url.path.endsWith('/organisation_members')
          ? {'organisation_id': 'o1'}
          : [],
    );
    final repo = build(signedIn: true);
    // Without waiting for the network: the session is still valid.
    await pumpEventQueue();
    Future<Map<String, List<String>>> sent(
      Future<Object?> Function() ask,
    ) async {
      requests.clear();
      await ask();
      return requests.last.url.queryParametersAll;
    }

    final after = PageCursor(DateTime.utc(2026), 'x');
    var q = await sent(
      () => repo.listInvoices(
        filter: InvoiceFilter.overdue,
        search: ' SHP-1",id.gt.0) ',
        after: after,
      ),
    );
    expect(q['paid_at'], ['is.null']);
    expect(q['due_at']!.single, startsWith('lt.'));
    // The page and the search are both asked for, and the text stays text.
    expect(q['or'], hasLength(2));
    expect(
      q['or']!.first,
      '(number.ilike."*SHP-1  id gt 0*",shipment_code.ilike."*SHP-1  id gt 0*")',
    );
    q = await sent(() => repo.listInvoices(filter: InvoiceFilter.paid));
    expect(q['paid_at'], ['not.is.null']);
    q = await sent(() => repo.listInvoices());
    expect(q.containsKey('or') || q.containsKey('paid_at'), isFalse);
    q = await sent(() => repo.listPayments(search: 'INV-7'));
    expect(q['or']!.single, contains('invoice_number.ilike."*INV-7*"'));
    q = await sent(() => repo.listNotifications(filter: NoticeFilter.unread));
    expect(q['read_at'], ['is.null']);
    q = await sent(() => repo.listNotifications(filter: NoticeFilter.billing));
    expect(q['type'], ['eq.billing']);
  });
}
