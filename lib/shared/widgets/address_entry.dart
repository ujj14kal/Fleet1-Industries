import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/models/industry_models.dart';
import '../../core/models/place.dart';
import '../../design/design.dart';
import '../constants/cities.dart';
import 'place_search.dart';

/// Checks the contact and address shared by bookings and saved locations.
/// Returns the first problem, or null.
String? addressProblem({
  required String who,
  required String name,
  required String phone,
  required String? placeId,
  required String? city,
  required String pincode,
}) {
  if (name.trim().isEmpty) return 'Enter the $who contact name.';
  if (!RegExp(r'^\d{10}$').hasMatch(phone.trim())) {
    return 'Enter a 10-digit $who phone number.';
  }
  if (placeId == null) return 'Choose the $who address on Google Maps.';
  if (city == null) return 'Choose a more exact $who address.';
  if (!RegExp(r'^\d{6}$').hasMatch(pincode.trim())) {
    return 'Enter a 6-digit $who PIN code.';
  }
  return null;
}

/// One address, always chosen on Google Maps and never typed, so that the
/// driver's navigation finds it.
class AddressEntry {
  final address = TextEditingController();
  final pincode = TextEditingController();
  final cityText = TextEditingController();

  /// Optional: gate, landmark or anything else the driver should know.
  final details = TextEditingController();

  /// Null until a place is chosen, and for places saved by older versions.
  String? placeId;

  /// Whether Google left it out, so that only this has to be filled in.
  bool askPincode = false;
  String? _state;

  String? get city => cityText.text.isEmpty ? null : cityText.text;
  set city(String? v) => cityText.text = v ?? '';

  /// Places saved by older versions have no state, but their city is known.
  String? get state => _state ?? kCities[city]?.state;
  set state(String? v) => _state = v;

  /// Null when nothing was typed.
  String? get instructions {
    final text = details.text.trim();
    return text.isEmpty ? null : text;
  }

  void use(PickedPlace p, {SavedLocation? from}) {
    if (from ?? p.saved case final l?) {
      details.text = l.instructions ?? '';
    } else if (placeId != null && placeId != p.placeId) {
      // The gate of another place would mislead the driver.
      details.clear();
    }
    address.text = p.address;
    pincode.text = p.pincode;
    city = p.city;
    state = p.state;
    placeId = p.placeId;
    askPincode = !RegExp(r'^\d{6}$').hasMatch(p.pincode);
  }

  /// Opens the search. Null when nothing was chosen.
  Future<PickedPlace?> choose(
    BuildContext context,
    String type, {
    bool showSaved = false,
  }) async {
    final picked = await searchPlace(
      context,
      type: type,
      showSaved: showSaved,
      // A place saved by an older version has to be found on Google once.
      text: placeId == null ? address.text : '',
    );
    if (picked != null && context.mounted) use(picked);
    return context.mounted ? picked : null;
  }

  void clear() {
    for (final c in [address, pincode, cityText, details]) {
      c.clear();
    }
    placeId = null;
    askPincode = false;
    state = null;
  }

  void dispose() {
    for (final c in [address, pincode, cityText, details]) {
      c.dispose();
    }
  }
}

/// Asks for what Google does not know about the chosen place. Usually nothing.
class AddressExtras extends StatelessWidget {
  final AddressEntry entry;

  /// 'pickup' or 'delivery'.
  final String type;
  final String? pincodeError;
  final VoidCallback onChanged;
  const AddressExtras({
    super.key,
    required this.entry,
    required this.type,
    required this.onChanged,
    this.pincodeError,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (entry.askPincode) ...[
        const SizedBox(height: 16),
        F1Field(
          label: 'PIN code of the $type',
          placeholder: '110001',
          hint: 'Google Maps has no PIN code for this place.',
          error: pincodeError,
          controller: entry.pincode,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          maxLength: 6,
          onChanged: (_) => onChanged(),
        ),
      ],
    ],
  );
}

/// Shows the chosen address. A tap opens the search.
class AddressField extends StatelessWidget {
  final String label;
  final AddressEntry entry;
  final String? error;
  final String placeholder;
  final VoidCallback onTap;
  const AddressField({
    super.key,
    required this.label,
    required this.entry,
    required this.onTap,
    this.error,
    this.placeholder = 'Search on Google Maps',
  });

  @override
  Widget build(BuildContext context) => F1Field(
    label: label,
    placeholder: placeholder,
    controller: entry.address,
    error: error,
    minLines: 1,
    maxLines: 4,
    readOnly: true,
    onTap: onTap,
    trailing: const _Arrow(),
  );
}

/// What Google cannot know about an address. Never required.
class AddressDetailsField extends StatelessWidget {
  final AddressEntry entry;
  const AddressDetailsField(this.entry, {super.key});

  @override
  Widget build(BuildContext context) => F1Field(
    label: 'Address details (optional)',
    placeholder: 'Gate, building or landmark',
    hint: 'Anything the driver should know, such as loading hours.',
    controller: entry.details,
    minLines: 1,
    maxLines: 3,
    maxLength: 300,
    keyboardType: TextInputType.text,
    textInputAction: TextInputAction.done,
    textCapitalization: TextCapitalization.sentences,
  );
}

class _Arrow extends StatelessWidget {
  const _Arrow();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(right: 16),
    child: F1Icon(F1Icons.chevron, size: 18, color: F1Colors.ink3),
  );
}
