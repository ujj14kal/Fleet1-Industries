import 'package:fleet1_app/core/data/sample_store.dart';
import 'package:fleet1_app/core/repositories/industry_repository.dart';
import 'package:fleet1_app/core/repositories/sample_industry_repository.dart';
import 'package:fleet1_app/features/manufacturer/active_rides_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final store = SampleStore.instance;
  final opened = <String>[];

  void add(String status, String from, String to) => store.addShipment({
    'goods_description': 'Goods',
    'weight': 100,
    'pickup_city': from,
    'receiver_city': to,
    'status': status,
    if (status == 'picked_up') 'truck_number': 'XX 00 0001',
  });

  Future<void> open(WidgetTester tester) async {
    Widget page(String name) {
      opened.add(name);
      return const SizedBox();
    }

    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) =>
                  const Scaffold(bottomNavigationBar: ActiveRidesBar()),
            ),
            GoRoute(
              path: '/m/tracking',
              builder: (_, s) => page('track ${s.uri.queryParameters['id']}'),
            ),
            GoRoute(
              path: '/m/shipment/:id',
              builder: (_, s) => page('open ${s.pathParameters['id']}'),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    opened.clear();
    store.signOut(); // Empties it.
    industryRepository = SampleIndustryRepository();
  });

  testWidgets('nothing on its way, nothing shown', (tester) async {
    add('delivered', 'Pune', 'Kochi');
    await open(tester);
    expect(find.byType(PageView), findsNothing);
  });

  testWidgets('one slide shows the next, a tap opens it', (tester) async {
    add('picked_up', 'Pune', 'Kochi');
    add('pending', 'Delhi', 'Agra');
    await open(tester);
    // The one on the road is first.
    expect(find.text('Pune → Kochi'), findsOneWidget);
    expect(find.textContaining('Track live · 1 of 2'), findsOneWidget);
    await tester.drag(find.byType(PageView), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('Delhi → Agra'), findsOneWidget);
    expect(find.textContaining('2 of 2'), findsOneWidget);

    // A refresh leaves the same ride in view.
    add('pending', 'Surat', 'Indore');
    industryDataChanged.value++;
    await tester.pumpAndSettle();
    expect(find.text('Delhi → Agra'), findsOneWidget);

    await tester.tap(find.text('Delhi → Agra'));
    await tester.pumpAndSettle();
    final waiting = store.shipments.firstWhere((s) => s.pickupCity == 'Delhi');
    expect(opened, contains('open ${waiting.id}'));
  });

  testWidgets('a truck on the road opens the map', (tester) async {
    add('picked_up', 'Pune', 'Kochi');
    await open(tester);
    await tester.tap(find.text('Pune → Kochi'));
    await tester.pumpAndSettle();
    final s = store.shipments.firstWhere((s) => s.pickupCity == 'Pune');
    expect(opened, contains('track ${s.id}'));
  });

  // ── The hint that it slides ──
  const says = 'Slide to see your next booking';
  double at(WidgetTester t) =>
      t.widget<PageView>(find.byType(PageView)).controller!.offset;

  /// Opens the bar and gives back how far it moved by itself.
  Future<double> watch(WidgetTester t, {bool still = false}) async {
    if (still) {
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(t.platformDispatcher.clearAllTestValues);
    }
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(
      const MaterialApp(home: Scaffold(bottomNavigationBar: ActiveRidesBar())),
    );
    await t.pump();
    await t.pump();
    var most = 0.0;
    for (var i = 0; i < 40; i++) {
      await t.pump(const Duration(milliseconds: 50));
      if (at(t) > most) most = at(t);
    }
    return most;
  }

  testWidgets('with several it peeks at the next, three times at most', (
    t,
  ) async {
    add('picked_up', 'Pune', 'Kochi');
    add('pending', 'Delhi', 'Agra');
    for (var visit = 0; visit < 3; visit++) {
      expect(await watch(t), inInclusiveRange(40, 60));
      expect(find.text(says), findsOneWidget);
      await t.pumpAndSettle();
      expect(find.text(says), findsNothing);
      expect(at(t), 0);
      expect(find.textContaining('1 of 2'), findsOneWidget);
    }
    expect(await watch(t), 0);
    expect(find.text(says), findsNothing);
    // The arrow stays.
    expect(find.bySemanticsLabel('Next active shipment'), findsOneWidget);
  });

  testWidgets('the arrows turn it, and then it never hints again', (t) async {
    add('picked_up', 'Pune', 'Kochi');
    add('pending', 'Delhi', 'Agra');
    await watch(t);
    await t.tap(find.bySemanticsLabel('Next active shipment'));
    await t.pumpAndSettle();
    expect(find.text(says), findsNothing);
    expect(find.textContaining('2 of 2'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Previous active shipment'));
    await t.pumpAndSettle();
    expect(find.textContaining('1 of 2'), findsOneWidget);
    expect(await watch(t), 0);
    expect(find.text(says), findsNothing);
  });

  testWidgets('one booking: no hint, no arrows', (t) async {
    add('picked_up', 'Pune', 'Kochi');
    expect(await watch(t), 0);
    expect(find.text(says), findsNothing);
    expect(find.bySemanticsLabel('Next active shipment'), findsNothing);
  });

  testWidgets('animations switched off: it is only said', (t) async {
    add('picked_up', 'Pune', 'Kochi');
    add('pending', 'Delhi', 'Agra');
    expect(await watch(t, still: true), 0);
    expect(find.text(says), findsOneWidget);
    await t.pumpAndSettle();
    expect(find.text(says), findsNothing);
  });
}
