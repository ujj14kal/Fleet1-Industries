import 'package:fleet1_app/design/design.dart';
import 'package:fleet1_app/features/support/support.dart';
import 'package:fleet1_app/features/support/support_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Help inside the app. The same test is in both apps, as the screens are.
void main() {
  late SampleSupport desk;
  late GoRouter router;
  late ValueNotifier<int> fresh;
  var offline = false;

  Future<void> show(
    WidgetTester tester,
    String path, {
    double letters = 1,
    Size size = const Size(360, 740),
    Map<String, Object> kept = const {},
    bool agreed = true,
  }) async {
    var keys = 0;
    offline = false;
    SharedPreferences.setMockInitialValues(kept);
    fresh = ValueNotifier(0);
    desk = SampleSupport(
      reach: () async => offline ? throw 'No internet' : null,
    );
    router = GoRouter(
      initialLocation: path,
      routes: [
        for (final p in ['/x/profile', '/x/shipment/:id'])
          GoRoute(path: p, builder: (_, s) => Text('page ${s.uri.path}')),
        ...supportRoutes(
          '/x',
          (_) => SupportKit(
            desk: desk,
            home: '/x',
            newKey: () => 'key${keys++}',
            errorText: (e) => '$e',
            fresh: fresh,
            person: 'p1',
            signedInAs: 'Asha, Test Company',
            email: 'me@example.com',
            agreed: agreed,
            bookings: () async => const [
              (
                id: 's1',
                code: 'SHP-1',
                route: 'Jaipur to Pune',
                status: 'delivered',
              ),
            ],
          ),
        ),
      ],
    );
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = letters;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.tap(f);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('ask, read the answer, and mark it solved', (tester) async {
    await show(tester, '/x/support');
    expect(find.text('No issues yet'), findsOneWidget);
    await press(tester, find.text('Report an issue'));

    await press(tester, find.text('Send to FLEET1'));
    expect(find.text('Choose what it is about.'), findsOneWidget);
    await press(tester, find.text('Bill or payment'));
    await tester.enterText(
      find.byType(TextField).first,
      'Was my payment received?',
    );
    await press(tester, find.text('Send to FLEET1'));

    expect(find.text('Was my payment received?'), findsOneWidget);
    expect(find.text('Waiting for FLEET1'), findsOneWidget);
    expect(find.text('FLEET1 has your issue'), findsOneWidget);
    final issue = (await desk.list()).single;
    expect(find.textContaining('The number is ${issue.code}'), findsOneWidget);
    final id = issue.id;
    desk.answer(id, 'Yes, thank you.');
    // It appears by itself.
    await tester.pump(const Duration(seconds: 16));
    await tester.pump();
    expect(find.text('Yes, thank you.'), findsOneWidget);
    await press(tester, find.text('My problem is solved'));
    expect((await desk.get(id)).status, SupportStatus.solved);

    router.pop();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Your issues'), findsOneWidget);
    expect(find.text('Solved'), findsOneWidget);
  });

  testWidgets('before the terms: a question, with an email for the answer', (
    tester,
  ) async {
    await show(tester, '/x/support/new', agreed: false);
    expect(find.text('Need help?'), findsOneWidget);
    expect(find.text('Which booking?'), findsNothing);
    expect(find.text('Signed in as Asha, Test Company'), findsOneWidget);
    final email = find.byType(TextField).last;
    expect(tester.widget<TextField>(email).controller!.text, 'me@example.com');
    await tester.enterText(find.byType(TextField).first, 'Who pays?');
    await tester.enterText(email, '');
    await tester.pump();
    expect(find.textContaining('only in this app'), findsOneWidget);
    await tester.enterText(email, 'other@');
    await tester.pump();
    expect(find.text('The answer also comes to this email.'), findsOneWidget);
    await press(tester, find.text('Send to FLEET1'));
    expect(find.textContaining('or leave it empty'), findsOneWidget);
    expect(await desk.list(), isEmpty);

    // What was typed stays when the page is opened again.
    router.go('/x/profile');
    await tester.pumpAndSettle();
    router.go('/x/support/new');
    await tester.pumpAndSettle();
    expect(find.text('other@'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'other@example.com');
    await press(tester, find.text('Send to FLEET1'));
    expect((await desk.list()).single.topic, SupportTopic.terms);
    expect(
      find.textContaining('The answer comes here and to other@example.com.'),
      findsOneWidget,
    );
  });

  testWidgets('offline: nothing typed is lost, nothing is sent twice', (
    tester,
  ) async {
    await show(tester, '/x/support/new?shipment=s1&code=SHP-1&state=at_hub');
    expect(find.text('About SHP-1'), findsOneWidget);
    expect(find.text('Late pickup'), findsNothing);
    await press(tester, find.text('Late delivery'));
    await tester.enterText(find.byType(TextField).first, 'Where is it?');
    offline = true;
    await press(tester, find.text('Send to FLEET1'));
    expect(find.textContaining('Not sent yet. No internet'), findsOneWidget);

    // The page was left, and opened again.
    router.go('/x/profile');
    await tester.pumpAndSettle();
    router.go('/x/support/new?shipment=s1&code=SHP-1&state=at_hub');
    await tester.pumpAndSettle();
    expect(find.text('Where is it?'), findsOneWidget);
    offline = false;
    final send = find.text('Send to FLEET1');
    await tester.ensureVisible(send);
    await tester.tap(send);
    await tester.tap(send);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    final r = (await desk.list()).single;
    expect((r.shipmentId, r.topic), ('s1', SupportTopic.lateDelivery));

    await tester.enterText(find.byType(TextField).first, 'Hello?');
    offline = true;
    await press(tester, find.text('Send'));
    expect(find.text('Hello?'), findsOneWidget);
    offline = false;
    await press(tester, find.text('Send'));
    expect((await desk.get(r.id)).messages.length, 2);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('an answer that got lost: the same issue is not made twice', (
    tester,
  ) async {
    await show(tester, '/x/support/new?shipment=s1&code=SHP-1&state=pending');
    final real = desk;
    desk = _LostAnswer(real);
    router.go('/x/profile');
    await tester.pumpAndSettle();
    router.go('/x/support/new?shipment=s1&code=SHP-1&state=pending');
    await tester.pumpAndSettle();
    await press(tester, find.text('Late pickup'));
    await tester.enterText(find.byType(TextField).first, 'No truck here');
    await press(tester, find.text('Send to FLEET1'));
    expect(find.textContaining('Not sent yet'), findsOneWidget);
    expect((await real.list()).length, 1);
    router.go('/x/profile');
    await tester.pumpAndSettle();
    router.go('/x/support/new?shipment=s1&code=SHP-1&state=pending');
    await tester.pumpAndSettle();
    await press(tester, find.text('Send to FLEET1'));
    expect((await real.list()).length, 1);
    expect(find.text('FLEET1 has your issue'), findsOneWidget);

    // Sent, so the next form is empty and shows what was reported.
    router.go('/x/support/new?shipment=s1&code=SHP-1&state=pending');
    await tester.pumpAndSettle();
    expect(find.text('Your issues'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      isEmpty,
    );
  });

  testWidgets('from the profile a booking can be picked', (tester) async {
    await show(tester, '/x/support/new');
    expect(find.text('Damaged or missing goods'), findsNothing);
    await press(tester, find.text('Which booking?'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SHP-1'));
    await tester.pumpAndSettle();
    expect(find.text('SHP-1, Jaipur to Pune'), findsOneWidget);
    await press(tester, find.text('Damaged or missing goods'));
    await tester.enterText(find.byType(TextField).first, 'Two boxes are wet');
    await press(tester, find.text('Send to FLEET1'));
    final r = (await desk.list()).single;
    expect((r.shipmentId, r.topic), ('s1', SupportTopic.goods));
  });

  test('every state has fitting choices, and no closed ones', () {
    for (final state in [
      null,
      'pending',
      'assigned',
      'picked_up',
      'in_transit_to_transporter',
      'at_hub',
      'delivered',
      'cancelled',
    ]) {
      final all = SupportTopic.fitting(state);
      expect(all.last, SupportTopic.other);
      expect(all, isNot(contains(SupportTopic.cancel)));
      expect(all, isNot(contains(SupportTopic.api)));
    }
    for (final t in SupportTopic.values) {
      expect(SupportTopic.parse(t.code), t);
    }
    expect(SupportTopic.parse('something_new'), SupportTopic.other);
    expect(SupportTopic.latePickup.code, 'late_pickup');
  });

  testWidgets('the server\'s notification opens the conversation', (
    tester,
  ) async {
    await show(tester, '/x/profile');
    final r = await desk.open(SupportTopic.app, 'It stops', key: 'k');
    router.push('/x/support/${r.id}');
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('It stops'), findsOneWidget);
    desk.answer(r.id, 'Please update.');
    fresh.value++;
    await tester.pump();
    await tester.pump();
    expect(find.text('Please update.'), findsOneWidget);
  });

  testWidgets('a long list is turned five at a time', (tester) async {
    await show(tester, '/x/profile', size: const Size(360, 3000));
    for (var i = 1; i <= 43; i++) {
      await desk.open(SupportTopic.other, 'Question $i.', key: 'k$i');
    }
    router.go('/x/support');
    await tester.pumpAndSettle();
    expect(find.text('Question 43.'), findsOneWidget);
    expect(find.text('Question 38.'), findsNothing);
    expect(find.text('1–5 of 20+'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await press(tester, find.text('See next'));
    }
    expect(find.text('Question 28.'), findsOneWidget);
    // News keeps the place.
    fresh.value++;
    await tester.pumpAndSettle();
    expect(find.text('Question 28.'), findsOneWidget);
    offline = true;
    for (var i = 0; i < 4; i++) {
      await press(tester, find.text('See next'));
    }
    offline = false;
    for (var i = 0; i < 8; i++) {
      await press(tester, find.text('See next'));
    }
    expect(find.text('41–43 of 43'), findsOneWidget);
    expect(find.text('Question 1.'), findsOneWidget);
    await press(tester, find.text('Answered'));
    expect(find.text('Nothing matches'), findsOneWidget);
  });

  testWidgets('more than five: search and states appear', (tester) async {
    await show(tester, '/x/profile', size: const Size(360, 3000));
    for (var i = 1; i <= 5; i++) {
      await desk.open(SupportTopic.other, 'Question $i', key: 'k$i');
    }
    router.go('/x/support');
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Search'), findsNothing);
    final r = await desk.open(SupportTopic.app, 'A zebra', key: 'k6');
    desk.answer(r.id, 'Which giraffe?');
    fresh.value++;
    await tester.pumpAndSettle();
    expect(find.byType(TextField).first, findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'ZEBRA');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(find.text('Which giraffe?'), findsOneWidget);
    expect(find.textContaining('Question'), findsNothing);
    await press(tester, find.text('Solved'));
    expect(find.text('Nothing matches'), findsOneWidget);
    await press(tester, find.text('Show all'));
    expect(find.textContaining('Question'), findsNWidgets(4));
    expect(find.text('1–5 of 6'), findsOneWidget);
    await press(tester, find.text('See next'));
    expect(find.textContaining('Question'), findsOneWidget);
    await press(tester, find.text('Back'));
    offline = true;
    await press(tester, find.text('Waiting'));
    expect(find.text('This did not load'), findsOneWidget);
    offline = false;
    await press(tester, find.text('Try again'));
    expect(find.textContaining('Question'), findsNWidgets(5));
    expect(find.text('Which giraffe?'), findsNothing);
  });

  for (final (size, letters) in [
    (const Size(320, 568), 2.0),
    (const Size(360, 740), 1.6),
    (const Size(800, 1280), 1.0),
  ]) {
    testWidgets('fits ${size.width} wide, letters x$letters', (tester) async {
      await show(tester, '/x/support', size: size, letters: letters);
      final r = await desk.open(
        SupportTopic.app,
        'Long words: ${'Thiruvananthapuram' * 6} and more of them. ' * 3,
        shipmentId: 's1',
        key: 'k',
      );
      desk.answer(r.id, 'An answer. ' * 40);
      for (final page in [
        '',
        '/new',
        '/new?shipment=s1&code=SHP-1&state=delivered',
        '/${r.id}',
      ]) {
        router.go('/x/support$page');
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull, reason: page);
        expect(find.byType(F1Header), findsOneWidget);
      }
    });
  }

  test('asks the server for exactly what it knows', () async {
    final calls = <(String, Map<String, dynamic>?)>[];
    final row = {
      'id': 'r1',
      'code': 'HELP-1',
      'topic': 'payment',
      'status': 'answered',
      'last_message': 'Yes',
      'last_message_at': '2026-01-02T03:04:05.123456+00:00',
      'created_at': '2026-01-02T03:04:05+00:00',
      'shipment_id': null,
      'shipment_code': null,
      'messages': [
        {
          'id': 'm1',
          'from_fleet1': true,
          'body': 'Yes',
          'created_at': '2026-01-02T03:04:05+00:00',
        },
      ],
    };
    final server = ServerSupport((name, [params]) async {
      calls.add((name, params));
      return name == 'list_support_requests' ? [row] : row;
    });
    final r = (await server.list()).single;
    expect(r.messages.single.fromFleet1, isTrue);
    await server.list(after: r);
    // The exact time, or a page could lose or repeat a row.
    expect(calls.last.$2!['p_before'], '2026-01-02T03:04:05.123456Z');
    await server.open(SupportTopic.payment, 'Hi', shipmentId: 's', key: 'k');
    expect(calls.last.$1, 'open_support_request');
    expect(calls.last.$2, {
      'p_topic': 'payment',
      'p_message': 'Hi',
      'p_shipment_id': 's',
      'p_key': 'k',
    });
    await server.open(
      SupportTopic.lateDelivery,
      'Hi',
      email: 'me@example.com',
      key: 'k',
    );
    expect(calls.last.$2!['p_topic'], 'late_delivery');
    expect(calls.last.$2!['p_email'], 'me@example.com');
    await server.list(shipmentId: 's');
    expect(calls.last.$2!['p_shipment_id'], 's');
    expect(calls.last.$2!.containsKey('p_search'), isFalse);
    await server.list(status: SupportStatus.solved, search: 'gate');
    expect(calls.last.$2, containsPair('p_status', 'solved'));
    expect(calls.last.$2, containsPair('p_search', 'gate'));
    await server.send('r1', 'More', key: 'k2');
    expect(calls.last.$2, {
      'p_request_id': 'r1',
      'p_message': 'More',
      'p_key': 'k2',
    });
    await server.solve('r1', key: 'k3');
    expect(calls.last.$2, {
      'p_request_id': 'r1',
      'p_solved': true,
      'p_key': 'k3',
    });
  });
}

/// FLEET1 gets the issue, but the first answer never reaches the phone.
class _LostAnswer extends SampleSupport {
  _LostAnswer(this.real);
  final SampleSupport real;
  var _lost = false;

  @override
  Future<SupportRequest> open(
    SupportTopic topic,
    String message, {
    String? shipmentId,
    String email = '',
    ReportedRequest? reported,
    required String key,
  }) async {
    final r = await real.open(topic, message, shipmentId: shipmentId, key: key);
    if (_lost) return r;
    _lost = true;
    throw 'No internet';
  }

  @override
  Future<List<SupportRequest>> list({
    SupportRequest? after,
    String? shipmentId,
    SupportStatus? status,
    String search = '',
  }) => real.list(
    after: after,
    shipmentId: shipmentId,
    status: status,
    search: search,
  );

  @override
  Future<SupportRequest> get(String id) => real.get(id);
}
