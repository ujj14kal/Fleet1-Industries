import 'dart:async';

import 'package:fleet1_app/core/data/sample_store.dart';
import 'package:fleet1_app/core/models/industry_models.dart';
import 'package:fleet1_app/core/models/profile_model.dart';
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

/// Sample data that can be slow, fail or give another total.
class TestRepository extends SampleIndustryRepository {
  Object? error;
  Completer<void>? wait;
  int? activeTotal;
  int listCalls = 0;

  Future<void> _gate() async {
    await wait?.future;
    if (error != null) throw error!;
  }

  @override
  Future<DashboardSummary> dashboardSummary() async {
    await _gate();
    final s = await super.dashboardSummary();
    return DashboardSummary(
      total: s.total,
      active: activeTotal ?? s.active,
      inTransit: s.inTransit,
      delivered: s.delivered,
      unread: s.unread,
    );
  }

  @override
  Future<PageOf<ShipmentModel>> listShipments({
    ShipmentGroup group = ShipmentGroup.all,
    String search = '',
    PageCursor? after,
    int limit = kPageSize,
  }) {
    // The bar with the active rides asks by itself.
    if (group != ShipmentGroup.active) listCalls++;
    return super.listShipments(
      group: group,
      search: search,
      after: after,
      limit: limit,
    );
  }

  @override
  Future<PageOf<AppNotification>> listNotifications({
    NoticeFilter filter = NoticeFilter.all,
    String search = '',
    PageCursor? after,
  }) async {
    await _gate();
    return super.listNotifications(
      filter: filter,
      search: search,
      after: after,
    );
  }
}

late TestRepository repo;

void add(String status, {String from = 'Pune', String to = 'Kochi'}) =>
    store.addShipment({
      'goods_description': 'Goods',
      'weight': 100,
      'pickup_city': from,
      'receiver_city': to,
      'status': status,
    });

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> open(WidgetTester tester, String route) async {
  tester.view
    ..physicalSize = const Size(390, 844)
    ..devicePixelRatio = 1;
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

Future<void> close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 6));
  expect(tester.takeException(), isNull);
}

/// The row with the number of active shipments.
Finder active(int count) => find.descendant(
  of: find.widgetWithText(F1Row, 'Active shipments'),
  matching: find.text('$count'),
);

Uri get place => appRouter.routerDelegate.currentConfiguration.uri;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store.seed();
    AuthService.profile.value = store.profile;
    industryRepository = repo = TestRepository();
  });
  tearDown(() => AuthService.profile.value = null);

  testWidgets('shows the totals and the three newest shipments', (
    tester,
  ) async {
    await open(tester, '/m/home');
    final s = await repo.dashboardSummary();
    for (final (title, count) in [
      ('Active shipments', s.active),
      ('On the way', s.inTransit),
      ('Delivered', s.delivered),
      ('Waiting for a truck', s.pending),
    ]) {
      expect(
        find.descendant(
          of: find.widgetWithText(F1Row, title),
          matching: find.text('$count'),
        ),
        findsOneWidget,
      );
    }
    expect(find.byType(F1ShipmentRow), findsNWidgets(3));
    expect(repo.listCalls, 1, reason: 'one short page, no counting of rows');
    await tap(tester, find.text('See all'));
    expect(place.path, '/m/shipments');
    await close(tester);
  });

  testWidgets('Find trucks takes both cities to the booking', (tester) async {
    await open(tester, '/m/home');
    expect(find.text('Delhi'), findsOneWidget, reason: "the company's city");
    // Without scrolling, so that the card stays over the header.
    await tester.tap(find.text('Find trucks'));
    await settle(tester);
    expect(find.text('Choose the drop city'), findsOneWidget);
    expect(place.path, '/m/home');

    // The top of the card, where it lies over the header.
    await tester.tapAt(
      tester.getTopLeft(find.byType(F1RouteField)) + const Offset(100, 4),
    );
    await settle(tester);
    expect(find.byType(F1Search), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'mumb');
    await settle(tester);
    expect(find.text('Agra'), findsNothing);
    await tap(tester, find.text('Mumbai'));

    await tester.tap(find.text('To'), warnIfMissed: false);
    await settle(tester);
    await tester.enterText(find.byType(TextField).last, 'zzz');
    await settle(tester);
    expect(find.text('No such city'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'kochi');
    await settle(tester);
    await tap(tester, find.text('Kochi'));

    await tap(tester, find.text('Find trucks'));
    expect(place.path, '/m/create');
    // The booking takes the cities and clears them from the address.
    expect(place.queryParameters, isEmpty);
    expect(find.text('New shipment'), findsOneWidget);
    expect(find.text('Choose address in Mumbai'), findsOneWidget);
    expect(find.text('Mumbai → Kochi'), findsOneWidget);
    await close(tester);
  });

  testWidgets('someone who may not book sees no booking actions', (
    tester,
  ) async {
    store.profile = ProfileModel(
      id: 'v',
      fullName: 'Vi Viewer',
      role: 'manufacturer',
      teamRole: TeamRole.viewer,
    );
    AuthService.profile.value = store.profile;
    await open(tester, '/m/home');
    expect(find.text('Active shipments'), findsOneWidget);
    expect(find.text('Waiting for a truck'), findsOneWidget);
    expect(find.text('Invoices to pay'), findsOneWidget);
    for (final text in ['Find trucks', 'Send again', 'Book', 'Create']) {
      expect(find.text(text), findsNothing);
    }
    await close(tester);
  });

  testWidgets('a new company sees what to do first', (tester) async {
    final profile = store.profile;
    store.signOut();
    store.profile = profile;
    await open(tester, '/m/home');
    expect(find.text('No shipments yet'), findsOneWidget);
    expect(find.text('Find trucks'), findsOneWidget);
    expect(find.text('Send again'), findsNothing);
    await close(tester);
  });

  testWidgets('home: loading, a failed load, then a failed refresh', (
    tester,
  ) async {
    repo.wait = Completer();
    await open(tester, '/m/home');
    expect(find.byType(F1Skeleton), findsWidgets);
    expect(find.text('Find trucks'), findsOneWidget);

    repo.error = const RepositoryException('X', 'The server is resting.');
    repo.wait!.complete();
    await settle(tester);
    expect(find.text('The server is resting.'), findsOneWidget);

    repo.error = null;
    await tap(tester, find.text('Try again'));
    expect(active(3), findsOneWidget);

    add('pending');
    industryDataChanged.value++;
    await settle(tester);
    expect(active(4), findsOneWidget);

    repo.error = Exception('offline');
    await tester.fling(
      find.text('Where is it going?'),
      const Offset(0, 400),
      1000,
    );
    await settle(tester);
    expect(active(4), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
    await close(tester);
  });

  group('notifications', () {
    testWidgets('can be filtered and marked read', (tester) async {
      await open(tester, '/m/notifications');
      expect(find.bySemanticsLabel('Unread'), findsWidgets);
      await tap(tester, find.text('Mark all read'));
      expect(store.notifications.every((n) => n.read), isTrue);
      await tap(tester, find.text('Unread'));
      expect(find.text('Nothing here'), findsOneWidget);
      await tap(tester, find.text('All'));
      expect(find.text('Booking confirmed'), findsOneWidget);
      await close(tester);
    });

    testWidgets('are read five at a time, and searched', (tester) async {
      for (var i = 0; i < 50; i++) {
        store.notify(
          'booking',
          'Note $i',
          'Body',
          at: DateTime(2020).subtract(Duration(days: i)),
        );
      }
      await open(tester, '/m/notifications');
      expect(find.text('Note 49'), findsNothing);
      for (var i = 0; i < 20 && find.text('Note 49').evaluate().isEmpty; i++) {
        await tap(tester, find.text('See next'));
      }
      expect(find.text('Note 49'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'note 33');
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Note 33'), findsOneWidget);
      expect(find.text('Note 32'), findsNothing);
      expect(find.text('See next'), findsNothing);
      await close(tester);
    });

    testWidgets('say when they cannot load, and try again', (tester) async {
      repo.error = Exception('offline');
      await open(tester, '/m/notifications');
      expect(find.textContaining('Could not reach FLEET1'), findsOneWidget);
      repo.error = null;
      await tap(tester, find.text('Try again'));
      expect(find.text('Booking confirmed'), findsOneWidget);
      await close(tester);
    });
  });
}
