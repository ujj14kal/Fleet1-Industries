import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/models/place.dart';
import '../../core/repositories/industry_repository.dart';
import '../../core/repositories/request_key.dart';
import 'industry_widgets.dart';

/// Opens the Google address search. Null when nothing was chosen.
Future<PickedPlace?> searchPlace(BuildContext context) =>
    showModalBottomSheet<PickedPlace>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      backgroundColor: AppColors.background,
      builder: (_) => const _PlaceSearch(),
    );

class PlaceSearchButton extends StatelessWidget {
  final ValueChanged<PickedPlace> onPicked;
  const PlaceSearchButton({super.key, required this.onPicked});

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      onPressed: () async {
        final place = await searchPlace(context);
        if (place != null && context.mounted) onPicked(place);
      },
      icon: const Icon(Icons.search_rounded, size: 18),
      label: const Text('Find address on Google Maps'),
    ),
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
  Timer? _timer;
  int _asked = 0;
  String _text = '';
  List<PlaceMatch>? _matches;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _timer?.cancel();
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
  Widget build(BuildContext context) {
    final matches = _matches;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.55,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              autofocus: true,
              textInputAction: TextInputAction.search,
              onChanged: _typed,
              decoration: const InputDecoration(
                hintText: 'Company, area or street',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
            SizedBox(
              height: 4,
              child: _busy ? const LinearProgressIndicator() : null,
            ),
            const SizedBox(height: 8),
            if (_error != null) Notice(_error!, kind: NoticeKind.error),
            Expanded(
              child: matches == null
                  ? const Text('Type at least 3 letters.')
                  : matches.isEmpty
                  ? const Text(
                      'Nothing found. Close this and type the address.',
                    )
                  : ListView(
                      children: [
                        for (final m in matches)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.location_on_outlined),
                            title: Text(m.title),
                            subtitle: m.detail.isEmpty ? null : Text(m.detail),
                            onTap: () => _choose(m),
                          ),
                      ],
                    ),
            ),
            // Google asks for its name wherever its results are shown.
            const Text(
              'Google Maps',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
