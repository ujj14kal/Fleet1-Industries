import 'package:fleet1_app/core/data/sample_store.dart';
import 'package:fleet1_app/core/models/industry_models.dart';
import 'package:fleet1_app/core/models/shipment_model.dart';
import 'package:fleet1_app/core/repositories/industry_repository.dart';
import 'package:fleet1_app/core/repositories/sample_industry_repository.dart';
import 'package:fleet1_app/core/router/app_router.dart';
import 'package:fleet1_app/core/services/auth_service.dart';
import 'package:fleet1_app/core/theme/app_theme.dart';
import 'package:fleet1_app/design/design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final store = SampleStore.instance;

/// Somebody else does something in the moment before the change is saved.
class _Repository extends SampleIndustryRepository {
  void Function()? meanwhile;
  int edits = 0, loseAnswers = 0;

  @override
  Future<ShipmentModel> editBooking(
    ShipmentModel seen,
    String quoteId,
    String key,
  ) async {
    edits++;
    meanwhile?.call();
    final s = await super.editBooking(seen, quoteId, key);
    if (loseAnswers-- > 0) throw Exception('lost');
    return s;
  }
}

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Finder field(String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w is F1Field && w.label == label),
  matching: find.byType(TextField),
);

void main() {
  late _Repository repo;
  late ShipmentModel booked;

  const booking = {
    'goods_description': 'Auto parts',
    'quantity': 20,
    'packaging_type': 'Box',
    'weight': 800.0,
    'goods_value': 40000,
    'eway_bill': null,
    'pickup_contact_name': 'Asha Verma',
    'pickup_contact_phone': '9000000001',
    'pickup_address': 'Plot 7, Okhla',
    'pickup_place_id': 'Delhi',
    'pickup_city': 'Delhi',
    'pickup_state': 'Delhi',
    'pickup_pincode': '110020',
    'pickup_instructions': 'Gate 2',
    'receiver_name': 'Sample Traders',
    'receiver_phone': '9000000002',
    'receiver_address': 'Shop 4',
    'receiver_place_id': 'Mumbai',
    'receiver_city': 'Mumbai',
    'receiver_state': 'Maharashtra',
    'receiver_pincode': '400001',
    'receiver_instructions': null,
    'load_type_required': 'part_load',
    'truck_type_required': null,
  };

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store.seed();
    AuthService.profile.value = store.profile;
    industryRepository = repo = _Repository();
    final quote = await repo.quoteBooking({
      ...booking,
      'pickup_date': DateUtils.dateOnly(
        DateTime.now().add(const Duration(days: 1)),
      ).toIso8601String(),
    });
    booked = await repo.createBooking(quote.id, 'first');
  });
  tearDown(() => AuthService.profile.value = null);

  ShipmentModel now() => store.shipments.firstWhere((s) => s.id == booked.id);

  Future<void> tap(WidgetTester t, String text) async {
    await t.ensureVisible(find.text(text));
    await t.pump();
    await t.tap(find.text(text));
    await settle(t);
  }

  Future<void> details(WidgetTester t) async {
    t.view.physicalSize = const Size(390, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    appRouter.go('/m/shipment/${booked.id}');
    await t.pumpWidget(
      MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: appRouter),
    );
    await settle(t);
  }

  /// To the review, with three units instead of twenty.
  Future<void> change(WidgetTester t) async {
    await details(t);
    await tap(t, 'Change booking');
    expect(find.text('Change ${booked.displayCode}'), findsOneWidget);
    expect(find.text('Plot 7, Okhla'), findsOneWidget);
    await tap(t, 'Next');
    await tap(t, 'Next');
    await t.enterText(field('Units'), '3');
    await tap(t, 'Next');
    await tap(t, 'Review');
  }

  testWidgets('a booking is changed and the page behind shows it', (t) async {
    await change(t);
    expect(find.text('Review your changes'), findsOneWidget);
    expect(find.text('Units'), findsNWidgets(2)); // What is new, and the fact.
    expect(now().quantity, 20);
    await tap(t, 'Save changes');
    expect(find.text('Shipment details'), findsOneWidget);
    expect(find.text('3 to print and attach'), findsOneWidget);
    expect(find.text('Booking changed'), findsOneWidget);
    expect(find.textContaining('print them again'), findsOneWidget);
    expect(now().quantity, 3);
    expect(store.tags[booked.id], hasLength(3));
  });

  testWidgets('nothing different: nothing is sent', (t) async {
    await details(t);
    await tap(t, 'Change booking');
    for (final step in ['Next', 'Next', 'Next', 'Review']) {
      await tap(t, step);
    }
    expect(find.text('Nothing is different yet.'), findsOneWidget);
    expect(repo.edits, 0);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('a colleague was faster: the person sees the new details', (
    t,
  ) async {
    await change(t);
    repo.meanwhile = () => store.editShipment(booked.id, {'weight': 700.0});
    await tap(t, 'Save changes');
    expect(find.text('Your changes were not saved'), findsOneWidget);
    expect(find.text('700 kg'), findsOneWidget);
    expect(now().quantity, 20);
  });

  testWidgets('it is found out before the review too', (t) async {
    await details(t);
    await tap(t, 'Change booking');
    await tap(t, 'Next');
    await tap(t, 'Next');
    await t.enterText(field('Units'), '3');
    store.askToCancel(booked.id, 'x'); // No longer to be changed.
    await tap(t, 'Next');
    await tap(t, 'Review');
    expect(find.text('Your changes were not saved'), findsOneWidget);
    expect(find.text('Change booking'), findsNothing);
    expect(repo.edits, 0);
  });

  testWidgets('a lost answer: saving again changes it once', (t) async {
    repo.loseAnswers = 1;
    await change(t);
    await tap(t, 'Save changes');
    expect(find.textContaining('We could not save your changes'), findsOne);
    await tap(t, 'Save changes');
    expect(find.text('Shipment details'), findsOneWidget);
    expect(
      store.updates[booked.id]!.where((u) => u.note == 'Booking changed'),
      hasLength(1),
    );
  });

  testWidgets('leaving with changes asks first', (t) async {
    await details(t);
    await tap(t, 'Change booking');
    await t.enterText(field('Contact name'), 'Ravi Kumar');
    await t.pump();
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.text('Leave without saving?'), findsOneWidget);
    await tap(t, 'Leave');
    expect(find.text('Shipment details'), findsOneWidget);
    expect(now().pickupContactName, 'Asha Verma');
  });

  testWidgets('a saved place corrected meanwhile is shown before booking', (
    t,
  ) async {
    const place = SavedLocation(
      id: 'w',
      label: 'Main warehouse',
      type: 'pickup',
      contactName: 'Ravi Kumar',
      phone: '9000000011',
      address: 'Plot 9, Okhla',
      city: 'Delhi',
      pincode: '110020',
      placeId: 'Delhi',
      state: 'Delhi',
    );
    await repo.saveLocation(place);
    t.view.physicalSize = const Size(390, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    appRouter.go('/m/create');
    await t.pumpWidget(
      MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: appRouter),
    );
    await settle(t);
    await t.tap(find.text('Choose pickup address'), warnIfMissed: false);
    await settle(t);
    await tap(t, 'Main warehouse');
    await t.tap(field('Pickup date'));
    await settle(t);
    await tap(t, 'OK');
    await tap(t, 'Next');
    await t.tap(find.text('Choose delivery address'), warnIfMissed: false);
    await settle(t);
    await t.enterText(find.byType(TextField).last, 'Mumbai');
    await t.pump(const Duration(milliseconds: 500));
    await settle(t);
    await tap(t, 'Sample address, Mumbai');
    await t.enterText(field('Receiver name'), 'Sample Traders');
    await t.enterText(field('Phone'), '9000000002');
    await tap(t, 'Next');
    await t.enterText(field('Goods'), 'Auto parts');
    await t.enterText(field('Units'), '2');
    await t.enterText(field('Total weight'), '500');
    await t.enterText(field('Value of the goods'), '900');
    await tap(t, 'Next');
    await tap(t, 'Review');
    final before = store.shipments.length;
    await repo.saveLocation(
      SavedLocation.fromJson({...place.toJson(), 'phone': '9000000099'}),
    );
    await tap(t, 'Confirm booking');
    expect(find.text('A saved place has new details'), findsOneWidget);
    expect(find.textContaining('9000000099'), findsOneWidget);
    expect(store.shipments.length, before);
    await tap(t, 'Confirm booking');
    expect(store.shipments.length, before + 1);
    expect(store.shipments.first.pickupContactPhone, '9000000099');
  });

  testWidgets('not offered after a wish to cancel', (t) async {
    store.askToCancel(booked.id, 'x');
    await details(t);
    expect(find.text('Change booking'), findsNothing);
  });
}
