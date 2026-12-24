import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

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
