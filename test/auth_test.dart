import 'package:fleet1_app/core/data/sample_store.dart';
import 'package:fleet1_app/core/repositories/industry_repository.dart';
import 'package:fleet1_app/core/repositories/sample_industry_repository.dart';
import 'package:fleet1_app/core/router/app_router.dart';
import 'package:fleet1_app/core/services/auth_service.dart';
import 'package:fleet1_app/core/theme/app_theme.dart';
import 'package:fleet1_app/design/design.dart';
import 'package:fleet1_app/features/auth/signup/sign_up_draft.dart';
import 'package:fleet1_app/features/auth/widgets/auth_fields.dart';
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

/// Goes through every page of signing up, and calls [onPage] on each.
Future<void> walkSignUp(
  WidgetTester tester,
  String role,
  Future<void> Function(String page) onPage,
) async {
  await onPage('role');
  await tap(tester, find.text(role));
  await press(tester, 'Continue');
  await onPage('you');
  await type(tester, 'Your name', 'Test Person');
  await type(tester, 'Company name', 'Test Works');
  await press(tester, 'Continue');
  await onPage('phone');
  await type(tester, 'Phone', '9000000006');
  await type(tester, 'Email', 'someone@example.test');
  await press(tester, 'Send OTP');
  expect(find.text('Coming soon: no code was sent.'), findsOneWidget);
  await onPage('code');
  await typeCode(tester, '123456');
  await press(tester, 'Verify');
  await onPage('password');
  await typePasswords(tester, 'Abcdef1!', 'Abcdef1!');
  await press(tester, 'Continue');
  if (role == 'Manufacturer') {
    await onPage('address');
    await type(tester, 'Street or area', 'Plot 1');
    await type(tester, 'City', 'Agra');
    await type(tester, 'State', 'Uttar Pradesh');
    await type(tester, 'PIN code', '282001');
  } else {
    await onPage('loads');
    await tap(tester, find.text('Part load'));
    await press(tester, 'Continue');
    await onPage('routes');
    await tap(
      tester,
      find.descendant(
        of: find.widgetWithText(F1Field, 'Base city'),
        matching: find.byType(TextField),
      ),
    );
    await tap(tester, find.widgetWithText(F1Row, 'Agra'));
    await tap(tester, find.widgetWithText(F1ChoicePill, 'Delhi'));
    await press(tester, 'Continue');
    await onPage('trucks');
    await tap(tester, find.text('Tata Ace, 7 ft'));
    await tester.enterText(find.byType(TextFormField), 'up80ab1234');
    await tester.pump();
  }
  await press(tester, 'Create account');
  await onPage('end');
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SampleStore.instance.seed();
    AuthService.profile.value = null;
    industryRepository = SampleIndustryRepository();
    SignUpDraft.current = SignUpDraft();
  });

  testWidgets('sliding the intro knob across opens sign in', (tester) async {
    await open(tester, '/intro');
    final knob =
        tester.getCenter(find.text('Get Started')) - const Offset(150, 0);
    await tester.dragFrom(knob, const Offset(80, 0));
    await settle(tester);
    expect(place, '/intro', reason: 'a short slide springs back');
    await tester.dragFrom(knob, const Offset(300, 0));
    await settle(tester);
    expect(place, '/login');
    await close(tester);
  });

  testWidgets('sign in: errors, then the home page', (tester) async {
    await open(tester, '/login');
    await press(tester, 'Sign in');
    expect(find.text('Enter your email and password.'), findsOneWidget);

    await type(tester, 'Phone or email', '98765 43210');
    expect(find.text('Enter your email and password.'), findsNothing);
    await type(tester, 'Password', 'secret');
    await press(tester, 'Sign in');
    expect(find.textContaining('Coming soon: signing in'), findsOneWidget);
    expect(place, '/login');
    expect(AuthService.profile.value, isNull);

    await type(tester, 'Phone or email', 'someone@example.test');
    await press(tester, 'Sign in');
    expect(place, '/m/home');
    expect(AuthService.profile.value, isNotNull);
    await close(tester);
  });

  testWidgets('Google only says that it is coming', (tester) async {
    await open(tester, '/login');
    await tap(tester, find.text('Sign in with Google'));
    await tap(tester, find.text('Your Google account'));
    expect(find.textContaining('Coming soon: Google'), findsOneWidget);
    expect(place, '/login');
    expect(AuthService.profile.value, isNull);
    await close(tester);
  });

  testWidgets('phone sign in shows its pages and signs nobody in', (
    tester,
  ) async {
    await open(tester, '/login');
    await press(tester, 'Sign in with OTP');
    await press(tester, 'Send OTP');
    expect(find.text('Phone number must be 10 digits.'), findsOneWidget);
    await type(tester, 'Phone', '90000000061234');
    await press(tester, 'Send OTP');
    expect(find.textContaining('+91 90000 00006'), findsOneWidget);
    await press(tester, 'Verify');
    expect(find.text('Type all 6 digits of the code.'), findsOneWidget);
    await typeCode(tester, '123456');
    await press(tester, 'Verify');
    expect(find.textContaining('you are not signed in'), findsOneWidget);
    expect(AuthService.profile.value, isNull);
    await press(tester, 'Back to sign in');
    expect(place, '/login');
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
    await tap(tester, find.text('First login or forgot password?'));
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

    await typePasswords(tester, 'abcdefgh', 'abcdefgh');
    await press(tester, 'Save password');
    expect(find.textContaining('needs all four'), findsOneWidget);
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

  for (final role in ['Manufacturer', 'Transporter']) {
    testWidgets('signing up as $role shows every page and makes no account', (
      tester,
    ) async {
      final pages = <String>[];
      await open(tester, '/login');
      await tap(tester, find.text('Create account'));
      await walkSignUp(tester, role, (page) async => pages.add(page));
      expect(pages, hasLength(role == 'Manufacturer' ? 7 : 9));
      expect(find.text('Almost there, Test'), findsOneWidget);
      expect(find.textContaining('Nothing was saved or sent'), findsOneWidget);
      expect(AuthService.profile.value, isNull);

      // What was typed is still there, but not the password.
      await press(tester, 'Back to sign in');
      await tap(tester, find.text('Create account'));
      await press(tester, 'Continue');
      expect(find.text('Test Works'), findsOneWidget);
      await close(tester);
    });
  }

  testWidgets('sign up says what is missing, and the address can wait', (
    tester,
  ) async {
    await open(tester, '/signup');
    await press(tester, 'Continue');
    expect(find.text('Pick one to continue.'), findsOneWidget);
    await tap(tester, find.text('Manufacturer'));
    await press(tester, 'Continue');
    await press(tester, 'Continue');
    expect(find.text('Please fill both boxes.'), findsOneWidget);
    await type(tester, 'Your name', 'Test Person');
    await type(tester, 'Company name', 'Test Works');
    await press(tester, 'Continue');
    await type(tester, 'Phone', '9000000006');
    await press(tester, 'Send OTP');
    expect(find.text('Please enter a valid email.'), findsOneWidget);
    await type(tester, 'Email', 'someone@example.test');
    await press(tester, 'Send OTP');
    await typeCode(tester, '123456');
    await press(tester, 'Verify');
    await typePasswords(tester, 'Abcdef1!', 'Abcdef1!');
    await press(tester, 'Continue');
    await press(tester, 'Create account');
    expect(find.textContaining('tap Skip for now'), findsOneWidget);
    await press(tester, 'Skip for now');
    expect(find.text('Almost there, Test'), findsOneWidget);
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
      for (final role in ['Manufacturer', 'Transporter']) {
        page = 'login';
        appRouter.go('/login');
        await settle(tester);
        appRouter.go('/signup');
        await settle(tester);
        await walkSignUp(tester, role, (p) async {
          page = '$role $p';
          if (p == 'role' || p == 'end') return;
          // The form gets a fair share of the screen, not only the bars.
          final form = tester.getSize(find.byType(SingleChildScrollView).first);
          if (form.height < size.height * .3) problems.add('$page: only $form');
        });
      }
      page = 'phone login';
      // The last message covers the button on a small phone until it goes.
      await tester.pump(const Duration(seconds: 3));
      appRouter.go('/sign-in/phone');
      await settle(tester);
      await type(tester, 'Phone', '9000000006');
      await press(tester, 'Send OTP');
      expect(find.text('Enter the code'), findsOneWidget);
      FlutterError.onError = old;
      await close(tester);
      expect(problems, isEmpty, reason: problems.join('\n'));
    });
  }
}
