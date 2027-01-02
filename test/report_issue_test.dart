import 'package:fleet1_app/core/data/sample_store.dart';
import 'package:fleet1_app/core/models/shipment_model.dart';
import 'package:fleet1_app/core/repositories/industry_repository.dart';
import 'package:fleet1_app/core/repositories/sample_industry_repository.dart';
import 'package:fleet1_app/core/router/app_router.dart';
import 'package:fleet1_app/core/services/auth_service.dart';
import 'package:fleet1_app/core/theme/app_theme.dart';
import 'package:fleet1_app/features/support/support.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The same booking, in the state that the test is about.
class _Repository extends SampleIndustryRepository {
  _Repository(this.status);
  final String status;

  @override
  Future<ShipmentModel?> getShipment(String id) async => ShipmentModel(
    id: id,
    shipmentCode: 'SHP-1',
    goodsDescription: 'Auto parts',
    pickupCity: 'Delhi',
    receiverName: 'Sample Traders',
    receiverPhone: '9000000002',
    receiverCity: 'Mumbai',
    status: status,
    createdAt: DateTime(2026),
  );
}

void main() {
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> open(WidgetTester t, String path, String status) async {
    SharedPreferences.setMockInitialValues({});
    SampleStore.instance.seed();
    AuthService.profile.value = SampleStore.instance.profile;
    addTearDown(() => AuthService.profile.value = null);
    industryRepository = _Repository(status);
    t.view
      ..physicalSize = const Size(390, 2600)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    appRouter.go(path);
    await t.pumpWidget(
      MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: appRouter),
    );
    await settle(t);
  }

  for (final (status, fits) in [
    ('pending', 'Late pickup'),
    ('assigned', 'Late pickup'),
    ('picked_up', 'Late delivery'),
    ('at_hub', 'Late delivery'),
    ('in_transit_to_receiver', 'Late delivery'),
    ('delivered', 'Damaged or missing goods'),
    ('cancelled', 'Bill or payment'),
  ]) {
    testWidgets('a $status booking: report, and see it there', (t) async {
      await open(t, '/m/shipment/s1', status);
      await t.tap(find.text('Report an issue'));
      await settle(t);
      expect(find.text('About SHP-1'), findsOneWidget);
      await t.tap(find.text(fits));
      await t.enterText(find.byType(TextField).first, 'Please look at this');
      await t.tap(find.text('Send to FLEET1'));
      await settle(t);
      expect(find.text('FLEET1 has your issue'), findsOneWidget);
      final r = (await industryRepository.support.list()).single;
      expect((r.shipmentId, r.topic.label), ('s1', fits));

      await t.tap(find.bySemanticsLabel('Back'));
      await settle(t);
      expect(find.text('Shipment details'), findsOneWidget);
      expect(find.text('Your issues'), findsOneWidget);
      expect(find.text('Please look at this'), findsOneWidget);
      expect(r.status, SupportStatus.open);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 20));
    });
  }

  testWidgets('the profile page opens the form', (t) async {
    await open(t, '/m/profile', 'pending');
    await t.tap(find.text('Report an issue'));
    await settle(t);
    expect(find.text('Which booking?'), findsOneWidget);
    expect(find.text('Send to FLEET1'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20));
  });
}
