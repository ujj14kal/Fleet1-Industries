import 'package:flutter/material.dart';

import '../../../core/models/industry_models.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../design/design.dart';
import '../../../shared/paging/pages.dart';
import '../../../shared/widgets/async_load.dart';
import '../../../shared/widgets/industry_widgets.dart' show goBack;
import '../../../shared/widgets/list_tools.dart' show matchesSearch;
import '../../../shared/widgets/location_form_sheet.dart' show showLocationForm;
import '../account/account_parts.dart';

class MLocationsScreen extends StatefulWidget {
  const MLocationsScreen({super.key});
  @override
  State<MLocationsScreen> createState() => _MLocationsScreenState();
}

class _MLocationsScreenState extends State<MLocationsScreen>
    with AsyncLoad<MLocationsScreen> {
  List<SavedLocation> _all = [];
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  Future<VoidCallback> fetch() async {
    final all = await industryRepository.listLocations();
    return () => _all = all;
  }

  Future<void> _edit(String type, [SavedLocation? existing]) async {
    if (await showLocationForm(context, type: type, existing: existing)) {
      await load();
    }
  }

  Future<void> _delete(SavedLocation l) async {
    final yes = await confirmSheet(
      context,
      title: 'Delete location?',
      body: '"${l.label}" will be removed from your saved list.',
      stay: 'Keep it',
      go: 'Delete',
    );
    if (!yes) return;
    try {
      await industryRepository.deleteLocation(l.id);
    } catch (e) {
      if (mounted) showF1Toast(context, errorMessage(e));
    }
    await load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: F1Colors.background,
    body: Column(
      children: [
        F1Header.bar(
          title: 'Saved locations',
          onBack: () => goBack(context, '/m/profile'),
        ),
        Expanded(
          child: loading
              ? const LoadingCards(heights: [48, 150, 150, 150])
              : error != null
              ? LoadFailed(error!, onRetry: load)
              : _list(),
        ),
      ],
    ),
  );

  Widget _list() {
    final searching = _search.text.trim().isNotEmpty;
    final rows = <Widget Function()>[
      if (_all.length > kBookings)
        () => Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 10),
          child: AccountSearch(
            placeholder: 'Name, city or contact',
            controller: _search,
            onSearch: () => setState(() {}),
          ),
        ),
      for (final (type, title, icon, use) in const [
        ('pickup', 'Pickup locations', F1Icons.pickup, 'send goods from'),
        ('delivery', 'Delivery locations', F1Icons.delivery, 'send goods to'),
      ])
        ..._section(type, title, icon, use, searching),
    ];
    // Only the rows on screen are built.
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 32),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: rows.length,
      itemBuilder: (_, i) => rows[i](),
    );
  }

  List<Widget Function()> _section(
    String type,
    String title,
    F1Icons icon,
    String use,
    bool searching,
  ) {
    final all = [
      for (final l in _all)
        if (l.type == type) l,
    ];
    final found = [
      for (final l in all)
        if (matchesSearch(_search.text, [
          l.label,
          l.address,
          l.city,
          l.pincode,
          l.contactName,
          l.phone,
        ]))
          l,
    ];
    return [
      () => F1ListHead(title, count: all.isEmpty ? null : all.length),
      if (found.isEmpty)
        () => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: F1Empty(
            icon: searching ? F1Icons.search : icon,
            title: searching ? 'Nothing matches' : 'None saved yet',
            body: searching
                ? 'Try another name, city or contact.'
                : 'Save a place you often $use.',
          ),
        ),
      if (found.isNotEmpty)
        () => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Pages(
            items: found,
            size: kBookings,
            of: _search.text,
            builder: (rows) => Column(
              spacing: 12,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final l in rows) _card(l)],
            ),
          ),
        ),
      () => Padding(
        padding: const EdgeInsets.only(bottom: 22),
        child: F1Button(
          'Add $type location',
          kind: F1ButtonKind.soft,
          small: true,
          leading: const F1Icon(F1Icons.create, size: 20, color: F1Colors.navy),
          onPressed: () => _edit(type),
        ),
      ),
    ];
  }

  Widget _card(SavedLocation l) => F1Panel(
    padding: EdgeInsets.zero,
    zones: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.label, style: F1Text.name),
            const SizedBox(height: 4),
            Text('${l.address}, ${l.city} ${l.pincode}', style: F1Text.sub),
            Text('${l.contactName} · ${l.phone}', style: F1Text.sub),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          children: [
            for (final (word, onTap) in [
              ('Edit', () => _edit(l.type, l)),
              ('Delete', () => _delete(l)),
            ])
              Semantics(
                button: true,
                label: '$word ${l.label}',
                excludeSemantics: true,
                onTap: onTap,
                child: F1Link(word, onTap: onTap),
              ),
          ],
        ),
      ),
    ],
  );
}
