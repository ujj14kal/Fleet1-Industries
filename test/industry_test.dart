import 'package:fleet1_app/core/data/sample_store.dart';
import 'package:fleet1_app/core/models/industry_models.dart';
import 'package:fleet1_app/core/router/app_router.dart';
import 'package:fleet1_app/features/manufacturer/screens/m_tags_screen.dart'
    show readPackageNumbers;
import 'package:fleet1_app/core/repositories/industry_repository.dart';
import 'package:fleet1_app/core/repositories/sample_industry_repository.dart';
import 'package:fleet1_app/core/services/location_book_service.dart';
import 'package:fleet1_app/core/services/pdf_service.dart';
import 'package:fleet1_app/core/services/pricing_service.dart';
import 'package:fleet1_app/core/theme/app_theme.dart';
import 'package:fleet1_app/design/design.dart';
import 'package:fleet1_app/shared/constants/truck_catalogue.dart';
import 'package:fleet1_app/shared/constants/weight_limits.dart';
import 'package:fleet1_app/shared/widgets/industry_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final store = SampleStore.instance;

Future<void> open(WidgetTester tester, String route) async {
  tester.view.physicalSize = const Size(375 * 3, 812 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  appRouter.go(route);
  await tester.pumpWidget(
    MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: appRouter),
  );
  await settle(tester);
}

/// Loading animations never finish, so step time instead of pumpAndSettle.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> type(WidgetTester tester, String label, String text) async {
  final field = find.descendant(
    of: find
        .ancestor(of: find.text(label), matching: find.byType(Column))
        .first,
    matching: find.byType(TextField),
  );
  await tester.ensureVisible(field.first);
  await tester.enterText(field.first, text);
  await tester.pump();
}

Future<void> tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await settle(tester);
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store.seed();
    industryRepository = SampleIndustryRepository();
  });

  group('price', () {
    test('part load adds handling, and no GST', () {
      final q = PricingService.quote(
        pickupCity: 'Delhi',
        deliveryCity: 'Jaipur',
        loadType: 'part_load',
        weightKg: 1000,
        packages: 10,
      );
      expect(q.handling, 100);
      expect((q.gst, q.hasGst), (0, false));
      expect(q.total, q.freight + q.handling);
    });

    test('small loads pay the minimum', () {
      final q = PricingService.quote(
        pickupCity: 'Delhi',
        deliveryCity: 'Noida',
        loadType: 'part_load',
        weightKg: 1,
        packages: 1,
      );
      expect(q.freight, RateCard.ptlMinimum);
    });

    test('refuses an overloaded truck', () {
      expect(
        () => PricingService.quote(
          pickupCity: 'Delhi',
          deliveryCity: 'Mumbai',
          loadType: 'full_load',
          weightKg: 9000,
          packages: 1,
          truckTypeId: 'open_17ft',
        ),
        throwsA(isA<OverweightError>()),
      );
    });

    test('an overweight refusal names the load, the excess and the rule', () {
      Map<String, dynamic> truck(String id) =>
          kTruckCatalogue.firstWhere((t) => t['id'] == id);
      expect(overweightReason(truck('container_32ft'), 15000), isNull);
      expect(
        overweightReason(truck('container_32ft'), 15000.5),
        allOf(
          contains('15,001 kg'),
          contains('1 kg over'),
          contains('3-axle truck may weigh at most 28,000 kg'),
        ),
      );
      expect(
        overweightReason(truck('trailer_32ft'), 31000),
        contains('5-axle trailer may weigh at most 49,000 kg'),
      );
      for (final t in kTruckCatalogue) {
        expect(overweightReason(t, 99999), isNotNull, reason: '${t['id']}');
      }
      expect(partLoadOverweightReason(30000), isNull);
      expect(partLoadOverweightReason(30001), contains('30,001 kg'));
    });
  });

  test('every package in every booking gets a unique tag', () {
    final all = store.tags.values.expand((t) => t).map((t) => t.qrData);
    expect(all.toSet().length, all.length);
    for (final s in store.shipments) {
      expect(store.tags[s.id]!.length, s.quantity);
    }
  });

  test('only assigned, active shipments report a truck', () async {
    final fresh = store.shipments.firstWhere((s) => s.status == 'pending');
    final done = store.shipments.firstWhere((s) => s.isDelivered);
    expect(await industryRepository.watchTruck(fresh).isEmpty, isTrue);
    expect(await industryRepository.watchTruck(done).isEmpty, isTrue);
    final moving = store.shipments.firstWhere((s) => s.isTrackable);
    expect(
      (await industryRepository.watchTruck(moving).first).truckNumber,
      moving.truckNumber,
    );
  });

  test('saved receivers from the old app are kept', () async {
    SharedPreferences.setMockInitialValues({
      'fleet1_saved_addresses': [
        '{"name":"Old","phone":"9000000004","address":"A","city":"Pune","pincode":"411001"}',
      ],
    });
    final all = await LocationBookService.getAll(type: 'delivery');
    expect(all.single.contactName, 'Old');
    await LocationBookService.save(
      const SavedLocation(
        id: 'n',
        label: 'New',
        type: 'pickup',
        contactName: 'N',
        phone: '9000000005',
        address: 'B',
        city: 'Delhi',
        pincode: '110001',
      ),
    );
    expect(await LocationBookService.getAll(), hasLength(2));
    await LocationBookService.delete('n');
    expect(await LocationBookService.getAll(), hasLength(1));
  });

  test('PDFs are created', () async {
    final s = store.shipments.firstWhere((s) => s.isDelivered);
    final invoice = store.invoices.firstWhere((i) => i.shipmentId == s.id);
    for (final bytes in [
      await PdfService.tags(s, store.tags[s.id]!),
      await PdfService.bookingReceipt(s, store.profile),
      await PdfService.deliveryProof(s, store.proofs[s.id]!, store.profile),
      await PdfService.invoice(invoice, s, store.profile),
    ]) {
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    }
  });

  group('screens fit a small phone', () {
    final routes = <String, (String Function(), String)>{
      'home': (() => '/m/home', 'Invoices to pay'),
      'shipments': (() => '/m/shipments', 'Shipments'),
      'booking': (() => '/m/create', 'New shipment'),
      'tracking': (() => '/m/tracking', 'On the way'),
      'profile': (() => '/m/profile', 'Billing and payments'),
      'locations': (() => '/m/locations', 'Add pickup location'),
      'team': (() => '/m/team', 'Add person'),
      'billing': (() => '/m/billing', 'To pay'),
      'notifications': (() => '/m/notifications', 'Mark all read'),
      'reset': (() => '/forgot-password', 'Send code'),
      'login': (() => '/login', 'Get code by SMS'),
      'detail': (
        () => '/m/shipment/${store.shipments.last.id}',
        'Package QR tags',
      ),
      'tags': (
        () => '/m/shipment/${store.shipments.last.id}/tags',
        'Package QR Tags',
      ),
      'proof': (
        () => '/m/shipment/${store.shipments.last.id}/proof',
        'Received by',
      ),
      'invoice': (() => '/m/invoice/${store.invoices.last.id}', 'Booking ID'),
    };
    for (final MapEntry(key: name, value: (route, text)) in routes.entries) {
      testWidgets(name, (tester) async {
        await open(tester, route());
        expect(find.text(text), findsWidgets);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 6));
      });
    }
  });

  test('package numbers can be written as a person writes them', () {
    expect(readPackageNumbers('1-3, 7', 12), {1, 2, 3, 7});
    expect(readPackageNumbers('2 – 4 9', 12), {2, 3, 4, 9});
    for (final wrong in ['', '0', '13', '5-3', 'a', '1-', '3-99']) {
      expect(readPackageNumbers(wrong, 12), isNull, reason: wrong);
    }
  });

  testWidgets('only the chosen tags are printed', (tester) async {
    final s = store.shipments.firstWhere((s) => (s.quantity ?? 0) > 3);
    await open(tester, '/m/shipment/${s.id}/tags');
    expect(find.text('Print or share ${s.quantity} tags'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '1-2, 3');
    await tester.tap(find.text('Choose these'));
    await settle(tester);
    expect(find.text('Print or share 3 tags'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Print package 1'));
    await settle(tester);
    expect(find.text('Print or share 2 tags'), findsOneWidget);
    await tester.tap(find.text('Choose all'));
    await settle(tester);
    await tester.tap(find.text('Choose none'));
    await settle(tester);
    expect(find.text('Choose a tag to print'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  });

  /// Fills in the person at one end of the trip.
  Future<void> typeStop(WidgetTester tester, String name) async {
    await type(tester, name, 'Someone');
    await type(tester, 'Phone', '9000000006');
  }

  Future<void> typeRoute(WidgetTester tester) async {
    await typeStop(tester, 'Contact name');
    await choose(tester, find.text('Choose pickup address'), 'Agra');
    await tap(tester, find.widgetWithText(TextField, 'Choose a date'));
    await tap(tester, find.text('OK'));
    await tap(tester, find.text('Next'));
    await typeStop(tester, 'Receiver name');
    await choose(tester, find.text('Choose delivery address'), 'Ajmer');
    await tap(tester, find.text('Next'));
  }

  testWidgets('booking: a review comes before anything is booked', (
    tester,
  ) async {
    await open(tester, '/m/create');
    final before = store.shipments.length;

    await tap(tester, find.text('Next'));
    expect(
      find.text('Choose the pickup address on Google Maps.'),
      findsOneWidget,
    );
    await typeRoute(tester);

    await tap(tester, find.text('Next'));
    expect(find.text('Describe the goods.'), findsOneWidget);
    await type(tester, 'Goods', 'Test goods');
    await type(tester, 'Units', '3');
    await type(tester, 'Total weight', '500');
    await type(tester, 'Value of the goods', '60000');
    await tap(tester, find.text('Next'));
    await tap(tester, find.text('Review'));

    expect(find.text('Review your booking'), findsOneWidget);
    expect(store.shipments.length, before);

    await tap(tester, find.textContaining('Confirm booking'));
    expect(store.shipments.length, before + 1);
    expect(store.tags[store.shipments.first.id], hasLength(3));
    expect(find.text('Shipment booked'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('pickup and delivery cannot be the same place', (tester) async {
    await open(tester, '/m/create');
    await typeStop(tester, 'Contact name');
    await choose(tester, find.text('Choose pickup address'), 'Agra');
    await tap(tester, find.widgetWithText(TextField, 'Choose a date'));
    await tap(tester, find.text('OK'));
    await tap(tester, find.text('Next'));
    await typeStop(tester, 'Receiver name');
    await choose(tester, find.text('Choose delivery address'), 'Agra');
    await tap(tester, find.text('Next'));
    expect(
      find.text('This is the pickup address. Choose where the goods go.'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('truck cards show spare or extra weight', (tester) async {
    await open(tester, '/m/create');
    await typeRoute(tester);
    await type(tester, 'Goods', 'Test goods');
    await type(tester, 'Units', '3');
    await type(tester, 'Total weight', '5000.5');
    await type(tester, 'Value of the goods', '60000');
    await tap(tester, find.text('Next'));
    await tap(tester, find.text('Full truck'));
    // 7,000 kg truck, and the 5,000 kg truck that is half a kilogram too small.
    expect(find.text('Under limit'), findsWidgets);
    expect(find.text('1,999 kg spare'), findsWidgets);
    expect(find.text('Over limit'), findsWidgets);
    expect(find.text('1 kg over'), findsWidgets);
    expect(find.textContaining('Red trucks are too small'), findsOneWidget);

    // Of the trucks, not of the two ways to travel.
    int chosen() => tester
        .widgetList<F1TruckCard>(find.byType(F1TruckCard))
        .where((c) => c.selected && c.title != 'Full truck')
        .length;
    await tap(tester, find.text('1 kg over').first);
    expect(find.textContaining('which is 1 kg over'), findsOneWidget);
    expect(find.text('See the official government rule'), findsOneWidget);
    await tap(tester, find.text('Choose another truck'));
    expect(chosen(), 0);
    await tap(tester, find.text('1,999 kg spare').first);
    expect(chosen(), 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('the app opens at the login, without asking for a role', (
    tester,
  ) async {
    await open(tester, '/splash');
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
    await tap(tester, find.text('Get started'));
    expect(find.text('Get code by SMS'), findsOneWidget);
    expect(find.textContaining('Manufacturer'), findsNothing);
    expect(find.textContaining('Transporter'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('shipment buttons on the map page can be read', (tester) async {
    await open(tester, '/m/tracking');
    final colors = <bool, Color?>{};
    for (final e in find.byType(ChoiceChip).evaluate()) {
      final text = find.descendant(
        of: find.byWidget(e.widget),
        matching: find.byType(RichText),
      );
      colors[(e.widget as ChoiceChip).selected] = tester
          .widget<RichText>(text.first)
          .text
          .style
          ?.color;
    }
    expect(colors[true], F1Colors.surface);
    expect(colors[false], F1Colors.navy);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('the details slide off the map and come back', (tester) async {
    await open(tester, '/m/tracking');
    double top() => tester.getTopLeft(find.byType(CustomScrollView)).dy;
    double left() =>
        tester.getBottomLeft(find.byType(CustomScrollView)).dy - top();
    final resting = top();
    expect(find.text('HR 55 XX 0002').hitTestable(), findsOneWidget);

    // By the button, and back.
    await tester.tap(find.byTooltip('Show the full map'));
    await settle(tester);
    expect(left(), lessThan(100));
    expect(find.text('HR 55 XX 0002').hitTestable(), findsNothing);
    expect(find.byTooltip('Show the details').hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('Show the details'));
    await settle(tester);
    expect(top(), closeTo(resting, 1));

    // By hand, and back.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 230));
    await settle(tester);
    expect(left(), lessThan(100));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -230));
    await settle(tester);
    expect(top(), closeTo(resting, 1));

    // From fully up and scrolled, one pull still lifts it afterwards.
    for (var i = 0; i < 3; i++) {
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
      await settle(tester);
    }
    expect(top(), lessThan(resting - 100));
    await tester.tap(find.byTooltip('Show the full map'));
    await settle(tester);
    expect(left(), lessThan(100));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -230));
    await settle(tester);
    expect(top(), closeTo(resting, 1));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  });

  test('weights read like 11,000 kg', () {
    expect(formatKg(11000.0), '11,000 kg');
    expect(formatKg(9000.5), '9,000.5 kg');
    expect(formatKg(null), '—');
  });

  group('search and filters', () {
    test('invoices, payments and notifications', () async {
      final repo = industryRepository;
      Future<List<Invoice>> invoices(
        InvoiceFilter f, [
        String text = '',
      ]) async => (await repo.listInvoices(filter: f, search: text)).items;
      final all = await invoices(InvoiceFilter.all);
      final paid = await invoices(InvoiceFilter.paid);
      final unpaid = await invoices(InvoiceFilter.unpaid);
      expect(paid, isNotEmpty);
      expect(paid.every((i) => i.isPaid), isTrue);
      expect(paid.length + unpaid.length, all.length);
      expect(
        (await invoices(InvoiceFilter.overdue)).every((i) => i.isOverdue),
        isTrue,
      );
      final one = all.first;
      final found = await invoices(
        InvoiceFilter.all,
        ' ${one.number.toLowerCase()} ',
      );
      expect(found.map((i) => i.id), [one.id]);
      expect(await invoices(InvoiceFilter.all, 'nothing'), isEmpty);
      expect((await repo.listPayments(search: 'nothing')).items, isEmpty);
      expect((await repo.listPayments()).items, isNotEmpty);

      final unread = await repo.listNotifications(filter: NoticeFilter.unread);
      expect(unread.items, isNotEmpty);
      expect(unread.items.every((n) => !n.read), isTrue);
      final bills = await repo.listNotifications(filter: NoticeFilter.billing);
      expect(bills.items.every((n) => n.type == 'billing'), isTrue);
    });

    testWidgets('on the billing page', (tester) async {
      await open(tester, '/m/billing');
      final paid = store.invoices.firstWhere((i) => i.isPaid);
      final open1 = store.invoices.firstWhere((i) => !i.isPaid);
      await tap(tester, find.widgetWithText(F1ChoicePill, 'Paid'));
      expect(find.text(paid.number), findsOneWidget);
      expect(find.text(open1.number), findsNothing);
      await tester.enterText(find.byType(TextField).first, open1.number);
      await settle(tester);
      expect(find.text('No invoice matches'), findsOneWidget);
      await tap(tester, find.widgetWithText(F1ChoicePill, 'All'));
      expect(find.text(open1.number), findsWidgets);
      expect(find.text(paid.number), findsNothing);
      await tap(tester, find.byTooltip('Clear search'));
      expect(find.text(paid.number), findsOneWidget);
    });

    testWidgets('a package by its number', (tester) async {
      final s = store.shipments.firstWhere((s) => (s.quantity ?? 0) > 9);
      await open(tester, '/m/shipment/${s.id}/tags');
      await tester.enterText(find.byType(TextField).first, '7');
      await settle(tester);
      expect(find.text('7 of ${s.quantity}'), findsOneWidget);
      expect(find.text('1 of ${s.quantity}'), findsNothing);
    });

    testWidgets('a shipment to track', (tester) async {
      await open(tester, '/m/tracking');
      await tap(tester, find.widgetWithText(ActionChip, 'Find'));
      final s = store.shipments.lastWhere((s) => s.isActive);
      await tester.enterText(find.byType(TextField), s.displayCode);
      await settle(tester);
      await tester.tap(find.text(s.displayCode).last);
      await settle(tester);
      expect(
        tester
            .widget<ChoiceChip>(
              find.widgetWithText(
                ChoiceChip,
                '${s.displayCode} · ${s.receiverCity}',
              ),
            )
            .selected,
        isTrue,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 6));
    });
  });
}
