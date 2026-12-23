import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/industry_models.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../design/design.dart';
import '../../../shared/paging/paged_list.dart';
import '../../../shared/widgets/fresh_when_seen.dart';
import '../../../shared/widgets/industry_widgets.dart'
    show formatDate, formatRupees, goBack;
import '../account/account_parts.dart';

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
      after: after,
    ),
  );
  final _invoiceSearch = TextEditingController();
  final _paymentSearch = TextEditingController();
  InvoiceFilter _filter = InvoiceFilter.all;
  DashboardSummary? _summary;
  int _tab = 0;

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

  Future<void> _load() =>
      Future.wait([_invoices.refresh(), _payments.refresh(), _loadTotals()]);

  Future<void> _loadTotals() async {
    try {
      final summary = await industryRepository.dashboardSummary();
      if (mounted) setState(() => _summary = summary);
    } catch (_) {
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
      ],
    ),
  );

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
        state: i.isPaid
            ? (F1Icons.check, i.statusLabel, F1Colors.greenInk)
            : i.isOverdue
            ? (F1Icons.alert, i.statusLabel, F1Colors.red)
            : (F1Icons.time, i.statusLabel, F1Colors.ink2),
        onTap: () => context.push('/m/invoice/${i.id}'),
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
      ],
    ),
    empty: _paymentSearch.text.trim().isEmpty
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
      subtitle: '${p.method} · ${formatDate(p.paidAt)}\n${p.reference}',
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
  });
  final String title, subtitle;
  final int amount;

  /// A mark and a word, never colour alone.
  final (F1Icons, String, Color)? state;
  final VoidCallback onTap;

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
                              style: F1Text.badge.copyWith(color: color),
                            ),
                          ),
                        ],
                      ),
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
