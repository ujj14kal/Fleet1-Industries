import 'package:flutter/material.dart';

import '../../core/repositories/industry_repository.dart';
import '../../core/services/auth_service.dart';
import '../../shared/widgets/support_email.dart';
import 'terms_page.dart';

/// The same points as in the web app, in the words of terms.html.
class IndustryTerms extends StatelessWidget {
  const IndustryTerms({super.key});

  @override
  Widget build(BuildContext context) => TermsPage(
    points: const [
      (
        'The transporter is responsible for your goods',
        'It answers for all loss, theft or shortage, and for goods **damaged '
            'during the trip**, from loading until delivery.',
      ),
      (
        'Goods already damaged when loaded are your loss',
        'Your business bears that loss, not the transporter. Check your goods '
            'and take photos before loading.',
      ),
      (
        'FLEET1 is not responsible for any loss',
        'FLEET1 does not pay compensation for goods that are lost, damaged or '
            'late.',
      ),
      (
        'Insure your goods',
        'Insurance is not included. We recommend cover for the full value '
            'before pickup, because the law can limit what a transporter pays.',
      ),
      (
        'Check the goods at delivery',
        'Count and check them before the receiver gives the delivery code. '
            'Note any damage and take photos.',
      ),
    ],
    company: AuthService.profile.value?.companyName ?? '',
    onTerms: () => openTerms(context),
    onPrivacy: () => openPrivacyPolicy(context),
    onAgree: () async {
      try {
        await AuthService.agreeToTerms();
        return null;
      } catch (e) {
        return errorMessage(e);
      }
    },
    onSupport: () =>
        writeEmail(context, kSupportEmail, subject: 'Question about the terms'),
  );
}
