import 'dart:async';

import 'package:fleet1_app/core/data/sample_store.dart';
import 'package:fleet1_app/core/models/industry_models.dart';
import 'package:fleet1_app/core/models/shipment_model.dart';
import 'package:fleet1_app/core/repositories/industry_repository.dart';
import 'package:fleet1_app/core/repositories/sample_industry_repository.dart';
import 'package:fleet1_app/core/router/app_router.dart';
import 'package:fleet1_app/core/theme/app_theme.dart';
import 'package:fleet1_app/design/design.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The sample data, with a server that can fail and GPS under our control.
class _Repo extends SampleIndustryRepository {
  bool offline = false;
  bool? empty;
  Completer<void>? wait;
  final gps = <String, StreamController<TruckPosition>>{};
  final live = <String, StreamController<void>>{};

  /// Shipments that have moved on since the start, by id.
  final moved = <String, ShipmentModel>{};

  @override
  Future<PageOf<ShipmentModel>> listShipments({
    ShipmentGroup group = ShipmentGroup.all,
    String search = '',
    PageCursor? after,
    int limit = kPageSize,
  }) async {
    await wait?.future;
    if (offline) throw Exception('no internet');
    if (empty ?? false) return const PageOf([], null);
    final page = await super.listShipments(
      group: group,
      search: search,
      after: after,
      limit: limit,
    );
    return PageOf([for (final s in page.items) moved[s.id] ?? s], page.next);
  }

  @override
  Stream<TruckPosition> watchTruck(ShipmentModel s) =>
      (gps[s.id] = StreamController<TruckPosition>()).stream;

  @override
  Stream<void> shipmentChanges(String id) =>
      (live[id] = StreamController<void>()).stream;

  /// The live links that are open now.
  int get links => live.values.where((c) => c.hasListener).length;

  /// The trucks someone is listening to now.
  Set<String> get heard => {
    for (final MapEntry(:key, :value) in gps.entries)
      if (value.hasListener) key,
  };
}

final _store = SampleStore.instance;

ShipmentModel _to(String city) =>
    _store.shipments.firstWhere((s) => s.receiverCity == city);

TruckPosition _at(ShipmentModel s, {int? left, Duration age = Duration.zero}) =>
    TruckPosition(
      truckNumber: s.truckNumber!,
      position: const LatLng(17, 75),
      speedKmh: 48,
      remainingKm: left,
      recordedAt: DateTime.now().subtract(age),
    );

void main() {
  late _Repo repo;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    _store.seed();
    industryRepository = repo = _Repo();
  });

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> open(WidgetTester t, [String? id]) async {
    t.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    appRouter.go(id == null ? '/m/tracking' : '/m/tracking?id=$id');
    await t.pumpWidget(
      MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: appRouter),
    );
    await settle(t);
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  }

  /// Pulls the panel all the way up, then reads on by [by].
  Future<void> pullUp(WidgetTester t, [double by = 1]) async {
    for (final y in [500.0, by]) {
      await t.drag(find.byType(CustomScrollView), Offset(0, -y));
      await settle(t);
    }
  }

  Finder chip(ShipmentModel s) =>
      find.widgetWithText(ChoiceChip, '${s.displayCode} · ${s.receiverCity}');

  testWidgets('opens on a truck, and listens only to the one chosen', (
    t,
  ) async {
    await open(t);
    final first = _store.shipments.firstWhere((s) => s.isTrackable);
    final other = [
      _to('Bengaluru'),
      _to('Jaipur'),
    ].firstWhere((s) => s.id != first.id);
    expect(t.widget<ChoiceChip>(chip(first)).selected, isTrue);
    expect(repo.heard, {first.id});
    await t.tap(chip(other));
    await settle(t);
    expect(t.widget<ChoiceChip>(chip(other)).selected, isTrue);
    expect(find.text('All trucks'), findsNothing);
    expect(repo.heard, {other.id}, reason: 'only the truck on screen');
    await close(t);
    expect(repo.heard, isEmpty);
  });

  testWidgets('a hidden tab gives its live link back', (t) async {
    await open(t);
    expect(repo.links, 1);
    appRouter.go('/m/shipments');
    await settle(t);
    expect(repo.links, 0);
    expect(repo.heard, isEmpty);
    appRouter.go('/m/tracking');
    await settle(t);
    expect(repo.links, 1);
    expect(repo.heard, hasLength(1));
    await close(t);
    expect(repo.links, 0);
  });

  testWidgets('a link to a shipment that is over opens an active one', (
    t,
  ) async {
    await open(t, _to('Lucknow').id);
    expect(find.text('Reached Lucknow'), findsNothing);
    expect(repo.heard, hasLength(1));
    await close(t);
  });

  testWidgets('the truck is followed on its way to the pickup', (t) async {
    final s = _store.addShipment({
      'goods_description': 'Goods',
      'pickup_city': 'Pune',
      'receiver_name': 'Sample Receiver',
      'receiver_phone': '9000000001',
      'receiver_city': 'Nagpur',
      'status': 'assigned',
      'truck_number': 'XX 00 TEST 0009',
      'pickup_started_at': '2026-12-24T05:00:00Z',
    });
    expect([s.isComing, s.isTrackable], [true, true]);
    await open(t, s.id);
    expect(find.text('Truck is coming to Pune'), findsOneWidget);
    repo.gps[s.id]!.add(_at(s, left: 12));
    await settle(t);
    expect(find.text('About 12 km to the pickup'), findsOneWidget);
    await close(t);
  });

  testWidgets('a driver without a number has no Call button', (t) async {
    final s = _store.addShipment({
      'goods_description': 'Goods',
      'pickup_city': 'Pune',
      'receiver_city': 'Agra',
      'truck_number': 'MH 12 XX 0009',
      'status': 'assigned',
    });
    await open(t, s.id);
    expect(find.text('Driver not available yet'), findsOneWidget);
    expect(find.widgetWithText(F1Button, 'Call'), findsNothing);
    await close(t);
  });

  testWidgets('distance and speed show only once the GPS has said so', (
    t,
  ) async {
    final s = _to('Bengaluru');
    await open(t, s.id);
    expect(find.text('Finding the truck…'), findsOneWidget);
    expect(find.text('Speed'), findsNothing);
    expect(find.textContaining('Arrives'), findsNothing);

    repo.gps[s.id]!.add(_at(s, left: 120));
    await settle(t);
    expect(find.text('About 120 km left'), findsOneWidget);
    expect(find.text('120 km'), findsOneWidget);
    expect(find.text('48 km/h'), findsOneWidget);

    repo.gps[s.id]!.add(_at(s, left: 90, age: const Duration(hours: 1)));
    await settle(t);
    expect(find.text('48 km/h'), findsNothing);
    expect(find.textContaining('90 km'), findsNothing);
    expect(find.textContaining('Last seen 1 h ago'), findsNWidgets(2));

    // A truck already on the map stays there when its GPS fails.
    repo.gps[s.id]!.addError(Exception('down'));
    await settle(t);
    expect(find.textContaining('Last seen 1 h ago'), findsNWidgets(2));
    await close(t);
  });

  testWidgets('says why there is no truck on the map yet', (t) async {
    final s = _to('Bengaluru');
    await open(t, s.id);
    repo.gps[s.id]!.addError(Exception('down'));
    await settle(t);
    expect(find.text('Location not available right now'), findsOneWidget);
    repo.gps[s.id]!.addError(
      const RepositoryException(RepositoryException.noReport, 'None yet.'),
    );
    await settle(t);
    expect(
      find.text('Waiting for the truck\'s first location'),
      findsOneWidget,
    );
    await close(t);
  });

  testWidgets('a shipment without a truck shows no driver and no plate', (
    t,
  ) async {
    await open(t, _to('Mumbai').id);
    expect(find.text('Waiting in Delhi'), findsOneWidget);
    expect(find.text('Waiting for a truck'), findsOneWidget);
    expect(find.byType(F1Plate), findsNothing);
    await close(t);
  });

  testWidgets('a change on the server shows by itself', (t) async {
    final s = _to('Bengaluru');
    await open(t, s.id);
    await pullUp(t, 400);
    final before = _store.updates[s.id]!;
    expect(find.text('${before.length} updates'), findsOneWidget);
    // On the server every new status also changes the shipment.
    const status = 'in_transit_to_transporter';
    before.add(
      StatusUpdate(
        id: 'new',
        shipmentId: s.id,
        status: status,
        city: 'Kolhapur',
        createdAt: DateTime.now(),
      ),
    );
    repo.moved[s.id] = ShipmentModel.fromJson({
      'id': s.id,
      'pickup_city': s.pickupCity,
      'receiver_city': s.receiverCity,
      'truck_number': s.truckNumber,
      'status': status,
      'created_at': s.createdAt.toIso8601String(),
    });
    repo.live[s.id]!.add(null);
    await settle(t);
    expect(find.text('${before.length} updates'), findsOneWidget);
    expect(find.text('Kolhapur'), findsOneWidget);
    await close(t);
  });

  testWidgets('loading, no internet, and trying again keeps the choice', (
    t,
  ) async {
    final s = _to('Bengaluru');
    repo
      ..wait = Completer()
      ..offline = true;
    await open(t, s.id);
    expect(find.byType(F1Skeleton), findsWidgets);
    repo.wait!.complete();
    await settle(t);
    expect(find.text('No internet'), findsOneWidget);
    repo.offline = false;
    await t.tap(find.text('Try again'));
    await settle(t);
    expect(find.text('On the way'), findsOneWidget);

    // A refresh that fails keeps what is there.
    repo.offline = true;
    industryDataChanged.value++;
    await settle(t);
    expect(find.text('On the way'), findsOneWidget);
    await close(t);
  });

  testWidgets('nothing to track', (t) async {
    repo.empty = true;
    await open(t);
    expect(find.text('No active shipments to track'), findsOneWidget);
    await close(t);
  });

  testWidgets('Call dials the driver and the receiver', (t) async {
    final dialled = <String>[];
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      if (call.method == 'launch') {
        dialled.add((call.arguments as Map)['url'] as String);
      }
      return true;
    });
    await open(t, _to('Bengaluru').id);
    await pullUp(t);
    final calls = find.widgetWithText(F1Button, 'Call');
    expect(calls, findsNWidgets(2));
    await t.tap(calls.first);
    await settle(t);
    await t.tap(calls.last);
    await settle(t);
    expect(dialled, ['tel:9000000003', 'tel:9000000002']);
    await close(t);
  });
}
