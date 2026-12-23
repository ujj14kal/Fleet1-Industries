import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/app_config.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/models/industry_models.dart';
import '../../../core/models/shipment_model.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/services/pdf_service.dart';
import '../../../shared/widgets/async_load.dart';
import '../../../shared/widgets/fleet1_app_bar.dart';
import '../../../shared/widgets/industry_widgets.dart';
import '../../../shared/widgets/primary_button.dart';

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
    final method = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      backgroundColor: AppColors.background,
      builder: (sheet) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(20),
        children: [
          SectionLabel('Pay ${formatRupees(i.total)}'),
          const Notice(
            'Test payment. This only marks the sample invoice as paid; '
            'no money moves.',
            kind: NoticeKind.warning,
          ),
          const SizedBox(height: 12),
          for (final (name, icon) in const [
            ('UPI', Icons.qr_code_rounded),
            ('Card', Icons.credit_card_rounded),
            ('Net banking', Icons.account_balance_outlined),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ActionTile(
                icon: icon,
                title: name,
                onTap: () => Navigator.pop(sheet, name),
              ),
            ),
        ],
      ),
    );
    if (method == null || !mounted) return;
    setState(() => _paying = true);
    try {
      await industryRepository.payInvoice(i.id, method);
      await load();
      if (mounted) showMessage(context, 'Test payment recorded.');
    } catch (e) {
      if (mounted) showMessage(context, errorMessage(e));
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
      if (mounted) showMessage(context, 'Could not create the PDF.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final i = _invoice, s = _shipment;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: Fleet1AppBar(
        title: i?.number ?? 'Invoice',
        onBack: () => goBack(context, '/m/billing'),
      ),
      body: whenLoaded(
        () => i == null || s == null
            ? const Center(child: Text('Invoice not found.'))
            : ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  if (i.isPaid)
                    Notice(
                      'Paid on ${formatDate(i.paidAt!)}',
                      kind: NoticeKind.success,
                    )
                  else
                    Notice(
                      '${i.isOverdue ? 'Overdue since' : 'Due on'} '
                      '${formatDate(i.dueAt)}',
                      kind: i.isOverdue ? NoticeKind.error : NoticeKind.info,
                    ),
                  const SizedBox(height: 16),
                  AppCard(
                    child: Column(
                      children: [
                        InfoRow('Issued', formatDate(i.issuedAt)),
                        InfoRow('Booking ID', s.displayCode),
                        InfoRow('Route', s.route),
                        InfoRow('Goods', s.goodsDescription),
                        if (s.quote case final q?) ...[
                          const Divider(color: AppColors.border),
                          InfoRow('Freight', formatRupees(q.freight)),
                          if (q.handling > 0)
                            InfoRow(
                              'Package handling',
                              formatRupees(q.handling),
                            ),
                          InfoRow(q.gstLabel, formatRupees(q.gst)),
                        ],
                        const Divider(color: AppColors.border),
                        InfoRow('Total', formatRupees(i.total), strong: true),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (!i.isPaid && !AppConfig.useSampleData) ...[
                    const Notice(
                      'Paying in the app is not available yet. Please contact '
                      'FLEET1 to pay this invoice.',
                    ),
                    const SizedBox(height: 12),
                  ] else if (!i.isPaid) ...[
                    PrimaryButton(
                      label: 'Pay ${formatRupees(i.total)}',
                      loading: _paying,
                      onTap: () => _pay(i),
                    ),
                    const SizedBox(height: 12),
                  ],
                  PrimaryButton(
                    label: 'Download PDF',
                    outline: true,
                    icon: Icons.download_rounded,
                    onTap: _share,
                  ),
                  TextButton(
                    onPressed: () => context.push('/m/shipment/${s.id}'),
                    child: const Text('View shipment'),
                  ),
                ],
              ),
      ),
    );
  }
}
