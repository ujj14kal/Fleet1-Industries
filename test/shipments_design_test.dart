import 'dart:async';

import 'package:fleet1_app/core/data/sample_store.dart';
import 'package:fleet1_app/core/models/industry_models.dart';
import 'package:fleet1_app/core/models/shipment_model.dart';
import 'package:fleet1_app/core/repositories/industry_repository.dart';
import 'package:fleet1_app/core/repositories/sample_industry_repository.dart';
import 'package:fleet1_app/core/router/app_router.dart';
import 'package:fleet1_app/core/theme/app_theme.dart';
import 'package:fleet1_app/design/design.dart';
import 'package:fleet1_app/features/manufacturer/screens/m_shipment_parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final store = SampleStore.instance;

class _Repository extends SampleIndustryRepository {
  bool offline = false, noTotals = false, noMorePages = false;
  bool noPhotos = false;

  @override
  Future<Uint8List> damagePhoto(String path) async =>
      noPhotos ? throw TimeoutException('offline') : super.damagePhoto(path);

  Completer<void>? wait;
  final groups = <ShipmentGroup>[];
  DeliveryCode? code;
  int codesAsked = 0;

  @override
  Future<DeliveryCode?> getDeliveryCode(String id) async {
    codesAsked++;
    return code;
  }

  @override
  Future<PageOf<ShipmentModel>> listShipments({
    ShipmentGroup group = ShipmentGroup.all,
    String search = '',
    PageCursor? after,
    int limit = kPageSize,
  }) async {
    // The bar with the active rides asks for twenty by itself.
    if (limit != 20 || group != ShipmentGroup.active) groups.add(group);
    await wait?.future;
    if (offline || (noMorePages && after != null)) {
      throw TimeoutException('offline');
    }
    return super.listShipments(
      group: group,
      search: search,
      after: after,
      limit: limit,
    );
  }

  @override
  Future<DashboardSummary> dashboardSummary() async {
    if (offline || noTotals) throw TimeoutException('offline');
    return super.dashboardSummary();
  }

  @override
  Future<ShipmentModel?> getShipment(String id) async {
    if (offline) throw TimeoutException('offline');
    return super.getShipment(id);
  }
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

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

Future<void> tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await settle(tester);
}

Finder chip(String label) => find.widgetWithText(F1ChoicePill, label);
F1ChoicePill chipOf(WidgetTester tester, String label) =>
    tester.widget<F1ChoicePill>(chip(label));

ShipmentModel add(String status, {DateTime? at}) => store.addShipment({
  'goods_description': 'Test goods',
  'quantity': 2,
  'weight': 100.0,
  'pickup_city': 'Agra',
  'receiver_city': 'Ajmer',
  'receiver_name': 'Someone',
  'receiver_phone': '9000000007',
  'status': status,
}, at: at ?? DateTime(2026, 1, 1));

void main() {
  late _Repository repo;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store.seed();
    industryRepository = repo = _Repository();
  });

  group('delivery code', () {
    testWidgets('shows for the receiver, and says when it is over', (
      tester,
    ) async {
      final s = add('in_transit_to_receiver');
      await open(tester, '/m/shipment/${s.id}');
      expect(find.text('Delivery code'), findsNothing);
      repo.code = DeliveryCode(
        code: '482913',
        expiresAt: DateTime.now().add(const Duration(minutes: 10)),
      );
      // The driver asked for it: the server changes the shipment.
      industryDataChanged.value++;
      await settle(tester);
      expect(find.text('482 913'), findsOneWidget);
      expect(find.textContaining('Pass this code on'), findsOneWidget);
      expect(
        find.textContaining('before the goods arrive at the destination'),
        findsOneWidget,
      );

      repo.code = DeliveryCode(code: '111222', expiresAt: DateTime(2026));
      industryDataChanged.value++;
      await settle(tester);
      expect(find.text('482 913'), findsNothing);
      expect(find.text('The delivery code has expired'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('is not asked for before the last leg', (tester) async {
      final s = add('picked_up');
      await open(tester, '/m/shipment/${s.id}');
      expect(repo.codesAsked, 0);
    });
  });

  group('list', () {
    testWidgets('chips show true totals, not the rows loaded', (tester) async {
      for (var i = 0; i < 50; i++) {
        add('pending');
      }
      add('cancelled');
      await open(tester, '/m/shipments');
      expect(chipOf(tester, 'All').count, 57);
      expect(chipOf(tester, 'Active').count, 53);
      expect(chipOf(tester, 'Delivered').count, 3);
      expect(chipOf(tester, 'Cancelled').count, isNull);
    });

    testWidgets('works without totals', (tester) async {
      repo.noTotals = true;
      await open(tester, '/m/shipments');
      expect(chipOf(tester, 'All').count, isNull);
      expect(find.byType(F1ShipmentRow), findsNWidgets(3));
    });

    testWidgets('the tab in the address and the chip stay in step', (
      tester,
    ) async {
      await open(tester, '/m/shipments?tab=2');
      expect(chipOf(tester, 'Delivered').selected, isTrue);
      expect(repo.groups.toSet(), {ShipmentGroup.delivered});
      expect(find.byType(F1ShipmentRow), findsNWidgets(3));

      await tap(tester, chip('All'));
      expect(find.byType(F1ShipmentRow), findsNWidgets(3));
      // The same link again must open its tab again.
      appRouter.go('/m/shipments?tab=2');
      await settle(tester);
      expect(chipOf(tester, 'Delivered').selected, isTrue);
      expect(find.byType(F1ShipmentRow), findsNWidgets(3));

      appRouter.go('/m/shipments?tab=9');
      await settle(tester);
      expect(chipOf(tester, 'All').selected, isTrue);
    });

    testWidgets('nothing found, then show all', (tester) async {
      await open(tester, '/m/shipments?tab=1');
      await tester.enterText(find.byType(TextField), 'zzzz');
      await settle(tester);
      expect(find.text('Nothing matches'), findsOneWidget);
      await tap(tester, find.text('Show all'));
      expect(chipOf(tester, 'All').selected, isTrue);
      expect(find.text('zzzz'), findsNothing);
      expect(find.byType(F1ShipmentRow), findsNWidgets(3));
    });

    testWidgets('the search can be cleared', (tester) async {
      await open(tester, '/m/shipments');
      await tester.enterText(find.byType(TextField), 'textile');
      await settle(tester);
      expect(find.byType(F1ShipmentRow), findsOneWidget);
      await tap(tester, find.byTooltip('Clear search'));
      expect(find.byType(F1ShipmentRow), findsNWidgets(3));
    });

    testWidgets('grey shapes while loading, then pull to refresh', (
      tester,
    ) async {
      final wait = repo.wait = Completer<void>();
      await open(tester, '/m/shipments');
      expect(find.byType(F1Skeleton), findsWidgets);
      wait.complete();
      await settle(tester);
      expect(find.byType(F1Skeleton), findsNothing);

      add('pending', at: DateTime.now());
      await tester.fling(
        find.byType(F1ShipmentRow).first,
        const Offset(0, 400),
        1000,
      );
      await settle(tester);
      expect(find.byType(F1ShipmentRow), findsNWidgets(3));
      expect(chipOf(tester, 'All').count, 7);
    });

    testWidgets('a page that fails keeps the rows and can be retried', (
      tester,
    ) async {
      for (var i = 0; i < 50; i++) {
        add('pending');
      }
      repo.noMorePages = true;
      await open(tester, '/m/shipments');
      // Twenty are here. The rows after them cannot be fetched.
      for (var i = 0; i < 6; i++) {
        // Finished trips have a Rebook button, so their page is longer.
        await tester.drag(find.byType(ListView).last, const Offset(0, -400));
        await settle(tester);
        await tap(tester, find.text('See next'));
      }
      expect(find.text('Try again'), findsOneWidget);
      expect(find.byType(F1ShipmentRow), findsWidgets);
      repo.noMorePages = false;
      await tap(tester, find.text('Try again'));
      expect(find.text('Try again'), findsNothing);
      expect(find.byType(F1ShipmentRow), findsNWidgets(3));
    });

    testWidgets('a new company sees where shipments will be', (tester) async {
      store.signOut();
      await open(tester, '/m/shipments');
      expect(find.text('No shipments yet'), findsOneWidget);
    });
  });

  group('parts the app does not have yet', () {
    testWidgets('are not on the screens', (tester) async {
      await open(tester, '/m/shipments');
      for (final text in ['Draft', 'At hub', 'Moving', 'Booked']) {
        expect(chip(text), findsNothing);
      }
      for (final s in [
        ...store.shipments.take(3),
        store.shipments.firstWhere((s) => s.isDelivered),
        add('cancelled'),
      ]) {
        await open(tester, '/m/shipment/${s.id}');
        expect(find.text('Shipment details'), findsOneWidget);
        expect(find.textContaining('Arriv'), findsNothing);
        expect(find.text('Cancel shipment'), findsNothing);
        expect(find.textContaining('Gate'), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a link brings its chip into view', (tester) async {
      await open(tester, '/m/shipments?tab=3');
      final place = tester.getRect(chip('Cancelled'));
      expect(place.left, greaterThanOrEqualTo(0));
      expect(place.right, lessThanOrEqualTo(390));
    });
  });

  group('details', () {
    testWidgets('a truck on the road can be tracked and called', (
      tester,
    ) async {
      final s = store.shipments.firstWhere((s) => s.isTrackable);
      // A phone without a phone app, which remembers what it was asked.
      const dialler = MethodChannel('plugins.flutter.io/url_launcher');
      final asked = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(dialler, (call) async {
        asked.add((call.arguments as Map)['url'] as String);
        return false;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(dialler, null));
      await open(tester, '/m/shipment/${s.id}');
      expect(find.text('On the way'), findsOneWidget);
      expect(find.widgetWithText(F1Plate, s.truckNumber!), findsOneWidget);
      expect(find.text('Track truck'), findsOneWidget);
      await tap(tester, find.text('Call').first);
      expect(asked, ['tel:${s.driverPhone}']);
      // The number is shown instead.
      expect(
        find.text('Could not open the phone app. Call ${s.driverPhone}.'),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('a new booking waits for a truck', (tester) async {
      await open(tester, '/m/shipment/${store.shipments.first.id}');
      expect(find.text('Waiting for a truck'), findsOneWidget);
      expect(find.text('Track truck'), findsNothing);
      expect(find.text('Available after delivery'), findsOneWidget);
      expect(find.text('Comes after delivery'), findsOneWidget);
    });

    testWidgets('goods damaged before loading, with photos', (tester) async {
      await open(tester, '/m/shipment/${store.damage.keys.single}');
      expect(find.text('Goods damaged before loading'), findsOneWidget);
      expect(find.text('2 of 30 packages damaged'), findsOneWidget);
      expect(find.text('Packages 4, 11'), findsOneWidget);
      await tap(tester, find.bySemanticsLabel('Photo 2 of the damage'));
      expect(find.text('Photo of the damage'), findsOneWidget);
    });

    testWidgets('a booking without a report has no damage card', (
      tester,
    ) async {
      await open(tester, '/m/shipment/${store.shipments.first.id}');
      expect(find.text('Goods damaged before loading'), findsNothing);
    });

    testWidgets('a damage photo that fails can be loaded again', (
      tester,
    ) async {
      repo.noPhotos = true;
      await open(tester, '/m/shipment/${store.damage.keys.single}');
      expect(find.text('Load the photo again'), findsNWidgets(2));
      repo.noPhotos = false;
      await tap(tester, find.text('Load the photo again').first);
      expect(find.text('Load the photo again'), findsOneWidget);
      expect(find.bySemanticsLabel('Photo 1 of the damage'), findsOneWidget);
    });

    testWidgets('proof and invoice open after delivery', (tester) async {
      final s = store.shipments.firstWhere((s) => s.isDelivered);
      await open(tester, '/m/shipment/${s.id}');
      expect(find.text('Reached ${s.receiverCity}'), findsOneWidget);
      await tap(tester, find.text('Delivery proof'));
      expect(find.text('Download PDF'), findsOneWidget);
      await tap(tester, find.bySemanticsLabel('Back').last);
      expect(find.text('Shipment details'), findsOneWidget);
      final invoice = store.invoices.firstWhere((i) => i.shipmentId == s.id);
      await tap(tester, find.text('Invoice'));
      expect(find.textContaining(invoice.number), findsWidgets);
    });

    testWidgets('no internet, then try again', (tester) async {
      repo.offline = true;
      await open(tester, '/m/shipment/${store.shipments.first.id}');
      expect(find.text('No internet'), findsOneWidget);
      repo.offline = false;
      await tap(tester, find.text('Try again'));
      expect(find.text('Waiting for a truck'), findsOneWidget);
    });

    testWidgets('a wrong address says so', (tester) async {
      await open(tester, '/m/shipment/none');
      expect(find.text('Shipment not found'), findsOneWidget);
      await open(tester, '/m/shipment/none/tags');
      expect(find.text('No tags'), findsOneWidget);
      await open(tester, '/m/shipment/none/proof');
      expect(find.text('No delivery proof yet'), findsOneWidget);
    });

    test('history: what happened, and where it is now', () {
      List<F1Event> events(ShipmentModel s) =>
          shipmentEvents(s, store.updates[s.id]!);
      final moving = events(
        store.shipments.firstWhere((s) => s.pickupCity == 'Pune'),
      );
      expect(moving.map((e) => e.title), [
        'Booked',
        'Truck assigned',
        'Picked up',
        'In transit',
      ]);
      expect(moving.map((e) => e.when), [
        F1When.done,
        F1When.done,
        F1When.done,
        F1When.now,
      ]);
      final done = events(store.shipments.firstWhere((s) => s.isDelivered));
      expect(done.map((e) => e.when).toSet(), {F1When.done});
      expect(events(add('cancelled')).map((e) => e.when).toSet(), {
        F1When.done,
      });
    });
  });

  testWidgets('a tag opens large, with the code to type', (tester) async {
    final s = store.shipments.first;
    final tag = store.tags[s.id]!.first;
    await open(tester, '/m/shipment/${s.id}/tags');
    await tap(tester, find.text(tag.packageId));
    expect(find.text(tag.printedCode), findsOneWidget);
    expect(find.text('Package 1 of ${tag.total}'), findsOneWidget);
  });
}
