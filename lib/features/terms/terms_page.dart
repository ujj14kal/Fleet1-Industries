import 'package:flutter/material.dart';

import '../../design/design.dart';

/// The terms that hold today (their date), and whether this person agreed.
class Terms {
  const Terms({this.version = '2027-01-02', this.agreed = true});
  final String version;
  final bool agreed;

  factory Terms.fromJson(Map<String, dynamic> json) =>
      Terms(version: json['version'] as String, agreed: json['agreed'] as bool);
}

/// Shown once after the first sign-in, and again when the terms change.
/// Nothing else opens before. The same file is in both apps.
class TermsPage extends StatefulWidget {
  const TermsPage({
    super.key,
    required this.points,
    required this.company,
    required this.onTerms,
    required this.onPrivacy,
    required this.onAgree,
    required this.onLeave,
  });

  /// What matters most for this person: a title and a sentence.
  final List<(String, String)> points;
  final String company;
  final VoidCallback onTerms, onPrivacy;

  /// Returns what went wrong, or null.
  final Future<String?> Function() onAgree;
  final Future<void> Function() onLeave;

  @override
  State<TermsPage> createState() => _TermsPageState();
}

class _TermsPageState extends State<TermsPage> {
  bool _read = false, _busy = false;
  String? _error;

  Future<void> _agree() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.onAgree();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  Future<void> _leave() async {
    setState(() => _busy = true);
    await widget.onLeave();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    child: Scaffold(
      backgroundColor: F1Colors.background,
      body: Column(
        children: [
          const F1Header.bar(
            title: 'Before you start',
            subtitle: 'Please read and agree to the terms of FLEET1',
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              children: [
                F1Panel(
                  zones: [
                    for (final (title, text) in widget.points)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [
                          Text(title, style: F1Text.rowName),
                          Text(text, style: F1Text.sub),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: F1Link(
                    'Read the full terms of service',
                    onTap: widget.onTerms,
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: F1Link(
                    'Read the privacy policy',
                    onTap: widget.onPrivacy,
                  ),
                ),
                const SizedBox(height: 8),
                F1Check(
                  label:
                      'I have read the terms and the privacy policy. '
                      '${widget.company.isEmpty ? '' : 'For myself and ${widget.company}, '}'
                      'I agree to the terms.',
                  value: _read,
                  onChanged: (v) {
                    if (!_busy) setState(() => _read = v);
                  },
                ),
                if (_error case final error?) ...[
                  const SizedBox(height: 12),
                  F1Notice(title: error, kind: F1NoticeKind.error),
                ],
                const SizedBox(height: 16),
                F1Button(
                  'Agree and continue',
                  loading: _busy,
                  onPressed: _read ? _agree : null,
                ),
                const SizedBox(height: 12),
                F1Button(
                  'Do not agree, sign out',
                  kind: F1ButtonKind.ghost,
                  onPressed: _busy ? null : _leave,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
