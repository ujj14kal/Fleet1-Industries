import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/models/industry_models.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../shared/paging/paged_list.dart';
import '../../../shared/widgets/fleet1_app_bar.dart';
import '../../../shared/widgets/industry_widgets.dart';
import '../../../shared/widgets/list_tools.dart';
import '../../../shared/widgets/fresh_when_seen.dart';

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

  Future<void> _load() async {
    _invoices.refresh();
    _payments.refresh();
    try {
      final summary = await industryRepository.dashboardSummary();
      if (mounted) setState(() => _summary = summary);
    } catch (_) {
      // The lists below show the error and the retry button.
    }
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Scaffold(
      backgroundColor: AppColors.background,
      appBar: Fleet1AppBar(
        title: 'Billing & Payments',
        onBack: () => goBack(context),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(20),
            child: AppCard(
              child: Column(
                children: [
                  InfoRow('To pay', _money(_summary?.toPay), strong: true),
                  InfoRow('Of which overdue', _money(_summary?.overdue)),
                ],
              ),
            ),
          ),
          const TabBar(
            labelColor: AppColors.primaryNavy,
            unselectedLabelColor: AppColors.textSecondary,
            indicatorColor: AppColors.primaryAmber,
            tabs: [
              Tab(text: 'Invoices'),
              Tab(text: 'Payments'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                PagedListView(
                  controller: _invoices,
                  header: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SearchBox(
                        hint: 'Invoice number or booking ID',
                        controller: _invoiceSearch,
                        onSearch: (_) {
                          setState(() {});
                          _invoices.refresh(clear: true);
                        },
                      ),
                      const SizedBox(height: 8),
                      FilterChips(
                        options: const {
                          InvoiceFilter.all: 'All',
                          InvoiceFilter.unpaid: 'To pay',
                          InvoiceFilter.overdue: 'Overdue',
                          InvoiceFilter.paid: 'Paid',
                        },
                        selected: _filter,
                        onSelected: (f) {
                          setState(() => _filter = f);
                          _invoices.refresh(clear: true);
                        },
                      ),
                    ],
                  ),
                  emptyText:
                      _filter == InvoiceFilter.all &&
                          _invoiceSearch.text.isEmpty
                      ? 'Invoices appear here after a delivery.'
                      : 'No invoice matches.',
                  itemBuilder: (i) => _BillTile(
                    title: i.number,
                    subtitle: '${i.shipmentCode} · due ${formatDate(i.dueAt)}',
                    amount: i.total,
                    status: i.statusLabel,
                    statusColor: i.isPaid
                        ? Colors.green.shade800
                        : i.isOverdue
                        ? AppColors.secondaryRed
                        : AppColors.textPrimary,
                    onTap: () => context.push('/m/invoice/${i.id}'),
                  ),
                ),
                PagedListView(
                  controller: _payments,
                  header: SearchBox(
                    hint: 'Invoice number or reference',
                    controller: _paymentSearch,
                    onSearch: (_) => _payments.refresh(clear: true),
                  ),
                  emptyText: 'No payments found.',
                  itemBuilder: (p) => _BillTile(
                    title: p.invoiceNumber,
                    subtitle:
                        '${p.method} · ${formatDate(p.paidAt)}\n${p.reference}',
                    amount: p.amount,
                    onTap: () => context.push('/m/invoice/${p.invoiceId}'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  String _money(int? amount) => amount == null ? '—' : formatRupees(amount);
}

class _BillTile extends StatelessWidget {
  final String title, subtitle;
  final int amount;
  final String? status;
  final Color? statusColor;
  final VoidCallback onTap;
  const _BillTile({
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.onTap,
    this.status,
    this.statusColor,
  });

  @override
  Widget build(BuildContext context) => AppCard(
    onTap: onTap,
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GoogleFonts.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                subtitle,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              formatRupees(amount),
              style: GoogleFonts.inter(
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (status != null)
              Text(
                status!,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: statusColor,
                ),
              ),
          ],
        ),
      ],
    ),
  );
}
