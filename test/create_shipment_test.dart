import 'dart:async';

import 'package:fleet1_app/core/data/sample_store.dart';
import 'package:fleet1_app/core/models/industry_models.dart';
import 'package:fleet1_app/core/models/place.dart';
import 'package:fleet1_app/core/models/profile_model.dart';
import 'package:fleet1_app/core/models/shipment_model.dart';
import 'package:fleet1_app/core/repositories/industry_repository.dart';
import 'package:fleet1_app/core/repositories/sample_industry_repository.dart';
import 'package:fleet1_app/core/router/app_router.dart';
import 'package:fleet1_app/core/services/auth_service.dart';
import 'package:fleet1_app/core/services/booking_draft.dart';
import 'package:fleet1_app/core/theme/app_theme.dart';
import 'package:fleet1_app/design/design.dart';
import 'package:fleet1_app/shared/constants/truck_suggestions.dart';
import 'package:fleet1_app/shared/widgets/location_form_sheet.dart';
import 'package:fleet1_app/shared/widgets/pick_one.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final store = SampleStore.instance;

/// Can be slow, refuse a booking, or lose the reply to a booking.
class TestRepository extends SampleIndustryRepository {
  Object? quoteError, locationError, searchError;

  /// Google's answer for any place, when set.
  PickedPlace? place;
  Completer<void>? savingLocation;
  int quotes = 0;
  Map<String, dynamic>? asked;

  @override
  Future<BookingQuote> quoteBooking(Map<String, dynamic> booking) async {
    quotes++;
    asked = booking;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (quoteError != null) throw quoteError!;
    return super.quoteBooking(booking);
  }

  /// The server refuses bookings until the profile is complete.
  final bookingKeys = <String>[];

  @override
  Future<ShipmentModel> createBooking(String quoteId, String key) {
    bookingKeys.add(key);
    if (!store.profile!.company.isComplete) {
      throw const RepositoryException(
        RepositoryException.profileIncomplete,
        'Complete your company profile first.',
      );
    }
    return super.createBooking(quoteId, key);
  }

  @override
  Future<List<PlaceMatch>> searchPlaces(String text, String session) async =>
      searchError == null
      ? super.searchPlaces(text, session)
      : throw searchError!;

  @override
  Future<PickedPlace> getPlace(String id, String session) async =>
      place ?? await super.getPlace(id, session);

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

/// Opens the Google search from [at] and takes the sample address of [city].
Future<void> choose(WidgetTester tester, Finder at, String city) async {
  await tap(tester, at);
  await search(tester, city);
  await tester.tap(find.text('Sample address, $city'));
  await settle(tester);
}

Future<void> search(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField).last, text);
  await tester.pump(const Duration(milliseconds: 500));
  await settle(tester);
}

Future<void> fillRoute(WidgetTester tester) async {
  await fillPickup(tester);
  await fillReceiver(tester);
}

Future<void> fillPickup(WidgetTester tester) async {
  await choose(tester, field('Pickup address'), 'Bengaluru');
  await type(tester, 'Address details (optional)', 'Gate 2');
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
  await type(tester, 'Value of the goods', '60000');
  await next(tester);
}

Future<void> fillReceiver(WidgetTester tester) async {
  await choose(tester, field('Delivery address'), 'Mumbai');
  await type(tester, 'Receiver name', 'Ravi');
  await type(tester, 'Phone', '9000000007');
  await next(tester);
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
    await choose(tester, field('Pickup address'), 'Jaipur');
    await tap(tester, find.text('Home'));
    await tap(tester, find.text('Create'));
    expect(find.text('Jaipur → Mumbai'), findsOneWidget);

    // Asking for the same trip again works again.
    appRouter.go(trip);
    await settle(tester);
    expect(find.text('Bengaluru → Mumbai'), findsOneWidget);

    // An old shipment's place that FLEET1 cannot find has to be chosen again.
    appRouter.go('/m/create?from=Port+Blair&to=Mumbai');
    await settle(tester);
    expect(find.text('… → Mumbai'), findsOneWidget);
    expect(find.text('Choose pickup address'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a new pickup city drops the address of the old one', (
    tester,
  ) async {
    await open(tester, trip);
    await choose(tester, field('Pickup address'), 'Bengaluru');
    expect(
      find.text('Sample address, Bengaluru, 1 Sample Road'),
      findsOneWidget,
    );
    await type(tester, 'Contact name', 'Asha');
    appRouter.go('/m/create?from=Delhi&to=Mumbai');
    await settle(tester);
    expect(find.text('Choose address in Delhi'), findsOneWidget);
    expect(textOf(tester, 'Contact name'), 'Asha');
    await close(tester);
  });

  testWidgets('going back keeps what was typed', (tester) async {
    await open(tester, trip);
    await fillRoute(tester);
    await fillLoad(tester, '7000');
    await tap(tester, find.text('Full truck'));
    await tap(tester, find.text('0 kg spare').first);
    shows(4);

    // The bar's button, the phone's own back, then a name on the road.
    await tap(tester, find.bySemanticsLabel('Back'));
    shows(3);
    expect(textOf(tester, 'Goods'), 'Test goods');
    await tester.binding.handlePopRoute();
    await settle(tester);
    shows(2);
    expect(textOf(tester, 'Receiver name'), 'Ravi');
    await tap(tester, find.bySemanticsLabel('Back to Pickup'));
    shows(1);
    expect(
      find.text('Sample address, Bengaluru, 1 Sample Road'),
      findsOneWidget,
    );
    await next(tester);
    await next(tester);
    await next(tester);
    expect(find.text('7,000 kg · 100% full'), findsOneWidget);

    // Another weight: the truck has to be chosen again.
    await tap(tester, find.bySemanticsLabel('Back to Load'));
    await type(tester, 'Total weight', '9500');
    await type(tester, 'Value of the goods', '60000');
    await next(tester);
    await tap(tester, find.text('Review'));
    shows(4);
    expect(find.text('Choose a truck.'), findsOneWidget);
    await close(tester);
  });

  testWidgets('the form can be cleared, after a question', (tester) async {
    await open(tester, '/m/create');
    expect(find.text('Clear the form'), findsNothing);
    await open(tester, trip);
    await fillRoute(tester);
    await type(tester, 'Goods', 'Test goods');
    await tap(tester, find.text('Clear the form'));
    await tap(tester, find.text('Keep it'));
    expect(textOf(tester, 'Goods'), 'Test goods');
    await tap(tester, find.text('Clear the form'));
    await tap(tester, find.text('Clear'));
    shows(1);
    expect(find.text('Clear the form'), findsNothing);
    expect(find.text('Your route'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a weight for the other type asks first', (tester) async {
    await open(tester, trip);
    await fillRoute(tester);
    await fillLoad(tester, '7000');
    await tap(tester, find.text('Review'));
    expect(find.text('Full truck may suit this better'), findsOneWidget);
    await tap(tester, find.text('Switch to full truck'));
    shows(4);
    expect(find.text('Choose a truck'), findsWidgets);
    await tap(tester, find.text('Part load'));
    await tap(tester, find.text('Review'));
    await tap(tester, find.text('Keep part load'));
    expect(find.text('Review your booking'), findsOneWidget);
    await close(tester);
  });

  testWidgets('suggested trucks open on request', (tester) async {
    await open(tester, trip);
    await fillRoute(tester);
    await fillLoad(tester, '4000');
    await tap(tester, find.text('Full truck'));
    expect(find.text('Suggested for your load'), findsNothing);
    await tap(tester, find.text('See suggested trucks'));
    expect(find.text('Suggested for your load'), findsOneWidget);
    expect(find.text('Other trucks'), findsOneWidget);
    expect(find.byType(F1TruckCard), findsNWidgets(18));
    expect(find.textContaining('Closed body'), findsNothing);
    await type(tester, 'Longest piece (if you know it)', '21');
    await settle(tester);
    expect(find.text('Too short'), findsWidgets);
    await tap(tester, find.textContaining('Open body, easy to load'));
    await tap(tester, find.text('Back to the truck list'));
    expect(find.text('Suggested for your load'), findsNothing);
    expect(find.byType(F1TruckCard), findsNWidgets(18));
    final chosen = tester
        .widgetList<F1TruckCard>(find.byType(F1TruckCard))
        .where((c) => c.selected && c.sub.startsWith('22 ft'));
    expect(chosen, hasLength(1));
    await close(tester);
  });

  test('suggestions always fit, the same ones as in the web app', () {
    List<String> ids(double kg, [int ft = 0]) => [
      for (final s in suggestTrucks(kg, ft)) s.truck['id'] as String,
    ];
    expect(ids(4000), ['container_19ft', 'open_19ft', 'container_20ft']);
    expect(ids(4000, 21), ['container_22ft', 'open_22ft', 'half_daala_32ft']);
    for (var kg = 1.0; kg <= 30000; kg += 250) {
      for (final ft in [0, 14, 20, 23, 32]) {
        final found = suggestTrucks(kg, ft);
        expect(found, isNotEmpty);
        expect({for (final s in found) s.truck['id']}, hasLength(found.length));
        for (final (:truck, why: _) in found) {
          expect(truck['cap_kg'], greaterThanOrEqualTo(kg));
          expect(truckLengthFt(truck), greaterThanOrEqualTo(ft));
        }
      }
    }
    expect([ids(0), ids(30001), ids(5000, 33)], everyElement(isEmpty));
  });

  testWidgets('a load no truck can take stops at its step', (tester) async {
    await open(tester, trip);
    await fillRoute(tester);
    await fillLoad(tester, '30001');
    shows(3);
    expect(find.text('Too heavy for one truck.'), findsOneWidget);
    expect(find.text('See the official government rule'), findsOneWidget);
    await type(tester, 'Total weight', '30000');
    await type(tester, 'Value of the goods', '60000');
    await next(tester);
    shows(4);
    await close(tester);
  });

  testWidgets('a refusal is explained, a double tap asks once', (tester) async {
    await open(tester, trip);
    await fillRoute(tester);
    await fillLoad(tester);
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
    expect(find.text('Review your booking'), findsOneWidget);
    expect(repo.asked, containsPair('pickup_city', 'Bengaluru'));
    expect(repo.asked, containsPair('pickup_state', 'Karnataka'));
    expect(repo.asked, containsPair('receiver_city', 'Mumbai'));
    expect(repo.asked, containsPair('receiver_pincode', '110001'));
    expect(repo.asked, containsPair('pickup_place_id', 'Bengaluru'));
    expect(repo.asked, containsPair('receiver_place_id', 'Mumbai'));
    expect(repo.asked, containsPair('pickup_instructions', 'Gate 2'));
    expect(repo.asked, containsPair('receiver_instructions', null));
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
    await tap(tester, find.bySemanticsLabel('Back to Delivery'));
    expect(textOf(tester, 'Receiver name'), 'Ravi');
    await close(tester);
  });

  testWidgets('an unfinished profile is completed, then it is booked', (
    tester,
  ) async {
    store.profile = store.profile!.change(
      company: const CompanyProfile(
        address: 'Plot 1',
        city: 'Pune',
        state: 'Maharashtra',
        pincode: '411001',
        missing: ['gst'],
      ),
    );
    AuthService.profile.value = store.profile;
    await open(tester, trip);
    await fillRoute(tester);
    await fillLoad(tester);
    await tap(tester, find.text('Review'));
    expect(repo.asked, containsPair('goods_value', 60000));
    await tester.dragUntilVisible(
      find.text('Goods value'),
      find.byType(ListView).last,
      const Offset(0, -200),
    );
    await tap(tester, find.textContaining('Confirm booking'));
    // The profile opened by itself.
    expect(find.text('Is your company registered for GST?'), findsOneWidget);
    await tester.ensureVisible(find.text('No'));
    await tap(tester, find.text('No'));
    await tap(tester, find.text('Save changes'));
    await settle(tester);
    expect(repo.bookingKeys, hasLength(2));
    expect(repo.bookingKeys.toSet(), hasLength(1), reason: 'the same booking');
    expect(find.text('Review your booking'), findsNothing);
    AuthService.profile.value = null;
    await close(tester);
  });

  // ── Not asked twice ──
  void signIn(ProfileModel me) {
    AuthService.profile.value = store.profile = me;
    addTearDown(() => AuthService.profile.value = null);
  }

  testWidgets('the person who books is the contact at pickup', (tester) async {
    signIn(
      store.profile!.change(fullName: 'Asha Verma', phone: '+919000000001'),
    );
    await open(tester, '/m/create');
    expect(textOf(tester, 'Contact name'), 'Asha Verma');
    expect(textOf(tester, 'Phone'), '9000000001');
    expect(find.textContaining('From your profile'), findsOneWidget);
    expect(find.text('Clear the form'), findsNothing);
    await type(tester, 'Contact name', 'Somebody Else');
    expect(find.textContaining('From your profile'), findsNothing);
    await tap(tester, find.text('Clear the form'));
    await tap(tester, find.text('Clear'));
    expect(textOf(tester, 'Contact name'), 'Asha Verma');
    await close(tester);
  });

  testWidgets('a saved place found on Google brings its contact', (
    tester,
  ) async {
    signIn(store.profile!.change(fullName: 'Asha Verma', phone: '9000000001'));
    for (final (type, city) in [('pickup', 'Pune'), ('delivery', 'Agra')]) {
      await repo.saveLocation(
        SavedLocation(
          id: city,
          type: type,
          label: 'Our place',
          contactName: 'Meera',
          phone: '9000000008',
          address: 'Shop 9',
          city: city,
          pincode: '411001',
          placeId: city,
          instructions: 'Gate 9',
        ),
      );
    }
    await open(tester, '/m/create');
    await choose(tester, field('Pickup address'), 'Pune');
    expect(textOf(tester, 'Contact name'), 'Meera');
    expect(textOf(tester, 'Address details (optional)'), 'Gate 9');
    await tap(tester, field('Pickup date'));
    await tap(tester, find.text('OK'));
    await next(tester);
    // But not over one that was typed.
    await type(tester, 'Receiver name', 'Ravi');
    await choose(tester, field('Delivery address'), 'Agra');
    expect(textOf(tester, 'Receiver name'), 'Ravi');
    await close(tester);
  });

  testWidgets('the form is still there after the phone closed the app', (
    tester,
  ) async {
    signIn(store.profile!);
    await open(tester, trip);
    await fillRoute(tester);
    await type(tester, 'Goods', 'Test goods');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await settle(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(const SizedBox());

    await open(tester, '/m/create');
    expect(find.text('Bengaluru → Mumbai'), findsOneWidget);
    expect(textOf(tester, 'Contact name'), 'Asha');
    await next(tester);
    expect(textOf(tester, 'Receiver name'), 'Ravi');
    await next(tester);
    expect(textOf(tester, 'Goods'), 'Test goods');

    // Not for the next person.
    await tester.pumpWidget(const SizedBox());
    signIn(ProfileModel(id: 'other', fullName: 'Ravi', role: 'manufacturer'));
    await open(tester, '/m/create');
    expect(find.text('Your route'), findsOneWidget);
    expect(await BookingDraft.load(store.profile!.id), isNull);
    await close(tester);
  });

  testWidgets('nothing is kept once it is sent, nor after signing out', (
    tester,
  ) async {
    signIn(store.profile!);
    final me = store.profile!.id;
    await open(tester, trip);
    await fillRoute(tester);
    expect(await BookingDraft.load(me), isNotNull);
    await fillLoad(tester);
    await tap(tester, find.text('Review'));
    await tap(tester, find.textContaining('Confirm booking'));
    expect(find.text('Shipment booked'), findsOneWidget);
    expect(await BookingDraft.load(me), isNull);
    await BookingDraft.save(me, {'goods': 'x'});
    await AuthService.signOut();
    expect(await BookingDraft.load(me), isNull);
    await close(tester);
  });

  // ── The owner's one look at the billing details ──
  const unseen = CompanyProfile(
    name: 'Sample',
    address: '1 Road',
    city: 'Pune',
    state: 'Maharashtra',
    pincode: '411001',
    gstRegistered: false,
    reviewed: false,
  );

  testWidgets('before the first booking the owner checks the company, once', (
    tester,
  ) async {
    signIn(store.profile!.change(company: unseen));
    await open(tester, trip);
    await fillRoute(tester);
    await fillLoad(tester);
    await tap(tester, find.text('Review'));
    expect(find.text('Check your company details'), findsOneWidget);
    expect(find.text('1 Road'), findsOneWidget);

    // Going back keeps the booking.
    await tester.binding.handlePopRoute();
    await settle(tester);
    shows(4);
    await tap(tester, find.text('Review'));
    await tap(tester, find.text('Correct, continue'));
    expect(find.text('Review your booking'), findsOneWidget);
    expect(AuthService.profile.value!.company.reviewed, isTrue);
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tap(tester, find.text('Review'));
    expect(find.text('Check your company details'), findsNothing);
    expect(find.text('Review your booking'), findsOneWidget);
    await close(tester);
  });

  testWidgets('wrong details: edit, save, and the booking goes on', (
    tester,
  ) async {
    signIn(store.profile!.change(phone: '9000000001', company: unseen));
    await open(tester, trip);
    await fillRoute(tester);
    await fillLoad(tester);
    await tap(tester, find.text('Review'));
    await tap(tester, find.text('Edit'));
    await type(tester, 'Billing address', '2 New Road');
    await tap(tester, find.text('Save changes'));
    expect(find.text('Review your booking'), findsOneWidget);
    expect(store.profile!.company.address, '2 New Road');
    await tap(tester, find.textContaining('Confirm booking'));
    expect(find.text('Shipment booked'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a booker is told where the bills go, and can book', (
    tester,
  ) async {
    signIn(
      ProfileModel(
        id: 'b',
        fullName: 'Bela',
        companyName: 'Sample',
        role: 'manufacturer',
        teamRole: TeamRole.booker,
        company: unseen,
      ),
    );
    await open(tester, trip);
    await fillRoute(tester);
    await fillLoad(tester);
    await tap(tester, find.text('Review'));
    expect(
      find.textContaining('Sample, 1 Road, Pune, Maharashtra, 411001'),
      findsOneWidget,
    );
    await tap(tester, find.textContaining('Confirm booking'));
    expect(find.text('Shipment booked'), findsOneWidget);
    await close(tester);
  });

  testWidgets('the address of the quotation is filled in for the owner', (
    tester,
  ) async {
    signIn(
      store.profile!.change(
        phone: '9000000001',
        company: CompanyProfile.fromJson({
          'name': 'Sample',
          'missing': ['address', 'city', 'state', 'pincode', 'gst'],
          'reviewed': false,
          'suggested': {
            'address': 'Plot 1, Example Area',
            'city': 'Jaipur',
            'state': 'Rajasthan',
            'pincode': '302013',
            'quotation': 'Q-7',
          },
        }),
      ),
    );
    await open(tester, trip);
    await fillRoute(tester);
    await fillLoad(tester);
    await tap(tester, find.text('Review'));
    await tap(tester, find.textContaining('Confirm booking'));
    expect(
      find.text('Address filled in from your quotation Q-7'),
      findsOneWidget,
    );
    expect(textOf(tester, 'Billing address'), 'Plot 1, Example Area');
    expect(textOf(tester, 'PIN code'), '302013');
    expect(store.profile!.company.address, isNull);
    await tap(tester, find.text('No'));
    await tap(tester, find.text('Save changes'));
    await settle(tester);
    expect(find.text('Shipment booked'), findsOneWidget);
    expect(store.profile!.company.city, 'Jaipur');
    await close(tester);
  });

  testWidgets('saved places fill the form and are never kept twice', (
    tester,
  ) async {
    SavedLocation place(String id, String label, String? placeId) =>
        SavedLocation(
          id: id,
          type: 'delivery',
          label: label,
          contactName: 'Meera',
          phone: '9000000008',
          address: 'Shop 9',
          city: 'Pune',
          pincode: '411001',
          placeId: placeId,
          instructions: 'Behind the bank',
        );
    await repo.saveLocation(place('d', 'Pune shop', 'Pune'));
    await open(tester, trip);
    await tap(tester, find.text('Save this pickup location'));
    // Only delivery places are offered for the delivery.
    await tap(tester, field('Pickup address'));
    expect(find.text('Saved places'), findsNothing);
    await tester.tapAt(const Offset(10, 10));
    await settle(tester);
    await fillPickup(tester);
    await tap(tester, field('Delivery address'));
    await tap(tester, find.text('Pune shop'));
    expect(textOf(tester, 'Receiver name'), 'Meera');
    expect(textOf(tester, 'Phone'), '9000000008');
    expect(textOf(tester, 'Delivery address'), 'Shop 9');
    expect(find.text('Save this receiver'), findsNothing);
    expect(textOf(tester, 'Address details (optional)'), 'Behind the bank');

    await next(tester);
    await fillLoad(tester);

    // The booking is shown at once, even when saving the location is slow.
    final saving = repo.savingLocation = Completer<void>();
    await tap(tester, find.text('Review'));
    await tap(tester, find.textContaining('Confirm booking'));
    expect(find.text('Shipment booked'), findsOneWidget);
    expect(repo.asked, containsPair('receiver_place_id', 'Pune'));
    saving.complete();
    repo.savingLocation = null;
    await settle(tester);
    final saved = await repo.listLocations();
    expect(saved.length, 2);
    final pickup = saved.singleWhere((l) => l.type == 'pickup');
    expect((pickup.contactName, pickup.placeId), ('Asha', 'Bengaluru'));
    expect(pickup.instructions, 'Gate 2');
    expect(
      repo.asked,
      containsPair('receiver_instructions', 'Behind the bank'),
    );
    expect(store.shipments.first.receiverInstructions, 'Behind the bank');

    // The next form starts empty, and the same place is not saved again.
    await tap(tester, find.text('Book another'));
    shows(1);
    expect(find.text('Choose pickup address'), findsOneWidget);
    await tap(tester, find.text('Save this pickup location'));
    await fillRoute(tester);
    await fillLoad(tester);
    await tap(tester, find.text('Review'));
    await tap(tester, find.textContaining('Confirm booking'));
    expect((await repo.listLocations()).length, 2);

    // One saved by an older version is found on Google once, then kept.
    await repo.saveLocation(place('old', 'Old shop', null));
    await tap(tester, find.text('Book another'));
    await fillPickup(tester);
    await tap(tester, field('Delivery address'));
    await tap(tester, find.text('Old shop'));
    expect(find.text('Choose "Old shop" once on Google Maps'), findsOneWidget);
    await search(tester, 'Pune');
    await tester.tap(find.text('Sample address, Pune'));
    await settle(tester);
    expect(textOf(tester, 'Receiver name'), 'Meera');
    await type(tester, 'Phone', '9000000009');
    await next(tester);
    await fillLoad(tester);
    await tap(tester, find.text('Review'));
    await tap(tester, find.textContaining('Confirm booking'));
    final after = await repo.listLocations();
    expect(after.length, 3);
    final renewed = after.singleWhere((l) => l.id == 'old');
    expect((renewed.label, renewed.placeId), ('Old shop', 'Pune'));
    await close(tester);
  });

  testWidgets('only what Google does not know is asked', (tester) async {
    await open(tester, trip);
    expect(find.textContaining('PIN code'), findsNothing);
    repo.place = const PickedPlace(
      placeId: 'far',
      address: 'Port Road',
      pincode: '',
      city: 'Port Blair',
      state: 'Andaman and Nicobar Islands',
    );
    await choose(tester, field('Pickup address'), 'Pune');
    repo.place = null;
    await next(tester);
    expect(find.text('Enter a 6-digit pickup PIN code.'), findsOneWidget);
    await type(tester, 'PIN code of the pickup', '744101');
    // Any town keeps its own name.
    expect(find.text('Port Blair → Mumbai'), findsOneWidget);
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, 600),
    );
    await settle(tester);
    // Another place drops the details of the old one.
    await type(tester, 'Address details (optional)', 'Gate 2');
    await choose(tester, field('Pickup address'), 'Agra');
    expect(textOf(tester, 'Address details (optional)'), isEmpty);
    // A place Google knows fully needs nothing more.
    expect(find.textContaining('PIN code'), findsNothing);
    expect(find.text('Agra → Mumbai'), findsOneWidget);
    await close(tester);
  });

  testWidgets('the search says what to do, and never to type an address', (
    tester,
  ) async {
    await open(tester, '/m/create');
    await tap(tester, field('Pickup address'));
    expect(find.text('Google Maps'), findsOneWidget);
    await search(tester, 'zzzz');
    expect(find.textContaining('Nothing found. Try'), findsOneWidget);
    repo.searchError = TimeoutException('offline');
    await tester.tapAt(const Offset(10, 10));
    await settle(tester);
    await tap(tester, field('Pickup address'));
    await search(tester, 'pune');
    expect(find.textContaining('Check your internet'), findsOneWidget);
    repo.searchError = null;
    await tap(tester, find.text('Try again'));
    await settle(tester);
    expect(find.text('Sample address, Pune'), findsOneWidget);
    await close(tester);
  });

  testWidgets('saved locations that cannot load say so', (tester) async {
    repo.locationError = TimeoutException('offline');
    await open(tester, trip);
    await tap(tester, field('Pickup address'));
    expect(find.textContaining('Could not load'), findsOneWidget);
    await close(tester);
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
      await tap(tester, find.text('Save location'));
      expect(
        find.text('Choose the pickup address on Google Maps.'),
        findsOneWidget,
      );
      await choose(tester, field('Address'), 'Agra');
      await tap(tester, find.text('Save location'));
      expect(saved, isTrue);
      final kept = (await repo.listLocations()).single;
      expect((kept.city, kept.placeId), ('Agra', 'Agra'));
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
      await next(tester); // All problems of each step.
      await fillPickup(tester);
      await next(tester);
      await fillReceiver(tester);
      await next(tester);
      await fillLoad(tester, '5500');
      await tap(tester, find.text('Full truck'));
      await tap(tester, find.text('Review'));
      await tap(tester, find.text('Container').first);
      await tap(tester, find.text('Part load'));
      repo.quoteError = TimeoutException('offline');
      await tap(tester, find.text('Review'));
      await tap(tester, find.text('Keep part load'));
      repo.quoteError = null;
      await tap(tester, find.text('Review'));
      await tap(tester, find.text('Keep part load'));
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
