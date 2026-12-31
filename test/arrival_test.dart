import 'package:fleet1_app/core/theme/app_theme.dart';
import 'package:fleet1_app/features/manufacturer/screens/m_shipment_parts.dart';
import 'package:fleet1_app/features/manufacturer/screens/m_tracking_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('counts from the last report, up to the next five minutes', () {
    final from = DateTime(2026, 6, 10, 14, 2),
        now = DateTime(2026, 6, 10, 14, 3);
    expect(arrivalWords(from, 31, now: now), '2:35 pm');
    expect(
      arrivalWords(from, 600, now: now),
      matches(RegExp(r'^11 Jun( 2026)?, 12:05 am$')),
    );
    expect(
      arrivalWords(from, 60 * 40, now: now),
      matches(RegExp(r'^12 Jun( 2026)?, 6:05 am$')),
    );
  });

  testWidgets('the panel fits a small phone with large letters', (t) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
          child: Scaffold(
            body: ArrivalPanel(
              'Expected in Thiruvananthapuram',
              from: DateTime.now(),
              minutes: 130,
            ),
          ),
        ),
      ),
    );
    expect(find.text('Expected in Thiruvananthapuram'), findsOneWidget);
    expect(find.textContaining(RegExp(r'\d:\d[05] [ap]m$')), findsOneWidget);
    expect(find.textContaining('driving'), findsNothing);
  });
}
