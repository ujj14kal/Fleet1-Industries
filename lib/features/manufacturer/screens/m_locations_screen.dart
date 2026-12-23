import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/models/industry_models.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../shared/widgets/async_load.dart';
import '../../../shared/widgets/fleet1_app_bar.dart';
import '../../../shared/widgets/industry_widgets.dart';
import '../../../shared/widgets/list_tools.dart';
import '../../../shared/widgets/location_form_sheet.dart';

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
    final yes = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Delete location?'),
        content: Text('"${l.label}" will be removed from your saved list.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await industryRepository.deleteLocation(l.id);
    } catch (e) {
      if (mounted) showMessage(context, errorMessage(e));
    }
    await load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: Fleet1AppBar(
      title: 'Saved Locations',
      onBack: () => goBack(context, '/m/profile'),
    ),
    body: whenLoaded(() {
      final rows = [
        for (final (type, title) in const [
          ('pickup', 'Pickup locations'),
          ('delivery', 'Delivery locations'),
        ]) ...[
          () => SectionLabel(title),
          for (final l in _all)
            if (l.type == type &&
                matchesSearch(_search.text, [
                  l.label,
                  l.address,
                  l.city,
                  l.pincode,
                  l.contactName,
                  l.phone,
                ]))
              () => _tile(l),
          () => Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: ActionTile(
              icon: Icons.add_location_alt_outlined,
              title: 'Add $type location',
              onTap: () => _edit(type),
            ),
          ),
        ],
      ];
      return ListView.builder(
        padding: const EdgeInsets.all(20),
        itemCount: rows.length + 1,
        itemBuilder: (_, i) => i > 0
            ? rows[i - 1]()
            : _all.length < 6
            ? const SizedBox.shrink()
            : Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: SearchBox(
                  hint: 'Search name, city or contact',
                  controller: _search,
                  onSearch: (_) => setState(() {}),
                ),
              ),
      );
    }),
  );

  Widget _tile(SavedLocation l) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: AppCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.label,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  '${l.address}, ${l.city} ${l.pincode}\n'
                  '${l.contactName} · ${l.phone}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Edit ${l.label}',
            icon: const Icon(Icons.edit_outlined, size: 20),
            onPressed: () => _edit(l.type, l),
          ),
          IconButton(
            tooltip: 'Delete ${l.label}',
            icon: const Icon(Icons.delete_outline_rounded, size: 20),
            onPressed: () => _delete(l),
          ),
        ],
      ),
    ),
  );
}
