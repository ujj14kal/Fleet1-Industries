import 'dart:async';
import 'dart:convert';

import 'package:fleet1_app/core/errors/error_report.dart';
import 'package:fleet1_app/core/errors/reports.dart';
import 'package:fleet1_app/core/models/industry_models.dart';
import 'package:fleet1_app/core/models/order_transporter.dart';
import 'package:fleet1_app/core/models/payment_models.dart';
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

  test('a change says which state of the booking the person saw', () async {
    final repo = build();
    answer = (_) => json({
      ...row(),
      'updated_at': '2026-01-02T03:04:05.123456+00:00',
      'can_edit': true,
    });
    final seen = (await repo.getShipment('s1'))!;
    expect(seen.canEdit, isTrue);
    requests.clear();
    await repo.editBooking(seen, 'q1', 'k1');
    expect(requests.single.url.path, endsWith('/rpc/edit_booking'));
    expect(jsonDecode(requests.single.body), {
      'p_shipment_id': 's1',
      'p_quote_id': 'q1',
      'p_seen': '2026-01-02T03:04:05.123456Z',
      'p_key': 'k1',
    });
  });

  test('a busy server is asked again, with the same key', () async {
    final repo = build();
    http.Response busy() =>
        json({'code': 'PGRST003', 'message': 'Timed out acquiring'}, 504);

    var calls = 0;
    answer = (_) => ++calls < 3 ? busy() : json(row());
    requests.clear();
    expect((await repo.createBooking('q1', 'key-1')).id, 's1');
    expect(requests, hasLength(3));
    expect(requests.map((r) => (jsonDecode(r.body) as Map)['p_key']).toSet(), {
      'key-1',
    });

    // It gives up in the end.
    answer = (_) => busy();
    requests.clear();
    await expectLater(repo.getShipment('s1'), throwsA(anything));
    expect(requests, hasLength(3));

    // A refusal is final, and an action without a key is never repeated.
    answer = (_) => refusal('NOT_ALLOWED', 'No.');
    requests.clear();
    await expectLater(repo.createBooking('q1', 'k'), throwsA(anything));
    expect(requests, hasLength(1));
    answer = (_) => busy();
    requests.clear();
    await expectLater(repo.deleteLocation('l1'), throwsA(anything));
    expect(requests, hasLength(1));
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
        'damage_reports': [
          {
            'id': 'd',
            'shipment_id': 's1',
            'status': 'sent',
            'created_at': '2026-01-02T03:04:05+00:00',
            'packages': [2, 5],
            'photos': ['s1/a.jpg'],
            'note': null,
            'reviewed_at': '2026-01-02T04:04:05+00:00',
          },
        ],
      }),
    );
    final repo = build();
    final (s, h, p, d) = await (
      repo.getShipment('s1'),
      repo.getStatusUpdates('s1'),
      repo.getProof('s1'),
      repo.getDamageReports('s1'),
    ).wait;
    expect(d.single.packages, [2, 5]);
    expect(d.single.photos, ['s1/a.jpg']);
    expect((s!.manufacturerId, h.length, p!.photoPath), ('o1', 1, 's1/p.jpg'));
    expect(requests, hasLength(1));
    await repo.getShipment('s1');
    expect(requests, hasLength(2), reason: 'nothing old is kept');
    answer = (_) => json(row({}));
    expect(await repo.getDamageReports('s1'), isEmpty);
    answer = (_) => refusal('NOT_FOUND', 'Shipment not found.');
    expect(await repo.getShipment('s1'), isNull);
  });

  test('the delivery code, or none', () async {
    final repo = build();
    answer = (_) =>
        json({'code': '012345', 'expires_at': '2026-01-02T03:04:05+00:00'});
    final code = await repo.getDeliveryCode('s1');
    expect((code!.code, code.expiresAt.minute), ('012345', 4));
    expect(requests.last.url.path, '/rest/v1/rpc/get_delivery_code');
    expect(jsonDecode(requests.last.body), {'p_shipment_id': 's1'});
    answer = (_) => json(null);
    expect(await repo.getDeliveryCode('s1'), isNull);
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

  test('orders by transporter: counts, one page, and all trucks', () async {
    answer = (_) => json([
      {
        'id': 't1',
        'transporter_name': 'Sample Roadlines',
        'total': 3,
        'counts': {'waiting': 2, 'delivered': 1, 'something_new': 4},
      },
    ]);
    final all = await build().listOrderTransporters();
    expect(all.single.counts, {OrderState.waiting: 2, OrderState.delivered: 1});

    answer = (_) => json([
      row({'order_state': 'not_delivered', 'transporter_name': 'Sample'}),
    ]);
    final page = await build().listTransporterOrders(
      't1',
      state: OrderState.notDelivered,
      search: 'ab',
    );
    expect(page.items.single.state, OrderState.notDelivered);
    expect(page.items.single.shipment.transporterName, 'Sample');
    expect(jsonDecode(requests.last.body), {
      'p_transporter_id': 't1',
      'p_state': 'not_delivered',
      'p_search': null, // Two letters are too few for the server.
      'p_before': null,
      'p_before_id': null,
      'p_limit': 20,
    });

    answer = (_) => json([
      {
        'truck_id': 'k1',
        'truck_number': 'XX 1',
        'transporter_id': 't1',
        'orders': 300,
        'to': 'Jaipur',
        'recorded_at': null,
      },
    ]);
    final trucks = await build().watchOrderTrucks().first;
    expect(requests.last.url.path, endsWith('/rpc/list_order_trucks'));
    expect((trucks.single.orders, trucks.single.position), (300, null));
  });

  test(
    'GPS: a moving truck is asked for more often than a still one',
    () async {
      var asked = 0;
      Future<int> count(num speed, Duration age) async {
        asked = 0;
        answer = (_) {
          asked++;
          return json({
            'truck_number': 'XX 1',
            'latitude': 23,
            'longitude': 72.5,
            'speed_kmh': speed,
            'heading': 200,
            'remaining_km': null,
            'recorded_at': DateTime.now().subtract(age).toIso8601String(),
          });
        };
        TruckPosition? last;
        final sub = build(
          gpsEvery: const Duration(milliseconds: 60),
        ).watchTruck(ShipmentModel.fromJson(row())).listen((p) => last = p);
        await Future<void>.delayed(const Duration(milliseconds: 700));
        await sub.cancel();
        expect(last!.heading, 200);
        return asked;
      }

      final moving = await count(50, Duration.zero);
      expect(await count(0, Duration.zero), lessThan(moving * 0.7));
      expect(await count(50, const Duration(hours: 1)), lessThan(moving * 0.7));
    },
  );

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
        placeId: 'ChIJ_saved-1',
      ),
    );
    final sent = jsonDecode(requests.single.body);
    expect(sent['p_id'], 'l1');
    expect(sent['p_location'], isNot(contains('id')));
    expect(sent['p_location'], containsPair('place_id', 'ChIJ_saved-1'));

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
    await repo.inviteMember(
      email: '',
      phone: '9876543210',
      fullName: 'N',
      role: TeamRole.viewer,
      key: 'k',
    );
    expect(jsonDecode(requests.last.body), containsPair('phone', '9876543210'));
    await repo.setMemberPhone('u', null, 'k');
    expect(requests.last.url.path, '/rest/v1/rpc/set_member_phone');
    expect(jsonDecode(requests.last.body), {
      'p_user_id': 'u',
      'p_phone': null,
      'p_key': 'k',
    });
    answer = (_) => json([
      {
        'user_id': 'u',
        'full_name': 'N',
        'email': '',
        'role': 'viewer',
        'status': 'active',
        'login_phone': '+919876543210',
        'login_phone_rests': true,
      },
    ]);
    final member = (await repo.listMembers()).single;
    expect((member.phone, member.phoneRests), ('9876543210', true));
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
    // FLEET1 adds the price later, so none has to come.
    answer = (_) => json({
      'quote_id': 'q',
      'expires_at': '2030-01-01T00:00:00Z',
      'price_quote': null,
    });
    expect((await repo.quoteBooking({'quantity': 2})).id, 'q');
    expect(jsonDecode(requests.last.body), {
      'action': 'quote',
      'booking': {'quantity': 2},
    });
    answer = (_) => json({
      'polyline': r'_p~iF~ps|U_ulLnnqC_mqNvxq`@',
      'km': 1400,
      'minutes': 1405,
    });
    final road = await repo.roadRoute('s1');
    expect(jsonDecode(requests.last.body), {
      'action': 'route',
      'shipment_id': 's1',
    });
    await repo.roadRoute('s1', fromTruck: true);
    expect(jsonDecode(requests.last.body), {
      'action': 'route',
      'shipment_id': 's1',
      'live': true,
    });
    answer = (_) => json([
      [28.46, 77],
      [28.5, 77.1],
    ]);
    final taken = await repo.roadTaken('s1');
    expect((taken.last.latitude, taken.last.longitude), (28.5, 77.1));
    expect(requests.last.url.path, endsWith('/rpc/get_truck_trail'));
    expect(road.driveTime, '23 h 25 min');
    expect(
      [for (final p in road.points) (p.latitude, p.longitude)],
      [(38.5, -120.2), (40.7, -120.95), (43.252, -126.453)],
    );
    answer = (_) => refusal('INVALID_INPUT', 'Already there.');
    final count = requests.length;
    await expectLater(repo.listInvoices(), refused('SIGNED_OUT'));
    expect(requests, hasLength(count));
  });

  test(
    'paying: details, and a bank reference that marks nothing paid',
    () async {
      final repo = build();
      answer = (_) => json({
        'bank': null,
        'reference': 'F1TESTTEST2',
        'amount': 150,
        'bills': [
          {
            'id': 'i',
            'number': 'N',
            'shipment_code': 'S',
            'total': 200,
            'left': 150,
          },
        ],
        'claims': [
          {
            'id': 'c',
            'utr': 'U',
            'amount': 5,
            'status': 'not_received',
            'status_note': 'Why',
            'created_at': '2026-01-02T03:04:05+00:00',
          },
        ],
        'can_pay': true,
      });
      final d = await repo.paymentDetails(['i']);
      expect(requests.last.url.path, '/rest/v1/rpc/get_payment_details');
      expect(jsonDecode(requests.last.body), {
        'p_invoice_ids': ['i'],
      });
      expect(
        (d.bank, d.amount, d.bills.single.left, d.canReport),
        (null, 150, 150, true),
      );
      expect(
        (d.claims.single.status, d.claims.single.note),
        (ClaimStatus.notReceived, 'Why'),
      );

      var tries = 0;
      answer = (_) => ++tries == 1 ? json({}, 503) : json({'id': 'c'});
      await repo.reportPayment(['i'], utr: 'UTR1', amount: 150, key: 'k');
      expect(tries, 2, reason: 'sent again with the same key');
      expect(requests.last.url.path, '/rest/v1/rpc/submit_payment_claim');
      expect(jsonDecode(requests.last.body), {
        'p_invoice_ids': ['i'],
        'p_utr': 'UTR1',
        'p_amount': 150,
        'p_key': 'k',
      });
    },
  );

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

  test('the quotation, and what a bill took from it', () async {
    final repo = build(signedIn: true);
    await pumpEventQueue();
    answer = (_) => json({
      'number': 'Q-1',
      'quote_date': '2026-12-05',
      'valid_until': null,
      'contact_name': null,
      'file_path': 'o1/f.pdf',
      'routes': [
        {'from': 'Pune', 'to': 'Mumbai', 'load_type': 'part_load', 'price': 18},
      ],
      'gives_prices': true,
      'gives_details': false,
    });
    final q = (await repo.getQuotation())!;
    expect(requests.last.url.path, endsWith('/rpc/get_company_quotation'));
    expect((q.number, q.routes.single.truck), ('Q-1', 'Part load'));
    expect(q.source!.what, 'Price taken from');
    answer = (_) => json(null);
    expect(await repo.getQuotation(), isNull);

    answer = (_) => http.Response.bytes([1, 2], 200);
    expect(await repo.quotationPdf('o1/f.pdf'), [1, 2]);
    expect(requests.last.url.path, endsWith('/quotations/o1/f.pdf'));

    Future<Invoice?> bill(List<String> gave, Object? quotation) {
      answer = (_) => json({
        'id': 'i',
        'number': 'INV-1',
        'shipment_id': 's',
        'shipment_code': 'SHP-1',
        'total': 1,
        'issued_at': '2026-12-05T00:00:00Z',
        'due_at': '2026-12-20T00:00:00Z',
        'quotation_gave': gave,
        'quotation': quotation,
      });
      return repo.getInvoice('i');
    }

    final both = await bill(['prices', 'details'], {'number': 'Q-1'});
    expect(both!.quotation!.what, 'Price and billing details taken from');
    expect(both.quotation!.number, 'Q-1');
    expect(
      (await bill(['details'], {'number': null}))!.quotation!.numberText,
      'Your quotation',
    );
    expect((await bill([], null))!.quotation, isNull);
  });

  test('FLEET1 hears once what failed, and refusals are counted', () async {
    final heard = errorReporter = ErrorReporter(
      app: 'test',
      url: '',
      key: '',
      version: '',
      refusal: refusalOf,
    );
    addTearDown(() => errorReporter = null);
    final repo = build(timeout: const Duration(milliseconds: 50));
    const id = '0b9f2c3a-1111-4222-8333-444455556666';
    answer = (_) => json({'code': 'PGRST003', 'message': 'no room'}, 504);
    await expectLater(repo.getShipment(id), throwsA(anything));
    expect(requests, hasLength(3));
    expect(
      heard.waiting.single,
      allOf(
        containsPair('what', 'get_shipment'),
        containsPair('code', 'PGRST003'),
        containsPair('booking', id),
        containsPair('times', 1),
        containsPair('expected', false),
      ),
    );
    answer = (_) =>
        json({'code': 'P0001', 'message': 'NOT_ALLOWED', 'details': 'x'}, 400);
    await expectLater(repo.dashboardSummary(), throwsA(anything));
    expect(heard.waiting.last, containsPair('code', 'NOT_ALLOWED'));
    expect(heard.waiting.last, containsPair('expected', true));
    answer = (_) => Completer<http.Response>().future;
    await expectLater(repo.dashboardSummary(), throwsA(anything));
    expect(heard.waiting.last, containsPair('code', 'TIMEOUT'));
    expect(heard.waiting, hasLength(3));

    // An answer the app cannot read.
    answer = (_) => json({'id': 5});
    try {
      await repo.getShipment(id);
      fail('This is no shipment');
    } on TypeError catch (e) {
      expect(errorMessage(e), ErrorReporter.plain);
      expect(heard.waiting.last, containsPair('kind', 'crash'));
    }
  });
}
