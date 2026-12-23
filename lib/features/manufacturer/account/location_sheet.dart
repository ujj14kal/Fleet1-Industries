import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/models/industry_models.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/repositories/request_key.dart';
import '../../../design/design.dart';
import '../../../shared/constants/cities.dart';
import '../../../shared/widgets/list_tools.dart';
import '../../../shared/widgets/location_form_sheet.dart' show addressProblem;
import '../../../shared/widgets/place_search.dart';

/// Adds or changes a saved location. Returns true when something was saved.
Future<bool> showLocationSheet(
  BuildContext context, {
  required String type,
  SavedLocation? existing,
}) async =>
    await showF1Sheet<bool>(
      context,
      title: '${existing == null ? 'Add' : 'Edit'} $type location',
      builder: (_) => _LocationForm(type: type, existing: existing),
    ) ??
    false;

class _LocationForm extends StatefulWidget {
  const _LocationForm({required this.type, this.existing});
  final String type;
  final SavedLocation? existing;

  @override
  State<_LocationForm> createState() => _LocationFormState();
}

class _LocationFormState extends State<_LocationForm> {
  late final _label = TextEditingController(text: widget.existing?.label);
  late final _name = TextEditingController(text: widget.existing?.contactName);
  late final _phone = TextEditingController(text: widget.existing?.phone);
  late final _address = TextEditingController(text: widget.existing?.address);
  late final _city = TextEditingController(text: widget.existing?.city);
  late final _pincode = TextEditingController(text: widget.existing?.pincode);
  String? _error;
  bool _saving = false;

  /// Kept for this form, so pressing Save again cannot add it twice.
  final _newId = newRequestKey();

  @override
  void dispose() {
    for (final c in [_label, _name, _phone, _address, _city, _pincode]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickCity() async {
    final city = await showF1Sheet<String>(
      context,
      title: 'City',
      builder: (_) => const _CityList(),
    );
    if (city != null && mounted) setState(() => _city.text = city);
  }

  Future<void> _findAddress() async {
    final place = await searchPlace(context);
    if (place == null || !mounted) return;
    setState(() {
      _address.text = place.address;
      _pincode.text = place.pincode;
      _city.text = kCities.containsKey(place.city) ? place.city! : '';
    });
  }

  Future<void> _save() async {
    final problem = _label.text.trim().isEmpty
        ? 'Give this location a name.'
        : addressProblem(
            who: widget.type,
            name: _name.text,
            phone: _phone.text,
            address: _address.text,
            city: _city.text.isEmpty ? null : _city.text,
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
          city: _city.text,
          pincode: _pincode.text.trim(),
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = errorMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 16,
    children: [
      F1Field(
        label: 'Location name',
        placeholder: 'e.g. Main warehouse',
        controller: _label,
        textInputAction: TextInputAction.next,
      ),
      F1Field(
        label: 'Contact name',
        controller: _name,
        textInputAction: TextInputAction.next,
      ),
      F1Field(
        label: 'Phone',
        prefix: '+91',
        controller: _phone,
        keyboardType: TextInputType.phone,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        maxLength: 10,
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          F1Field(
            label: 'Address',
            placeholder: 'e.g. Plot 23, Sector 5',
            controller: _address,
          ),
          F1Link('Find address on Google Maps', onTap: _findAddress),
        ],
      ),
      F1Field(
        label: 'City',
        placeholder: 'Choose a city',
        controller: _city,
        readOnly: true,
        onTap: _pickCity,
        trailing: const Padding(
          padding: EdgeInsets.only(right: 16),
          child: F1Icon(F1Icons.chevron, size: 18, color: F1Colors.ink3),
        ),
      ),
      F1Field(
        label: 'PIN code',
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

class _CityList extends StatefulWidget {
  const _CityList();
  @override
  State<_CityList> createState() => _CityListState();
}

class _CityListState extends State<_CityList> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final found = [
      for (final MapEntry(key: city, value: info) in kCities.entries)
        if (matchesSearch(_search, [city, info.state])) (city, info.state),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        F1Search(
          placeholder: 'City or state',
          onChanged: (t) => setState(() => _search = t),
        ),
        const SizedBox(height: 12),
        if (found.isEmpty)
          Text(
            'FLEET1 does not serve that city yet.',
            style: F1Text.body.copyWith(color: F1Colors.ink2),
          )
        else
          F1Panel(
            padding: EdgeInsets.zero,
            zones: [
              for (final (city, state) in found)
                F1Row(
                  title: city,
                  sub: state,
                  onTap: () => Navigator.pop(context, city),
                ),
            ],
          ),
      ],
    );
  }
}
