import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../../core/models/quotation_models.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/services/pdf_service.dart';
import '../../../design/design.dart';
import '../../../shared/paging/pages.dart';
import '../../../shared/widgets/async_load.dart';
import '../../../shared/widgets/fresh_when_seen.dart';
import '../../../shared/widgets/industry_widgets.dart'
    show formatDate, formatRupees, goBack;
import '../../../shared/widgets/list_tools.dart' show matchesSearch;
import '../account/account_parts.dart';
import '../../../core/errors/error_report.dart';

/// The company's quotation from FLEET1: the PDF, and its agreed prices if any.
class MQuotationScreen extends StatefulWidget {
  const MQuotationScreen({super.key});
  @override
  State<MQuotationScreen> createState() => _MQuotationScreenState();
}

class _MQuotationScreenState extends State<MQuotationScreen>
    with AsyncLoad<MQuotationScreen>, FreshWhenSeen<MQuotationScreen> {
  CompanyQuotation? _quotation;
  bool _opening = false;

  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void refresh() => load();

  @override
  Future<VoidCallback> fetch() async {
    final quotation = await industryRepository.getQuotation();
    return () => _quotation = quotation;
  }

  Future<void> _openPdf(CompanyQuotation q) async {
    setState(() => _opening = true);
    try {
      final bytes = await industryRepository.quotationPdf(q.filePath);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _PdfPage(bytes, q.number ?? 'Quotation'),
        ),
      );
    } catch (e, s) {
      noteError(e, stack: s, what: 'quotation_pdf');
      if (mounted) showF1Toast(context, 'Could not open the PDF. Try again.');
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _quotation;
    return Scaffold(
      backgroundColor: F1Colors.background,
      body: Column(
        children: [
          F1Header.bar(
            title: 'Your quotation',
            onBack: () => goBack(context, '/m/billing'),
          ),
          Expanded(
            child: loading
                ? const LoadingCards(heights: [66, 190, 230])
                : error != null
                ? LoadFailed(error!, onRetry: load)
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
                    children: q == null
                        ? const [
                            F1Empty(
                              icon: F1Icons.search,
                              title: 'No quotation yet',
                              body: 'Your quotation from FLEET1 appears here.',
                            ),
                          ]
                        : _details(q),
                  ),
          ),
          if (!loading && error == null && q != null)
            F1ActionBar(
              action: F1Button(
                'Open PDF',
                loading: _opening,
                onPressed: () => _openPdf(q),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _details(CompanyQuotation q) => [
    if (q.isExpired)
      F1Notice(
        title: 'Expired on ${formatDate(q.validUntil!)}',
        body: q.givesPrices || q.documentOnly
            ? 'Ask FLEET1 for a new one.'
            : null,
        icon: F1Icons.time,
        kind: F1NoticeKind.warn,
      )
    else if (q.documentOnly)
      const F1Notice(
        title: 'Your quotation from FLEET1',
        body: 'Open the PDF to see the prices and terms.',
        icon: F1Icons.check,
      )
    else
      F1Notice(
        title: q.givesPrices
            ? 'Your agreed prices with FLEET1'
            : 'FLEET1 has changed your prices since this quotation',
        icon: q.givesPrices ? F1Icons.check : F1Icons.alert,
        kind: q.givesPrices ? F1NoticeKind.news : F1NoticeKind.warn,
      ),
    if (q.givesDetails) ...[
      const SizedBox(height: 12),
      const F1Notice(
        title: 'Billing details taken from this quotation',
        icon: F1Icons.check,
      ),
    ],
    const SizedBox(height: 10),
    const F1ListHead('Details'),
    F1Panel(
      padding: EdgeInsets.zero,
      zones: [
        if (q.number != null) F1Fact('Number', q.number!),
        F1Fact('Date', formatDate(q.quotedOn)),
        if (q.validUntil != null)
          F1Fact('Valid until', formatDate(q.validUntil!)),
        if (q.contactName != null) F1Fact('Contact', q.contactName!),
      ],
    ),
    if (!q.documentOnly) ..._prices(q),
  ];

  List<Widget> _prices(CompanyQuotation q) => [
    const SizedBox(height: 9),
    F1ListHead('Agreed prices', count: q.routes.length),
    if (q.routes.length > kRows) ...[
      AccountSearch(
        placeholder: 'City or truck',
        controller: _search,
        onSearch: () => setState(() {}),
      ),
      const SizedBox(height: 12),
    ],
    Pages(
      items: [
        for (final r in q.routes)
          if (matchesSearch(_search.text, [r.from, r.to, r.truck])) r,
      ],
      of: _search.text,
      builder: (routes) => routes.isEmpty
          ? const F1Empty(
              icon: F1Icons.search,
              title: 'No price matches',
              body: 'Try another city or truck.',
            )
          : F1Panel(
              padding: EdgeInsets.zero,
              zones: [
                for (final r in routes)
                  F1Row(
                    title: '${r.from} to ${r.to}',
                    sub: r.truck,
                    trailing: Text(
                      formatRupees(r.price),
                      textAlign: TextAlign.end,
                      style: F1Text.name.copyWith(fontFeatures: F1Text.tabular),
                    ),
                  ),
              ],
            ),
    ),
    const SizedBox(height: 8),
    Text(
      'Each price is for one whole trip in one direction. FLEET1 puts the '
      'price of each booking on its bill.',
      style: F1Text.sub,
    ),
  ];
}

class _PdfPage extends StatelessWidget {
  const _PdfPage(this.bytes, this.name);
  final Uint8List bytes;
  final String name;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: F1Colors.background,
    body: Column(
      children: [
        F1Header.bar(title: name, onBack: () => Navigator.of(context).pop()),
        Expanded(
          child: PdfPreview(
            build: (_) => bytes,
            useActions: false,
            loadingWidget: const LoadingCards(heights: [420]),
            onError: (_, e) {
              noteError(e, what: 'quotation_pdf');
              return const F1Empty(
                icon: F1Icons.alert,
                title: 'The PDF cannot be shown here',
                body: 'Use Share or save to open it in another app.',
              );
            },
          ),
        ),
        F1ActionBar(
          action: F1Button(
            'Share or save',
            kind: F1ButtonKind.soft,
            onPressed: () => PdfService.share(
              name.replaceAll(RegExp(r'[^A-Za-z0-9-]+'), '-'),
              bytes,
            ),
          ),
        ),
      ],
    ),
  );
}
