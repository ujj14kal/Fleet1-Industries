import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../core/constants/app_colors.dart';
import '../../core/models/shipment_model.dart';

/// Status history, newest first.
class ShipmentTimeline extends StatelessWidget {
  final List<StatusUpdate> updates;
  const ShipmentTimeline({super.key, required this.updates});

  @override
  Widget build(BuildContext context) => updates.isEmpty
      ? const Text('No status updates yet')
      : Column(
          children: [
            for (final u in updates.reversed) _TimelineEntry(update: u),
          ],
        );
}

class _TimelineEntry extends StatelessWidget {
  final StatusUpdate update;
  const _TimelineEntry({required this.update});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 20,
              height: 20,
              decoration: const BoxDecoration(
                color: AppColors.supportGreen,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check, color: Colors.white, size: 12),
            ),
            Container(width: 1.5, height: 30, color: AppColors.border),
          ],
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                update.status.replaceAll('_', ' ').toUpperCase(),
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                  letterSpacing: 0.3,
                ),
              ),
              if (update.city != null)
                Text(
                  update.city!,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              if (update.note != null)
                Text(
                  update.note!,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    color: AppColors.textMuted,
                  ),
                ),
              Text(
                DateFormat(
                  'd MMM yyyy, hh:mm a',
                ).format(update.createdAt.toLocal()),
                style: GoogleFonts.inter(
                  fontSize: 10,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
