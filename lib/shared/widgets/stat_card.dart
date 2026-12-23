import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/constants/app_colors.dart';
import '../../core/models/shipment_model.dart';
import 'industry_widgets.dart';

// ── Status Badge ─────────────────────────────────────────
class StatusBadge extends StatelessWidget {
  final String status;
  const StatusBadge({super.key, required this.status});

  static const _statusMap = {
    'pending': {'label': 'Pending', 'color': 0xFFFFa800},
    'assigned': {'label': 'Assigned', 'color': 0xFF3B82F6},
    'picked_up': {'label': 'Picked Up', 'color': 0xFFFFa800},
    'picked_up_by_ops': {'label': 'Picked Up by Ops', 'color': 0xFFFFa800},
    'in_transit': {'label': 'In Transit', 'color': 0xFF8B5CF6},
    'in_transit_to_transporter': {
      'label': 'On the way to hub',
      'color': 0xFF8B5CF6,
    },
    'in_transit_to_receiver': {'label': 'On the way', 'color': 0xFF8B5CF6},
    'at_hub': {'label': 'At Hub', 'color': 0xFF3B82F6},
    'arrived_at_hub': {'label': 'Arrived at Hub', 'color': 0xFF3B82F6},
    'handover': {'label': 'Handover', 'color': 0xFFFFa800},
    'handed_to_transporter': {
      'label': 'Handed to Transporter',
      'color': 0xFF00BF63,
    },
    'delivered': {'label': 'Delivered', 'color': 0xFF00BF63},
    'cancelled': {'label': 'Cancelled', 'color': 0xFFAF0000},
  };

  @override
  Widget build(BuildContext context) {
    final meta = _statusMap[status];
    final label = meta != null
        ? meta['label'] as String
        : status.replaceAll('_', ' ').toUpperCase();
    final colorVal = meta != null ? meta['color'] as int : 0xFF94A3B8;
    final color = Color(colorVal);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        label,
        style: GoogleFonts.inter(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: color,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

class LoadTypeBadge extends StatelessWidget {
  final String loadType;
  const LoadTypeBadge({super.key, required this.loadType});

  @override
  Widget build(BuildContext context) {
    final isPtl = loadType == 'part_load';
    final color = isPtl ? const Color(0xFF3B82F6) : AppColors.supportGreen;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        isPtl ? 'PTL' : 'FTL',
        style: GoogleFonts.inter(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: color,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

// ── Stat Card ────────────────────────────────────────────
class StatCard extends StatelessWidget {
  final String value;
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  const StatCard({
    super.key,
    required this.value,
    required this.label,
    required this.icon,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
          boxShadow: [
            BoxShadow(
              color: AppColors.shadow,
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon, color: color, size: 16),
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: GoogleFonts.inter(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 11,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Shipment Card ─────────────────────────────────────────
/// One shipment in a list. Long names go on to the next line.
class ShipmentCard extends StatelessWidget {
  final ShipmentModel shipment;
  const ShipmentCard({super.key, required this.shipment});

  @override
  Widget build(BuildContext context) {
    final s = shipment;
    return AppCard(
      padding: const EdgeInsets.all(14),
      onTap: () => context.push('/m/shipment/${s.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(
                s.displayCode,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primaryAmber,
                  letterSpacing: 0.5,
                ),
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (s.loadTypeRequired != null)
                    LoadTypeBadge(loadType: s.loadTypeRequired!),
                  StatusBadge(status: s.status),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(
                Icons.radio_button_checked,
                size: 12,
                color: AppColors.primaryNavy,
              ),
              const SizedBox(width: 6),
              Flexible(child: _city(s.pickupCity)),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Icon(
                  Icons.arrow_forward_rounded,
                  size: 14,
                  color: AppColors.textMuted,
                ),
              ),
              const Icon(
                Icons.location_on,
                size: 12,
                color: AppColors.secondaryRed,
              ),
              const SizedBox(width: 6),
              Flexible(child: _city(s.receiverCity)),
            ],
          ),
          const SizedBox(height: 6),
          _line(
            Icons.inventory_2_outlined,
            [
              s.goodsDescription,
              if (s.quantity != null) '${s.quantity} packages',
              if (s.weight != null) formatKg(s.weight),
            ].join(' · '),
          ),
          if (s.truckTypeRequired != null)
            _line(Icons.local_shipping_outlined, s.truckTypeLabel),
          _line(Icons.calendar_today_outlined, formatDate(s.createdAt)),
        ],
      ),
    );
  }

  Widget _city(String name) => Text(
    name,
    style: GoogleFonts.inter(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: AppColors.textPrimary,
    ),
  );

  Widget _line(IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(top: 3),
    child: Row(
      children: [
        Icon(icon, size: 12, color: AppColors.textMuted),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(
              fontSize: 11,
              color: AppColors.textSecondary,
            ),
          ),
        ),
      ],
    ),
  );
}
