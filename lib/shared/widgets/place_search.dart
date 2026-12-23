import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/models/place.dart';
import '../../core/repositories/industry_repository.dart';
import '../../core/repositories/request_key.dart';
import '../../design/design.dart';

/// Opens the Google address search. Null when nothing was chosen.
Future<PickedPlace?> searchPlace(BuildContext context) =>
    showF1Sheet<PickedPlace>(
      Navigator.of(context, rootNavigator: true).context,
      title: 'Find address',
      builder: (_) => const _PlaceSearch(),
    );

class PlaceSearchButton extends StatelessWidget {
  final ValueChanged<PickedPlace> onPicked;
  const PlaceSearchButton({super.key, required this.onPicked});

  @override
  Widget build(BuildContext context) => F1Button(
    'Find address on Google Maps',
    kind: F1ButtonKind.soft,
    small: true,
    leading: const F1Icon(F1Icons.search, size: 20, color: F1Colors.navy),
    onPressed: () async {
      final place = await searchPlace(context);
      if (place != null && context.mounted) onPicked(place);
    },
  );
}

class _PlaceSearch extends StatefulWidget {
  const _PlaceSearch();
  @override
  State<_PlaceSearch> createState() => _PlaceSearchState();
}

class _PlaceSearchState extends State<_PlaceSearch> {
  /// One search asks Google once per pause in typing, not once per letter.
  static const _pause = Duration(milliseconds: 400);

  final _session = newRequestKey();
  final _focus = FocusNode();
  Timer? _timer;
  int _asked = 0;
  String _text = '';
  List<PlaceMatch>? _matches;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _focus.requestFocus();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _focus.dispose();
    super.dispose();
  }

  void _typed(String text) {
    _timer?.cancel();
    _text = text.trim();
    final ask = ++_asked;
    if (_text.length < 3) {
      return setState(() {
        _matches = null;
        _error = null;
        _busy = false;
      });
    }
    _timer = Timer(_pause, () => _search(ask));
  }

  Future<void> _search(int ask) async {
    setState(() => _busy = true);
    try {
      final found = await industryRepository.searchPlaces(_text, _session);
      // A slow answer to an older text must not replace a newer one.
      if (!mounted || ask != _asked) return;
      setState(() {
        _matches = found;
        _error = null;
        _busy = false;
      });
    } catch (e) {
      if (!mounted || ask != _asked) return;
      setState(() {
        _error = errorMessage(e);
        _busy = false;
      });
    }
  }

  Future<void> _choose(PlaceMatch match) async {
    if (_busy) return;
    _timer?.cancel();
    final ask = ++_asked;
    setState(() => _busy = true);
    try {
      final p = await industryRepository.getPlace(match.id, _session);
      if (!mounted || ask != _asked) return;
      // Keeps the name of a factory or shop, which the address leaves out.
      final named = p.address.toLowerCase().contains(match.title.toLowerCase());
      Navigator.pop(
        context,
        PickedPlace(
          address: named ? p.address : '${match.title}, ${p.address}',
          pincode: p.pincode,
          city: p.city,
        ),
      );
    } catch (e) {
      if (!mounted || ask != _asked) return;
      setState(() {
        _error = errorMessage(e);
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      F1Field(
        label: 'Company, area or street',
        focusNode: _focus,
        textInputAction: TextInputAction.search,
        onChanged: _typed,
      ),
      const SizedBox(height: 12),
      // A fixed share of the screen, so the sheet stays still while typing.
      SizedBox(
        height: MediaQuery.sizeOf(context).height * .4,
        child: _results(),
      ),
      const SizedBox(height: 8),
      // Google asks for its name wherever its results are shown.
      Text('Google Maps', style: F1Text.fine.copyWith(color: F1Colors.ink2)),
    ],
  );

  Widget _results() {
    final matches = _matches;
    return Material(
      color: F1Colors.surface,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          if (_error != null) ...[
            F1Notice(title: _error!, kind: F1NoticeKind.error),
            const SizedBox(height: 12),
          ],
          if (_busy)
            for (var i = 0; i < 3; i++)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: F1Skeleton(height: 44, radius: F1Radius.md),
              )
          else if (matches == null)
            Text('Type at least 3 letters.', style: F1Text.sub)
          else if (matches.isEmpty)
            Text(
              'Nothing found. Close this and type the address.',
              style: F1Text.body,
            )
          else
            for (final m in matches)
              F1Row(
                leading: const F1Icon(F1Icons.location, color: F1Colors.navy),
                title: m.title,
                sub: m.detail.isEmpty ? null : m.detail,
                onTap: () => _choose(m),
              ),
        ],
      ),
    );
  }
}
