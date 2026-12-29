import 'dart:async';

import 'package:fleet1_app/core/data/sample_store.dart';
import 'package:fleet1_app/core/models/order_transporter.dart';
import 'package:fleet1_app/core/repositories/industry_repository.dart';
import 'package:fleet1_app/core/repositories/sample_industry_repository.dart';
import 'package:fleet1_app/core/router/app_router.dart';
import 'package:fleet1_app/core/theme/app_theme.dart';
import 'package:fleet1_app/design/design.dart';
import 'package:fleet1_app/features/manufacturer/screens/m_shipment_parts.dart';
import 'package:fleet1_app/shared/widgets/fleet_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as g;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Trucks report only when the test says so.
class _Repository extends SampleIndustryRepository {
  StreamController<List<OrderTruck>>? radio;
  int listening = 0;

  @override
  Stream<List<OrderTruck>> watchOrderTrucks() {
    late final StreamController<List<OrderTruck>> c;
    c = radio = StreamController(
      onListen: () => listening++,
      onCancel: () => listening--,
    );
    return c.stream;
  }
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

OrderTruck truck(int n, {LatLng? at = const LatLng(27, 76), int ago = 0}) =>
    OrderTruck(
      id: 't$n',
      number: 'DL 01 XX 000$n',
      transporterId: 'sample-Sample Roadlines',
      transporterName: 'Sample Roadlines',
      to: 'Jaipur',
      orders: n * 40,
      driverName: 'Sample Driver $n',
      driverPhone: '9000000003',
      position: at,
      speedKmh: 50,
      recordedAt: at == null
          ? null
          : DateTime.now().subtract(Duration(minutes: ago)),
    );

void main() {
  late _Repository repo;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SampleStore.instance
      ..seed()
      ..seedMany();
    industryRepository = repo = _Repository();
  });

  Future<void> open(WidgetTester tester, String route) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    appRouter.go(route);
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: appRouter),
    );
    await settle(tester);
  }

  testWidgets('each transporter with its orders, and nobody to call there', (
    tester,
  ) async {
    await open(tester, '/m/transporters');
    expect(find.text('Sample Roadlines'), findsOneWidget);
    // 300, one on the way and one delivered in the last week.
    expect(find.text('302 orders'), findsOneWidget);
    expect(find.text('201 orders'), findsOneWidget);
    expect(find.text('Waiting for pickup 85'), findsOneWidget);
    expect(find.text('Delivered 1'), findsOneWidget);
    expect(find.byType(CallButton), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a truck shows its driver, and opens its own orders', (
    tester,
  ) async {
    await open(tester, '/m/transporters');
    repo.radio!.add([truck(1), truck(2, at: null), truck(3, ago: 20)]);
    await settle(tester);
    expect(find.textContaining('No location yet'), findsOneWidget);
    await tester.tap(find.text('DL 01 XX 0001'));
    await settle(tester);
    expect(find.text('Sample Driver 1'), findsOneWidget);
    expect(find.byType(CallButton), findsOneWidget);
    // One failed question keeps the trucks.
    repo.radio!.addError(TimeoutException('offline'));
    await settle(tester);
    expect(find.text('Sample Driver 1'), findsOneWidget);
    expect(find.textContaining('newest locations'), findsOneWidget);
    // The truck is done: its driver is no longer shown.
    repo.radio!.add([truck(2)]);
    await settle(tester);
    expect(find.text('Sample Driver 1'), findsNothing);
    expect(repo.listening, 1);
    await tester.tap(find.text('DL 01 XX 0002'));
    await settle(tester);
    await tester.ensureVisible(find.text('See its orders'));
    await tester.tap(find.text('See its orders'));
    await settle(tester);
    // Covered by the next page: no more questions.
    expect(repo.listening, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('orders of one transporter: filter, search, call and track', (
    tester,
  ) async {
    await open(tester, '/m/transporters/sample-Sample%20Roadlines');
    expect(find.text('Sample Roadlines'), findsOneWidget);
    expect(find.byType(CallButton), findsWidgets);
    expect(find.text('Track'), findsWidgets);
    await tester.tap(find.widgetWithText(F1ChoicePill, 'Waiting for pickup'));
    await settle(tester);
    expect(find.text('Truck not chosen yet'), findsWidgets);
    expect(find.byType(CallButton), findsNothing);
    await tester.enterText(find.byType(EditableText), 'nowhere');
    await settle(tester);
    expect(find.textContaining('Nothing matches'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  test('more pages, and a truck number finds its orders', () async {
    const id = 'sample-Sample Roadlines';
    final first = await repo.listTransporterOrders(id);
    final second = await repo.listTransporterOrders(id, after: first.next);
    expect({
      for (final o in [...first.items, ...second.items]) o.shipment.id,
    }, hasLength(40));
    final onTruck = await repo.listTransporterOrders(
      id,
      search: 'DL 01 XX 1002',
    );
    expect(onTruck.items.map((o) => o.shipment.receiverCity).toSet(), {
      'Jaipur',
    });
  });

  test('one marker for one truck, none without a location', () {
    final trucks = [truck(1), truck(2, at: null), truck(3)];
    String? pressed;
    final markers = fleetMarkers(
      trucks,
      {for (final t in trucks) t.id: g.BitmapDescriptor.defaultMarker},
      't3',
      (id) => pressed = id,
    );
    expect(markers.map((m) => m.markerId.value), ['t1', 't3']);
    markers.last.onTap!();
    expect(pressed, 't3');
  });
}
