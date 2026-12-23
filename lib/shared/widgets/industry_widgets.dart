import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../core/constants/app_colors.dart';
import '../../design/design.dart';

final _rupees = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 0,
);
String formatRupees(num amount) => _rupees.format(amount);
String formatKg(num? kg) =>
    kg == null ? '—' : '${NumberFormat('#,##,##0.##', 'en_IN').format(kg)} kg';
String formatDate(DateTime d) => DateFormat('d MMM yyyy').format(d.toLocal());
String formatDateTime(DateTime d) =>
    DateFormat('d MMM yyyy, hh:mm a').format(d.toLocal());

/// Back, or [fallback] when the screen was opened directly.
void goBack(BuildContext context, [String fallback = '/m/home']) =>
    context.canPop() ? context.pop() : context.go(fallback);

void showMessage(BuildContext context, String text) =>
    showF1Toast(context, text);

enum NoticeKind { info, warning, error, success }

class Notice extends StatelessWidget {
  final String text;
  final NoticeKind kind;

  /// Shown under the text, such as a link.
  final Widget? action;
  const Notice(
    this.text, {
    super.key,
    this.kind = NoticeKind.info,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final (bg, border, color, icon) = switch (kind) {
      NoticeKind.info => (
        AppColors.navyLight,
        AppColors.borderMedium,
        AppColors.primaryNavy,
        Icons.info_outline_rounded,
      ),
      NoticeKind.warning => (
        AppColors.amberLight,
        AppColors.amberBorder,
        AppColors.textPrimary,
        Icons.warning_amber_rounded,
      ),
      NoticeKind.error => (
        AppColors.redLight,
        AppColors.redBorder,
        AppColors.secondaryRed,
        Icons.error_outline_rounded,
      ),
      NoticeKind.success => (
        AppColors.greenLight,
        AppColors.greenBorder,
        AppColors.textPrimary,
        Icons.check_circle_outline_rounded,
      ),
    };
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  text,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    height: 1.4,
                    color: color,
                  ),
                ),
                ?action,
              ],
            ),
          ),
        ],
      ),
    );
  }
}
