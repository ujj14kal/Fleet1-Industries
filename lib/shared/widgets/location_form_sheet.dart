import 'package:flutter/material.dart';

import '../../core/models/industry_models.dart';
import '../../core/repositories/industry_repository.dart';
import '../../core/repositories/request_key.dart';
import '../../design/design.dart';
import 'address_entry.dart';
import 'pick_one.dart';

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
  final _place = AddressEntry();
  String? _error;
  bool _saving = false;

  /// Kept for this form, so pressing Save again cannot add it twice.
  final _newId = newRequestKey();

  @override
  void initState() {
    super.initState();
    if (widget.existing case final l?) {
      _place.address.text = l.address;
      _place.pincode.text = l.pincode;
      _place.city = l.city;
      _place.state = l.state;
      _place.placeId = l.placeId;
      _place.details.text = l.instructions ?? '';
    }
  }

  @override
  void dispose() {
    for (final c in [_label, _name, _phone]) {
      c.dispose();
    }
    _place.dispose();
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
            placeId: _place.placeId,
            city: _place.city,
            pincode: _place.pincode.text,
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
          address: _place.address.text.trim(),
          city: _place.city!,
          pincode: _place.pincode.text.trim(),
          placeId: _place.placeId,
          instructions: _place.instructions,
          state: _place.state,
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
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AddressField(
            label: 'Address',
            entry: _place,
            onTap: () async {
              final picked = await _place.choose(context, widget.type);
              if (picked != null && mounted) setState(() => _error = null);
            },
          ),
          AddressExtras(
            entry: _place,
            type: widget.type,
            onChanged: () => setState(() => _error = null),
          ),
        ],
      ),
      AddressDetailsField(_place),
      if (_error != null) F1Notice(title: _error!, kind: F1NoticeKind.error),
      F1Button('Save location', loading: _saving, onPressed: _save),
    ],
  );
}
