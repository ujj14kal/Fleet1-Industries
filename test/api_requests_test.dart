import 'package:fleet1_app/features/support/api_requests.dart';
import 'package:fleet1_app/features/support/api_requests_screen.dart';
import 'package:fleet1_app/features/support/support.dart';
import 'package:fleet1_app/features/support/support_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// What the company's own system sent to the order API.
void main() {
  late SampleSupport support;
  late GoRouter router;
  var offline = false, loseAnswer = false;

  Future<void> show(
    WidgetTester tester, {
    double letters = 1,
    Size size = const Size(360, 740),
  }) async {
    var keys = 0;
    offline = loseAnswer = false;
    support = SampleSupport();
    final kit = SupportKit(
      desk: support,
      home: '/x',
      newKey: () => 'key${keys++}',
      errorText: (e) => '$e',
      fresh: ValueNotifier(0),
    );
    final desk = _Desk(
      SampleApiDesk(
        support,
        reach: () async => offline ? throw 'No internet' : null,
      ),
      () => loseAnswer,
    );
    router = GoRouter(
      initialLocation: '/x/api-requests',
      routes: [
        GoRoute(path: '/x/profile', builder: (_, _) => const Text('profile')),
        GoRoute(
          path: '/x/api-requests',
          builder: (_, _) => ApiRequestsScreen(desk: desk, kit: kit),
        ),
        ...supportRoutes('/x', (_) => kit),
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
    await tester.pump();
    await tester.tap(f);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('all and problems, live and test, page by page', (tester) async {
    await show(tester, size: const Size(360, 9000));
    expect(find.text('Report a problem'), findsNWidgets(20));
    await press(tester, find.text('Show more'));
    expect(find.text('Report a problem'), findsNWidgets(40));
    // The second page was full too, so there may be more. There is not.
    await press(tester, find.text('Show more'));
    expect(find.text('Report a problem'), findsNWidgets(40));
    expect(find.text('Show more'), findsNothing);
    await press(tester, find.text('Problems'));
    expect(find.text('Successful'), findsNothing);
    expect(find.text('Too late for this change'), findsWidgets);
    expect(find.textContaining('What to do: The order has'), findsWidgets);
    await press(tester, find.text('Test'));
    expect(find.text('Report a problem').evaluate().length, lessThan(5));
  });

  testWidgets('a report: a lost answer does not send it twice', (tester) async {
    await show(tester);
    await press(tester, find.text('Problems'));
    await press(tester, find.text('Report a problem').first);
    await tester.enterText(find.byType(TextField), 'Which number?');
    loseAnswer = true;
    await press(tester, find.text('Send to FLEET1'));
    expect(find.text('No answer'), findsOneWidget);
    loseAnswer = false;
    await press(tester, find.text('Send to FLEET1'));

    final help = (await support.list()).single;
    expect(help.topic, SupportTopic.api);
    expect(help.reported!.orderNumber, 'WEB-1044');
    expect(find.text('API problem'), findsOneWidget);
    expect(find.text('Order saved, details missing'), findsOneWidget);
    expect(find.text('Your company'), findsOneWidget);
    expect(find.text('Which number?'), findsOneWidget);

    support.answer(help.id, 'The receiver\'s.');
    router.pop();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await press(tester, find.text('FLEET1 answered'));
    expect(find.text('The receiver\'s.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('offline: it says so and can be tried again', (tester) async {
    await show(tester);
    offline = true;
    await press(tester, find.text('Problems'));
    expect(find.text('No internet'), findsOneWidget);
    offline = false;
    await press(tester, find.text('Try again'));
    expect(find.text('Details missing'), findsWidgets);
  });

  testWidgets('nobody can choose the topic by hand', (tester) async {
    await show(tester);
    router.go('/x/support/new');
    await tester.pumpAndSettle();
    expect(find.text('App problem'), findsOneWidget);
    expect(find.text('API problem'), findsNothing);
  });

  for (final (size, letters) in [
    (const Size(320, 568), 2.0),
    (const Size(360, 740), 1.6),
    (const Size(800, 1280), 1.0),
  ]) {
    testWidgets('fits ${size.width} wide, letters x$letters', (tester) async {
      await show(tester, size: size, letters: letters);
      await press(tester, find.text('Problems'));
      expect(tester.takeException(), isNull);
      await press(tester, find.text('Report a problem').first);
      expect(tester.takeException(), isNull);
      await press(tester, find.text('Send to FLEET1'));
      expect(find.text('API problem'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  test('asks the server for exactly what it knows', () async {
    final calls = <(String, Map<String, dynamic>?)>[];
    final server = ServerApiDesk((name, [params]) async {
      calls.add((name, params));
      return switch (name) {
        'get_api_access' => true,
        'list_my_api_requests' => [
          {
            'id': 7,
            'request_id': 'q7',
            'at': '2026-01-02T03:04:05.123456+00:00',
            'what': 'Send an order',
            'order_number': null,
            'result': 'failed',
            'reason': {'name': 'Too big', 'todo': 'Send less.'},
            'message': 'Over 1 MB.',
            'times': 2,
            'report': {'id': 'r1', 'code': 'HELP-1', 'status': 'answered'},
          },
        ],
        _ => {
          'id': 'r1',
          'code': 'HELP-1',
          'topic': 'api',
          'status': 'open',
          'last_message': 'Hi',
          'last_message_at': '2026-01-02T03:04:05+00:00',
          'shipment_id': null,
          'shipment_code': null,
          'api': {
            'live': false,
            'what': 'Send an order',
            'at': '2026-01-02T03:04:05+00:00',
            'request_id': 'q7',
            'order_number': null,
            'reason': null,
            'message': null,
          },
        },
      };
    });
    expect(await server.used(), isTrue);
    final r = (await server.list(live: true, problems: false)).single;
    expect((r.todo, r.reportStatus), ('Send less.', SupportStatus.answered));
    await server.list(live: false, problems: true, after: r);
    expect(calls.last.$2, {
      'p_live': false,
      'p_problems': true,
      'p_before': '2026-01-02T03:04:05.123456Z',
      'p_before_id': 7,
      'p_limit': 20,
    });
    final help = await server.report(7, '', key: 'k');
    expect(help.reported!.live, isFalse);
    expect(calls.last, isA<(String, Map<String, dynamic>?)>());
    expect(calls.last.$1, 'report_api_request');
    expect(calls.last.$2, {'p_id': 7, 'p_message': null, 'p_key': 'k'});
  });
}

/// Does the work, and then may lose the answer on its way back.
class _Desk implements ApiDesk {
  _Desk(this._real, this._lost);
  final ApiDesk _real;
  final bool Function() _lost;

  @override
  Future<bool> used() => _real.used();
  @override
  Future<List<ApiRequest>> list({
    required bool live,
    required bool problems,
    ApiRequest? after,
  }) => _real.list(live: live, problems: problems, after: after);
  @override
  Future<SupportRequest> report(
    int id,
    String message, {
    required String key,
  }) async {
    final help = await _real.report(id, message, key: key);
    return _lost() ? throw 'No answer' : help;
  }
}
