import 'package:fleet1_app/core/data/sample_store.dart';
import 'package:fleet1_app/core/repositories/industry_repository.dart';
import 'package:fleet1_app/core/repositories/sample_industry_repository.dart';
import 'package:fleet1_app/core/router/app_router.dart';
import 'package:fleet1_app/core/theme/app_theme.dart';
import 'package:fleet1_app/design/design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Walks from page to page the way a person does.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await settle(tester);
}

Finder field(String label) =>
    find.byWidgetPredicate((w) => w is F1Field && w.label == label);

Future<void> type(WidgetTester tester, String label, String text) async {
  await tester.ensureVisible(field(label));
  await tester.enterText(
    find.descendant(of: field(label), matching: find.byType(TextField)),
    text,
  );
  await tester.pump();
}

/// Opens the Google search from [at] and takes the sample address of [city].
Future<void> choose(WidgetTester tester, Finder at, String city) async {
  await tap(tester, at);
  await tester.enterText(find.byType(TextField).last, city);
  await tester.pump(const Duration(milliseconds: 500));
  await settle(tester);
  await tester.tap(find.text('Sample address, $city'));
  await settle(tester);
}

Finder tab(String name) =>
    find.descendant(of: find.byType(F1TabBar), matching: find.text(name));

String get path => appRouter.routerDelegate.currentConfiguration.uri.path;

void main() {
  testWidgets('from Home to a booking, then to every tab', (tester) async {
    final store = SampleStore.instance;
    SharedPreferences.setMockInitialValues({});
    store.seed();
    industryRepository = SampleIndustryRepository();
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    appRouter.go('/m/home');
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: appRouter),
    );
    await settle(tester);
    final before = store.shipments.length;

    // Where Find trucks leads once both cities are chosen.
    appRouter.go('/m/create?from=Delhi&to=Jaipur');
    await settle(tester);
    expect(path, '/m/create');
    await choose(tester, field('Pickup address'), 'Delhi');
    await type(tester, 'Contact name', 'Asha');
    await type(tester, 'Phone', '9000000006');
    await tap(tester, field('Pickup date'));
    await tap(tester, find.text('OK'));
    await tap(tester, find.text('Next'));
    await choose(tester, field('Delivery address'), 'Jaipur');
    await type(tester, 'Receiver name', 'Ravi');
    await type(tester, 'Phone', '9000000007');
    await tap(tester, find.text('Next'));
    await type(tester, 'Goods', 'Glass bottles');
    await type(tester, 'Units', '3');
    await type(tester, 'Total weight', '500');
    await type(tester, 'Value of the goods', '60000');
    await tap(tester, find.text('Next'));
    await tap(tester, find.text('Review'));
    expect(store.shipments.length, before, reason: 'nothing is booked yet');
    await tap(tester, find.textContaining('Confirm booking'));
    expect(store.shipments.length, before + 1);
    expect(path, '/m/confirm');

    await tap(tester, find.text('Back to home'));
    expect(path, '/m/home');
    await tap(tester, tab('Shipments'));
    expect(path, '/m/shipments');
    await tap(tester, find.textContaining('Glass bottles'));
    // Opened on top of the list, so the address stays the list's.
    expect(find.text('Shipment details'), findsOneWidget);
    expect(find.text('Glass bottles'), findsOneWidget);
    await tap(tester, find.bySemanticsLabel('Back'));
    await tap(tester, tab('Tracking'));
    expect(path, '/m/tracking');
    await tap(tester, tab('Profile'));
    expect(path, '/m/profile');
    await tester.dragUntilVisible(
      find.text('Help and support'),
      find.byType(Scrollable).hitTestable().first,
      const Offset(0, -200),
    );

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  });
}
