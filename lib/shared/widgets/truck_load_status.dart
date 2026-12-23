import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../core/constants/app_colors.dart';

/// Works out how a load compares with a truck's capacity.
class TruckLoadStatus {
  final int capacityKg;
  final int loadKg;

  TruckLoadStatus({required this.capacityKg, required double weightKg})
    // Rounded up: 750.5 kg does not fit a 750 kg truck, and pricing refuses it.
    : loadKg = weightKg.ceil();

  /// False when the capacity is missing or zero, so there is nothing to compare.
  bool get hasCapacity => capacityKg > 0;

  bool get isOver => hasCapacity && loadKg > capacityKg;

  String get label {
    if (!hasCapacity) return 'Capacity not listed';
    final kg = NumberFormat.decimalPattern().format(
      (capacityKg - loadKg).abs(),
    );
    // Same words as the TruckCard in the design system.
    if (isOver) return 'Over limit · $kg kg over';
    return 'Under limit · $kg kg spare';
  }
}

/// Small pill on a truck card: an icon and words, so colour is not the only cue.
class TruckLoadBadge extends StatelessWidget {
  final TruckLoadStatus status;
  const TruckLoadBadge({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color accent, Color textColor) = !status.hasCapacity
        ? (
            Icons.help_outline_rounded,
            AppColors.textSecondary,
            AppColors.textSecondary,
          )
        : status.isOver
        ? (Icons.error_rounded, AppColors.secondaryRed, AppColors.secondaryRed)
        // Dark text, because green text on light green is hard to read.
        : (
            Icons.check_circle_rounded,
            AppColors.supportGreen,
            AppColors.textPrimary,
          );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: accent.withValues(alpha: 0.4)),
      ),
      // Shrinks the pill on narrow phones instead of cutting the text off.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 11, color: accent),
            const SizedBox(width: 3),
            Text(
              status.label,
              style: GoogleFonts.inter(
                fontSize: 9,
                fontWeight: FontWeight.w700,
                color: textColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
