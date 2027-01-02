import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/shipment_model.dart';
import '../../../design/design.dart';
import '../../../shared/widgets/support_email.dart';

/// Customers never cancel in the app. They write to support, and FLEET1
/// decides.
class NoCancelling extends StatelessWidget {
  const NoCancelling({super.key, this.code});

  /// Of the booking, for the subject of the email.
  final String? code;

  @override
  Widget build(BuildContext context) => F1Notice(
    title: 'Bookings cannot be cancelled in the app',
    body:
        'To request a cancellation, write to $kSupportEmail with your shipment '
        'code. The booking stays active until FLEET1 agrees.',
    action: code == null ? null : 'Email',
    onAction: code == null
        ? null
        : () => writeEmail(
            context,
            kSupportEmail,
            subject: 'Cancellation request for $code',
          ),
  );
}

/// Until the pickup: how to ask for a cancellation, or that FLEET1 was asked and
/// has not answered. After it, it is a question for support like any other.
class ShipmentCancelling extends StatelessWidget {
  const ShipmentCancelling({super.key, required this.shipment});
  final ShipmentModel shipment;

  @override
  Widget build(BuildContext context) {
    final s = shipment;
    if (!s.isBeforePickup) return const SizedBox.shrink();
    if (!s.isAskedToCancel) return NoCancelling(code: s.displayCode);
    final request = s.cancelRequestId;
    return F1Notice(
      title: 'You asked to cancel this booking',
      body: 'It stays booked until FLEET1 answers.',
      icon: F1Icons.time,
      kind: F1NoticeKind.warn,
      action: request == null ? null : 'See your request',
      onAction: request == null
          ? null
          : () => context.push('/m/support/$request'),
    );
  }
}
