import 'dart:async';

import 'package:fleet1_app/core/data/sample_store.dart';
import 'package:fleet1_app/core/models/industry_models.dart';
import 'package:fleet1_app/core/models/shipment_model.dart';
import 'package:fleet1_app/core/repositories/industry_repository.dart';
import 'package:fleet1_app/core/repositories/sample_industry_repository.dart';
import 'package:fleet1_app/core/router/app_router.dart';
import 'package:fleet1_app/core/theme/app_theme.dart';
import 'package:fleet1_app/design/design.dart';
import 'package:fleet1_app/features/manufacturer/screens/create_shipment/static_parts.dart';
import 'package:fleet1_app/shared/widgets/location_form_sheet.dart';
import 'package:fleet1_app/shared/widgets/pick_one.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final store = SampleStore.instance;

/// Can be slow, refuse a price, or lose the reply to a booking.
class TestRepository extends SampleIndustryRepository {
  Object? quoteError, locationError;
  Completer<void>? savingLocation;
  int quotes = 0, loseReplies = 0;
  Map<String, dynamic>? asked;

  @override
  Future<BookingQuote> quoteBooking(Map<String, dynamic> booking) async {
    quotes++;
    asked = booking;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (quoteError != null) throw quoteError!;
    return super.quoteBooking(booking);
  }

  @override
  Future<ShipmentModel> createBooking(String quoteId, String key) async {
    final saved = await super.createBooking(quoteId, key);
    if (loseReplies-- > 0) throw TimeoutException('reply lost');
    return saved;
  }

  @override
  Future<List<SavedLocation>> listLocations() async =>
      locationError == null ? super.listLocations() : throw locationError!;

  @override
  Future<void> saveLocation(SavedLocation location) async {
    await savingLocation?.future;
    return super.saveLocation(location);
  }
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> open(
  WidgetTester tester,
  String route, {
  Size size = const Size(390, 844),
  double letters = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = letters;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  appRouter.go(route);
  await tester.pumpWidget(
    MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: appRouter),
  );
  await settle(tester);
}

Finder field(String label) =>
    find.byWidgetPredicate((w) => w is F1Field && w.label == label);

String textOf(WidgetTester tester, String label) =>
    tester.widget<F1Field>(field(label)).controller!.text;

Future<void> type(WidgetTester tester, String label, String text) async {
  await tester.ensureVisible(field(label));
  await tester.enterText(
    find.descendant(of: field(label), matching: find.byType(TextField)),
    text,
  );
  await tester.pump();
}

Future<void> tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await settle(tester);
}

Future<void> next(WidgetTester tester) => tap(tester, find.text('Next'));

void shows(int step) =>
    expect(find.textContaining('Step $step of 4'), findsOneWidget);

/// Needs both cities in the address of the page.
Future<void> fillRoute(WidgetTester tester) async {
  await type(tester, 'Pickup address', 'Plot 1');
  await type(tester, 'PIN code', '110001');
  await type(tester, 'Contact name', 'Asha');
  await type(tester, 'Phone', '9000000006');
  await tap(tester, field('Pickup date'));
  await tap(tester, find.text('OK'));
  await next(tester);
}

Future<void> fillLoad(WidgetTester tester, [String kg = '500']) async {
  await type(tester, 'Goods', 'Test goods');
  await type(tester, 'Units', '3');
  await type(tester, 'Total weight', kg);
  await next(tester);
}

Future<void> fillReceiver(WidgetTester tester) async {
  await type(tester, 'Name', 'Ravi');
  await type(tester, 'Phone', '9000000007');
  await type(tester, 'Delivery address', 'Shop 1');
  await type(tester, 'PIN code', '302001');
}

const trip = '/m/create?from=Bengaluru&to=mumbai';

void main() {
  late TestRepository repo;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store.seed();
    industryRepository = repo = TestRepository();
  });

  /// Lets timers end, and forgets the form before the next test.
  Future<void> close(WidgetTester tester) async {
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  }

  testWidgets('cities and type come from the address, once', (tester) async {
    await open(tester, '$trip&type=full_load');
    expect(find.text('Bengaluru → Mumbai'), findsOneWidget);
    expect(appRouter.state.uri.toString(), '/m/create');

    // A change made by hand survives a visit to another tab.
    await tap(tester, find.text('Mumbai'));
    await tester.enterText(find.byType(TextField).last, 'jai');
    await tester.pump();
    await tap(tester, find.text('Jaipur').last);
    await tap(tester, find.text('Home'));
    await tap(tester, find.text('Create'));
    expect(find.text('Bengaluru → Jaipur'), findsOneWidget);

    // Asking for the same trip again works again.
    appRouter.go(trip);
    await settle(tester);
    expect(find.text('Bengaluru → Mumbai'), findsOneWidget);

    // An old shipment's place that FLEET1 cannot price has to be replaced.
    appRouter.go('/m/create?from=Port+Blair&to=Mumbai');
    await settle(tester);
    expect(find.text('… → Mumbai'), findsOneWidget);
    expect(find.textContaining('Port Blair is not on our'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a new pickup city drops the address of the old one', (
    tester,
  ) async {
    await open(tester, trip);
    await type(tester, 'Pickup address', 'Plot 1');
    await type(tester, 'Contact name', 'Asha');
    appRouter.go('/m/create?from=Delhi&to=Mumbai');
    await settle(tester);
    expect(textOf(tester, 'Pickup address'), isEmpty);
    expect(textOf(tester, 'Contact name'), 'Asha');
    await close(tester);
  });

  testWidgets('going back keeps what was typed', (tester) async {
    await open(tester, trip);
    await fillRoute(tester);
    await fillLoad(tester, '9000');
    await tap(tester, find.text('Full truck'));
    await tap(tester, find.text('0 kg spare').first);
    await next(tester);
    await fillReceiver(tester);
    shows(4);

    // The bar's button, the phone's own back, then a name on the road.
    await tap(tester, find.bySemanticsLabel('Back'));
    shows(3);
    await tester.binding.handlePopRoute();
    await settle(tester);
    shows(2);
    expect(textOf(tester, 'Goods'), 'Test goods');
    await tap(tester, find.bySemanticsLabel('Back to Route'));
    shows(1);
    expect(textOf(tester, 'Pickup address'), 'Plot 1');
    await next(tester);
    await next(tester);
    expect(find.text('9,000 kg · 100% full'), findsOneWidget);
    await next(tester);
    expect(textOf(tester, 'Name'), 'Ravi');

    // Another weight: the truck has to be chosen again.
    await tap(tester, find.bySemanticsLabel('Back to Load'));
    await type(tester, 'Total weight', '9500');
    await next(tester);
    await next(tester);
    shows(3);
    expect(find.text('Choose a truck.'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a weight for the other type asks first', (tester) async {
    await open(tester, trip);
    await fillRoute(tester);
    await fillLoad(tester, '7000');
    await next(tester);
    expect(find.text('Full truck may suit this better'), findsOneWidget);
    await tap(tester, find.text('Switch to full truck'));
    shows(3);
    expect(find.text('Choose a truck'), findsWidgets);
    await tap(tester, find.text('Part load'));
    await next(tester);
    await tap(tester, find.text('Keep part load'));
    shows(4);
    await close(tester);
  });

  testWidgets('a load no truck can take stops at its step', (tester) async {
    await open(tester, trip);
    await fillRoute(tester);
    await fillLoad(tester, '30001');
    shows(2);
    expect(find.text('Too heavy for one truck.'), findsOneWidget);
    expect(find.text('See the official government rule'), findsOneWidget);
    await type(tester, 'Total weight', '30000');
    await next(tester);
    shows(3);
    await close(tester);
  });

  testWidgets('a refused price is explained, a double tap asks once', (
    tester,
  ) async {
    await open(tester, trip);
    await fillRoute(tester);
    await fillLoad(tester);
    await next(tester);
    await fillReceiver(tester);
    repo.quoteError = const RepositoryException(
      RepositoryException.overWeight,
      'Too much.',
    );
    await tester.tap(find.text('Review'));
    await tester.tap(find.text('Review'), warnIfMissed: false);
    await settle(tester);
    expect(repo.quotes, 1);
    expect(find.text('Too much.').hitTestable(), findsOneWidget);
    expect(find.text('See the official government rule'), findsOneWidget);

    repo.quoteError = null;
    await tap(tester, find.text('Review'));
    expect(find.text('Review and price'), findsOneWidget);
    expect(repo.asked, containsPair('pickup_city', 'Bengaluru'));
    expect(repo.asked, containsPair('pickup_state', 'Karnataka'));
    expect(repo.asked, containsPair('receiver_city', 'Mumbai'));
    expect(repo.asked, containsPair('receiver_pincode', '302001'));
    expect(repo.asked, containsPair('packaging_type', 'Box'));
    expect(repo.asked, containsPair('load_type_required', 'part_load'));

    // Back to the form with everything still there.
    await tester.dragUntilVisible(
      find.text('Edit details'),
      find.byType(ListView).last,
      const Offset(0, -200),
    );
    await tap(tester, find.text('Edit details'));
    shows(4);
    expect(textOf(tester, 'Name'), 'Ravi');
    await close(tester);
  });

  testWidgets('leaving after a lost reply warns about a second booking', (
    tester,
  ) async {
    await open(tester, trip);
    await fillRoute(tester);
    await fillLoad(tester);
    await next(tester);
    await fillReceiver(tester);
    await tap(tester, find.text('Review'));
    final before = store.shipments.length;
    repo.loseReplies = 1;
    await tap(tester, find.textContaining('Confirm booking'));
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('It may already be booked'), findsOneWidget);
    await tap(tester, find.text('Stay here'));
    await tap(tester, find.textContaining('Confirm booking'));
    expect(find.text('Shipment booked'), findsOneWidget);
    expect(store.shipments.length, before + 1);
    await close(tester);
  });

  testWidgets('saved receivers fill the form, new ones do not hold it up', (
    tester,
  ) async {
    await repo.saveLocation(
      const SavedLocation(
        id: 'd',
        type: 'delivery',
        label: 'Pune shop',
        contactName: 'Meera',
        phone: '9000000008',
        address: 'Shop 9',
        city: 'Pune',
        pincode: '411001',
      ),
    );
    await open(tester, trip);
    await tap(tester, find.text('Use a saved pickup location'));
    expect(
      find.text('You have no saved pickup locations yet.'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
    await tap(tester, find.text('Save this pickup location'));
    await fillRoute(tester);
    await fillLoad(tester);
    await next(tester);
    expect(find.text('1 saved. Fills name and address'), findsOneWidget);
    await tap(tester, find.text('Use a saved receiver'));
    await tap(tester, find.text('Pune shop'));
    expect(textOf(tester, 'Name'), 'Meera');
    expect(textOf(tester, 'Delivery city'), 'Pune');

    // The booking is shown at once, even when saving the location is slow.
    final saving = repo.savingLocation = Completer<void>();
    await tap(tester, find.text('Review'));
    await tap(tester, find.textContaining('Confirm booking'));
    expect(find.text('Shipment booked'), findsOneWidget);
    saving.complete();
    await settle(tester);
    final saved = await repo.listLocations();
    expect(saved.where((l) => l.type == 'pickup').single.contactName, 'Asha');

    // And the next form starts empty.
    await tap(tester, find.text('Book another'));
    shows(1);
    expect(textOf(tester, 'Pickup address'), isEmpty);
    await close(tester);
  });

  testWidgets('saved locations that cannot load say so', (tester) async {
    repo.locationError = TimeoutException('offline');
    await open(tester, trip);
    await tap(tester, find.text('Use a saved pickup location'));
    expect(find.textContaining('Could not load'), findsOneWidget);
    await close(tester);
  });

  testWidgets('parts without a backend never reach the booking', (
    tester,
  ) async {
    await open(tester, trip);
    await tap(tester, find.text('Use a saved shipment'));
    await tap(tester, find.text('Textile run'));
    expect(find.textContaining('Nothing was filled in'), findsOneWidget);
    expect(find.text('Bengaluru → Mumbai'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);

    await tap(tester, find.text('Set loading gate on map'));
    expect(find.text('Loading gate in Bengaluru'), findsOneWidget);
    await tap(tester, find.text('Gate 3 · Warehouse'));
    await tap(tester, find.text('Confirm this gate'));
    expect(find.text('Gate 3 · Warehouse'), findsOneWidget);
    expect(find.textContaining('Not sent with the booking'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);

    await fillRoute(tester);
    await fillLoad(tester);
    await next(tester);
    await fillReceiver(tester);
    await tap(tester, find.text('Save this shipment'));
    expect(find.textContaining('It will not be saved yet'), findsOneWidget);
    await type(tester, 'Name it (optional)', 'Weekly');
    await tap(tester, find.text('Review'));
    expect('${repo.asked}', isNot(contains('Gate 3')));
    expect('${repo.asked}', isNot(contains('Weekly')));
    expect(find.textContaining('Gate 3'), findsNothing);
    await tap(tester, find.textContaining('Confirm booking'));
    expect(find.text('Shipment booked'), findsOneWidget);
    expect(find.textContaining('coming soon'), findsOneWidget);
    await close(tester);
  });

  testWidgets('without sample data there are no example gates or shipments', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: LoadingGatePage(city: 'Pune', examples: false)),
    );
    expect(find.text('No gates yet'), findsOneWidget);
    expect(find.textContaining('Gate 1'), findsNothing);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SavedShipmentRow(examples: false)),
      ),
    );
    await settle(tester);
    await tap(tester, find.text('Use a saved shipment'));
    expect(find.text('No saved shipments yet'), findsOneWidget);
    expect(find.text('Textile run'), findsNothing);
  });

  for (final letters in [1.0, 2.0]) {
    testWidgets('the location form saves, letters x$letters', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = letters;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      bool? saved;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  saved = await showLocationForm(context, type: 'pickup'),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tap(tester, find.text('Open'));
      await tap(tester, find.text('Save location'));
      expect(find.text('Give this location a name.'), findsOneWidget);
      await type(tester, 'Location name', 'Main store');
      await type(tester, 'Contact name', 'Asha');
      await type(tester, 'Phone', '9000000006');
      await type(tester, 'Address', 'Plot 1');
      await type(tester, 'PIN code', '110001');
      await tap(tester, field('City'));
      await tap(tester, find.text('Agra'));
      await tap(tester, find.text('Save location'));
      expect(saved, isTrue);
      expect((await repo.listLocations()).single.city, 'Agra');
      expect(tester.takeException(), isNull);
    });
  }

  test('a pasted phone number loses +91 or 0', () {
    String paste(String text) => const PhoneFormatter()
        .formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: text))
        .text;
    expect(paste('+91 98765 43210'), '9876543210');
    expect(paste('09876543210'), '9876543210');
    expect(paste('9198765432'), '9198765432');
    expect(paste('919876543'), '919876543');
  });

  for (final (size, letters) in [
    (const Size(320, 568), 2.0),
    (const Size(360, 740), 1.6),
    (const Size(800, 1280), 1.0),
  ]) {
    testWidgets('every step fits ${size.width.round()} wide, x$letters', (
      tester,
    ) async {
      await open(tester, trip, size: size, letters: letters);
      await next(tester); // All problems of the first step.
      await tap(tester, find.text('Set loading gate on map'));
      await tap(tester, find.text('Confirm this gate'));
      await tester.pump(const Duration(seconds: 3));
      await settle(tester);
      await tap(tester, find.text('Bengaluru'));
      await tap(tester, find.text('Agra').last);
      await fillRoute(tester);
      await next(tester);
      await fillLoad(tester, '5500');
      await tap(tester, find.text('Full truck'));
      await next(tester);
      await tap(tester, find.text('Container').first);
      await tap(tester, find.text('Part load'));
      await next(tester);
      await tap(tester, find.text('Keep part load'));
      await tap(tester, find.text('Review'));
      await fillReceiver(tester);
      repo.quoteError = TimeoutException('offline');
      await tap(tester, find.text('Review'));
      repo.quoteError = null;
      await tap(tester, find.text('Review'));
      for (var i = 0; i < 8; i++) {
        await tester.drag(find.byType(ListView).last, const Offset(0, -300));
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tap(tester, find.textContaining('Confirm booking'));
      expect(find.text('Shipment booked'), findsOneWidget);
      await tap(tester, find.text('Back to home'));
      await close(tester);
    });
  }
}
