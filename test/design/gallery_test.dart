import 'package:fleet1_app/core/theme/app_theme.dart';
import 'package:fleet1_app/design/design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'gallery.dart';

void main() {
  for (final (width, letters) in [
    (320.0, 1.0),
    (320.0, 2.0),
    (390.0, 1.0),
    (390.0, 1.6),
    (800.0, 1.0),
  ]) {
    testWidgets('kit fits ${width.round()} wide, letters x$letters', (
      tester,
    ) async {
      // Tall enough to lay out every piece at once.
      tester.view.physicalSize = Size(width, 20000);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = letters;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.lightTheme, home: const Gallery()),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(F1LoadFailed), findsOneWidget);
      // Tests fail by themselves on anything that overflows.
    });
  }

  test('every saved status has its place on the road', () {
    expect(F1Status.of('pending'), F1Status.booked);
    expect(F1Status.of('picked_up_by_ops'), F1Status.pickedUp);
    expect(F1Status.of('in_transit_to_transporter'), F1Status.toHub);
    expect(F1Status.of('arrived_at_hub'), F1Status.atHub);
    expect(F1Status.of('in_transit_to_receiver'), F1Status.moving);
    expect(F1Status.of('delivered'), F1Status.delivered);
    expect(F1Status.of('cancelled'), F1Status.cancelled);
  });

  testWidgets('a truck over its limit cannot be picked', (tester) async {
    var picked = 0;
    Widget card(bool fits) => MaterialApp(
      home: Scaffold(
        body: F1TruckCard(
          picture: const SizedBox(),
          title: 'Tata Ace',
          sub: '7 ft',
          fits: fits,
          selected: false,
          onTap: () => picked++,
        ),
      ),
    );
    await tester.pumpWidget(card(false));
    await tester.tap(find.text('Tata Ace'));
    expect(picked, 0);
    await tester.pumpWidget(card(true));
    await tester.tap(find.text('Tata Ace'));
    expect(picked, 1);
  });

  testWidgets('a working button ignores taps', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: F1Button('Sign in', loading: true, onPressed: () => taps++),
      ),
    );
    await tester.tap(find.byType(F1Button), warnIfMissed: false);
    expect(taps, 0);
  });
}
