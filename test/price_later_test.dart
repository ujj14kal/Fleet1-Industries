import 'package:fleet1_app/core/data/sample_store.dart';
import 'package:fleet1_app/core/models/shipment_model.dart';
import 'package:fleet1_app/core/repositories/industry_repository.dart';
import 'package:fleet1_app/core/repositories/sample_industry_repository.dart';
import 'package:fleet1_app/core/router/app_router.dart';
import 'package:fleet1_app/core/services/auth_service.dart';
import 'package:fleet1_app/core/theme/app_theme.dart';
import 'package:fleet1_app/features/manufacturer/screens/m_booking_review_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Booking without a price, and cancelling only by asking FLEET1.

class _Repository extends SampleIndustryRepository {
  /// So many times the server says that the page was open too long.
  int tooLate = 0;
  bool offline = false;
  final bookingKeys = <String>[], cancelKeys = <String>[];

  @override
  Future<ShipmentModel> createBooking(String quoteId, String key) {
    bookingKeys.add(key);
    if (tooLate-- > 0) {
      throw const RepositoryException(
        RepositoryException.quoteExpired,
        'Too late.',
      );
    }
    return super.createBooking(quoteId, key);
  }

  @override
  Future<void> requestCancellation(
    String shipmentId,
    String reason,
    String key,
  ) async {
    cancelKeys.add(key);
    await super.requestCancellation(shipmentId, reason, key);
    if (offline) throw Exception('The answer was lost.');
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

  testWidgets('a customer can only ask to cancel, and the booking stays', (
    t,
  ) async {
    final s = store.shipments.firstWhere((s) => s.status == 'pending');
    await shipment(t, s.id);
    expect(find.textContaining('Price'), findsNothing);
    await t.tap(find.text('Ask to cancel'));
    await settle(t);
    await t.tap(find.text('Send request'));
    await settle(t);
    expect(find.text('Write the reason.'), findsOneWidget);
    expect(repo.cancelKeys, isEmpty);

    // The answer is lost: the same request is sent again, not a second one.
    await t.enterText(find.byType(TextField).last, 'Order changed');
    repo.offline = true;
    await t.tap(find.text('Send request'));
    await settle(t);
    expect(find.textContaining('Could not reach FLEET1'), findsOneWidget);
    repo.offline = false;
    await t.tap(find.text('Send request'));
    await settle(t);
    expect(repo.cancelKeys, hasLength(2));
    expect(repo.cancelKeys.toSet(), hasLength(1));

    expect(find.text('You asked to cancel this booking'), findsOneWidget);
    expect(find.text('Ask to cancel'), findsNothing);
    expect((await repo.getShipment(s.id))!.status, 'pending');
    await t.tap(find.text('See your request'));
    await settle(t);
    expect(find.textContaining('Order changed'), findsWidgets);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('not offered after the pickup', (t) async {
    final s = store.shipments.firstWhere((s) => s.isTrackable);
    await shipment(t, s.id);
    expect(find.text('Shipment details'), findsOneWidget);
    expect(find.text('Ask to cancel'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  test('an older server, which cannot take the request, is not asked', () {
    Map<String, dynamic> row(String status) => {
      'id': 's',
      'status': status,
      'created_at': '2030-01-01T00:00:00Z',
    };
    expect(ShipmentModel.fromJson(row('pending')).canAskToCancel, isFalse);
    final now = {...row('pending'), 'cancel_asked_at': null};
    expect(ShipmentModel.fromJson(now).canAskToCancel, isTrue);
  });
}
