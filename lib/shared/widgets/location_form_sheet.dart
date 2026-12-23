import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/models/industry_models.dart';
import '../../core/repositories/industry_repository.dart';
import '../../core/repositories/request_key.dart';
import '../../design/design.dart';
import '../constants/cities.dart';
import 'pick_one.dart';
import 'place_search.dart';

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
    await showF1Sheet<bool>(
      Navigator.of(context, rootNavigator: true).context,
      title: '${existing == null ? 'Add' : 'Edit'} $type location',
      builder: (_) => _LocationForm(type: type, existing: existing),
    ) ??
    false;

/// Lets the user pick one of their saved locations.
Future<SavedLocation?> pickLocation(
  BuildContext context,
  List<SavedLocation> locations, {
  String title = 'Saved locations',
}) => pickOne(
  context,
  title: title,
  items: locations,
  name: (l) => l.label,
  sub: (l) => '${l.address}, ${l.city} ${l.pincode}',
  searchHint: 'Search name or city',
);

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
  late final _cityText = TextEditingController(text: widget.existing?.city);
  late String? _city = widget.existing?.city;
  String? _error;
  bool _saving = false;

  /// Kept for this form, so pressing Save again cannot add it twice.
  final _newId = newRequestKey();

  @override
  void dispose() {
    for (final c in [_label, _name, _phone, _address, _pincode, _cityText]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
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

  Future<void> _pickCity() async {
    final city = await pickOne(
      context,
      title: 'City',
      items: kCities.keys.toList(),
      name: (c) => c,
      searchHint: 'Search city',
      selected: _city,
    );
    if (city != null && mounted) _setCity(city);
  }

  void _setCity(String? city) => setState(() {
    _city = city;
    _cityText.text = city ?? '';
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 16,
    children: [
      F1Field(
        label: 'Location name',
        placeholder: 'Main warehouse',
        controller: _label,
        textInputAction: TextInputAction.next,
      ),
      F1Field(
        label: 'Contact name',
        placeholder: 'Full name',
        controller: _name,
        textInputAction: TextInputAction.next,
      ),
      F1Field(
        label: 'Phone',
        placeholder: '10-digit number',
        prefix: '+91',
        controller: _phone,
        keyboardType: TextInputType.phone,
        inputFormatters: const [PhoneFormatter()],
        textInputAction: TextInputAction.next,
      ),
      PlaceSearchButton(
        onPicked: (p) {
          _address.text = p.address;
          _pincode.text = p.pincode;
          _setCity(kCities.containsKey(p.city) ? p.city : null);
        },
      ),
      F1Field(
        label: 'Address',
        placeholder: 'Plot 23, Sector 5',
        controller: _address,
      ),
      F1Field(
        label: 'City',
        placeholder: 'Choose a city',
        controller: _cityText,
        readOnly: true,
        onTap: _pickCity,
        trailing: const Padding(
          padding: EdgeInsets.only(right: 16),
          child: F1Icon(F1Icons.chevron, size: 18, color: F1Colors.ink3),
        ),
      ),
      F1Field(
        label: 'PIN code',
        placeholder: '110001',
        controller: _pincode,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        maxLength: 6,
      ),
      if (_error != null) F1Notice(title: _error!, kind: F1NoticeKind.error),
      F1Button('Save location', loading: _saving, onPressed: _save),
    ],
  );
}
