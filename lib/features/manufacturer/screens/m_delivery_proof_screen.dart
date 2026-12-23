import 'dart:typed_data';

import 'package:flutter/material.dart';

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

  Widget _photoText(String text) => SizedBox(
    height: 120,
    child: Center(
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(color: AppColors.textSecondary),
      ),
    ),
  );

  Future<void> _share() async {
    try {
      final profile = await AuthService.getCurrentProfile();
      await PdfService.share(
        'Delivery-proof-${_shipment!.displayCode}',
        await PdfService.deliveryProof(_shipment!, _proof!, profile),
      );
    } catch (_) {
      if (mounted) showMessage(context, 'Could not create the PDF.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _proof, s = _shipment;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: Fleet1AppBar(
        title: 'Delivery Proof',
        onBack: () => goBack(context),
      ),
      body: whenLoaded(
        () => p == null || s == null
            ? const Center(child: Text('Delivery proof is not available yet.'))
            : ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  if (p.otpVerified)
                    const Notice(
                      'The receiver confirmed this delivery with an OTP.',
                      kind: NoticeKind.success,
                    ),
                  const SizedBox(height: 16),
                  AppCard(
                    child: Column(
                      children: [
                        InfoRow('Booking ID', s.displayCode),
                        InfoRow('Delivered', formatDateTime(p.deliveredAt)),
                        InfoRow('Received by', p.receivedBy),
                        InfoRow(
                          'Packages',
                          '${p.packagesDelivered} of ${s.quantity ?? '—'}',
                        ),
                        if (p.remarks != null) InfoRow('Remarks', p.remarks!),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  const SectionLabel('Delivery photo'),
                  AppCard(
                    child: _photo == null
                        ? _photoText(
                            AppConfig.useSampleData
                                ? 'The driver\'s photo will appear here.'
                                : 'No photo was uploaded.',
                          )
                        : FutureBuilder(
                            future: _photo,
                            builder: (_, photo) => photo.hasData
                                ? Image.memory(
                                    photo.data!,
                                    errorBuilder: (_, _, _) => _photoText(
                                      'The photo could not be shown.',
                                    ),
                                  )
                                : photo.hasError
                                ? _photoText(
                                    'The photo could not be loaded. Open this '
                                    'page again to retry.',
                                  )
                                : const SizedBox(
                                    height: 120,
                                    child: Center(
                                      child: CircularProgressIndicator(),
                                    ),
                                  ),
                          ),
                  ),
                  const SizedBox(height: 24),
                  PrimaryButton(
                    label: 'Download PDF',
                    icon: Icons.download_rounded,
                    onTap: _share,
                  ),
                ],
              ),
      ),
    );
  }
}
