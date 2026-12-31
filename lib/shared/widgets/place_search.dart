import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/models/industry_models.dart';
import '../../core/models/place.dart';
import '../../core/repositories/industry_repository.dart';
import '../../core/repositories/request_key.dart';
import '../../design/design.dart';
import 'list_tools.dart';
import '../../core/errors/error_report.dart';

/// Opens the Google address search for a 'pickup' or 'delivery', starting with
/// [text]. [showSaved] also offers the company's saved locations of that type.
/// Null when nothing was chosen.
Future<PickedPlace?> searchPlace(
  BuildContext context, {
  required String type,
  bool showSaved = false,
  String text = '',
}) => showF1Sheet<PickedPlace>(
  Navigator.of(context, rootNavigator: true).context,
  title: type == 'pickup' ? 'Pickup address' : 'Delivery address',
  builder: (_) => _PlaceSearch(type: type, showSaved: showSaved, text: text),
);

class _PlaceSearch extends StatefulWidget {
  final String type, text;
  final bool showSaved;
  const _PlaceSearch({
    required this.type,
    required this.showSaved,
    required this.text,
  });
  @override
  State<_PlaceSearch> createState() => _PlaceSearchState();
}

class _PlaceSearchState extends State<_PlaceSearch> {
  /// One search asks Google once per pause in typing, not once per letter.
  static const _pause = Duration(milliseconds: 400);

  final _session = newRequestKey();
  final _focus = FocusNode();
  late final _input = TextEditingController(text: widget.text);
  Timer? _timer;
  int _asked = 0;
  String _text = '';
  List<PlaceMatch>? _matches;
  String? _error;
  bool _busy = false;

  /// Null while they load.
  List<SavedLocation>? _saved;
  bool _savedFailed = false;

  /// A saved location without a Google place, now being looked up.
  SavedLocation? _old;

  @override
  void initState() {
    super.initState();
    _focus.requestFocus();
    widget.showSaved ? _loadSaved() : _saved = const [];
    if (widget.text.isNotEmpty) _typed(widget.text);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _focus.dispose();
    _input.dispose();
    super.dispose();
  }

  Future<void> _loadSaved() async {
    var found = const <SavedLocation>[];
    try {
      final all = await industryRepository.listLocations();
      found = [
        for (final l in all)
          if (l.type == widget.type) l,
      ];
    } catch (e, s) {
      noteError(e, stack: s, what: 'saved_locations');
      _savedFailed = true;
    }
    if (mounted) setState(() => _saved = found);
  }

  void _chooseSaved(SavedLocation l) {
    if (l.placeId case final id?) {
      return Navigator.pop(
        context,
        PickedPlace(
          placeId: id,
          address: l.address,
          pincode: l.pincode,
          city: l.city,
          state: l.state,
          saved: l,
        ),
      );
    }
    _old = l;
    _input.text = '${l.address}, ${l.city}';
    _typed(_input.text);
  }

  void _typed(String text) {
    _timer?.cancel();
    _text = text.trim();
    final ask = ++_asked;
    if (_text.isEmpty) _old = null;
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
      final same = [
        for (final l in _saved ?? const <SavedLocation>[])
          if (l.placeId == p.placeId) l,
      ];
      Navigator.pop(
        context,
        PickedPlace(
          placeId: p.placeId,
          address: named ? p.address : '${match.title}, ${p.address}',
          pincode: p.pincode,
          city: p.city,
          state: p.state,
          saved: _old,
          // With two contacts at one place, nobody knows which one is meant.
          known: same.length == 1 ? same.single : null,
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
        placeholder: 'Search on Google Maps',
        controller: _input,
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
    final saved = [
      for (final l in _saved ?? const <SavedLocation>[])
        if (_old == null &&
            matchesSearch(_text, [l.label, l.address, l.city, l.contactName]))
          l,
    ];
    return Material(
      color: F1Colors.surface,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          if (_error != null) ...[
            F1Notice(title: _error!, kind: F1NoticeKind.error),
            if (matches == null)
              Align(
                alignment: Alignment.centerLeft,
                child: F1Link('Try again', onTap: () => _typed(_input.text)),
              ),
            const SizedBox(height: 12),
          ],
          if (_old case final old?) ...[
            F1Notice(
              title: 'Choose "${old.label}" once on Google Maps',
              body: 'The driver then gets the exact place every time.',
            ),
            const SizedBox(height: 12),
          ],
          if (saved.isNotEmpty) const _Head('Saved places'),
          for (final l in saved)
            _Result(
              icon: F1Icons.bookmark,
              saved: true,
              title: l.label,
              sub: '${l.address}, ${l.city} ${l.pincode}',
              onTap: () => _chooseSaved(l),
            ),
          if (_savedFailed && _text.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'Could not load your saved places. You can still search.',
                style: F1Text.sub,
              ),
            ),
          if (saved.isNotEmpty && _text.length >= 3)
            const _Head('On Google Maps'),
          if (_busy || (_saved == null && _text.isEmpty))
            for (var i = 0; i < 3; i++)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: F1Skeleton(height: 44, radius: F1Radius.md),
              )
          else if (matches != null && matches.isEmpty)
            Text(
              'Nothing found. Try the company name, the area or a landmark '
              'close by.',
              style: F1Text.body,
            )
          else if (matches != null)
            for (final m in matches)
              _Result(
                icon: F1Icons.location,
                title: m.title,
                sub: m.detail,
                onTap: () => _choose(m),
              )
          else if (saved.isEmpty && _error == null)
            Text('Type at least 3 letters.', style: F1Text.sub),
        ],
      ),
    );
  }
}

class _Head extends StatelessWidget {
  const _Head(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4, bottom: 4),
    child: Semantics(header: true, child: Text(text, style: F1Text.label)),
  );
}

/// One place: amber for the company's own, navy for Google's.
class _Result extends StatelessWidget {
  const _Result({
    required this.icon,
    required this.title,
    required this.sub,
    required this.onTap,
    this.saved = false,
  });
  final F1Icons icon;
  final String title, sub;
  final VoidCallback onTap;
  final bool saved;

  @override
  Widget build(BuildContext context) => F1Row(
    leading: Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: saved ? F1Colors.amberTint : F1Colors.navyTint,
      ),
      child: F1Icon(
        icon,
        size: 20,
        color: saved ? F1Colors.amberInk : F1Colors.navy,
      ),
    ),
    title: title,
    sub: sub.isEmpty ? null : sub,
    onTap: onTap,
  );
}
