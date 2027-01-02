import 'package:flutter/material.dart';

import '../../../shared/widgets/industry_widgets.dart' show formatRupees;
import '../../../design/design.dart';
import '../../../shared/widgets/support_email.dart';

/// Before a booking is made: who answers for the goods, and what can be lost
/// without insurance.
class InsureNotice extends StatelessWidget {
  const InsureNotice(this.value, {super.key});
  final int? value;

  @override
  Widget build(BuildContext context) => F1Notice(
    title: 'Insure your goods before pickup',
    kind: F1NoticeKind.warn,
    body:
        'If your goods${value == null ? '' : ' worth ${formatRupees(value!)}'} '
        'are lost or damaged during the trip, the transporter is responsible, '
        'not FLEET1. If they were already damaged when loaded, your business '
        'bears the loss, so check them and take photos first. The '
        'law can limit what the transporter pays, and insurance is not '
        'included.',
    action: 'See cover',
    onAction: () => openWebsite(context, '/transit-insurance.html'),
  );
}

/// Goods of this value usually may not travel without one.
bool needsEway(int? value, String? eway) =>
    (value ?? 0) > 50000 && (eway ?? '').isEmpty;

class EwayNotice extends StatelessWidget {
  const EwayNotice({super.key});

  @override
  Widget build(BuildContext context) => const F1Notice(
    title: 'You may need an e-way bill',
    body:
        'Goods worth more than ₹50,000 usually need one. Without it the truck '
        'can be stopped. Make it on the government e-way bill website and give '
        'it to the driver at pickup.',
    kind: F1NoticeKind.warn,
  );
}
