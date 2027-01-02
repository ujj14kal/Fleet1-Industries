import 'package:fleet1_app/core/data/sample_store.dart';
import 'package:fleet1_app/core/models/industry_models.dart';
import 'package:fleet1_app/core/models/shipment_model.dart';
import 'package:fleet1_app/core/repositories/industry_repository.dart';
import 'package:fleet1_app/core/repositories/sample_industry_repository.dart';
import 'package:fleet1_app/core/router/app_router.dart';
import 'package:fleet1_app/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Opens every screen on small, normal and large phones, with normal and large
/// letters and very long names. Flutter reports anything that does not fit.
final store = SampleStore.instance;

const longCity = 'Thiruvananthapuram Industrial Area';
const longName = 'Venkatanarasimharajuvaripeta Engineering Private Limited';

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

ShipmentModel addLong(String status) => store.addShipment({
  'goods_description': 'Machined steel components in wooden crates with foam',
  'quantity': 120,
  'weight': 12500.5,
  'packaging_type': 'Wooden Crate',
  'load_type_required': 'full_load',
  'truck_type_required': 'container_32ft',
  'pickup_city': longCity,
  'pickup_address': 'Plot 1, $longName, Phase 2',
  'pickup_pincode': '110001',
  'pickup_contact_name': longName,
  'pickup_contact_phone': '9000000006',
  'pickup_date': '2030-01-01T00:00:00.000',
  'receiver_name': longName,
  'receiver_phone': '9000000007',
  'receiver_address': 'Shop 1, $longName',
  'receiver_city': longCity,
  'receiver_pincode': '302001',
  'status': status,
}, at: DateTime(2026, 6));

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store.seed();
    industryRepository = SampleIndustryRepository();
  });

  final routes = <String, String Function()>{
    for (final r in [
      '/login',
      '/forgot-password',
      '/m/home',
      '/m/shipments',
      '/m/create',
      '/m/tracking',
      '/m/profile',
      '/m/locations',
      '/m/team',
      '/m/billing',
      '/m/quotation',
      '/m/notifications',
      '/m/support',
      '/m/support/new',
    ])
      r: () => r,
    'details': () => '/m/shipment/${addLong('in_transit_to_transporter').id}',
    'tags': () => '/m/shipment/${addLong('assigned').id}/tags',
    'confirm': () => '/m/confirm?id=${addLong('pending').id}',
    'damage': () => '/m/shipment/${SampleStore.instance.damage.keys.single}',
    'proof': () {
      final s = store.shipments.firstWhere((s) => s.isDelivered);
      return '/m/shipment/${s.id}/proof';
    },
    'invoice': () => '/m/invoice/${store.invoices.first.id}',
    'pay': () => '/m/pay?bills=${store.invoices.map((i) => i.id).join(',')}',
  };

  for (final (width, height, letters) in [
    (320.0, 568.0, 1.0),
    (360.0, 740.0, 1.0),
    (360.0, 740.0, 1.6),
    (320.0, 568.0, 2.0),
    (412.0, 915.0, 1.3),
    (800.0, 1280.0, 1.0),
  ]) {
    for (final MapEntry(key: name, value: route) in routes.entries) {
      testWidgets('$name fits ${width.round()} wide, letters x$letters', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, height);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = letters;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        addLong('in_transit_to_receiver');
        addLong('handed_to_transporter');
        store.members.add(
          TeamMember(
            userId: 'long',
            fullName: longName,
            email: 'someone.with.a.long.address@invented-example.test',
            role: TeamRole.booker,
            invited: true,
          ),
        );
        for (final type in ['pickup', 'delivery']) {
          await industryRepository.saveLocation(
            SavedLocation(
              id: type,
              type: type,
              label: longName,
              contactName: longName,
              phone: '9000000006',
              address: 'Plot 1, $longName',
              city: longCity,
              pincode: '110001',
            ),
          );
        }

        final problems = <String>{};
        final old = FlutterError.onError;
        FlutterError.onError = (d) => problems.add(
          '${d.exceptionAsString().split('\n').first} '
          '${RegExp(r'(\w+\.dart:\d+)').firstMatch(d.toString())?.group(1)}',
        );
        appRouter.go(route());
        await tester.pumpWidget(
          MaterialApp.router(
            theme: AppTheme.lightTheme,
            routerConfig: appRouter,
          ),
        );
        await settle(tester);
        // The page itself gets most of the screen, not the bars around it.
        final page = find.descendant(
          of: find.byType(Scaffold).last,
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          ),
        );
        if (page.evaluate().isEmpty) {
          problems.add('Nothing to scroll on $name');
        } else if (tester.getSize(page.first).height < height * 0.35 &&
            name != '/m/tracking') {
          // Tracking is a map with a card that can be pulled up.
          problems.add('The page is only ${tester.getSize(page.first)}');
        }
        // Down the whole page, so that every part is drawn.
        for (var i = 0; i < 14; i++) {
          final lists = find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          );
          if (lists.evaluate().isEmpty) break;
          await tester.drag(
            lists.first,
            Offset(0, -height * 0.6),
            warnIfMissed: false,
          );
          await tester.pump(const Duration(milliseconds: 120));
        }
        await settle(tester);
        FlutterError.onError = old;
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 6));
        expect(problems, isEmpty, reason: problems.join('\n'));
      });
    }
  }
}
