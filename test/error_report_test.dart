import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fleet1_app/core/errors/error_report.dart';
import 'package:fleet1_app/core/errors/reports.dart' show kAppVersion;
import 'package:fleet1_app/core/errors/start_safely.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthException, PostgrestException;

class _No implements Exception {}

void main() {
  late List<http.Request> sent;
  late int status;
  String? user, token;
  var now = DateTime(2026, 12, 31);

  ErrorReporter make({bool keepOnly = false, void Function(String)? show}) =>
      ErrorReporter(
        app: 'logistics',
        url: 'https://server.test',
        key: 'public-key',
        version: '1',
        user: () => user,
        token: () => token,
        place: () => '/m/shipments/:id',
        refusal: (e) => e is _No ? 'WRONG_CODE' : null,
        show: show,
        keepOnly: keepOnly,
        now: () => now,
        client: MockClient((r) async {
          sent.add(r);
          if (status == 0) throw http.ClientException('offline');
          return http.Response('', status);
        }),
      );
  List<dynamic> items(http.Request r) =>
      (jsonDecode(r.body) as Map)['p_items'] as List;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    sent = [];
    status = 204;
    user = token = null;
  });
  tearDown(() => errorReporter = null);

  test('secrets and people are taken out', () {
    for (final (text, gone) in [
      ('password: hunter2 wrong', 'hunter2'),
      ('otp=482913', '482913'),
      ('the token is abcDEF', 'abcDEF'),
      ('Bearer abc.def', 'abc.def'),
      ('key f1_live_a1b2c3d4e5f6', 'a1b2c3'),
      ('eyJhbGciOi.eyJzdWIi.sig', 'eyJ'),
      ('mail to asha@example.com failed', 'asha'),
      ('call +91 98765 43210 now', '43210'),
      ('IFSC HDFC0001234', 'HDFC0001234'),
      ('account number: 50100234567890', '501002'),
      ('sent {"name":"Asha","pin":1}', 'Asha'),
      ('got {name: Asha, city: Pune}', 'Asha'),
      ('Failing row contains (1, Asha)', 'Asha'),
      ('Key (phone)=(98) exists', '98'),
      ('https://a.test/x?code=zz9', 'zz9'),
      ('id 0b9f2c3a-1111-4222-8333-444455556666', '0b9f2c3a'),
    ]) {
      expect(cleanText(text, 300), isNot(contains(gone)), reason: text);
    }
    // Where it broke stays readable.
    expect(
      cleanText('package:app/home_screen.dart:1024:17', 300),
      'package:app/home_screen.dart:1024:17',
    );
    expect(cleanText('x' * 900, 300).length, 300);
  });

  test('the value inside an error is not told', () {
    expect(describeError(const FormatException('Bad', 'Asha')).message, 'Bad');
    expect(
      describeError(ArgumentError.value('Asha', 'name', 'Bad')).message,
      'Bad (name)',
    );
  });

  test('the same error is sent once with a count', () async {
    final r = make();
    for (var i = 0; i < 5; i++) {
      r.note(StateError('row $i'), what: 'list_shipments');
    }
    r.note(StateError('row 1'), what: 'get_shipment');
    await r.flush();
    expect(sent, hasLength(1));
    expect(items(sent[0]).map((i) => (i as Map)['times']), [5, 1]);
    expect(items(sent[0])[0], containsPair('place', '/m/shipments/:id'));
    expect(items(sent[0])[0], isNot(contains('by')));
    expect(r.waiting, isEmpty);
  });

  test('a refusal and a lost connection are only counted', () async {
    errorReporter = make();
    await expectLater(
      noted('verify', () async => throw _No()),
      throwsA(isA<_No>()),
    );
    await expectLater(
      noted('list', () async => throw http.ClientException('x')),
      throwsA(isA<http.ClientException>()),
    );
    for (final i in errorReporter!.waiting) {
      expect(i['expected'], true);
      expect(i['message'], '');
    }
    expect(errorReporter!.waiting.map((i) => i['code']), [
      'WRONG_CODE',
      'UNREACHABLE',
    ]);
    // A slow or broken server is a fault.
    expect(describeError(TimeoutException('')).expected, false);
    expect(
      describeError(const PostgrestException(message: '', code: '500')),
      isNot(predicate<dynamic>((d) => d.expected as bool)),
    );
    expect(
      describeError(const AuthException('', code: 'otp_expired')).expected,
      true,
    );
  });

  test('one error on its way up is written down once', () async {
    errorReporter = make();
    try {
      await noted(
        'outer',
        () => noted('inner', () async => throw StateError('')),
      );
    } catch (e) {
      noteError(e);
      noteError(e);
    }
    expect(errorReporter!.waiting.single['what'], 'inner');
    expect(errorReporter!.waiting.single['times'], 1);
  });

  test('without internet it waits on the phone and goes later', () async {
    status = 0;
    final first = make();
    await first.start();
    first.note(StateError('a'));
    await first.flush();
    expect(first.waiting, hasLength(1));
    await first.saved;
    // The app was closed and opened again.
    status = 204;
    final second = make();
    await second.start();
    expect(second.waiting, hasLength(1));
    now = now.add(const Duration(minutes: 5));
    await second.flush();
    expect(items(sent.last).single, containsPair('ago', 300));
    await second.saved;
    final third = make();
    await third.start();
    expect(third.waiting, isEmpty);
    first.stop();
    second.stop();
  });

  test('a week old is thrown away, and never more than 30 wait', () async {
    final r = make();
    await r.start();
    for (var i = 0; i < 50; i++) {
      r.note(StateError('x'), what: 'call ${'a' * i}');
    }
    expect(r.waiting, hasLength(30));
    await r.saved;
    r.stop();
    now = now.add(const Duration(days: 8));
    final later = make();
    await later.start();
    expect(later.waiting, isEmpty);
  });

  test('the login goes only with its own errors', () async {
    final r = make();
    r.note(StateError('before'));
    user = 'u1';
    token = 't1';
    r.note(StateError('after'));
    await r.flush();
    await r.flush();
    expect(sent[0].headers['authorization'], 'Bearer t1');
    expect((items(sent[0]).single as Map)['message'], contains('after'));
    expect(sent[1].headers['authorization'], 'Bearer public-key');
    expect(sent[1].body, isNot(contains('u1')));
  });

  test('a refused report is dropped, a busy server is asked later', () async {
    final r = make();
    r.note(StateError('a'));
    status = 503;
    await r.flush();
    status = 429;
    await r.flush();
    expect(r.waiting, hasLength(1));
    status = 400;
    await r.flush();
    expect(r.waiting, isEmpty);
    expect(sent, hasLength(3)); // Its own trouble is not reported.
  });

  test('the location service only stores, and the app sends', () async {
    final service = make(keepOnly: true);
    service.note(StateError('a'), what: 'trip');
    service.note(StateError('a'), what: 'trip');
    await service.saved;
    expect(sent, isEmpty);
    final app = make();
    await app.start();
    expect(app.waiting.single['times'], 2);
    app.stop();
  });

  test('a reporter that breaks does no harm', () {
    errorReporter = ErrorReporter(
      app: 'a',
      url: '',
      key: '',
      version: '',
      user: () => throw StateError(''),
      place: () => throw StateError(''),
      refusal: (_) => throw StateError(''),
      show: (_) => throw StateError(''),
    );
    noteError(StateError('x'));
    errorReporter!.note(StateError('x'));
    errorReporter!.tell();
  });

  testWidgets('what nobody caught is written down, and the person told', (
    tester,
  ) async {
    final shown = <String>[];
    final flutter = FlutterError.onError;
    final platform = PlatformDispatcher.instance.onError;
    FlutterError.onError = (_) {};
    errorReporter = make(show: shown.add);
    listenForErrors();
    FlutterError.onError!(FlutterErrorDetails(exception: StateError('build')));
    PlatformDispatcher.instance.onError!(
      StateError('later'),
      StackTrace.fromString('#0 _HomeState._go (package:a/home.dart:12:3)'),
    );
    PlatformDispatcher.instance.onError!(StateError('again'), StackTrace.empty);
    PlatformDispatcher.instance.onError!(
      http.ClientException('offline'),
      StackTrace.empty,
    );
    FlutterError.onError = flutter;
    PlatformDispatcher.instance.onError = platform;
    final all = errorReporter!.waiting;
    expect(all.map((i) => i['kind']), ['crash', 'crash', 'crash', 'call']);
    expect(all[1]['detail'], contains('home.dart:12:3'));
    expect(shown, [ErrorReporter.plain]);
  });

  testWidgets('a broken part and a failed start show plain words', (
    tester,
  ) async {
    await tester.pumpWidget(const SizedBox(height: 20, child: BrokenPart()));
    expect(find.textContaining('could not be shown'), findsOneWidget);
    var tries = 0;
    errorReporter = make();
    await startSafely(() async {
      if (++tries == 1) throw StateError('no store');
      return const MaterialApp(home: Text('Open'));
    });
    await tester.pump();
    expect(find.textContaining('could not start'), findsOneWidget);
    expect(find.textContaining('no store'), findsNothing);
    expect(errorReporter!.waiting.single['what'], 'start');
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
  });

  test('reports carry the version of the app', () {
    expect(
      File('pubspec.yaml').readAsStringSync(),
      contains('\nversion: $kAppVersion\n'),
    );
  });
}
