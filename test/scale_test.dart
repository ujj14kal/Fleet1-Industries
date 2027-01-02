import 'dart:async';

import 'package:fleet1_app/core/data/sample_store.dart';
import 'package:fleet1_app/core/models/industry_models.dart';
import 'package:fleet1_app/core/models/price_quote.dart';
import 'package:fleet1_app/core/models/shipment_model.dart';
import 'package:fleet1_app/core/repositories/industry_repository.dart';
import 'package:fleet1_app/core/repositories/request_key.dart';
import 'package:fleet1_app/core/repositories/sample_industry_repository.dart';
import 'package:fleet1_app/core/router/app_router.dart';
import 'package:fleet1_app/core/theme/app_theme.dart';
import 'package:fleet1_app/features/manufacturer/screens/m_booking_review_screen.dart';
import 'package:fleet1_app/shared/paging/paged_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final store = SampleStore.instance;

const booking = <String, dynamic>{
  'goods_description': 'Test goods',
  'quantity': 2,
  'weight': 100.0,
  'packaging_type': 'Box',
  'load_type_required': 'part_load',
  'pickup_city': 'Delhi',
  'pickup_address': 'Plot 1',
  'pickup_pincode': '110001',
  'pickup_contact_name': 'Someone',
  'pickup_contact_phone': '9000000006',
  'pickup_date': '2030-01-01T00:00:00.000',
  'receiver_name': 'Someone',
  'receiver_phone': '9000000007',
  'receiver_address': 'Shop 1',
  'receiver_city': 'Jaipur',
  'receiver_pincode': '302001',
};

/// Can lose replies or fail, like a bad network.
class FlakyRepository extends SampleIndustryRepository {
  bool offline = false;
  int loseReplies = 0;
  final keys = <String>[];
  Duration delay = Duration.zero;

  @override
  Future<ShipmentModel> createBooking(String quoteId, String key) async {
    keys.add(key);
    await Future<void>.delayed(delay);
    final saved = await super.createBooking(quoteId, key);
    if (loseReplies-- > 0) throw TimeoutException('reply lost');
    return saved;
  }

  @override
  Future<PageOf<ShipmentModel>> listShipments({
    ShipmentGroup group = ShipmentGroup.all,
    String search = '',
    PageCursor? after,
    int limit = kPageSize,
  }) async {
    if (offline) throw TimeoutException('offline');
    return super.listShipments(
      group: group,
      search: search,
      after: after,
      limit: limit,
    );
  }
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FlakyRepository repo;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store.seed();
    industryRepository = repo = FlakyRepository();
  });

  void addMany(int count) {
    final at = DateTime(2026, 1, 1);
    for (var i = 0; i < count; i++) {
      // Many rows share a time, as bulk bookings do.
      store.addShipment({
        ...booking,
        'status': 'pending',
      }, at: at.add(Duration(minutes: i ~/ 50)));
    }
  }

  test('pages cover every booking once, even with equal times', () async {
    addMany(1000);
    final seen = <String>[];
    PageCursor? after;
    do {
      final page = await repo.listShipments(after: after);
      expect(page.items.length, lessThanOrEqualTo(kPageSize));
      seen.addAll(page.items.map((s) => s.id));
      after = page.next;
    } while (after != null);
    expect(seen.length, store.shipments.length);
    expect(seen.toSet().length, seen.length);
  });

  test('repeating a booking request returns the same booking', () async {
    final quote = await repo.quoteBooking(booking);
    final before = store.shipments.length;
    final key = newRequestKey();
    final results = await Future.wait([
      for (var i = 0; i < 10; i++) repo.createBooking(quote.id, key),
    ]);
    expect(results.map((s) => s.id).toSet(), hasLength(1));
    expect(store.shipments.length, before + 1);
  });

  test('reverse charge GST is shown but not billed', () {
    final json = {
      'distance_km': 10,
      'freight': 100,
      'handling': 20,
      'gst_percent': 5,
      'gst': 6,
    };
    expect(PriceQuote.fromJson(json).total, 126);
    final reverse = PriceQuote.fromJson({...json, 'gst_treatment': 'reverse'});
    expect(reverse.total, 120);
    expect(PriceQuote.fromJson(reverse.toJson()).total, 120);
  });

  test('package codes can be typed from a damaged label', () {
    for (final tag in store.tags.values.expand((t) => t)) {
      expect(
        tag.printedCode,
        matches(r'^Code [2-9A-HJ-NP-Z]{4}-[2-9A-HJ-NP-Z]{4}$'),
      );
      expect(tag.qrData, endsWith('|${tag.token}'));
    }
  });

  test('request keys are valid and unique', () {
    final keys = {for (var i = 0; i < 1000; i++) newRequestKey()};
    expect(keys, hasLength(1000));
    expect(
      keys.first,
      matches(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-'),
    );
  });

  test('a slow old reply never replaces a newer one', () async {
    final replies = [Completer<PageOf<int>>(), Completer<PageOf<int>>()];
    var call = 0;
    final list = PagedController<int>((_) => replies[call++].future);
    final first = list.refresh(), second = list.refresh();
    replies[1].complete(const PageOf([2], null));
    await second;
    replies[0].complete(const PageOf([1], null));
    await first;
    expect(list.items, [2]);
  });

  test('a failed refresh keeps the rows already shown', () async {
    var fail = false;
    final list = PagedController<int>(
      (_) async => fail ? throw TimeoutException('x') : const PageOf([1], null),
    );
    await list.refresh();
    fail = true;
    await list.refresh();
    expect(list.items, [1]);
    expect(list.error, isNotNull);
  });

  test('the last owner cannot be removed or downgraded', () async {
    expect(
      repo.removeMember('sample-user', 'k'),
      throwsA(isA<RepositoryException>()),
    );
    expect(
      repo.setMemberRole('sample-user', TeamRole.viewer, 'k'),
      throwsA(isA<RepositoryException>()),
    );
    await repo.setMemberRole('sample-booker', TeamRole.owner, 'k');
    await repo.removeMember('sample-user', 'k');
    expect(await repo.listMembers(), hasLength(1));
  });

  testWidgets('double tap and lost reply make one booking', (tester) async {
    final quote = await repo.quoteBooking(booking);
    final before = store.shipments.length;
    repo
      ..loseReplies = 1
      ..delay = const Duration(milliseconds: 300);
    tester.view.physicalSize = const Size(375 * 3, 1800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: MBookingReviewScreen(booking: booking, quote: quote),
      ),
    );
    final confirm = find.textContaining('Confirm booking');
    await tester.tap(confirm);
    await tester.tap(confirm, warnIfMissed: false);
    await settle(tester);
    expect(find.textContaining('will not be booked twice'), findsOneWidget);
    await tester.tap(confirm);
    await settle(tester);
    expect(repo.keys, hasLength(2));
    expect(repo.keys.toSet(), hasLength(1));
    expect(store.shipments.length, before + 1);
  });

  testWidgets('a long list is read three at a time, and recovers offline', (
    tester,
  ) async {
    addMany(300);
    repo.offline = true;
    tester.view
      ..physicalSize = const Size(800, 1400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    appRouter.go('/m/shipments');
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: appRouter),
    );
    await settle(tester);
    expect(find.text('Try again'), findsOneWidget);
    repo.offline = false;
    await tester.tap(find.text('Try again'));
    await settle(tester);
    expect(find.textContaining('SHP-'), findsNWidgets(3));
    expect(find.text('1–3 of 306'), findsOneWidget);
    final oldest = store.shipments.last.createdAt;
    for (var i = 0; i < 101; i++) {
      await tester.tap(find.text('See next'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('304–306 of 306'), findsOneWidget);
    final last = await repo.listShipments(limit: 1000);
    expect(last.items.last.createdAt, oldest);
    expect(find.textContaining(last.items.last.displayCode), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'textile');
    await settle(tester);
    expect(find.textContaining('SHP-'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
