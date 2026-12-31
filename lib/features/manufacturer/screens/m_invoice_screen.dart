import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/industry_models.dart';
import '../../../core/models/shipment_model.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/pdf_service.dart';
import '../../../design/design.dart';
import '../../../shared/widgets/async_load.dart';
import '../../../shared/widgets/fresh_when_seen.dart';
import '../../../shared/widgets/industry_widgets.dart'
    show formatDate, formatRupees, goBack;
import '../account/account_parts.dart';
import '../../../core/errors/error_report.dart';

class MInvoiceScreen extends StatefulWidget {
  final String invoiceId;
  const MInvoiceScreen({super.key, required this.invoiceId});
  @override
  State<MInvoiceScreen> createState() => _MInvoiceScreenState();
}

class _MInvoiceScreenState extends State<MInvoiceScreen>
    with AsyncLoad<MInvoiceScreen>, FreshWhenSeen<MInvoiceScreen> {
  Invoice? _invoice;
  ShipmentModel? _shipment;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void refresh() => load();

  @override
  Future<VoidCallback> fetch() async {
    final invoice = await industryRepository.getInvoice(widget.invoiceId);
    final shipment = invoice == null
        ? null
        : await industryRepository.getShipment(invoice.shipmentId);
    return () {
      _invoice = invoice;
      _shipment = shipment;
    };
  }

  Future<void> _share() async {
    try {
      final profile = await AuthService.getCurrentProfile();
      await PdfService.share(
        _invoice!.number,
        await PdfService.invoice(
          _invoice!,
          _shipment!,
          profile,
          pay: _invoice!.isPaid
              ? null
              : await industryRepository.paymentDetails([_invoice!.id]),
        ),
      );
    } catch (e, s) {
      noteError(e, stack: s, what: 'invoice_pdf');
      if (mounted) showF1Toast(context, 'Could not create the PDF.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final i = _invoice, s = _shipment;
    return Scaffold(
      backgroundColor: F1Colors.background,
      body: Column(
        children: [
          F1Header.bar(
            title: i?.number ?? 'Invoice',
            onBack: () => goBack(context, '/m/billing'),
          ),
          Expanded(
            child: loading
                ? const LoadingCards(heights: [48, 190, 190, 52])
                : error != null
                ? LoadFailed(error!, onRetry: load)
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
                    children: i == null || s == null
                        ? const [
                            F1Empty(
                              icon: F1Icons.search,
                              title: 'Invoice not found',
                              body: 'Go back and choose another one.',
                            ),
                          ]
                        : _bill(i, s),
                  ),
          ),
        ],
      ),
    );
  }

  List<Widget> _bill(Invoice i, ShipmentModel s) => [
    if (i.isPaid)
      F1Notice(title: 'Paid on ${formatDate(i.paidAt!)}', icon: F1Icons.check)
    else if (i.checkingSince != null)
      const F1Notice(
        title: 'Payment being checked',
        body: 'The bill is marked paid when the money reaches FLEET1.',
        icon: F1Icons.time,
      )
    else
      F1Notice(
        title:
            '${i.isOverdue ? 'Overdue since' : 'Due on'} '
            '${formatDate(i.dueAt)}',
        icon: i.isOverdue ? F1Icons.alert : F1Icons.time,
        kind: i.isOverdue ? F1NoticeKind.error : F1NoticeKind.news,
      ),
    if (i.quotation case final q?) ...[
      const SizedBox(height: 12),
      F1Notice(
        title: '${q.what} your quotation',
        body: q.number,
        icon: F1Icons.check,
        action: 'View',
        onAction: () => context.push('/m/quotation'),
      ),
    ],
    const SizedBox(height: 10),
    const F1ListHead('Details'),
    F1Panel(
      padding: EdgeInsets.zero,
      zones: [
        F1Fact('Issued', formatDate(i.issuedAt)),
        F1Fact('Booking ID', s.displayCode),
        F1Fact('Route', s.route),
        F1Fact('Goods', s.goodsDescription),
      ],
    ),
    for (final (title, who) in [('From', i.from), ('Bill to', i.to)])
      if (who != null) ...[
        const SizedBox(height: 9),
        F1ListHead(title),
        F1Panel(
          zones: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(who.name, style: F1Text.name),
                for (final line in who.lines) Text(line, style: F1Text.sub),
              ],
            ),
          ],
        ),
      ],
    const SizedBox(height: 9),
    const F1ListHead('Charges'),
    F1Panel(
      padding: EdgeInsets.zero,
      zones: [
        if (s.quote case final q?) ...[
          F1Fact('Freight', formatRupees(q.freight)),
          if (q.handling > 0)
            F1Fact('Package handling', formatRupees(q.handling)),
          if (q.hasGst) F1Fact(q.gstLabel, formatRupees(q.gst)),
        ],
        _sum('Total', i.total),
        if (!i.isPaid && i.paidAmount > 0) ...[
          F1Fact('Paid so far', formatRupees(i.paidAmount)),
          _sum('Left to pay', i.left),
        ],
      ],
    ),
    const SizedBox(height: 20),
    if (!i.isPaid) ...[
      F1Button.go(
        'Pay ${formatRupees(i.left)}',
        onPressed: () => context.push('/m/pay?bills=${i.id}'),
      ),
      const SizedBox(height: 12),
    ],
    F1Button('Download PDF', kind: F1ButtonKind.soft, onPressed: _share),
    const SizedBox(height: 4),
    Center(
      child: F1Link(
        'View shipment',
        onTap: () => context.push('/m/shipment/${s.id}'),
      ),
    ),
  ];

  Widget _sum(String label, int amount) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    child: Row(
      spacing: 16,
      children: [
        Text(label, style: F1Text.name),
        Expanded(
          child: Text(
            formatRupees(amount),
            textAlign: TextAlign.end,
            style: F1Text.title,
          ),
        ),
      ],
    ),
  );
}
