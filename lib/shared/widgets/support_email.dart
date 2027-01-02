import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'industry_widgets.dart';
import '../../core/errors/error_report.dart';

/// Help with the app.
const kSupportEmail = 'support@fleet1.in';

/// New customers who want to join FLEET1.
const kJoinEmail = 'info@fleet1.in';

/// Google Play wants it inside the app too.
Future<void> openPrivacyPolicy(BuildContext context) =>
    openWebsite(context, '/privacy.html');
Future<void> openTerms(BuildContext context) =>
    openWebsite(context, '/terms.html');

/// A page of www.fleet1.in, in the phone's browser.
Future<void> openWebsite(BuildContext context, String page) async {
  var opened = false;
  try {
    opened = await launchUrl(
      Uri.https('www.fleet1.in', page),
      mode: LaunchMode.externalApplication,
    );
  } catch (e, s) {
    noteError(e, stack: s, what: 'open_browser');
    // Falls through to the message below.
  }
  if (!opened && context.mounted) {
    showMessage(context, 'Could not open a browser on this phone.');
  }
}

/// Opens the phone's email app, or says the address when there is none.
Future<void> writeEmail(
  BuildContext context,
  String address, {
  String? subject,
}) async {
  var opened = false;
  try {
    opened = await launchUrl(
      Uri(
        scheme: 'mailto',
        path: address,
        query: subject == null
            ? null
            : 'subject=${Uri.encodeComponent(subject)}',
      ),
      mode: LaunchMode.externalApplication,
    );
  } catch (e, s) {
    noteError(e, stack: s, what: 'open_email_app');
    // Falls through to the message below.
  }
  if (!opened && context.mounted) {
    showMessage(context, 'No email app was found. Write to $address.');
  }
}
