import 'dart:async';

import 'package:fleet1_app/core/data/sample_store.dart';
import 'package:fleet1_app/core/models/industry_models.dart';
import 'package:fleet1_app/core/models/profile_model.dart';
import 'package:fleet1_app/core/repositories/industry_repository.dart';
import 'package:fleet1_app/core/repositories/sample_industry_repository.dart';
import 'package:fleet1_app/core/router/app_router.dart';
import 'package:fleet1_app/core/services/auth_service.dart';
import 'package:fleet1_app/core/theme/app_theme.dart';
import 'package:fleet1_app/design/design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The profile, settings and the small screens that open from them.
final store = SampleStore.instance;

class _Offline extends SampleIndustryRepository {
  bool offline = true;
  T _get<T>(T Function() answer) =>
      offline ? throw TimeoutException('offline') : answer();

  @override
  Future<List<SavedLocation>> listLocations() async =>
      _get(super.listLocations);
  @override
  Future<List<TeamMember>> listMembers() async => _get(super.listMembers);
  @override
  Future<Invoice?> getInvoice(String id) async =>
      _get(() => super.getInvoice(id));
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
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = letters;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  appRouter.go(route);
  await tester.pumpWidget(
    MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: appRouter),
  );
  await settle(tester);
}

Future<void> tap(WidgetTester tester, Finder f) async {
  // A list builds only what is near the screen: go down until it is there.
  for (var i = 0; i < 20 && f.evaluate().isEmpty; i++) {
    await tester.drag(find.byType(ListView).last, const Offset(0, -200));
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await settle(tester);
}

Finder field(String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w is F1Field && w.label == label),
  matching: find.byType(TextField),
);

Finder button(String label) => find.widgetWithText(F1Button, label);

Future<void> fill(WidgetTester tester, String label, String text) async {
  await tester.ensureVisible(field(label));
  await tester.enterText(field(label), text);
  await tester.pump();
}

/// The toast stays for a while; let its timer end.
Future<void> close(WidgetTester tester) async {
  expect(tester.takeException(), isNull);
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 6));
}

String where() => appRouter.state.uri.path;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'Fleet1 Logistics',
      packageName: 'test',
      version: '4.5.6',
      buildNumber: '1',
      buildSignature: '',
    );
    store.seed();
    industryRepository = SampleIndustryRepository();
    AuthService.profile.value = null;
  });

  group('profile', () {
    testWidgets('every account screen can be reached', (tester) async {
      for (final (row, path) in [
        ('Saved locations', '/m/locations'),
        ('Team', '/m/team'),
        ('Billing and payments', '/m/billing'),
        ('Your quotation', '/m/quotation'),
        ('Notifications', '/m/notifications'),
      ]) {
        await open(tester, '/m/profile');
        await tap(tester, find.widgetWithText(F1Row, row));
        expect(where(), path);
      }
      await tap(tester, find.bySemanticsLabel('Back').last);
      expect(where(), '/m/profile');
      await close(tester);
    });

    testWidgets('only an owner sees the team', (tester) async {
      store.profile = ProfileModel(
        id: 'x',
        role: 'manufacturer',
        fullName: 'Ravi',
        teamRole: TeamRole.booker,
      );
      await open(tester, '/m/profile');
      expect(find.text('Booker'), findsOneWidget);
      expect(find.text('Team'), findsNothing);
      expect(find.text('Billing and payments'), findsOneWidget);
      // What is not known is said, not made up.
      expect(find.text('Not added'), findsNWidgets(7));
      await close(tester);
    });

    testWidgets('changes are checked, then saved', (tester) async {
      await open(tester, '/m/profile');
      expect(find.text('+91 90000 00001'), findsOneWidget);
      await tap(tester, find.text('Edit').first);
      expect(find.byType(F1TabBar), findsNothing);

      await fill(tester, 'Full name', ' ');
      await fill(tester, 'Phone', '12345');
      await tap(tester, button('Save changes'));
      expect(find.text('Enter your name.'), findsOneWidget);
      expect(find.textContaining('all 10 digits'), findsOneWidget);
      expect(store.profile!.fullName, 'Asha Verma');

      // FLEET1 filled in the name. It can be changed, but not emptied.
      await fill(tester, 'Company', ' ');
      await tap(tester, button('Save changes'));
      expect(find.text('Enter the name of your company.'), findsOneWidget);
      await fill(tester, 'Company', 'New Factory');
      await fill(tester, 'Full name', 'Asha Rao ');
      await fill(tester, 'Phone', '9876543210');
      await fill(tester, 'City', 'Pune');
      await fill(tester, 'PIN code', '411001');
      await tap(tester, button('Save changes'));
      expect(store.profile!.fullName, 'Asha Rao');
      expect(store.profile!.phone, '9876543210');
      expect(store.profile!.companyName, 'New Factory');
      expect(store.profile!.company.pincode, '411001');
      expect(store.profile!.company.state, 'Delhi');
      expect(store.profile!.teamRole, TeamRole.owner);
      expect(find.text('Profile updated'), findsOneWidget);
      expect(find.text('Pune'), findsOneWidget);
      expect(find.text('+91 98765 43210'), findsOneWidget);
      await close(tester);
    });

    testWidgets('cancel keeps the old details', (tester) async {
      await open(tester, '/m/profile');
      await tap(tester, find.text('Edit').last);
      await fill(tester, 'City', 'Pune');
      await tap(tester, button('Cancel'));
      expect(store.profile!.company.city, 'Delhi');
      expect(find.text('Pune'), findsNothing);
      await close(tester);
    });

    testWidgets('an old phone of another shape is not lost', (tester) async {
      store.profile = store.profile!.change(phone: '+91 98765-43210');
      await open(tester, '/m/profile');
      await tap(tester, find.text('Edit').first);
      await fill(tester, 'City', 'Pune');
      await tap(tester, button('Save changes'));
      expect(store.profile!.company.city, 'Pune');
      expect(store.profile!.phone, '+91 98765-43210');
      await close(tester);
    });

    testWidgets('an owner must fill in all that a bill needs', (tester) async {
      store.profile = store.profile!.change(
        company: const CompanyProfile(
          missing: ['address', 'city', 'state', 'pincode', 'gst'],
        ),
      );
      await open(tester, '/m/profile');
      expect(find.textContaining('1 of 6 done'), findsOneWidget);
      await tap(tester, button('Complete profile'));
      await tap(tester, button('Save changes'));
      for (final error in [
        'Enter the address of your company.',
        'Enter the city.',
        'Enter the state.',
        'Enter the 6-digit PIN code.',
        'Choose yes or no.',
      ]) {
        expect(find.text(error), findsOneWidget);
      }
      await fill(tester, 'Billing address', 'Plot 1');
      await fill(tester, 'City', 'Pune');
      await fill(tester, 'State', 'Maharashtra');
      await fill(tester, 'PIN code', '411001');
      await tap(tester, find.text('Yes'));
      await tap(tester, button('Save changes'));
      expect(find.textContaining('of your GSTIN'), findsOneWidget);
      await tap(tester, find.text('No'));
      await tap(tester, button('Save changes'));
      expect(store.profile!.company.gstRegistered, false);
      expect(find.text('Complete your company profile'), findsNothing);
      expect(find.text('Not registered'), findsOneWidget);
      await close(tester);
    });

    testWidgets('who is not the owner is sent to the owner', (tester) async {
      store.profile = ProfileModel(
        id: 'x',
        role: 'manufacturer',
        fullName: 'Ravi',
        teamRole: TeamRole.booker,
        company: const CompanyProfile(missing: ['address']),
      );
      await open(tester, '/m/profile');
      expect(find.textContaining('Ask the owner'), findsOneWidget);
      expect(button('Complete profile'), findsNothing);
      await tap(tester, find.text('Edit'));
      expect(find.text('Billing address'), findsNothing);
      await close(tester);
    });

    testWidgets('signing out asks first', (tester) async {
      await open(tester, '/m/profile');
      await tap(tester, button('Sign out'));
      await tap(tester, button('Stay'));
      expect(where(), '/m/profile');
      expect(store.profile, isNotNull);
      await tap(tester, button('Sign out'));
      await tap(tester, button('Sign out').last);
      expect(where(), '/login');
      expect(store.profile, isNull);
      await close(tester);
    });

    testWidgets('someone signed out can leave the page', (tester) async {
      store.profile = null;
      await open(tester, '/m/profile');
      expect(find.textContaining('You are signed out'), findsOneWidget);
      expect(button('Try again'), findsOneWidget);
      expect(button('Sign out'), findsOneWidget);
      await close(tester);
    });
  });

  testWidgets('locations open the form, and can be deleted', (tester) async {
    await open(tester, '/m/locations');
    expect(find.text('None saved yet'), findsNWidgets(2));
    await tap(tester, button('Add pickup location'));
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    await industryRepository.saveLocation(
      const SavedLocation(
        id: 'a',
        type: 'pickup',
        label: 'Main warehouse',
        contactName: 'Ravi',
        phone: '9000000006',
        address: 'Plot 1',
        city: 'Agra',
        pincode: '110001',
      ),
    );
    appRouter.go('/m/profile');
    await open(tester, '/m/locations');
    expect(find.text('Plot 1, Agra 110001'), findsOneWidget);
    await tap(tester, find.text('Edit'));
    expect(find.widgetWithText(TextField, 'Plot 1'), findsOneWidget);
    Navigator.of(tester.element(find.byType(BottomSheet))).pop();
    await settle(tester);

    await tap(tester, find.text('Delete'));
    await tap(tester, button('Keep it'));
    expect(find.text('Main warehouse'), findsOneWidget);
    await tap(tester, find.text('Delete'));
    await tap(tester, button('Delete'));
    expect(find.text('Main warehouse'), findsNothing);
    await close(tester);
  });

  testWidgets('a person is added, given a role and removed', (tester) async {
    await open(tester, '/m/team');
    await tap(tester, button('Add person'));
    await fill(tester, 'Name', 'Neha Shah');
    await fill(tester, 'Email', 'neha');
    await tap(tester, button('Send invite'));
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    await fill(tester, 'Email', 'neha@example.com');
    await tap(tester, find.widgetWithText(F1Row, 'Viewer'));
    await tap(tester, button('Send invite'));
    TeamMember? neha() =>
        store.members.where((m) => m.fullName == 'Neha Shah').firstOrNull;
    expect(neha()!.role, TeamRole.viewer);
    expect(find.textContaining('Viewer · Invited'), findsOneWidget);

    await tap(tester, find.text('Neha Shah'));
    expect(find.text('Make viewer'), findsNothing);
    await tap(tester, find.text('Make booker'));
    expect(neha()!.role, TeamRole.booker);

    await tap(tester, find.text('Neha Shah'));
    await tap(tester, button('Remove from team'));
    await tap(tester, button('Remove'));
    expect(neha(), isNull);
    await close(tester);
  });

  testWidgets('a person can be added with only a mobile number', (
    tester,
  ) async {
    await open(tester, '/m/team');
    await tap(tester, button('Add person'));
    await fill(tester, 'Name', 'Ravi Das');
    await tap(tester, button('Send invite'));
    expect(
      find.text('Enter a mobile number or an email address.'),
      findsOneWidget,
    );
    await fill(tester, 'Mobile number', '+91 98765 43210');
    await tap(tester, find.widgetWithText(F1Row, 'Owner'));
    await tap(tester, button('Add to team'));
    expect(find.textContaining('An owner needs an email'), findsOneWidget);
    await tap(tester, find.widgetWithText(F1Row, 'Booker'));
    await tap(tester, button('Add to team'));
    TeamMember ravi() =>
        store.members.firstWhere((m) => m.fullName == 'Ravi Das');
    expect((ravi().phone, ravi().email), ('9876543210', ''));
    expect(
      find.textContaining('Tell Ravi Das to sign in with +91 98765 43210'),
      findsOneWidget,
    );

    await tap(tester, find.text('Ravi Das'));
    await tap(tester, find.text('Mobile number'));
    expect(button('Remove number'), findsNothing, reason: 'the only way in');
    await fill(tester, 'Mobile number', '9876500000');
    await tap(tester, button('Save number'));
    expect(ravi().phone, '9876500000');

    // Somebody with an email may also get a number, but not Ravi's.
    await tap(tester, find.text('Sample Booker'));
    await tap(tester, find.text('Add mobile number'));
    await fill(tester, 'Mobile number', '9876500000');
    await tap(tester, button('Save number'));
    expect(find.textContaining('already belongs to another'), findsOneWidget);
    await close(tester);
  });

  testWidgets('payments have their own list and search', (tester) async {
    await open(tester, '/m/billing');
    await tap(tester, find.text('Payments'));
    final p = store.payments.first;
    expect(find.text(p.invoiceNumber), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'nothing');
    await settle(tester);
    expect(find.text('No payment matches'), findsOneWidget);
    await tap(tester, find.byTooltip('Clear search'));
    await tap(tester, find.text(p.invoiceNumber));
    expect(where(), '/m/invoice/${p.invoiceId}');
    await close(tester);
  });

  testWidgets('no internet: says so, and tries again', (tester) async {
    final repo = _Offline();
    industryRepository = repo;
    for (final (route, text) in [
      ('/m/locations', 'Pickup locations'),
      ('/m/team', 'Add person'),
      ('/m/invoice/${store.invoices.first.id}', 'Booking ID'),
    ]) {
      repo.offline = true;
      await open(tester, route);
      expect(find.text('No internet'), findsOneWidget, reason: route);
      expect(find.text(text), findsNothing);
      repo.offline = false;
      await tap(tester, button('Try again'));
      expect(find.text(text), findsOneWidget);
    }
    await close(tester);
  });

  // The other pages are measured in layout_test.dart.
  for (final letters in [1.0, 2.0]) {
    testWidgets('forms fit a small phone, letters x$letters', (tester) async {
      const small = Size(320, 568);
      Future<void> check(String route, List<Finder> taps, String shown) async {
        await open(tester, route, size: small, letters: letters);
        for (final f in taps) {
          await tap(tester, f);
        }
        expect(find.text(shown), findsWidgets);
        expect(tester.takeException(), isNull, reason: '$route $shown');
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 6));
      }

      await check('/m/profile', [find.text('Edit').first], 'Save changes');
      await check('/m/profile', [button('Sign out')], 'Stay');
      await check('/m/team', [button('Add person')], 'Send invite');
      await check('/m/team', [find.text('Sample Booker')], 'Remove from team');
      final bill = store.invoices.firstWhere((i) => !i.isPaid).id;
      await check('/m/invoice/$bill', [
        find.textContaining('Pay ₹'),
      ], 'Pay by net banking');
      await check('/m/pay?bills=$bill', [
        find.text('Open my bank', skipOffstage: false),
      ], 'Axis Bank');
      await check('/m/pay?bills=$bill', [
        find.text('I have paid: enter UTR', skipOffstage: false),
        button('Send for checking'),
      ], 'Send for checking');
      await check('/m/billing', [
        find.text('Pay several bills together'),
      ], 'Choose bills');
    });
  }
}
