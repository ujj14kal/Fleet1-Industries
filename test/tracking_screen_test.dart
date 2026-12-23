import 'dart:async';

import 'package:fleet1_app/core/data/sample_store.dart';
import 'package:fleet1_app/core/models/industry_models.dart';
import 'package:fleet1_app/core/models/shipment_model.dart';
import 'package:fleet1_app/core/repositories/industry_repository.dart';
import 'package:fleet1_app/core/repositories/sample_industry_repository.dart';
import 'package:fleet1_app/core/router/app_router.dart';
import 'package:fleet1_app/core/theme/app_theme.dart';
import 'package:fleet1_app/design/design.dart';
import 'package:fleet1_app/features/manufacturer/screens/m_tracking_screen.dart';
import 'package:fleet1_app/shared/widgets/map_look.dart';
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
    return super.listShipments(
      group: group,
      search: search,
      after: after,
      limit: limit,
    );
  }

  @override
  Stream<TruckPosition> watchTruck(ShipmentModel s) =>
      (gps[s.id] = StreamController<TruckPosition>()).stream;

  @override
  Stream<void> shipmentChanges(String id) =>
      (live[id] = StreamController<void>()).stream;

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

  String address() => appRouter.routeInformationProvider.value.uri.toString();
  Finder chip(ShipmentModel s) =>
      find.widgetWithText(ChoiceChip, '${s.displayCode} · ${s.receiverCity}');

  testWidgets('all trucks, then one, then all again', (t) async {
    final s = _to('Bengaluru');
    await open(t);
    expect(find.text('2 trucks on the road'), findsOneWidget);
    expect(find.text('1 shipment is waiting for a truck'), findsOneWidget);
    expect(repo.heard, {s.id, _to('Jaipur').id});

    await t.tap(find.text(s.truckNumber!));
    await settle(t);
    expect(address(), '/m/tracking?id=${s.id}');
    expect(t.widget<ChoiceChip>(chip(s)).selected, isTrue);
    expect(find.text('On the way'), findsOneWidget);
    expect(find.text('Sample Driver'), findsOneWidget);
    expect(repo.heard, {s.id}, reason: 'only the truck on screen');

    await t.tap(find.text('All trucks'));
    await settle(t);
    expect(address(), '/m/tracking');
    expect(find.text('2 trucks on the road'), findsOneWidget);
    expect(repo.heard, hasLength(2));
    await close(t);
    expect(repo.heard, isEmpty);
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
    expect(find.text(arrivalText(short: false)), findsOneWidget);
    expect(find.text('120 km'), findsOneWidget);
    expect(find.text('48 km/h'), findsOneWidget);

    repo.gps[s.id]!.add(_at(s, left: 90, age: const Duration(hours: 1)));
    await settle(t);
    expect(find.text('48 km/h'), findsNothing);
    expect(find.textContaining('90 km'), findsNothing);
    expect(find.textContaining('has stopped reporting'), findsOneWidget);

    repo.gps[s.id]!.addError(Exception('down'));
    await settle(t);
    expect(find.text('Location not available right now'), findsOneWidget);
    await close(t);
  });

  testWidgets('a shipment without a truck shows no driver and no plate', (
    t,
  ) async {
    await open(t, _to('Mumbai').id);
    expect(find.text('Waiting in Delhi'), findsOneWidget);
    expect(find.text('Waiting for a truck'), findsOneWidget);
    expect(find.byType(F1Plate), findsNothing);
    expect(repo.heard, isEmpty);
    await close(t);
  });

  testWidgets('a delivered shipment from a link is shown as delivered', (
    t,
  ) async {
    await open(t, _to('Lucknow').id);
    expect(find.text('Reached Lucknow'), findsOneWidget);
    expect(find.text('Waiting for a truck'), findsNothing);
    await close(t);
  });

  testWidgets('a link to a shipment that is gone shows all trucks', (t) async {
    await open(t, 'gone');
    expect(find.text('2 trucks on the road'), findsOneWidget);
    await close(t);
  });

  testWidgets('a change on the server shows by itself', (t) async {
    final s = _to('Bengaluru');
    await open(t, s.id);
    await pullUp(t, 400);
    final before = _store.updates[s.id]!;
    expect(find.text('${before.length} updates'), findsOneWidget);
    before.add(
      StatusUpdate(
        id: 'new',
        shipmentId: s.id,
        status: 'in_transit_to_receiver',
        city: 'Kolhapur',
        createdAt: DateTime.now(),
      ),
    );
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

  testWidgets('without a name or number nothing is made up or dialled', (
    t,
  ) async {
    final s = _store.addShipment({
      'goods_description': 'Goods',
      'pickup_city': 'Pune',
      'receiver_city': 'Agra',
      'truck_number': 'MH 12 XX 0009',
      'status': 'assigned',
    });
    await open(t, s.id);
    expect(find.text('Driver not available yet'), findsOneWidget);
    await t.tap(find.widgetWithText(F1Button, 'Call').first);
    await settle(t);
    expect(find.text('Coming soon'), findsOneWidget);
    await close(t);
  });

  test('an arrival time is an example in sample data and never real', () {
    expect(arrivalText(short: true, sample: true), 'Arrives today, 6:30 pm');
    expect(
      arrivalText(short: true, km: 90, sample: false),
      'Arrives — · 90 km left',
    );
    expect(
      arrivalText(short: false, km: 90, sample: false),
      'Arrival time not available yet',
    );
    expect(arrivalTime(sample: false), '—');
  });

  test('the history promises a next step only where it is certain', () {
    ShipmentModel s(String status) => ShipmentModel.fromJson({
      'id': 'a',
      'pickup_city': 'Pune',
      'receiver_city': 'Bengaluru',
      'status': status,
      'created_at': '2026-01-01T00:00:00Z',
    });
    final one = [
      StatusUpdate(
        id: '1',
        shipmentId: 'a',
        status: 'something_new',
        createdAt: DateTime(2026),
      ),
    ];
    final moving = trackEvents(s('in_transit_to_receiver'), one);
    expect(moving.map((e) => e.title), ['Something new', 'Delivered']);
    expect(moving.map((e) => e.when), [F1When.now, F1When.next]);
    expect(trackEvents(s('picked_up'), one), hasLength(1));
    expect(trackEvents(s('delivered'), one).single.when, F1When.done);
  });

  test('the road is cut where the truck is', () {
    const road = [LatLng(20, 75), LatLng(20, 76), LatLng(21, 76)];
    final (driven, ahead) = splitRoad(road, const LatLng(20.5, 76.01));
    expect(driven, hasLength(3));
    expect(ahead, hasLength(2));
    expect(driven.last, ahead.first);
    expect(ahead.first.latitude, closeTo(20.5, 1e-6));
    expect(ahead.first.longitude, closeTo(76, 1e-6));
  });
}
