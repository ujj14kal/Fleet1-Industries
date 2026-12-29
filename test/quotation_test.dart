import 'package:fleet1_app/core/data/sample_store.dart';
import 'package:fleet1_app/core/models/industry_models.dart';
import 'package:fleet1_app/core/models/quotation_models.dart';
import 'package:fleet1_app/core/repositories/industry_repository.dart';
import 'package:fleet1_app/core/repositories/sample_industry_repository.dart';
import 'package:fleet1_app/core/services/pdf_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'account_screens_test.dart' show button, close, open, tap, where;

final store = SampleStore.instance;

CompanyQuotation quotation({
  bool prices = true,
  bool details = true,
  DateTime? until,
}) => CompanyQuotation(
  number: 'Q-1',
  quotedOn: DateTime(2026, 1, 5),
  validUntil: until,
  filePath: 'x',
  givesPrices: prices,
  givesDetails: details,
  routes: const [QuotedRoute('Pune', 'Mumbai', 'open_14ft', 18000)],
);

Invoice plain(Invoice i) => Invoice(
  id: i.id,
  number: i.number,
  shipmentId: i.shipmentId,
  shipmentCode: i.shipmentCode,
  issuedAt: i.issuedAt,
  dueAt: i.dueAt,
  total: i.total,
);

class _NoFile extends SampleIndustryRepository {
  @override
  Future<Never> quotationPdf(String path) async => throw Exception('gone');
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store.seed();
    industryRepository = SampleIndustryRepository();
  });

  testWidgets('the quotation shows its prices, dates and source', (t) async {
    store.quotation = quotation();
    await open(t, '/m/quotation');
    for (final text in [
      'Q-1',
      'Pune to Mumbai',
      'Open · 14ft',
      '₹18,000',
      'Your agreed prices with FLEET1',
      'Billing details taken from this quotation',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.text('Valid until'), findsNothing);
    await close(t);
  });

  testWidgets('a quotation that is only a PDF claims no prices', (t) async {
    CompanyQuotation document(String until) => CompanyQuotation.fromJson({
      'number': 'FQ-1',
      'quote_date': '2026-12-25',
      'valid_until': until,
      'file_path': 'x',
      'routes': <Object>[],
      'gives_prices': false,
      'gives_details': false,
      'document_only': true,
    });
    store.quotation = document('2099-01-01');
    await open(t, '/m/quotation');
    expect(find.text('Your quotation from FLEET1'), findsOneWidget);
    expect(find.text('FQ-1'), findsOneWidget);
    expect(find.textContaining('Agreed prices'), findsNothing);
    expect(find.textContaining('changed your prices'), findsNothing);
    expect(button('Open PDF'), findsOneWidget);
    await close(t);

    store.quotation = document('2026-12-01');
    await open(t, '/m/quotation');
    expect(find.text('Ask FLEET1 for a new one.'), findsOneWidget);
    await close(t);

    await open(t, '/m/billing');
    expect(find.text('You have a quotation from FLEET1'), findsOneWidget);
    await close(t);
  });

  testWidgets('expired, changed and missing are said plainly', (t) async {
    store.quotation = quotation(until: DateTime(2026, 2));
    await open(t, '/m/quotation');
    expect(find.text('Expired on 1 Feb 2026'), findsOneWidget);
    await close(t);

    store.quotation = quotation(prices: false, details: false);
    await open(t, '/m/quotation');
    expect(find.textContaining('has changed your prices'), findsOneWidget);
    expect(find.textContaining('taken from'), findsNothing);
    await close(t);

    store.quotation = null;
    await open(t, '/m/quotation');
    expect(find.text('No quotation yet'), findsOneWidget);
    expect(button('Open PDF'), findsNothing);
    await close(t);
  });

  testWidgets('billing says it only when it is true', (t) async {
    const said = 'Price and billing details taken from your quotation';
    await open(t, '/m/billing');
    expect(find.text(said), findsOneWidget);
    await tap(t, find.text('View'));
    expect(where(), '/m/quotation');
    await close(t);

    store.quotation = quotation(details: false);
    await open(t, '/m/billing');
    expect(find.text('Price taken from your quotation'), findsOneWidget);
    await close(t);

    store.quotation = null;
    await open(t, '/m/billing');
    expect(find.textContaining('quotation'), findsNothing);
    await close(t);
  });

  testWidgets('a bill keeps its own source', (t) async {
    final bill = store.invoices.first;
    store.quotation = null;
    await open(t, '/m/invoice/${bill.id}');
    expect(
      find.text('Price and billing details taken from your quotation'),
      findsOneWidget,
    );
    await close(t);

    store.invoices[0] = plain(bill);
    await open(t, '/m/invoice/${bill.id}');
    expect(find.textContaining('quotation'), findsNothing);
    await close(t);
  });

  testWidgets('a PDF that does not load is said, and can be tried again', (
    t,
  ) async {
    industryRepository = _NoFile();
    await open(t, '/m/quotation');
    await tap(t, button('Open PDF'));
    expect(find.textContaining('Could not open the PDF'), findsOneWidget);
    expect(button('Open PDF'), findsOneWidget);
    await close(t);
  });

  test('valid through its last day', () {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    expect(quotation(until: today).isExpired, isFalse);
    expect(
      quotation(until: DateTime(now.year, now.month, now.day - 1)).isExpired,
      isTrue,
    );
  });

  test('the bill PDF names the quotation', () async {
    final bill = store.invoices.first;
    final s = store.shipments.firstWhere((s) => s.id == bill.shipmentId);
    final named = await PdfService.invoice(bill, s, null);
    final without = await PdfService.invoice(plain(bill), s, null);
    expect(named.length, greaterThan(without.length));
  });
}
