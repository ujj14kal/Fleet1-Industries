import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/shipment_model.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/repositories/request_key.dart';
import '../../../core/services/auth_service.dart';
import '../../../design/design.dart';

/// A customer never cancels a booking: they ask, and FLEET1 decides. After the
/// pickup it is a question for support, like anything else on the road.
class ShipmentCancelRequest extends StatelessWidget {
  const ShipmentCancelRequest({super.key, required this.shipment});
  final ShipmentModel shipment;

  @override
  Widget build(BuildContext context) {
    final s = shipment;
    if (s.isAskedToCancel) {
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
    final mayBook = AuthService.profile.value?.canBook ?? true;
    if (!s.canAskToCancel || !mayBook) return const SizedBox.shrink();
    return F1Button(
      'Ask to cancel',
      kind: F1ButtonKind.ghost,
      onPressed: () => showF1Sheet<void>(
        Navigator.of(context, rootNavigator: true).context,
        title: 'Ask to cancel ${s.displayCode}',
        builder: (_) => _Ask(s.id),
      ),
    );
  }
}

class _Ask extends StatefulWidget {
  const _Ask(this.shipmentId);
  final String shipmentId;

  @override
  State<_Ask> createState() => _AskState();
}

class _AskState extends State<_Ask> {
  final _reason = TextEditingController();
  String? _wrong, _refusal;
  bool _sending = false;

  /// Kept while the same request is sent again after a lost answer.
  String _key = newRequestKey();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending) return;
    final reason = _reason.text.trim();
    if (reason.isEmpty) return setState(() => _wrong = 'Write the reason.');
    setState(() {
      _wrong = _refusal = null;
      _sending = true;
    });
    try {
      await industryRepository.requestCancellation(
        widget.shipmentId,
        reason,
        _key,
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      // "Too late": what the page behind shows is old.
      if (e is RepositoryException) industryDataChanged.value++;
      if (mounted) {
        setState(() {
          _refusal = errorMessage(e);
          _sending = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      F1Field(
        label: 'Why do you want to cancel?',
        controller: _reason,
        minLines: 3,
        maxLines: 6,
        error: _wrong,
        hint: 'The booking is not cancelled until FLEET1 agrees.',
        textCapitalization: TextCapitalization.sentences,
        inputFormatters: [LengthLimitingTextInputFormatter(500)],
        onChanged: (_) => _key = newRequestKey(),
      ),
      const SizedBox(height: 16),
      if (_refusal case final refusal?) ...[
        F1Notice(title: refusal, kind: F1NoticeKind.error),
        const SizedBox(height: 16),
      ],
      F1Button('Send request', loading: _sending, onPressed: _send),
    ],
  );
}
