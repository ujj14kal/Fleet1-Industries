import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../design/design.dart';
import '../constants/weight_limits.dart';
import '../../core/errors/error_report.dart';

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
    } catch (e, s) {
      noteError(e, stack: s, what: 'open_browser');
      // Falls through to the message below.
    }
    if (!opened && context.mounted) {
      showF1Toast(context, 'Could not open a browser on this phone.');
    }
  }

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: F1Link(
      'See the official government rule',
      onTap: () => _open(context),
    ),
  );
}

/// Tells the user why a truck cannot be chosen, with the link to the rule.
Future<void> showOverweight(BuildContext context, String reason) =>
    showF1Sheet<void>(
      Navigator.of(context, rootNavigator: true).context,
      title: 'Too heavy for this truck',
      builder: (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(reason, style: F1Text.body.copyWith(color: F1Colors.ink2)),
          const WeightRuleLink(),
          const SizedBox(height: 12),
          F1Button(
            'Choose another truck',
            onPressed: () => Navigator.pop(sheet),
          ),
        ],
      ),
    );
