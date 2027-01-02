import 'package:fleet1_app/core/data/sample_store.dart';
import 'package:fleet1_app/core/models/shipment_model.dart';
import 'package:fleet1_app/core/repositories/industry_repository.dart';
import 'package:fleet1_app/core/repositories/sample_industry_repository.dart';
import 'package:fleet1_app/core/repositories/shipment_period.dart';
import 'package:fleet1_app/core/router/app_router.dart';
import 'package:fleet1_app/core/services/auth_service.dart';
import 'package:fleet1_app/core/theme/app_theme.dart';
import 'package:fleet1_app/features/manufacturer/screens/m_booking_review_screen.dart';
import 'package:fleet1_app/features/manufacturer/screens/m_create_shipment_screen.dart';
import 'package:fleet1_app/features/manufacturer/screens/m_rebook.dart';
import 'package:fleet1_app/features/support/support.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Booking without a price, booking again, and cancelling only by email.

class _Repository extends SampleIndustryRepository {
  /// So many times the server says that the page was open too long.
  int tooLate = 0;
  bool offline = false;
  final bookingKeys = <String>[];

  @override
  Future<ShipmentModel> createBooking(String quoteId, String key) {
    bookingKeys.add(key);
    if (tooLate-- > 0) {
      throw const RepositoryException(
        RepositoryException.quoteExpired,
        'Too late.',
      );
    }
    if (offline) throw Exception('The answer was lost.');
    return super.createBooking(quoteId, key);
  }
}

const booking = <String, dynamic>{
  'goods_description': 'Auto parts',
  'quantity': 2,
  'packaging_type': 'Box',
  'weight': 800.0,
  'pickup_contact_name': 'Asha',
  'pickup_contact_phone': '9000000001',
  'pickup_address': 'Plot 1',
  'pickup_city': 'Delhi',
  'pickup_pincode': '110020',
  'pickup_date': '2030-01-01',
  'receiver_name': 'Ravi',
  'receiver_phone': '9000000002',
  'receiver_address': 'Shop 1',
  'receiver_city': 'Mumbai',
  'receiver_pincode': '400001',
  'load_type_required': 'part_load',
};

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  final store = SampleStore.instance;
  late _Repository repo;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store.seed();
    AuthService.profile.value = store.profile;
    industryRepository = repo = _Repository();
  });
  tearDown(() => AuthService.profile.value = null);

  void tall(WidgetTester t) {
    t.view.physicalSize = const Size(390, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  Future<void> review(WidgetTester t) async {
    tall(t);
    final quote = await repo.quoteBooking(booking);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: MBookingReviewScreen(booking: booking, quote: quote),
      ),
    );
    await settle(t);
  }

  Future<void> shipment(WidgetTester t, String id) async {
    tall(t);
    appRouter.go('/m/shipment/$id');
    await t.pumpWidget(
      MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: appRouter),
    );
    await settle(t);
  }

  testWidgets('the review shows no amount and says when the bill comes', (
    t,
  ) async {
    await review(t);
    expect(find.text('Review your booking'), findsOneWidget);
    expect(find.text('Nothing to pay now'), findsOneWidget);
    expect(find.text('Confirm booking'), findsOneWidget);
    expect(find.textContaining('₹'), findsNothing);
  });

  testWidgets('a page that was open too long still books with one tap', (
    t,
  ) async {
    final before = store.shipments.length;
    repo.tooLate = 1;
    await review(t);
    await t.tap(find.text('Confirm booking'));
    await settle(t);
    expect(store.shipments.length, before + 1);
    expect(repo.bookingKeys.toSet(), hasLength(2));
    expect(store.shipments.first.quote, isNull);
  });

  testWidgets('a server that always says too late is not asked for ever', (
    t,
  ) async {
    repo.tooLate = 99;
    await review(t);
    await t.tap(find.text('Confirm booking'));
    await settle(t);
    expect(repo.bookingKeys, hasLength(2));
    expect(find.textContaining('Please try again'), findsOneWidget);
  });

  const noCancelling = 'Bookings cannot be cancelled in the app';
  testWidgets('a customer cancels by email only, and sees an old request', (
    t,
  ) async {
    final s = store.shipments.firstWhere((s) => s.status == 'pending');
    await shipment(t, s.id);
    expect(find.textContaining('Price'), findsNothing);
    expect(find.text(noCancelling), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Ask to cancel'), findsNothing);

    final request = await repo.support.open(
      SupportTopic.cancel,
      'Please cancel. Order changed',
      shipmentId: s.id,
      key: 'k',
    );
    store.askToCancel(s.id, request.id);
    industryDataChanged.value++;
    await settle(t);
    expect(find.text('You asked to cancel this booking'), findsOneWidget);
    expect(find.text(noCancelling), findsNothing);
    await t.tap(find.text('See your request'));
    await settle(t);
    expect(find.textContaining('Order changed'), findsWidgets);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('nothing about cancelling after the pickup', (t) async {
    final s = store.shipments.firstWhere((s) => s.isTrackable);
    await shipment(t, s.id);
    expect(find.text('Shipment details'), findsOneWidget);
    expect(find.text(noCancelling), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  // ── Booking again ──────────────────────────────────────────
  ShipmentModel old({String? place = 'Delhi'}) => store.addShipment({
    ...booking,
    'status': 'delivered',
    'pickup_date': '2026-01-05',
    'pickup_place_id': place,
    'receiver_place_id': 'Mumbai',
    'goods_value': 40000,
    'eway_bill': '123456789012',
  });

  testWidgets('two taps from the profile book the same trip for a new day', (
    t,
  ) async {
    old();
    final before = store.shipments.length;
    tall(t);
    appRouter.go('/m/profile');
    await t.pumpWidget(
      MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: appRouter),
    );
    await settle(t);
    expect(find.text('Order history'), findsOneWidget);
    await t.tap(find.text('Rebook').first);
    await settle(t);
    expect(find.text('Book this again'), findsOneWidget);
    expect(find.text('Auto parts'), findsOneWidget);
    expect(find.text('123456789012'), findsNothing);
    expect(find.text(noCancelling), findsOneWidget);
    await t.tap(find.text('Confirm booking'));
    await settle(t);
    expect(find.text('Shipment booked'), findsOneWidget);
    expect(find.text(noCancelling), findsOneWidget);
    expect(store.shipments, hasLength(before + 1));
    final made = store.shipments.first;
    expect(made.goodsDescription, 'Auto parts');
    expect(made.ewayBill, isNull);
    expect(DateUtils.dateOnly(made.pickupDate!), tomorrow());
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a trip that is not finished cannot be booked again', (t) async {
    final s = store.addShipment({...booking, 'status': 'assigned'});
    await shipment(t, s.id);
    expect(find.text('Rebook'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('the ordinary review points out the same open booking', (
    t,
  ) async {
    final open = store.addShipment({...booking, 'status': 'pending'});
    tall(t);
    final quote = await industryRepository.quoteBooking(booking);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: MBookingReviewScreen(booking: booking, quote: quote),
      ),
    );
    await settle(t);
    expect(
      find.textContaining('${open.displayCode} has the same goods'),
      findsOneWidget,
    );
    expect(find.textContaining('Confirm booking'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('the same booking that is still open is pointed out', (t) async {
    final s = old();
    final open = store.addShipment({...booking, 'status': 'pending'});
    await shipment(t, s.id);
    await t.tap(find.text('Rebook'));
    await settle(t);
    expect(find.text('You already have this booking open'), findsOneWidget);
    expect(
      find.textContaining('${open.displayCode} has the same goods'),
      findsOneWidget,
    );
    expect(find.text('Confirm booking'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a lost answer is asked for again with the same key', (t) async {
    await shipment(t, old().id);
    await t.tap(find.text('Rebook'));
    await settle(t);
    repo.offline = true;
    await t.tap(find.text('Confirm booking'));
    await settle(t);
    expect(find.textContaining('not be booked twice'), findsOneWidget);
    expect(find.text('Change details'), findsNothing);
    await t.tap(find.bySemanticsLabel('Back'));
    await settle(t);
    await t.tap(find.text('Rebook'));
    await settle(t);
    expect(find.textContaining('not be booked twice'), findsOneWidget);
    repo.offline = false;
    await t.tap(find.text('Confirm booking'));
    await settle(t);
    expect(find.text('Shipment booked'), findsOneWidget);
    expect(repo.bookingKeys, hasLength(2));
    expect(repo.bookingKeys.toSet(), hasLength(1));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('details can be changed in the form', (t) async {
    await shipment(t, old().id);
    await t.tap(find.text('Rebook'));
    await settle(t);
    await t.tap(find.text('Change details'));
    await settle(t);
    expect(find.byType(MCreateTab), findsOneWidget);
    expect(find.text('Asha'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('an old booking without its Google place goes to the form', (
    t,
  ) async {
    await shipment(t, old(place: null).id);
    await t.tap(find.text('Rebook'));
    await settle(t);
    expect(find.byType(MBookingReviewScreen), findsNothing);
    expect(find.byType(MCreateTab), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  // ── When it was booked ─────────────────────────────────────
  test('periods follow the calendar of India', () {
    DateTime day(String d) => DateTime.parse('${d}T00:00:00+05:30');
    final now = DateTime.parse('2027-01-02T01:00:00+05:30');
    expect(ShipmentPeriod.month.bounds(now).from, day('2027-01-01'));
    expect(ShipmentPeriod.lastMonth.bounds(now), (
      from: day('2026-12-01'),
      until: day('2027-01-01'),
    ));
    expect(ShipmentPeriod.quarter.bounds(now).from, day('2026-11-01'));
    expect(ShipmentPeriod.lastYear.bounds(now), (
      from: day('2026-01-01'),
      until: day('2027-01-01'),
    ));
  });

  test('a period holds only its own bookings, and then ends', () async {
    final now = old().id;
    final page = await shipmentsIn(
      ShipmentPeriod.lastYear,
      group: ShipmentGroup.all,
      search: '',
    );
    final (:from, :until) = ShipmentPeriod.lastYear.bounds();
    expect(page.items.map((s) => s.id), isNot(contains(now)));
    for (final s in page.items) {
      expect(s.createdAt.isBefore(from!), isFalse);
      expect(s.createdAt.isBefore(until!), isTrue);
    }
  });
}
