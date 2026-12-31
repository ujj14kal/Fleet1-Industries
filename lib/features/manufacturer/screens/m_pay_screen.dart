import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/app_config.dart';
import '../../../core/models/payment_models.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/repositories/request_key.dart';
import '../../../design/design.dart';
import '../../../shared/constants/net_banking.dart';
import '../../../shared/paging/pages.dart';
import '../../../shared/widgets/async_load.dart';
import '../../../shared/widgets/fresh_when_seen.dart';
import '../../../shared/widgets/industry_widgets.dart'
    show formatDate, formatRupees, goBack;
import '../../../shared/widgets/list_tools.dart' show matchesSearch;
import '../account/account_parts.dart';
import '../../../core/errors/error_report.dart';

/// How to pay one or more bills by bank transfer. The app never sees the
/// customer's bank login and cannot mark a bill as paid.
class MPayScreen extends StatefulWidget {
  final List<String> invoiceIds;
  const MPayScreen({super.key, required this.invoiceIds});
  @override
  State<MPayScreen> createState() => _MPayScreenState();
}

class _MPayScreenState extends State<MPayScreen>
    with AsyncLoad<MPayScreen>, FreshWhenSeen<MPayScreen> {
  PaymentDetails? _pay;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void refresh() => load();

  @override
  Future<VoidCallback> fetch() async {
    final details = await industryRepository.paymentDetails(widget.invoiceIds);
    return () => _pay = details;
  }

  Future<void> _enterUtr(PaymentDetails p) async {
    final sent = await showF1Sheet<bool>(
      context,
      title: 'After you have paid',
      builder: (_) => _UtrSheet(invoiceIds: widget.invoiceIds, pay: p),
    );
    if (sent != true || !mounted) return;
    await load();
    if (mounted) showF1Toast(context, 'Thank you. We are checking it.');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: F1Colors.background,
    body: Column(
      children: [
        F1Header.bar(
          title: 'Pay by net banking',
          onBack: () => goBack(context, '/m/billing'),
        ),
        Expanded(
          child: loading
              ? const LoadingCards(heights: [64, 330, 120])
              : error != null
              ? LoadFailed(error!, onRetry: load)
              : ListView(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
                  children: _body(_pay!),
                ),
        ),
      ],
    ),
  );

  List<Widget> _body(PaymentDetails p) {
    final bank = p.bank;
    const gap = SizedBox(height: 12);
    return [
      F1Panel(
        padding: EdgeInsets.zero,
        zones: [
          Pages(
            items: p.bills,
            padding: const EdgeInsets.fromLTRB(16, 0, 12, 8),
            builder: (bills) => Column(
              children: [
                for (final b in bills)
                  F1Fact(b.number, b.left == 0 ? 'Paid' : formatRupees(b.left)),
              ],
            ),
          ),
          if (p.bills.length > 1)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                spacing: 16,
                children: [
                  Text('Total to pay', style: F1Text.name),
                  Expanded(
                    child: Text(
                      formatRupees(p.amount),
                      textAlign: TextAlign.end,
                      style: F1Text.title,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      if (p.claims.isNotEmpty) ...[
        gap,
        Pages(
          items: p.claims,
          size: kBookings,
          builder: (claims) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [for (final c in claims) _ClaimNotice(c)],
          ),
        ),
      ],
      const SizedBox(height: 10),
      if (p.amount == 0)
        const F1Notice(title: 'Nothing left to pay here.', icon: F1Icons.check)
      else if (bank == null)
        const F1Notice(
          title: 'Payment is not set up yet',
          body:
              'FLEET1 has not added its bank account. Please contact FLEET1 '
              'before you pay.',
          kind: F1NoticeKind.warn,
        )
      else ...[
        const F1ListHead('1. Copy these details'),
        if (AppConfig.useSampleData) ...[
          const F1Notice(
            title: 'Sample details',
            body: 'Do not send money to this account.',
            kind: F1NoticeKind.warn,
          ),
          gap,
        ],
        F1Panel(
          padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
          zones: [
            _CopyRow('Account name', bank.accountName),
            _CopyRow('Account number', bank.accountNumber),
            _CopyRow('IFSC', bank.ifsc),
            _CopyRow('Amount', formatRupees(p.amount), copy: '${p.amount}'),
            _CopyRow('Payment reference', p.reference),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Bank: ${bank.bankName}. Account type: current.',
          style: F1Text.sub,
        ),
        gap,
        const F1Notice(
          title: 'Put the payment reference in the remarks of the transfer',
          body: 'That is how we know which bill you paid.',
        ),
        const SizedBox(height: 10),
        const F1ListHead('2. Pay in your net banking'),
        Text(
          'Add ${bank.accountName} as a payee and send the money by NEFT, RTGS or IMPS. '
          'Your bank does not get these details from the app, so paste them '
          'there. You may also pay a part now and the rest later. FLEET1 never '
          'asks for your bank password or OTP.',
          style: F1Text.body,
        ),
        gap,
        F1Button(
          'Open my bank',
          kind: F1ButtonKind.ghost,
          onPressed: _chooseBank,
        ),
        const SizedBox(height: 10),
        const F1ListHead('3. Tell us the bank reference (UTR)'),
        Text(
          p.canReport
              ? 'Your bank shows it after you pay. It helps us find your '
                    'payment. The bill is marked paid when the money arrives.'
              : 'After paying, an owner of your company can enter the bank '
                    'reference here. The bill is marked paid when the money '
                    'arrives.',
          style: F1Text.body,
        ),
        if (p.canReport) ...[
          gap,
          F1Button('I have paid: enter UTR', onPressed: () => _enterUtr(p)),
        ],
      ],
      const SizedBox(height: 28),
      const _Owner(),
    ];
  }

  Future<void> _chooseBank() async {
    var words = '';
    final address = await showF1Sheet<String>(
      context,
      title: 'Open your bank',
      builder: (sheet) => StatefulBuilder(
        builder: (_, redraw) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            const F1Notice(
              title: 'Opens the website of the bank in your browser',
              body:
                  'Bank not here, or a separate login for companies? Open it as '
                  'you always do.',
            ),
            F1Search(
              placeholder: 'Name of the bank',
              onChanged: (text) => redraw(() => words = text.trim()),
            ),
            Pages(
              items: [
                for (final bank in kNetBanking)
                  if (matchesSearch(words, [bank.$1])) bank,
              ],
              of: words,
              builder: (banks) => F1Panel(
                padding: EdgeInsets.zero,
                zones: [
                  for (final (name, address) in banks)
                    F1Row(
                      title: name,
                      sub: Uri.parse(address).host,
                      onTap: () => Navigator.pop(sheet, address),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (address == null) return;
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse(address),
        mode: LaunchMode.externalApplication,
      );
    } catch (e, s) {
      noteError(e, stack: s, what: 'open_payment_qr');
      // Falls through to the message below.
    }
    if (!opened && mounted) {
      showF1Toast(context, 'Could not open a browser on this phone.');
    }
  }
}

/// Why the account is not in the name of FLEET1.
class _Owner extends StatelessWidget {
  const _Owner();

  @override
  Widget build(BuildContext context) => F1Panel(
    zones: [
      Column(
        spacing: 8,
        children: [
          Text('Fleet1 is owned by', style: F1Text.sub),
          Image.asset(
            'assets/images/shagoon_softech.png',
            width: 220,
            semanticLabel: 'Shagoon Softech',
          ),
          Text(
            'Shagoon Softech Private Limited',
            textAlign: TextAlign.center,
            style: F1Text.label,
          ),
        ],
      ),
    ],
  );
}

class _CopyRow extends StatelessWidget {
  final String label, value;

  /// What the bank's form accepts, when it differs from what is shown.
  final String? copy;
  const _CopyRow(this.label, this.value, {this.copy});

  @override
  Widget build(BuildContext context) => Row(
    spacing: 12,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: F1Text.sub),
            Text(value, style: F1Text.name),
          ],
        ),
      ),
      Tooltip(
        message: 'Copy ${label.toLowerCase()}',
        excludeFromSemantics: true,
        child: Semantics(
          label: 'Copy ${label.toLowerCase()}',
          button: true,
          excludeSemantics: true,
          onTap: () => _copy(context),
          child: F1Link('Copy', onTap: () => _copy(context)),
        ),
      ),
    ],
  );

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: copy ?? value));
    if (context.mounted) showF1Toast(context, '$label copied.');
  }
}

class _ClaimNotice extends StatelessWidget {
  final PaymentClaim claim;
  const _ClaimNotice(this.claim);

  @override
  Widget build(BuildContext context) {
    final c = claim;
    final what =
        '${c.statusLabel}: ${formatRupees(c.amount)}, UTR ${c.utr}, '
        'entered ${formatDate(c.createdAt)}.';
    final next = switch (c.status) {
      ClaimStatus.checking =>
        'The bill is marked paid when the money reaches FLEET1.',
      ClaimStatus.notReceived =>
        '${c.note ?? 'The money has not reached FLEET1.'} Check the UTR, then '
            'ask your bank with this number. If the transfer failed, your bank '
            'returns the money to you. FLEET1 cannot pull it back.',
      ClaimStatus.returned => '${c.note ?? ''} Please pay again.'.trim(),
      _ => '',
    };
    return F1Notice(
      title: what,
      body: next.isEmpty ? null : next,
      icon: switch (c.status) {
        ClaimStatus.checking => F1Icons.time,
        ClaimStatus.received || ClaimStatus.closed => F1Icons.check,
        _ => F1Icons.alert,
      },
      kind: switch (c.status) {
        ClaimStatus.notReceived || ClaimStatus.returned => F1NoticeKind.error,
        _ => F1NoticeKind.news,
      },
    );
  }
}

class _UtrSheet extends StatefulWidget {
  final List<String> invoiceIds;
  final PaymentDetails pay;
  const _UtrSheet({required this.invoiceIds, required this.pay});
  @override
  State<_UtrSheet> createState() => _UtrSheetState();
}

class _UtrSheetState extends State<_UtrSheet> {
  final _utr = TextEditingController();
  late final _amount = TextEditingController(text: '${widget.pay.amount}');
  String _key = newRequestKey();
  String? _sentAs, _error;
  bool _sending = false;

  @override
  void dispose() {
    _utr.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final utr = _utr.text.replaceAll(RegExp('[^A-Za-z0-9]'), '').toUpperCase();
    final amount = int.tryParse(_amount.text.replaceAll(RegExp('[,₹ ]'), ''));
    if (utr.length < 10 || utr.length > 22) {
      return setState(
        () => _error = 'The UTR has 12 to 22 letters and numbers.',
      );
    }
    if (amount == null || amount < 1) {
      return setState(() => _error = 'Enter the amount in whole rupees.');
    }
    // The same key for the same words, so a retry is never counted twice.
    if (_sentAs != null && _sentAs != '$utr $amount') _key = newRequestKey();
    _sentAs = '$utr $amount';
    setState(() {
      _error = null;
      _sending = true;
    });
    try {
      await industryRepository.reportPayment(
        widget.invoiceIds,
        utr: utr,
        amount: amount,
        key: _key,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = errorMessage(e);
          _sending = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 16,
    children: [
      F1Field(
        label: 'Bank reference (UTR)',
        hint: 'From your bank, not the payment reference',
        controller: _utr,
        textCapitalization: TextCapitalization.characters,
        autocorrect: false,
      ),
      F1Field(
        label: 'Amount you sent, in rupees',
        controller: _amount,
        keyboardType: TextInputType.number,
      ),
      if (_error != null) F1Notice(title: _error!, kind: F1NoticeKind.error),
      F1Button('Send for checking', loading: _sending, onPressed: _send),
    ],
  );
}
