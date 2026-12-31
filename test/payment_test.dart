import 'package:fleet1_app/core/data/sample_store.dart';
import 'package:fleet1_app/core/models/industry_models.dart';
import 'package:fleet1_app/core/models/payment_models.dart';
import 'package:fleet1_app/core/repositories/industry_repository.dart';
import 'package:fleet1_app/core/repositories/sample_industry_repository.dart';
import 'package:fleet1_app/core/router/app_router.dart';
import 'package:fleet1_app/core/services/pdf_service.dart';
import 'package:fleet1_app/core/theme/app_theme.dart';
import 'package:fleet1_app/shared/constants/net_banking.dart';
import 'package:fleet1_app/shared/widgets/industry_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final store = SampleStore.instance;

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> open(WidgetTester tester, String route) async {
  tester.view.physicalSize = const Size(390, 1600);
  tester.view.devicePixelRatio = 1;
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

/// Lets messages at the bottom of the screen run out.
Future<void> close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 6));
}

List<Invoice> get unpaid => store.invoices.where((i) => !i.isPaid).toList();

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store.seed();
    industryRepository = SampleIndustryRepository();
  });

  test('the status of a bill', () {
    Invoice bill({
      int days = 1,
      int paid = 0,
      bool checking = false,
      bool done = false,
    }) => Invoice(
      id: 'i',
      number: 'N',
      shipmentId: 's',
      shipmentCode: 'S',
      issuedAt: DateTime(2026),
      dueAt: DateTime.now().add(Duration(days: days)),
      total: 100,
      paidAmount: paid,
      checkingSince: checking ? DateTime(2026) : null,
      paidAt: done ? DateTime(2026) : null,
    );
    expect(bill().status, BillStatus.unpaid);
    expect(bill(paid: 40).status, BillStatus.partPaid);
    expect(bill(paid: 40).left, 60);
    expect(bill(paid: 40, days: -1).status, BillStatus.overdue);
    expect(bill(days: -1, checking: true).status, BillStatus.checking);
    expect(bill(paid: 100, done: true, checking: true).status, BillStatus.paid);
  });

  test('a bank reference never marks a bill paid, and counts once', () async {
    final bills = unpaid;
    final ids = [for (final b in bills) b.id];
    final repo = industryRepository;
    final d = await repo.paymentDetails(ids);
    expect(d.amount, bills.fold(0, (sum, b) => sum + b.total));
    expect(
      (await repo.paymentDetails(ids.reversed.toList())).reference,
      d.reference,
    );
    expect(
      (await repo.paymentDetails([ids.first])).reference,
      isNot(d.reference),
    );
    for (var i = 0; i < 3; i++) {
      await repo.reportPayment(ids, utr: 'TEST00000001', amount: 5, key: 'k');
    }
    expect((await repo.paymentDetails([ids.first])).claims, hasLength(1));
    expect(unpaid.map((b) => b.status).toSet(), {BillStatus.checking});
    expect((await repo.dashboardSummary()).toPay, d.amount);
    await expectLater(
      repo.reportPayment(ids, utr: 'TEST00000001', amount: 5, key: 'other'),
      throwsA(isA<RepositoryException>()),
    );
    final paid = store.invoices.firstWhere((i) => i.isPaid);
    await expectLater(
      repo.reportPayment([paid.id], utr: 'TEST00000002', amount: 5, key: 'x'),
      throwsA(isA<RepositoryException>()),
    );
  });

  test('bank addresses are the banks\' own, and secure', () {
    for (final (name, address) in kNetBanking) {
      final uri = Uri.parse(address);
      expect(uri.scheme, 'https', reason: name);
      expect(
        uri.host,
        matches(r'(\.bank\.in|\.onlinesbi\.sbi)$'),
        reason: name,
      );
    }
  });

  testWidgets('copies each detail and sends the UTR', (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    final bill = unpaid.first;
    await open(tester, '/m/invoice/${bill.id}');
    expect(find.textContaining('GST'), findsNothing);
    expect(find.text('UPI'), findsNothing);
    expect(find.text('Card'), findsNothing);
    await tap(tester, find.text('Pay ${formatRupees(bill.total)}'));
    expect(find.textContaining('paste them'), findsOneWidget);
    for (final what in [
      'account name',
      'account number',
      'ifsc',
      'amount',
      'payment reference',
    ]) {
      await tap(tester, find.byTooltip('Copy $what'));
    }
    final reference = (await industryRepository.paymentDetails([
      bill.id,
    ])).reference;
    expect(copied, [
      store.bank!.accountName,
      store.bank!.accountNumber,
      store.bank!.ifsc,
      '${bill.total}',
      reference,
    ]);

    await tap(tester, find.text('Open my bank'));
    await tester.enterText(find.byType(TextField).last, 'state');
    await settle(tester);
    expect(
      find.text('State Bank of India', skipOffstage: false),
      findsOneWidget,
    );
    await tester.tapAt(const Offset(10, 10));
    await settle(tester);

    await tap(tester, find.text('I have paid: enter UTR'));
    await tap(tester, find.text('Send for checking'));
    expect(find.textContaining('12 to 22'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'test 0000-0012 34');
    await tap(tester, find.text('Send for checking'));
    expect(find.textContaining('Payment being checked'), findsOneWidget);
    expect(find.textContaining('TEST0000001234'), findsOneWidget);
    expect(store.invoices.firstWhere((i) => i.id == bill.id).isPaid, isFalse);
    // The bill under this page shows it too.
    await tester.pageBack().catchError((_) => appRouter.pop());
    await settle(tester);
    expect(find.textContaining('Payment being checked'), findsOneWidget);
    await close(tester);
  });

  testWidgets('without bank details, it says so', (tester) async {
    store.bank = null;
    await open(tester, '/m/pay?bills=${unpaid.first.id}');
    expect(find.textContaining('Payment is not set up yet'), findsOneWidget);
    expect(find.text('Open my bank'), findsNothing);
    expect(find.textContaining('enter UTR'), findsNothing);
    await close(tester);
  });

  testWidgets('only an owner enters the UTR', (tester) async {
    industryRepository = _AsBooker();
    await open(tester, '/m/pay?bills=${unpaid.first.id}');
    expect(find.text('Open my bank'), findsOneWidget);
    expect(find.text('I have paid: enter UTR'), findsNothing);
    expect(find.textContaining('an owner of your company'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a payment that did not arrive says what to do', (tester) async {
    final id = unpaid.first.id;
    store.claims.add((
      [id],
      PaymentClaim(
        id: 'c',
        utr: 'TEST00000009',
        amount: 10,
        status: ClaimStatus.notReceived,
        createdAt: DateTime(2026),
      ),
    ));
    await open(tester, '/m/pay?bills=$id');
    expect(
      find.textContaining('Not received: ₹10, UTR TEST00000009'),
      findsOneWidget,
    );
    expect(find.textContaining('FLEET1 cannot pull it back'), findsOneWidget);
    await close(tester);
  });

  testWidgets('several bills with one transfer', (tester) async {
    await open(tester, '/m/billing');
    final bills = unpaid;
    await tap(tester, find.text('Pay several bills together'));
    for (final b in bills) {
      await tap(tester, find.text(b.number));
    }
    final sum = formatRupees(bills.fold<int>(0, (s, b) => s + b.left));
    await tap(tester, find.text('Pay $sum (${bills.length})'));
    expect(find.text('Total to pay'), findsOneWidget);
    expect(find.text(sum), findsWidgets);
    await close(tester);
  });

  test('the PDF is made with the bank details', () async {
    final bill = unpaid.first;
    final s = store.shipments.firstWhere((s) => s.id == bill.shipmentId);
    final plain = await PdfService.invoice(bill, s, store.profile);
    final full = await PdfService.invoice(
      bill,
      s,
      store.profile,
      pay: await industryRepository.paymentDetails([bill.id]),
    );
    expect(full.length, greaterThan(plain.length));
  });
}

class _AsBooker extends SampleIndustryRepository {
  @override
  Future<PaymentDetails> paymentDetails(List<String> invoiceIds) async {
    final d = await super.paymentDetails(invoiceIds);
    return PaymentDetails(
      bank: d.bank,
      reference: d.reference,
      amount: d.amount,
      bills: d.bills,
      claims: d.claims,
      canReport: false,
    );
  }
}
