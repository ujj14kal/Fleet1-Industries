import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_colors.dart';
import '../constants/weight_limits.dart';
import 'industry_widgets.dart';

/// Opens the government document the weight limits come from.
class WeightRuleLink extends StatelessWidget {
  const WeightRuleLink({super.key});

  Future<void> _open(BuildContext context) async {
    var opened = false;
    try {
      opened = await launchUrl(
        kWeightRuleSource,
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      // Falls through to the message below.
    }
    if (!opened && context.mounted) {
      showMessage(context, 'Could not open a browser on this phone.');
    }
  }

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: () => _open(context),
    style: TextButton.styleFrom(
      foregroundColor: AppColors.primaryNavy,
      padding: EdgeInsets.zero,
      alignment: Alignment.centerLeft,
    ),
    icon: const Icon(Icons.open_in_new_rounded, size: 16),
    label: const Text('See the official government rule'),
  );
}

/// Tells the user why a truck cannot be chosen, with the link to the rule.
Future<void> showOverweight(BuildContext context, String reason) =>
    showDialog<void>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Too heavy for this truck'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(reason),
              const SizedBox(height: 8),
              const WeightRuleLink(),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Choose another truck'),
          ),
        ],
      ),
    );
