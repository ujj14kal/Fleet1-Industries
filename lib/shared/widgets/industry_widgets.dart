import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../core/constants/app_colors.dart';
import '../constants/cities.dart';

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
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));

class AppCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  const AppCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: AppColors.border),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(padding: padding, child: child),
    ),
  );
}

class SectionLabel extends StatelessWidget {
  final String text;

  /// Space below. None when a button stands beside the label.
  final double gap;
  const SectionLabel(this.text, {super.key, this.gap = 12});

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: gap),
    child: Text(
      text.toUpperCase(),
      style: GoogleFonts.inter(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: AppColors.textSecondary,
        letterSpacing: 0.8,
      ),
    ),
  );
}

/// Label on the left, value on the right.
class InfoRow extends StatelessWidget {
  final String label, value;
  final bool strong;
  const InfoRow(this.label, this.value, {super.key, this.strong = false});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: LayoutBuilder(
      builder: (_, box) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The label takes what it needs, at most half; the value gets the rest.
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: box.maxWidth / 2),
            child: Text(
              label,
              style: GoogleFonts.inter(
                fontSize: strong ? 15 : 13,
                fontWeight: strong ? FontWeight.w700 : FontWeight.w400,
                color: strong ? AppColors.textPrimary : AppColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: GoogleFonts.inter(
                fontSize: strong ? 17 : 13,
                fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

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

/// Tappable row with an icon, used for menus and document lists.
class ActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  const ActionTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Icon(
            icon,
            size: 22,
            color: enabled ? AppColors.primaryNavy : AppColors.textMuted,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: enabled
                        ? AppColors.textPrimary
                        : AppColors.textSecondary,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          if (enabled)
            const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
        ],
      ),
    );
  }
}

class AppDropdown extends StatelessWidget {
  final String label;
  final String? value;
  final List<String> options;
  final IconData icon;
  final ValueChanged<String?> onChanged;
  const AppDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.icon,
    required this.onChanged,
  });

  AppDropdown.city({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.icon = Icons.location_city_outlined,
  }) : options = kCities.keys.toList();

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: c, width: w),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          initialValue: value,
          isExpanded: true,
          onChanged: onChanged,
          decoration: InputDecoration(
            filled: true,
            fillColor: AppColors.white,
            border: border(AppColors.border),
            enabledBorder: border(AppColors.border),
            focusedBorder: border(AppColors.primaryNavy, 2),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 14,
            ),
            prefixIcon: Icon(icon, color: AppColors.textMuted, size: 18),
          ),
          hint: Text(
            'Select',
            style: GoogleFonts.inter(color: AppColors.textMuted, fontSize: 13),
          ),
          items: [
            for (final o in options)
              DropdownMenuItem(
                value: o,
                child: Text(o, style: GoogleFonts.inter(fontSize: 13)),
              ),
          ],
        ),
      ],
    );
  }
}
