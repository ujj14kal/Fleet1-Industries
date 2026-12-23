import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/app_config.dart';
import '../../../core/models/industry_models.dart';
import '../../../core/models/shipment_model.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/pdf_service.dart';
import '../../../design/design.dart';
import '../../../shared/widgets/async_load.dart';
import '../../../shared/widgets/industry_widgets.dart'
    show formatDate, formatRupees, goBack;
import '../account/account_parts.dart';

class MInvoiceScreen extends StatefulWidget {
  final String invoiceId;
  const MInvoiceScreen({super.key, required this.invoiceId});
  @override
  State<MInvoiceScreen> createState() => _MInvoiceScreenState();
}

class _MInvoiceScreenState extends State<MInvoiceScreen>
    with AsyncLoad<MInvoiceScreen> {
  Invoice? _invoice;
  ShipmentModel? _shipment;
  bool _paying = false;

  @override
  void initState() {
    super.initState();
    load();
  }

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

  Future<void> _pay(Invoice i) async {
    final method = await showF1Sheet<String>(
      context,
      title: 'Pay ${formatRupees(i.total)}',
      builder: (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          const F1Notice(
            title: 'Test payment',
            body: 'This only marks the sample invoice as paid. No money moves.',
            kind: F1NoticeKind.warn,
          ),
          F1Panel(
            padding: EdgeInsets.zero,
            zones: [
              for (final name in const ['UPI', 'Card', 'Net banking'])
                F1Row(title: name, onTap: () => Navigator.pop(sheet, name)),
            ],
          ),
        ],
      ),
    );
    if (method == null || !mounted) return;
    setState(() => _paying = true);
    try {
      await industryRepository.payInvoice(i.id, method);
      await load();
      if (mounted) showF1Toast(context, 'Test payment recorded.');
    } catch (e) {
      if (mounted) showF1Toast(context, errorMessage(e));
    }
    if (mounted) setState(() => _paying = false);
  }

  Future<void> _share() async {
    try {
      final profile = await AuthService.getCurrentProfile();
      await PdfService.share(
        _invoice!.number,
        await PdfService.invoice(_invoice!, _shipment!, profile),
      );
    } catch (_) {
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
    else
      F1Notice(
        title:
            '${i.isOverdue ? 'Overdue since' : 'Due on'} '
            '${formatDate(i.dueAt)}',
        icon: i.isOverdue ? F1Icons.alert : F1Icons.time,
        kind: i.isOverdue ? F1NoticeKind.error : F1NoticeKind.news,
      ),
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
    const SizedBox(height: 9),
    const F1ListHead('Charges'),
    F1Panel(
      padding: EdgeInsets.zero,
      zones: [
        if (s.quote case final q?) ...[
          F1Fact('Freight', formatRupees(q.freight)),
          if (q.handling > 0)
            F1Fact('Package handling', formatRupees(q.handling)),
          F1Fact(q.gstLabel, formatRupees(q.gst)),
        ],
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            spacing: 16,
            children: [
              Text('Total', style: F1Text.name),
              Expanded(
                child: Text(
                  formatRupees(i.total),
                  textAlign: TextAlign.end,
                  style: F1Text.title,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
    const SizedBox(height: 20),
    if (!i.isPaid && !AppConfig.useSampleData) ...[
      const F1Notice(
        title: 'Paying in the app is not available yet',
        body: 'Please contact FLEET1 to pay this invoice.',
      ),
      const SizedBox(height: 12),
    ] else if (!i.isPaid) ...[
      F1Button(
        'Pay ${formatRupees(i.total)}',
        loading: _paying,
        onPressed: () => _pay(i),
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
}
