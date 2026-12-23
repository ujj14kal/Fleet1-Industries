import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/constants/app_colors.dart';
import '../../core/models/industry_models.dart';
import '../../core/repositories/industry_repository.dart';
import '../../core/repositories/request_key.dart';
import '../constants/cities.dart';
import 'custom_text_field.dart';
import 'industry_widgets.dart';
import 'list_tools.dart';
import 'place_search.dart';
import 'primary_button.dart';

/// Checks the contact and address fields shared by bookings and saved
/// locations. Returns the first problem, or null.
String? addressProblem({
  required String who,
  required String name,
  required String phone,
  required String address,
  required String? city,
  required String pincode,
}) {
  if (name.trim().isEmpty) return 'Enter the $who contact name.';
  if (!RegExp(r'^\d{10}$').hasMatch(phone.trim())) {
    return 'Enter a 10-digit $who phone number.';
  }
  if (address.trim().isEmpty) return 'Enter the $who address.';
  if (city == null) return 'Select the $who city.';
  if (!RegExp(r'^\d{6}$').hasMatch(pincode.trim())) {
    return 'Enter a 6-digit $who PIN code.';
  }
  return null;
}

/// Opens the add/edit form. Returns true when something was saved.
Future<bool> showLocationForm(
  BuildContext context, {
  required String type,
  SavedLocation? existing,
}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      backgroundColor: AppColors.background,
      builder: (_) => _LocationForm(type: type, existing: existing),
    ) ??
    false;

/// Lets the user pick one of their saved locations.
Future<SavedLocation?> pickLocation(
  BuildContext context,
  List<SavedLocation> locations,
) => showModalBottomSheet<SavedLocation>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: AppColors.background,
  builder: (_) => _LocationPicker(locations),
);

class _LocationPicker extends StatefulWidget {
  final List<SavedLocation> locations;
  const _LocationPicker(this.locations);
  @override
  State<_LocationPicker> createState() => _LocationPickerState();
}

class _LocationPickerState extends State<_LocationPicker> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final found = [
      for (final l in widget.locations)
        if (matchesSearch(_search.text, [
          l.label,
          l.address,
          l.city,
          l.pincode,
        ]))
          l,
    ];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ListView.builder(
        shrinkWrap: true,
        padding: const EdgeInsets.all(20),
        itemCount: found.length + 1,
        itemBuilder: (context, i) {
          if (i > 0) {
            final l = found[i - 1];
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ActionTile(
                icon: Icons.location_on_outlined,
                title: l.label,
                subtitle: '${l.address}, ${l.city} ${l.pincode}',
                onTap: () => Navigator.pop(context, l),
              ),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionLabel('Saved locations'),
              if (widget.locations.length > 5) ...[
                SearchBox(
                  hint: 'Search name or city',
                  controller: _search,
                  onSearch: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
              ],
              if (found.isEmpty) const Text('No location matches.'),
            ],
          );
        },
      ),
    );
  }
}

class _LocationForm extends StatefulWidget {
  final String type;
  final SavedLocation? existing;
  const _LocationForm({required this.type, this.existing});
  @override
  State<_LocationForm> createState() => _LocationFormState();
}

class _LocationFormState extends State<_LocationForm> {
  late final _label = TextEditingController(text: widget.existing?.label);
  late final _name = TextEditingController(text: widget.existing?.contactName);
  late final _phone = TextEditingController(text: widget.existing?.phone);
  late final _address = TextEditingController(text: widget.existing?.address);
  late final _pincode = TextEditingController(text: widget.existing?.pincode);
  late String? _city = widget.existing?.city;
  String? _error;
  bool _saving = false;

  /// Kept for this form, so pressing Save again cannot add it twice.
  final _newId = newRequestKey();

  @override
  void dispose() {
    for (final c in [_label, _name, _phone, _address, _pincode]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final problem = _label.text.trim().isEmpty
        ? 'Give this location a name.'
        : addressProblem(
            who: widget.type,
            name: _name.text,
            phone: _phone.text,
            address: _address.text,
            city: _city,
            pincode: _pincode.text,
          );
    if (problem != null) return setState(() => _error = problem);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await industryRepository.saveLocation(
        SavedLocation(
          id: widget.existing?.id ?? _newId,
          label: _label.text.trim(),
          type: widget.type,
          contactName: _name.text.trim(),
          phone: _phone.text.trim(),
          address: _address.text.trim(),
          city: _city!,
          pincode: _pincode.text.trim(),
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = errorMessage(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(
      20,
      24,
      20,
      24 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${widget.existing == null ? 'Add' : 'Edit'} ${widget.type} location',
          style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 18),
        Fleet1TextField(
          label: 'Location name *',
          hint: 'Main warehouse',
          controller: _label,
        ),
        const SizedBox(height: 14),
        Fleet1TextField(
          label: 'Contact name *',
          hint: 'Full name',
          controller: _name,
        ),
        const SizedBox(height: 14),
        Fleet1TextField(
          label: 'Phone *',
          hint: '10-digit number',
          controller: _phone,
          keyboardType: TextInputType.phone,
          maxLength: 10,
        ),
        const SizedBox(height: 14),
        PlaceSearchButton(
          onPicked: (p) => setState(() {
            _address.text = p.address;
            _pincode.text = p.pincode;
            _city = kCities.containsKey(p.city) ? p.city : null;
          }),
        ),
        Fleet1TextField(
          label: 'Address *',
          hint: 'Plot 23, Sector 5',
          controller: _address,
        ),
        const SizedBox(height: 14),
        AppDropdown.city(
          label: 'City *',
          value: _city,
          onChanged: (v) => setState(() => _city = v),
        ),
        const SizedBox(height: 14),
        Fleet1TextField(
          label: 'PIN code *',
          hint: '110001',
          controller: _pincode,
          keyboardType: TextInputType.number,
          maxLength: 6,
        ),
        if (_error != null) ...[
          const SizedBox(height: 14),
          Notice(_error!, kind: NoticeKind.error),
        ],
        const SizedBox(height: 20),
        PrimaryButton(label: 'Save Location', loading: _saving, onTap: _save),
      ],
    ),
  );
}
