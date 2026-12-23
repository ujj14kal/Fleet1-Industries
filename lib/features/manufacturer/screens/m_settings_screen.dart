import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../design/design.dart';
import '../../../shared/widgets/industry_widgets.dart' show goBack;
import '../../../shared/widgets/support_email.dart';
import '../account/account_parts.dart';

/// Only settings that do something today. The design has more switches; each
/// one is added here together with the thing it switches.
class MSettingsScreen extends StatefulWidget {
  const MSettingsScreen({super.key});
  @override
  State<MSettingsScreen> createState() => _MSettingsScreenState();
}

class _MSettingsScreenState extends State<MSettingsScreen> {
  String? _version;

  @override
  void initState() {
    super.initState();
    _readVersion();
  }

  Future<void> _readVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) setState(() => _version = info.version);
    } catch (_) {
      // Without a version the line is left out.
    }
  }

  /// Signs out first: the server then insists on the emailed code, so nobody
  /// can change the password just by holding this phone.
  Future<void> _changePassword() async {
    final yes = await confirmSheet(
      context,
      title: 'Change password?',
      body:
          'You will be signed out. Then enter your email, and we send you a '
          'code for the new password.',
      stay: 'Not now',
      go: 'Continue',
      undoable: true,
    );
    if (yes && mounted) await signOutTo(context, '/forgot-password');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: F1Colors.background,
    body: Column(
      children: [
        F1Header.bar(
          title: 'Settings',
          onBack: () => goBack(context, '/m/profile'),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 32),
            children: [
              const F1ListHead('Privacy and security'),
              F1Panel(
                padding: EdgeInsets.zero,
                zones: [
                  F1Row(
                    title: 'Change password',
                    sub: 'We email you a code',
                    onTap: _changePassword,
                  ),
                ],
              ),
              const SizedBox(height: 22),
              const F1ListHead('Help'),
              F1Panel(
                padding: EdgeInsets.zero,
                zones: [
                  F1Row(
                    title: 'Contact support',
                    sub: 'Email $kSupportEmail',
                    onTap: () => writeEmail(context, kSupportEmail),
                  ),
                ],
              ),
              if (_version != null) ...[
                const SizedBox(height: 32),
                Text(
                  'Fleet1 · version $_version',
                  textAlign: TextAlign.center,
                  style: F1Text.sub,
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}
