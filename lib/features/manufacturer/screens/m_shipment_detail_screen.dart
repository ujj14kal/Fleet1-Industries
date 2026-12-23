import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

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
import '../../../shared/widgets/shipment_timeline.dart';
import '../../../shared/widgets/stat_card.dart';
import '../../../shared/widgets/fresh_when_seen.dart';

class MShipmentDetailScreen extends StatefulWidget {
  final String shipmentId;
  const MShipmentDetailScreen({super.key, required this.shipmentId});
  @override
  State<MShipmentDetailScreen> createState() => _MShipmentDetailScreenState();
}

class _MShipmentDetailScreenState extends State<MShipmentDetailScreen>
    with AsyncLoad<MShipmentDetailScreen>, FreshWhenSeen {
  @override
  void refresh() => load();

  ShipmentModel? _shipment;
  List<StatusUpdate> _updates = [];
  DeliveryProof? _proof;
  Invoice? _invoice;
  StreamSubscription<void>? _changes;

  @override
  void initState() {
    super.initState();
    _changes = industryRepository
        .shipmentChanges(widget.shipmentId)
        .listen((_) => industryDataChanged.value++, onError: (_) {});
    load();
  }

  @override
  void dispose() {
    _changes?.cancel();
    super.dispose();
  }

  @override
  Future<VoidCallback> fetch() async {
    final id = widget.shipmentId;
    final ((shipment, updates), proof) = await together(
      together(
        industryRepository.getShipment(id),
        industryRepository.getStatusUpdates(id),
      ),
      industryRepository.getProof(id),
    );
    // The server makes the invoice at delivery, so do not ask earlier.
    final invoice = shipment?.status == 'delivered'
        ? await industryRepository.getInvoiceForShipment(id)
        : null;
    return () {
      _shipment = shipment;
      _updates = updates;
      _proof = proof;
      _invoice = invoice;
    };
  }

  Future<void> _receipt(ShipmentModel s) async {
    try {
      final profile = await AuthService.getCurrentProfile();
      await PdfService.share(
        'Booking-${s.displayCode}',
        await PdfService.bookingReceipt(s, profile),
      );
    } catch (_) {
      if (mounted) showMessage(context, 'Could not create the PDF.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _shipment;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: Fleet1AppBar(
        title: s?.displayCode ?? 'Shipment',
        onBack: () => goBack(context, '/m/shipments'),
      ),
      body: whenLoaded(
        () => s == null
            ? const Center(child: Text('Shipment not found.'))
            : _body(s),
      ),
    );
  }

  Widget _body(ShipmentModel s) {
    const gap = SizedBox(height: 24);
    const small = SizedBox(height: 10);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  StatusBadge(status: s.status),
                  if (s.loadTypeRequired != null)
                    LoadTypeBadge(loadType: s.loadTypeRequired!),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                s.route,
                style: GoogleFonts.inter(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                'Booked ${formatDateTime(s.createdAt)}',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              if (s.isTrackable) ...[
                const SizedBox(height: 16),
                PrimaryButton(
                  label: 'Track Truck',
                  icon: Icons.location_on_rounded,
                  onTap: () => context.go('/m/tracking?id=${s.id}'),
                ),
              ],
            ],
          ),
        ),
        gap,
        const SectionLabel('Tags and documents'),
        ActionTile(
          icon: Icons.qr_code_2_rounded,
          title: 'Package QR tags',
          subtitle: '${s.quantity ?? 1} to print and attach',
          onTap: () => context.push('/m/shipment/${s.id}/tags'),
        ),
        small,
        ActionTile(
          icon: Icons.receipt_long_outlined,
          title: 'Booking receipt',
          subtitle: 'PDF',
          onTap: () => _receipt(s),
        ),
        small,
        ActionTile(
          icon: Icons.verified_outlined,
          title: 'Delivery proof',
          subtitle: _proof == null
              ? 'Available after delivery'
              : 'Received by ${_proof!.receivedBy}',
          onTap: _proof == null
              ? null
              : () => context.push('/m/shipment/${s.id}/proof'),
        ),
        small,
        ActionTile(
          icon: Icons.request_quote_outlined,
          title: 'Invoice',
          subtitle: _invoice == null
              ? 'Available after delivery'
              : '${_invoice!.number} · ${_invoice!.statusLabel}',
          onTap: _invoice == null
              ? null
              : () => context.push('/m/invoice/${_invoice!.id}'),
        ),
        gap,
        const SectionLabel('Vehicle'),
        AppCard(
          child: Column(
            children: [
              if (s.truckTypeRequired != null)
                InfoRow('Type', s.truckTypeLabel),
              InfoRow('Truck number', s.truckNumber ?? 'Not assigned yet'),
              if (s.driverName != null) InfoRow('Driver', s.driverName!),
              if (s.driverPhone != null)
                InfoRow('Driver phone', s.driverPhone!),
            ],
          ),
        ),
        gap,
        const SectionLabel('Pickup and delivery'),
        AppCard(
          child: Column(
            children: [
              InfoRow(
                'Pickup',
                _join([s.pickupAddress, s.pickupCity, s.pickupPincode]),
              ),
              if (s.pickupContactName != null)
                InfoRow(
                  'Pickup contact',
                  _join([s.pickupContactName, s.pickupContactPhone]),
                ),
              if (s.pickupDate != null)
                InfoRow('Pickup date', formatDate(s.pickupDate!)),
              if (s.pickupInstructions != null)
                InfoRow('Instructions', s.pickupInstructions!),
              const Divider(color: AppColors.border),
              InfoRow(
                'Delivery',
                _join([s.receiverAddress, s.receiverCity, s.receiverPincode]),
              ),
              InfoRow('Receiver', _join([s.receiverName, s.receiverPhone])),
            ],
          ),
        ),
        gap,
        const SectionLabel('Goods'),
        AppCard(
          child: Column(
            children: [
              InfoRow('Description', s.goodsDescription),
              InfoRow(
                'Packages',
                '${s.quantity ?? '—'} × ${s.packagingType ?? 'package'}',
              ),
              InfoRow('Weight', formatKg(s.weight)),
            ],
          ),
        ),
        if (s.quote case final q?) ...[
          gap,
          const SectionLabel('Price agreed at booking'),
          AppCard(
            child: Column(
              children: [
                InfoRow('Freight', formatRupees(q.freight)),
                if (q.handling > 0)
                  InfoRow('Package handling', formatRupees(q.handling)),
                InfoRow(q.gstLabel, formatRupees(q.gst)),
                InfoRow('Total', formatRupees(q.total), strong: true),
              ],
            ),
          ),
        ],
        gap,
        const SectionLabel('Status history'),
        AppCard(child: ShipmentTimeline(updates: _updates)),
      ],
    );
  }

  String _join(List<String?> parts) =>
      parts.where((p) => p != null && p.isNotEmpty).join(', ');
}
