import 'package:fleet1_app/design/design.dart';
import 'package:fleet1_app/features/support/support.dart';
import 'package:fleet1_app/features/support/support_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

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
  }) async {
    var keys = 0;
    offline = false;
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
    expect(find.text('No requests yet'), findsOneWidget);
    await press(tester, find.text('Ask for help'));

    await press(tester, find.text('Send'));
    expect(find.text('Choose what it is about.'), findsOneWidget);
    await press(tester, find.text('Bill or payment'));
    await tester.enterText(find.byType(TextField), 'Was my payment received?');
    await press(tester, find.text('Send'));

    expect(find.text('Was my payment received?'), findsOneWidget);
    expect(find.text('Waiting for FLEET1'), findsOneWidget);
    final id = (await desk.list()).single.id;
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
    expect(find.text('Your requests'), findsOneWidget);
    expect(find.text('Solved'), findsOneWidget);
  });

  testWidgets('offline: nothing typed is lost, nothing is sent twice', (
    tester,
  ) async {
    await show(tester, '/x/support/new?shipment=s1&code=SHP-1');
    expect(find.text('About SHP-1'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Where is it?');
    offline = true;
    await press(tester, find.text('Send'));
    expect(find.text('No internet'), findsOneWidget);
    offline = false;
    await press(tester, find.text('Send'));
    final r = (await desk.list()).single;
    expect((r.shipmentId, r.topic), ('s1', SupportTopic.booking));

    await tester.enterText(find.byType(TextField), 'Hello?');
    offline = true;
    await press(tester, find.text('Send'));
    expect(find.text('Hello?'), findsOneWidget);
    offline = false;
    await press(tester, find.text('Send'));
    expect((await desk.get(r.id)).messages.length, 2);
    await tester.pump(const Duration(seconds: 6));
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

  testWidgets('a long list comes in pages', (tester) async {
    await show(tester, '/x/profile', size: const Size(360, 6000));
    for (var i = 0; i < 25; i++) {
      await desk.open(SupportTopic.other, 'Question $i', key: 'k$i');
    }
    router.go('/x/support');
    await tester.pumpAndSettle();
    expect(find.textContaining('Question'), findsNWidgets(20));
    await press(tester, find.text('Show more'));
    expect(find.textContaining('Question'), findsNWidgets(25));
    expect(find.text('Show more'), findsNothing);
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
        '/new?shipment=s&code=SHP-1',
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
