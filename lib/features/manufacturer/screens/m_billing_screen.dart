import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/industry_models.dart';
import '../../../core/models/quotation_models.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../design/design.dart';
import '../../../shared/paging/paged_list.dart';
import '../../../shared/widgets/fresh_when_seen.dart';
import '../../../shared/widgets/industry_widgets.dart'
    show formatDate, formatRupees, goBack;
import '../account/account_parts.dart';
import '../../../core/errors/error_report.dart';

class MBillingScreen extends StatefulWidget {
  const MBillingScreen({super.key});
  @override
  State<MBillingScreen> createState() => _MBillingScreenState();
}

class _MBillingScreenState extends State<MBillingScreen> with FreshWhenSeen {
  @override
  void refresh() => _load();

  late final _invoices = PagedController<Invoice>(
    (after) => industryRepository.listInvoices(
      filter: _filter,
      search: _invoiceSearch.text,
      after: after,
    ),
  );
  late final _payments = PagedController<Payment>(
    (after) => industryRepository.listPayments(
      search: _paymentSearch.text,
      days: _days,
      after: after,
    ),
  );
  final _invoiceSearch = TextEditingController();
  final _paymentSearch = TextEditingController();
  InvoiceFilter _filter = InvoiceFilter.all;

  /// Payments of the last so many days, or all of them.
  int? _days;
  DashboardSummary? _summary;
  CompanyQuotation? _quotation;
  int _tab = 0;

  /// Bills chosen to be paid with one transfer. Null while not choosing.
  Map<String, Invoice>? _chosen;
  static const _mostBills = 50;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _invoices.dispose();
    _payments.dispose();
    _invoiceSearch.dispose();
    _paymentSearch.dispose();
    super.dispose();
  }

  Future<void> _load() => Future.wait([
    _invoices.refresh(),
    _payments.refresh(),
    _loadTotals(),
    _loadQuotation(),
  ]);

  Future<void> _loadQuotation() async {
    try {
      final quotation = await industryRepository.getQuotation();
      if (mounted) setState(() => _quotation = quotation);
    } catch (e, s) {
      noteError(e, stack: s, what: 'get_company_quotation');
      // Its own page shows the error. The bills do not need it.
    }
  }

  Future<void> _loadTotals() async {
    try {
      final summary = await industryRepository.dashboardSummary();
      if (mounted) setState(() => _summary = summary);
    } catch (e, s) {
      noteError(e, stack: s, what: 'invoice_totals');
      // The lists below show the error and the retry button.
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: F1Colors.background,
    body: Column(
      children: [
        F1Header.bar(
          title: 'Billing and payments',
          onBack: () => goBack(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: F1Space.gutter),
            child: F1Segments(
              labels: const ['Invoices', 'Payments'],
              index: _tab,
              onChanged: (i) => setState(() => _tab = i),
            ),
          ),
        ),
        Expanded(
          // Both stay alive, so each keeps its place and its search.
          child: IndexedStack(
            index: _tab,
            children: [_invoiceList(), _paymentList()],
          ),
        ),
        if (_chosen case final chosen? when _tab == 0) _payBar(chosen),
      ],
    ),
  );

  Widget _payBar(Map<String, Invoice> chosen) => F1ActionBar(
    action: ButtonPair(
      wide: 2,
      first: F1Button(
        'Cancel',
        kind: F1ButtonKind.ghost,
        onPressed: () => setState(() => _chosen = null),
      ),
      second: F1Button(
        chosen.isEmpty
            ? 'Choose bills'
            : 'Pay ${formatRupees(chosen.values.fold(0, (sum, i) => sum + i.left))}'
                  ' (${chosen.length})',
        onPressed: chosen.isEmpty ? null : _payChosen,
      ),
    ),
  );

  void _choose(Invoice i) {
    final chosen = _chosen!;
    if (!chosen.containsKey(i.id) && chosen.length == _mostBills) {
      return showF1Toast(context, 'At most $_mostBills bills at once.');
    }
    setState(() => chosen.remove(i.id) ?? (chosen[i.id] = i));
  }

  void _payChosen() {
    final ids = _chosen!.keys.join(',');
    setState(() => _chosen = null);
    context.push('/m/pay?bills=$ids');
  }

  Widget _invoiceList() {
    final everything =
        _filter == InvoiceFilter.all && _invoiceSearch.text.trim().isEmpty;
    return PagedCards(
      controller: _invoices,
      onRefresh: _load,
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          _totals(),
          if (_quotation case final q?)
            F1Notice(
              title: q.source == null
                  ? 'You have a quotation from FLEET1'
                  : '${q.source!.what} your quotation',
              body: q.number,
              icon: F1Icons.check,
              action: 'View',
              onAction: () => context.push('/m/quotation'),
            ),
          AccountSearch(
            placeholder: 'Invoice or booking number',
            controller: _invoiceSearch,
            onSearch: () {
              setState(() {});
              _invoices.refresh(clear: true);
            },
          ),
          F1Chips(
            onNavy: false,
            padding: EdgeInsets.zero,
            chips: const [
              (value: InvoiceFilter.all, label: 'All', count: null),
              (value: InvoiceFilter.unpaid, label: 'To pay', count: null),
              (value: InvoiceFilter.overdue, label: 'Overdue', count: null),
              (value: InvoiceFilter.paid, label: 'Paid', count: null),
            ],
            selected: _filter,
            onSelected: (f) {
              if (f == _filter) return;
              setState(() => _filter = f);
              _invoices.refresh(clear: true);
            },
          ),
          if (_chosen == null)
            Align(
              alignment: Alignment.centerLeft,
              child: F1Link(
                'Pay several bills together',
                onTap: () => setState(() => _chosen = {}),
              ),
            )
          else
            const F1Notice(
              title: 'Tap the bills to pay with one bank transfer.',
            ),
        ],
      ),
      empty: everything
          ? const F1Empty(
              icon: F1Icons.shipments,
              title: 'No invoices yet',
              body: 'They appear here after a delivery.',
            )
          : const F1Empty(
              icon: F1Icons.search,
              title: 'No invoice matches',
              body: 'Try another number or filter.',
            ),
      itemBuilder: (i) => _BillCard(
        title: i.number,
        subtitle: '${i.shipmentCode} · due ${formatDate(i.dueAt)}',
        amount: i.total,
        note: !i.isPaid && i.paidAmount > 0
            ? '${formatRupees(i.left)} left'
            : null,
        state: switch (i.status) {
          BillStatus.paid => (F1Icons.check, i.statusLabel, F1Colors.greenInk),
          BillStatus.overdue => (F1Icons.alert, i.statusLabel, F1Colors.red),
          _ => (F1Icons.time, i.statusLabel, F1Colors.ink2),
        },
        chosen: _chosen == null || i.isPaid ? null : _chosen!.containsKey(i.id),
        onTap: () => _chosen == null || i.isPaid
            ? context.push('/m/invoice/${i.id}')
            : _choose(i),
      ),
    );
  }

  Widget _paymentList() => PagedCards(
    controller: _payments,
    onRefresh: _load,
    header: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        _totals(),
        AccountSearch(
          placeholder: 'Invoice or reference',
          controller: _paymentSearch,
          onSearch: () {
            setState(() {});
            _payments.refresh(clear: true);
          },
        ),
        F1Chips<int?>(
          onNavy: false,
          padding: EdgeInsets.zero,
          chips: const [
            (value: null, label: 'All', count: null),
            (value: 30, label: 'Last 30 days', count: null),
            (value: 90, label: 'Last 90 days', count: null),
          ],
          selected: _days,
          onSelected: (days) {
            if (days == _days) return;
            setState(() => _days = days);
            _payments.refresh(clear: true);
          },
        ),
      ],
    ),
    empty: _paymentSearch.text.trim().isEmpty && _days == null
        ? const F1Empty(
            icon: F1Icons.time,
            title: 'No payments yet',
            body: 'Payments you make appear here.',
          )
        : const F1Empty(
            icon: F1Icons.search,
            title: 'No payment matches',
            body: 'Try another invoice or reference.',
          ),
    itemBuilder: (p) => _BillCard(
      title: p.invoiceNumber,
      subtitle:
          '${p.amount < 0 ? 'Taken back' : p.method} · '
          '${formatDate(p.paidAt)}\nUTR ${p.reference}',
      amount: p.amount,
      onTap: () => context.push('/m/invoice/${p.invoiceId}'),
    ),
  );

  Widget _totals() {
    final late = (_summary?.overdue ?? 0) > 0;
    Widget line(String label, int? amount, TextStyle style) => Row(
      spacing: 16,
      children: [
        Expanded(
          child: Text(label, style: F1Text.body.copyWith(color: F1Colors.ink2)),
        ),
        F1AtMost(
          child: Text(
            amount == null ? '—' : formatRupees(amount),
            textAlign: TextAlign.end,
            style: style,
          ),
        ),
      ],
    );
    return F1Panel(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      zones: [
        line('To pay', _summary?.toPay, F1Text.title),
        line(
          'Of which overdue',
          _summary?.overdue,
          F1Text.name.copyWith(color: late ? F1Colors.red : null),
        ),
        if ((_summary?.credit ?? 0) > 0)
          line('Your credit for the next bill', _summary?.credit, F1Text.name),
      ],
    );
  }
}

class _BillCard extends StatelessWidget {
  const _BillCard({
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.onTap,
    this.state,
    this.note,
    this.chosen,
  });
  final String title, subtitle;
  final int amount;

  /// A mark and a word, never colour alone.
  final (F1Icons, String, Color)? state;
  final VoidCallback onTap;

  /// Under the status: what is left to pay.
  final String? note;

  /// Shows a tick box when not null.
  final bool? chosen;

  @override
  Widget build(BuildContext context) => F1Panel(
    padding: EdgeInsets.zero,
    zones: [
      InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            spacing: 12,
            children: [
              if (chosen case final on?) F1Tick(on),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: F1Text.rowName),
                    Text(subtitle, style: F1Text.sub),
                  ],
                ),
              ),
              F1AtMost(
                share: .42,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      formatRupees(amount),
                      textAlign: TextAlign.end,
                      style: F1Text.name.copyWith(fontFeatures: F1Text.tabular),
                    ),
                    if (state case (final icon, final word, final color)?)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 4,
                        children: [
                          F1Icon(icon, size: 16, color: color),
                          Flexible(
                            child: Text(
                              word,
                              textAlign: TextAlign.end,
                              style: F1Text.badge.copyWith(color: color),
                            ),
                          ),
                        ],
                      ),
                    if (note != null)
                      Text(note!, textAlign: TextAlign.end, style: F1Text.sub),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}
