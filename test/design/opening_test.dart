import 'package:fleet1_app/core/router/app_router.dart';
import 'package:fleet1_app/features/auth/opening/drive.dart';
import 'package:fleet1_app/features/auth/opening/opening.dart';
import 'package:fleet1_app/features/auth/opening/settings.dart';
import 'package:fleet1_app/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('rolling without slip during entry, cruise and departure', () {
    Drive frame(int i) =>
        Drive(i / 60, i / 60 - 1.4, i < 168 ? 0 : (i - 168) / 60);
    for (var i = 1; i <= 207; i++) {
      final a = frame(i - 1), b = frame(i);
      final relative = b.road - a.road + b.advance - a.advance;
      expect((b.radians - a.radians) * Drive.radius, closeTo(relative, 1e-9));
      expect(relative, greaterThan(0));
    }
    expect(frame(15).pitch, isNegative);
    expect(frame(50).pitch, isPositive);
    expect(frame(80).pitch, closeTo(0, 1e-9));
    expect(frame(180).pitch, isNegative);
    final longWait = Drive(3600, -1, 0);
    expect(longWait.zoom, Drive(3600, 0, 0).zoom);
  });

  Future<void> start(WidgetTester tester) async {
    appRouter.go('/splash');
    await tester.pumpWidget(const Fleet1App());
    await tester.pump();
  }

  String route(WidgetTester tester) => GoRouter.of(
    tester.element(find.byType(Navigator).first),
  ).routerDelegate.currentConfiguration.uri.path;

  testWidgets(
    'cold open retains the same shot and Get started gives one light tap',
    (tester) async {
      tester.view
        ..physicalSize = const Size(390, 844)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final haptics = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add(call.arguments);
          }
          return null;
        },
      );
      await start(tester);
      final scene = tester.state(find.byType(BootView));
      expect(route(tester), '/splash');
      await tester.pump(const Duration(milliseconds: 1400));
      await tester.pump();
      expect(route(tester), '/intro');
      expect(tester.state(find.byType(BootView)), same(scene));
      expect(find.textContaining('Try as'), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      await tester.tap(find.text('Get started'));
      await tester.pump();
      expect(haptics, ['HapticFeedbackType.lightImpact']);
      expect(route(tester), '/login');
      expect(tester.state(find.byType(BootView)), same(scene));
      await tester.pump(const Duration(milliseconds: 680));
      expect(find.byType(BootView), findsNothing);
      expect(find.text('Welcome back'), findsOneWidget);
    },
  );

  for (final size in const [
    Size(320, 568),
    Size(568, 320),
    Size(800, 1280),
    Size(1280, 800),
  ]) {
    testWidgets('finished still, semantics and 200% type at $size', (
      tester,
    ) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher
        ..textScaleFactorTestValue = 2
        ..accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
          disableAnimations: true,
        );
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await start(tester);
      await tester.pump(const Duration(milliseconds: 1450));
      await tester.pumpAndSettle();
      expect(route(tester), '/intro');
      expect(find.bySemanticsLabel('$headline $accent'), findsOneWidget);
      expect(find.text(caption), findsOneWidget);
      expect(tester.binding.transientCallbackCount, 0);
      final button = find.text('Get started');
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(button),
        isSemantics(
          label: 'Get started',
          isButton: true,
          hasTapAction: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
        ),
      );
      await tester.tap(button);
      await tester.pump();
      expect(route(tester), '/login');
      expect(find.byType(BootView), findsNothing);
      expect(find.text('Welcome back'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the sign-in message is announced over the form', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Stack(
          children: [
            Text('Underneath'),
            Positioned.fill(child: BootView.signIn()),
          ],
        ),
      ),
    );
    await tester.pump();
    expect(find.bySemanticsLabel('Signing you in…'), findsOneWidget);
    expect(find.bySemanticsLabel('Underneath'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
