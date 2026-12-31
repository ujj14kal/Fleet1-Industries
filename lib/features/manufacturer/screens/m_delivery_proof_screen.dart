import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../core/config/app_config.dart';
import '../../../core/models/industry_models.dart';
import '../../../core/models/shipment_model.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/pdf_service.dart';
import '../../../design/design.dart';
import '../../../shared/widgets/async_load.dart';
import '../../../shared/widgets/industry_widgets.dart'
    show formatDateTime, goBack;
import 'm_shipment_parts.dart';
import '../../../core/errors/error_report.dart';

class MDeliveryProofScreen extends StatefulWidget {
  final String shipmentId;
  const MDeliveryProofScreen({super.key, required this.shipmentId});
  @override
  State<MDeliveryProofScreen> createState() => _MDeliveryProofScreenState();
}

class _MDeliveryProofScreenState extends State<MDeliveryProofScreen>
    with AsyncLoad<MDeliveryProofScreen> {
  ShipmentModel? _shipment;
  DeliveryProof? _proof;
  Future<Uint8List>? _photo;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  Future<VoidCallback> fetch() async {
    final (shipment, proof) = await together(
      industryRepository.getShipment(widget.shipmentId),
      industryRepository.getProof(widget.shipmentId),
    );
    final path = proof?.photoPath;
    if (path != null) _photo ??= industryRepository.proofPhoto(path);
    return () {
      _shipment = shipment;
      _proof = proof;
    };
  }

  Future<void> _share() async {
    try {
      final profile = await AuthService.getCurrentProfile();
      await PdfService.share(
        'Delivery-proof-${_shipment!.displayCode}',
        await PdfService.deliveryProof(_shipment!, _proof!, profile),
      );
    } catch (e, s) {
      noteError(e, stack: s, what: 'proof_pdf');
      if (mounted) showF1Toast(context, 'Could not create the PDF.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _proof, s = _shipment;
    return Scaffold(
      backgroundColor: F1Colors.background,
      body: Column(
        children: [
          F1Header.bar(title: 'Delivery Proof', onBack: () => goBack(context)),
          Expanded(
            child: loading
                ? const _Skeleton()
                : error != null
                ? ShipmentLoadFailed(error: error!, onRetry: load)
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(F1Space.gutter),
                    child: p == null || s == null
                        ? const F1Empty(
                            icon: F1Icons.delivery,
                            title: 'No delivery proof yet',
                            body: 'It shows here once the goods are delivered',
                          )
                        : _body(s, p),
                  ),
          ),
          if (!loading && error == null && p != null && s != null)
            F1ActionBar(action: F1Button('Download PDF', onPressed: _share)),
        ],
      ),
    );
  }

  Widget _body(ShipmentModel s, DeliveryProof p) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (p.otpVerified) ...[
        const F1Notice(
          icon: F1Icons.check,
          title: 'Confirmed by the receiver',
          body: 'They gave the driver the OTP for this delivery.',
        ),
        const SizedBox(height: 12),
      ],
      F1Panel(
        padding: EdgeInsets.zero,
        zones: [
          F1Fact('Booking ID', s.displayCode),
          F1Fact('Delivered', formatDateTime(p.deliveredAt)),
          F1Fact('Received by', p.receivedBy),
          F1Fact('Packages', '${p.packagesDelivered} of ${s.quantity ?? '—'}'),
          if (p.remarks != null) F1Fact('Remarks', p.remarks!),
        ],
      ),
      const SizedBox(height: 20),
      const F1ListHead('Delivery photo'),
      F1Panel(zones: [_photoView()]),
    ],
  );

  Widget _photoView() {
    if (_photo == null) {
      return _photoText(
        AppConfig.useSampleData
            ? 'The driver\'s photo will appear here.'
            : 'No photo was uploaded.',
      );
    }
    return FutureBuilder(
      future: _photo,
      builder: (_, photo) => photo.hasData
          ? ClipRRect(
              borderRadius: F1Radius.md,
              child: Image.memory(
                photo.data!,
                semanticLabel: 'Photo of the delivery',
                errorBuilder: (_, _, _) =>
                    _photoText('The photo could not be shown.'),
              ),
            )
          : photo.hasError
          ? _photoText(
              'The photo could not be loaded. Open this page again to retry.',
            )
          : const F1Skeleton(height: 180, radius: F1Radius.md),
    );
  }

  Widget _photoText(String text) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 120),
    child: Center(
      child: Text(text, textAlign: TextAlign.center, style: F1Text.sub),
    ),
  );
}

/// The shape of the page while it loads.
class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) => const SingleChildScrollView(
    physics: NeverScrollableScrollPhysics(),
    padding: EdgeInsets.all(F1Space.gutter),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        F1Skeleton(height: 66, radius: F1Radius.md),
        F1Skeleton(height: 230, radius: F1Radius.card),
        SizedBox(height: 8),
        F1Skeleton(width: 150, height: 25),
        F1Skeleton(height: 152, radius: F1Radius.card),
      ],
    ),
  );
}
