import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../design/design.dart';
import '../../../shared/widgets/industry_widgets.dart' show goBack;
import '../../../shared/widgets/support_email.dart';
import '../account/account_parts.dart';

/// The choices that nothing uses yet. They last while the app is open and are
/// not saved anywhere, so every row that shows one says "Coming soon".
abstract final class _NotYet {
  static bool push = true, updates = true, delays = true, sms = false;
  static bool saveReceivers = true, showPhone = true, appLock = false;
  static int bookingType = 0;
  static String language = 'English';
  static final pickupCity = TextEditingController();
}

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

  Future<void> _chooseLanguage() async {
    final chosen = await showF1Sheet<String>(
      Navigator.of(context, rootNavigator: true).context,
      title: 'Language',
      builder: (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          const F1Notice(
            title: 'Coming soon',
            body: 'The app stays in English for now.',
          ),
          F1Panel(
            padding: EdgeInsets.zero,
            zones: [
              for (final name in const ['English', 'हिन्दी', 'ಕನ್ನಡ', 'தமிழ்'])
                Semantics(
                  inMutuallyExclusiveGroup: true,
                  checked: name == _NotYet.language,
                  child: F1Row(
                    title: name,
                    trailing: F1Radio(selected: name == _NotYet.language),
                    onTap: () => Navigator.pop(sheet, name),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
    if (chosen != null && mounted) setState(() => _NotYet.language = chosen);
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
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              const F1Notice(
                title: 'Some settings are not ready',
                body:
                    'Rows marked "Coming soon" change nothing yet and are not '
                    'saved.',
              ),
              const SizedBox(height: 10),
              ..._section('Notifications', _notifications()),
              ..._section('Booking', _booking()),
              ..._section('App', [
                // STATIC: needs translated texts and a language on the profile.
                _SoonRow(
                  title: 'Language',
                  sub: 'Text used in the app',
                  trailing: Text(
                    _NotYet.language,
                    style: F1Text.body.copyWith(
                      color: F1Colors.ink2,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: _chooseLanguage,
                ),
              ]),
              ..._section('Privacy and security', _privacy()),
              ..._section('Help', [
                F1Row(
                  title: 'Contact support',
                  sub: 'Email $kSupportEmail',
                  onTap: () => writeEmail(context, kSupportEmail),
                ),
                // STATIC: needs a published terms and privacy page to open.
                _SoonRow(
                  title: 'Terms and privacy',
                  sub: 'How your data is used',
                  onTap: () => showF1Toast(
                    context,
                    'The terms and privacy page is coming soon',
                  ),
                ),
              ]),
              if (_version != null)
                Text(
                  'Fleet1 · version $_version',
                  textAlign: TextAlign.center,
                  style: F1Text.sub,
                ),
            ],
          ),
        ),
      ],
    ),
  );

  List<Widget> _section(String title, List<Widget> rows) => [
    F1ListHead(title),
    F1Panel(padding: EdgeInsets.zero, zones: rows),
    const SizedBox(height: 22),
  ];

  List<Widget> _notifications() => [
    // STATIC: needs push messages: a phone token saved on the server, and a
    // server that sends to it.
    _SoonSwitch(
      title: 'Push notifications',
      sub: 'Alerts on this phone',
      value: _NotYet.push,
      onChanged: (v) => setState(() => _NotYet.push = v),
    ),
    // STATIC: needs push messages and a saved choice per person.
    _SoonSwitch(
      title: 'Shipment updates',
      sub: 'Picked up, at hub, delivered',
      value: _NotYet.push && _NotYet.updates,
      onChanged: _NotYet.push
          ? (v) => setState(() => _NotYet.updates = v)
          : null,
    ),
    // STATIC: needs push messages and a server check for late shipments.
    _SoonSwitch(
      title: 'Delay alerts',
      sub: 'No truck, or no update for a day',
      value: _NotYet.push && _NotYet.delays,
      onChanged: _NotYet.push
          ? (v) => setState(() => _NotYet.delays = v)
          : null,
    ),
    // STATIC: needs an SMS service on the server.
    _SoonSwitch(
      title: 'SMS alerts',
      sub: 'Texts when you are offline',
      value: _NotYet.sms,
      onChanged: (v) => setState(() => _NotYet.sms = v),
    ),
  ];

  List<Widget> _booking() => [
    // STATIC: needs a saved choice that the Create page starts from.
    Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          F1Field(
            label: 'Usual pickup city',
            placeholder: 'e.g. Bengaluru',
            controller: _NotYet.pickupCity,
            textInputAction: TextInputAction.done,
          ),
          const _Soon(),
        ],
      ),
    ),
    // STATIC: needs a saved choice that the Create page starts from.
    Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Usual booking type', style: F1Text.rowName),
          Text('Selected first on a new shipment', style: F1Text.sub),
          const SizedBox(height: 6),
          const _Soon(),
          const SizedBox(height: 12),
          F1Segments(
            labels: const ['Part load', 'Full truck'],
            index: _NotYet.bookingType,
            onChanged: (i) => setState(() => _NotYet.bookingType = i),
          ),
        ],
      ),
    ),
    // STATIC: needs a saved choice that the Create page reads.
    _SoonSwitch(
      title: 'Save receivers',
      sub: 'Tick "Save this receiver" for you',
      value: _NotYet.saveReceivers,
      onChanged: (v) => setState(() => _NotYet.saveReceivers = v),
    ),
    // STATIC: needs unfinished shipments to be kept as drafts.
    _SoonRow(
      title: 'Delete saved draft',
      sub: 'Clears the unfinished shipment',
      onTap: () =>
          showF1Toast(context, 'Drafts are coming soon. Nothing was deleted'),
    ),
  ];

  List<Widget> _privacy() => [
    // STATIC: needs a choice on the profile that the server obeys when it
    // shows a booking to a transporter.
    _SoonSwitch(
      title: 'Show my phone to transporters',
      sub: 'So they can call about a pickup',
      soon: 'Coming soon. Hides nothing yet',
      value: _NotYet.showPhone,
      onChanged: (v) => setState(() => _NotYet.showPhone = v),
    ),
    // STATIC: needs a fingerprint or PIN check when the app opens. This one
    // is work on the phone, not on the server.
    _SoonSwitch(
      title: 'App lock',
      sub: 'Ask for fingerprint or PIN',
      soon: 'Coming soon. Does not lock yet',
      value: _NotYet.appLock,
      onChanged: (v) => setState(() => _NotYet.appLock = v),
    ),
    F1Row(
      title: 'Change password',
      sub: 'We email you a code',
      onTap: _changePassword,
    ),
  ];
}

/// Says that a row does nothing yet.
class _Soon extends StatelessWidget {
  const _Soon([this.text = 'Coming soon']);
  final String text;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: const BoxDecoration(
        color: F1Colors.amberTint,
        borderRadius: F1Radius.sm,
      ),
      child: Text(text, style: F1Text.badge.copyWith(color: F1Colors.amberInk)),
    ),
  );
}

/// The kit's row with a [_Soon] mark under the words.
class _SoonRow extends StatelessWidget {
  const _SoonRow({
    required this.title,
    required this.sub,
    this.soon = 'Coming soon',
    this.trailing,
    this.arrow = true,
    this.onTap,
  });
  final String title, sub, soon;
  final Widget? trailing;
  final bool arrow;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        spacing: 12,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: F1Text.rowName),
                Text(sub, style: F1Text.sub),
                const SizedBox(height: 6),
                _Soon(soon),
              ],
            ),
          ),
          if (trailing != null) F1AtMost(share: .4, child: trailing!),
          if (arrow)
            const F1Icon(F1Icons.chevron, size: 18, color: F1Colors.ink3),
        ],
      ),
    ),
  );
}

/// A [_SoonRow] with a switch. The whole row can be tapped.
class _SoonSwitch extends StatelessWidget {
  const _SoonSwitch({
    required this.title,
    required this.sub,
    this.soon = 'Coming soon',
    required this.value,
    required this.onChanged,
  });
  final String title, sub, soon;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: _SoonRow(
      title: title,
      sub: sub,
      soon: soon,
      arrow: false,
      trailing: F1Switch(value: value, onChanged: onChanged),
      onTap: onChanged == null ? null : () => onChanged!(!value),
    ),
  );
}
