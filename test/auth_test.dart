import 'package:fleet1_app/features/terms/terms_page.dart';
import 'package:fleet1_app/core/data/sample_store.dart';
import 'package:fleet1_app/core/repositories/industry_repository.dart';
import 'package:fleet1_app/core/repositories/sample_industry_repository.dart';
import 'package:fleet1_app/core/router/app_router.dart';
import 'package:fleet1_app/core/services/auth_service.dart';
import 'package:fleet1_app/core/theme/app_theme.dart';
import 'package:fleet1_app/design/design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

String get place => appRouter.routerDelegate.currentConfiguration.uri.path;

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> open(
  WidgetTester tester,
  String route, {
  Size size = const Size(390, 844),
  double letters = 1,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = letters;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  appRouter.go(route);
  await tester.pumpWidget(
    MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: appRouter),
  );
  await settle(tester);
}

Future<void> close(WidgetTester tester) async {
  expect(tester.takeException(), isNull);
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 6));
}

Future<void> tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await settle(tester);
}

/// The amber button at the end of a page.
Future<void> press(WidgetTester tester, String label) =>
    tap(tester, find.widgetWithText(F1Button, label));

Future<void> type(WidgetTester tester, String label, String text) async {
  await tester.enterText(
    find.descendant(
      of: find.widgetWithText(F1Field, label),
      matching: find.byType(TextField),
    ),
    text,
  );
  await tester.pump();
}

Future<void> typeCode(WidgetTester tester, String code) async {
  await tester.enterText(
    find.descendant(
      of: find.byType(CodeEntry),
      matching: find.byType(TextField),
    ),
    code,
  );
  await tester.pump();
}

Future<void> typePasswords(WidgetTester tester, String a, String b) async {
  await type(tester, 'Password', a);
  await type(tester, 'Type it again', b);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SampleStore.instance.seed();
    AuthService.profile.value = null;
    industryRepository = SampleIndustryRepository();
  });

  testWidgets('Get started opens login', (tester) async {
    await open(tester, '/intro');
    await tap(tester, find.text('Get started'));
    expect(place, '/login');
    expect(find.text('Welcome back'), findsOneWidget);
    await close(tester);
  });

  testWidgets('sign in: errors, then the home page', (tester) async {
    await open(tester, '/login');
    await tap(tester, find.text('Email'));
    await press(tester, 'Sign in');
    expect(find.text('Enter your email and password.'), findsOneWidget);

    await type(tester, 'Email', 'someone@example.test');
    expect(find.text('Enter your email and password.'), findsNothing);
    await type(tester, 'Password', 'secret');
    // Nothing that the app cannot do yet is on the page.
    for (final text in ['OTP', 'Create account']) {
      expect(find.textContaining(text), findsNothing);
    }
    await press(tester, 'Sign in');
    expect(place, '/m/home');
    expect(AuthService.profile.value, isNotNull);
    await close(tester);
  });

  testWidgets('phone: checks the number, then the code opens the home page', (
    tester,
  ) async {
    await open(tester, '/login');
    for (final bad in ['', '98765', '1234567890']) {
      await type(tester, 'Mobile number', bad);
      await press(tester, 'Get code by SMS');
      expect(find.text('Enter a 10-digit mobile number.'), findsOneWidget);
    }
    // Pasted with the country code.
    await type(tester, 'Mobile number', '+91 98765 43210');
    expect(find.text('Enter a 10-digit mobile number.'), findsNothing);
    await press(tester, 'Get code by SMS');
    expect(find.text('Enter the code'), findsOneWidget);
    await typeCode(tester, '123');
    await press(tester, 'Continue');
    expect(find.text('Type all 6 digits of the code.'), findsOneWidget);

    await tap(tester, find.text('Change number'));
    expect(find.text('9876543210'), findsOneWidget, reason: 'still there');
    await press(tester, 'Get code by SMS');
    // The last digit goes on by itself.
    await typeCode(tester, '123456');
    await settle(tester);
    expect(place, '/m/home');
    expect(find.text('Enter the code'), findsNothing);
    await close(tester);
  });

  testWidgets('Google opens the home page', (tester) async {
    await open(tester, '/login');
    await tap(tester, find.text('Continue with Google'));
    expect(place, '/m/home');
    await close(tester);
  });

  testWidgets('a new code can be asked for after the wait', (tester) async {
    await open(tester, '/forgot-password');
    await type(tester, 'Email', 'someone@example.test');
    await press(tester, 'Send code');
    expect(find.text('Resend code'), findsNothing);
    await tester.pump(const Duration(seconds: 30));
    await tap(tester, find.text('Resend code'));
    expect(find.text('Resend code'), findsNothing);
    expect(find.text('Sample version: no email was sent.'), findsOneWidget);
    await close(tester);
  });

  testWidgets('forgot password: checks each page and goes back one', (
    tester,
  ) async {
    await open(tester, '/login');
    await tap(tester, find.text('Email'));
    await type(tester, 'Email', 'asha@example.test');
    await tap(tester, find.text('First login or forgot password?'));
    // What was typed is not asked again.
    expect(find.text('asha@example.test'), findsOneWidget);
    await type(tester, 'Email', 'nobody');
    await press(tester, 'Send code');
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    await type(tester, 'Email', 'someone@example.test');
    await press(tester, 'Send code');

    await typeCode(tester, '123');
    await press(tester, 'Continue');
    expect(find.text('Type all the digits of the code.'), findsOneWidget);
    // The backend may be set to longer codes.
    await typeCode(tester, '12345678');
    await press(tester, 'Continue');

    await typePasswords(tester, 'abcdefg', 'abcdefg');
    await press(tester, 'Save password');
    expect(find.text('Use at least 8 characters.'), findsOneWidget);
    await typePasswords(tester, 'Abcdef1!', 'Abcdef1?');
    await press(tester, 'Save password');
    expect(find.text('The two passwords do not match.'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Enter the code'), findsOneWidget);
    await press(tester, 'Continue');
    await type(tester, 'Type it again', 'Abcdef1!');
    await press(tester, 'Save password');
    // Never claims a change that the sample version cannot make.
    expect(find.text('Password changed'), findsNothing);
    expect(find.textContaining('no password was saved'), findsOneWidget);
    await press(tester, 'Back to sign in');
    expect(place, '/login');
    await close(tester);
  });

  for (final (size, letters) in const [
    (Size(320, 568), 1.0),
    (Size(320, 568), 2.0),
    (Size(360, 740), 1.6),
    (Size(800, 1280), 1.0),
  ]) {
    testWidgets('pages fit ${size.width.round()} wide, letters x$letters', (
      tester,
    ) async {
      final problems = <String>{};
      final old = FlutterError.onError;
      var page = 'splash';
      FlutterError.onError = (d) =>
          problems.add('$page: ${d.exceptionAsString().split('\n').first}');
      await open(tester, '/splash', size: size, letters: letters);
      await tester.pump(const Duration(seconds: 2));
      page = 'intro';
      await settle(tester);
      expect(place, '/intro');
      page = 'login';
      appRouter.go('/login');
      await settle(tester);
      await tap(tester, find.text('Email'));
      await tap(tester, find.text('Mobile number').first);
      page = 'phone code';
      await type(tester, 'Mobile number', '9876543210');
      await press(tester, 'Get code by SMS');
      expect(find.text('Enter the code'), findsOneWidget);
      page = 'forgot password';
      appRouter.go('/forgot-password');
      await settle(tester);
      await type(tester, 'Email', 'someone@example.test');
      await press(tester, 'Send code');
      await typeCode(tester, '123456');
      await press(tester, 'Continue');
      expect(find.text('Type it again'), findsOneWidget);
      FlutterError.onError = old;
      await close(tester);
      expect(problems, isEmpty, reason: problems.join('\n'));
    });
  }

  testWidgets('the terms come first, whatever was asked for', (tester) async {
    await open(tester, '/login');
    final me = SampleStore.instance.profile!;
    AuthService.profile.value = me.change(
      terms: const Terms(version: '2027-01-02', agreed: false),
    );
    appRouter.go('/m/team');
    await tester.pumpAndSettle();
    expect(find.text('Before you start'), findsOneWidget);
    await tap(tester, find.text('Need help?'));
    expect(find.text('Question about the terms'), findsOneWidget);
    expect(find.text('asha@example.com'), findsOneWidget);
    appRouter.go('/m/supporters');
    await tester.pumpAndSettle();
    expect(place, '/terms');
    expect(find.text('FLEET1 is not responsible for any loss'), findsOneWidget);
    await press(tester, 'Agree and continue');
    expect(AuthService.profile.value!.terms.agreed, isFalse);
    await tap(tester, find.byType(F1Check));
    await press(tester, 'Agree and continue');
    expect(AuthService.profile.value!.terms.agreed, isTrue);
    expect(place, '/m/home');
    await close(tester);
  });
}
