import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/models/profile_model.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/repositories/request_key.dart';
import '../../../core/services/auth_service.dart';
import '../../../design/design.dart';
import '../account/account_parts.dart';

/// Opens above the tabs, so that the save bar takes their place. Gives back
/// the saved profile, or null when nothing was saved.
Future<ProfileModel?> openProfileEditor(
  BuildContext context,
  ProfileModel profile,
) => Navigator.of(
  context,
  rootNavigator: true,
).push<ProfileModel>(MaterialPageRoute(builder: (_) => _EditProfile(profile)));

/// Without the `+91` that some older numbers have.
String tenDigits(String phone) =>
    phone.replaceFirst(RegExp(r'^\+91\s*(?=\d{10}$)'), '');

/// Says how much of the company profile is done. Without [onOpen], for people
/// who may not fill it in, it says who can.
class ProfileBanner extends StatelessWidget {
  const ProfileBanner(this.profile, {super.key, this.onOpen});
  final ProfileModel profile;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final company = profile.company;
    return F1Panel(
      color: F1Colors.amberTint,
      zones: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Text('Complete your company profile', style: F1Text.name),
            F1Meter(
              company.done / CompanyProfile.steps,
              track: F1Colors.surface,
            ),
            Text(
              '${company.done} of ${CompanyProfile.steps} done. '
              '${onOpen == null ? 'Ask the owner of your company to finish '
                        'it.' : 'Your bills need it.'} '
              'Bookings open once it is complete.',
              style: F1Text.sub,
            ),
            if (onOpen != null) F1Button('Complete profile', onPressed: onOpen),
          ],
        ),
      ],
    );
  }
}

class _EditProfile extends StatefulWidget {
  const _EditProfile(this.profile);
  final ProfileModel profile;

  @override
  State<_EditProfile> createState() => _EditProfileState();
}

class _EditProfileState extends State<_EditProfile> {
  late final _old = widget.profile;
  late final _name = TextEditingController(text: _old.fullName);
  late final _phone = TextEditingController(text: tenDigits(_old.phone ?? ''));
  late final _company = TextEditingController(text: _old.companyName);

  /// Only when the company has no address of its own. The owner saves it.
  late final _quoted = _old.isOwner && _old.company.address == null
      ? _old.company.suggested
      : null;
  late final _address = TextEditingController(
    text: _old.company.address ?? _quoted?.address,
  );
  late final _city = TextEditingController(
    text: _old.company.city ?? _quoted?.city,
  );
  late final _state = TextEditingController(
    text: _old.company.state ?? _quoted?.state,
  );
  late final _pincode = TextEditingController(
    text: _old.company.pincode ?? _quoted?.pincode,
  );
  late final _gstin = TextEditingController(text: _old.company.gstin);
  late bool? _gst = _old.company.gstRegistered;
  Map<String, String> _errors = const {};
  bool _saving = false;

  /// The same key for the same name, so that trying again saves it once.
  final _renameKeys = <String, String>{};

  /// Only an owner may change what the bills say.
  bool get _owner => _old.isOwner;

  @override
  void dispose() {
    for (final c in [
      _name,
      _phone,
      _company,
      _address,
      _city,
      _state,
      _pincode,
      _gstin,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  // The server checks all of this again.
  Map<String, String> _problems() {
    final phone = _phone.text.trim();
    // An old number of another shape may stay.
    final samePhone = phone.isNotEmpty && phone == tenDigits(_old.phone ?? '');
    return {
      if (_name.text.trim().isEmpty) 'name': 'Enter your name.',
      if (phone.isEmpty && _owner)
        'phone': 'Enter your phone number.'
      else if (phone.isNotEmpty &&
          !samePhone &&
          !RegExp(r'^\d{10}$').hasMatch(phone))
        'phone': 'Enter all 10 digits of the phone number.',
      if (_owner) ...{
        if (_company.text.trim().isEmpty)
          'company': 'Enter the name of your company.',
        if (_address.text.trim().isEmpty)
          'address': 'Enter the address of your company.',
        if (_city.text.trim().isEmpty) 'city': 'Enter the city.',
        if (_state.text.trim().isEmpty) 'state': 'Enter the state.',
        if (!RegExp(r'^[1-9]\d{5}$').hasMatch(_pincode.text.trim()))
          'pincode': 'Enter the 6-digit PIN code.',
        if (_gst == null) 'gst': 'Choose yes or no.',
        if (_gst == true &&
            !RegExp(
              r'^\d{2}[A-Z]{5}\d{4}[A-Z][A-Z\d]Z[A-Z\d]$',
            ).hasMatch(_gstin.text.trim().toUpperCase()))
          'gstin': 'Enter the 15 letters and numbers of your GSTIN.',
      },
    };
  }

  Future<void> _save() async {
    final errors = _problems();
    setState(() => _errors = errors);
    if (errors.isNotEmpty) {
      return showF1Toast(context, 'Not saved. Check the red boxes.');
    }
    setState(() => _saving = true);
    final phone = _phone.text.trim();
    var saved = _old.change(
      fullName: _name.text.trim(),
      phone: phone == tenDigits(_old.phone ?? '') ? _old.phone : phone,
    );
    try {
      await AuthService.updateProfile(saved);
      if (_owner) {
        final name = _company.text.trim();
        if (name != _old.companyName) {
          await AuthService.renameCompany(
            name,
            _renameKeys[name] ??= newRequestKey(),
          );
        }
        // After the phone number, which counts for the company too.
        saved = await AuthService.saveCompany(
          CompanyProfile(
            address: _address.text.trim(),
            city: _city.text.trim(),
            state: _state.text.trim(),
            pincode: _pincode.text.trim(),
            gstRegistered: _gst,
            gstin: _gst! ? _gstin.text.trim().toUpperCase() : null,
          ),
        );
      }
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showF1Toast(context, 'Not saved. ${errorMessage(e)}');
    }
  }

  void _chooseGst(bool registered) => setState(() {
    _gst = registered;
    _errors = {..._errors}
      ..remove('gst')
      ..remove('gstin');
  });

  @override
  Widget build(BuildContext context) {
    // Leaving while the server is answering would hide how it ended.
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        backgroundColor: F1Colors.background,
        bottomNavigationBar: F1ActionBar(
          action: ButtonPair(
            wide: 2,
            first: F1Button(
              'Cancel',
              kind: F1ButtonKind.ghost,
              onPressed: _saving ? null : () => Navigator.pop(context),
            ),
            second: F1Button(
              'Save changes',
              loading: _saving,
              onPressed: _save,
            ),
          ),
        ),
        body: Column(
          children: [
            ProfileHeader(_old),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const F1ListHead('Contact'),
                    F1Field(
                      label: 'Full name',
                      controller: _name,
                      error: _errors['name'],
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: 16),
                    F1Field(
                      label: 'Phone',
                      prefix: '+91',
                      controller: _phone,
                      error: _errors['phone'],
                      keyboardType: TextInputType.phone,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      maxLength: 10,
                      textInputAction: _owner
                          ? TextInputAction.next
                          : TextInputAction.done,
                    ),
                    if (_owner) ..._companyFields(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _companyFields() {
    final large = MediaQuery.textScalerOf(context).scale(16) > 21;
    const gap = SizedBox(height: 16);
    final city = F1Field(
      label: 'City',
      controller: _city,
      error: _errors['city'],
      textCapitalization: TextCapitalization.words,
      textInputAction: TextInputAction.next,
    );
    final state = F1Field(
      label: 'State',
      controller: _state,
      error: _errors['state'],
      textCapitalization: TextCapitalization.words,
      textInputAction: TextInputAction.next,
    );
    return [
      const SizedBox(height: 20),
      const F1ListHead('Company on bills'),
      if (_quoted case final quoted?) ...[
        F1Notice(
          title: 'Address filled in from your quotation ${quoted.quotation}',
          body: 'Check it and correct it if needed, then save.',
        ),
        gap,
      ],
      F1Field(
        label: 'Company',
        controller: _company,
        error: _errors['company'],
        hint: 'FLEET1 and your new bills will use this name.',
        maxLength: 200,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.next,
      ),
      gap,
      F1Field(
        label: 'Billing address',
        controller: _address,
        error: _errors['address'],
        placeholder: 'Building, street and area',
        maxLength: 300,
        minLines: 1,
        maxLines: 3,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.next,
      ),
      gap,
      if (large) ...[
        city,
        gap,
        state,
      ] else
        Row(
          spacing: 12,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: city),
            Expanded(child: state),
          ],
        ),
      gap,
      F1Field(
        label: 'PIN code',
        controller: _pincode,
        error: _errors['pincode'],
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        maxLength: 6,
        textInputAction: TextInputAction.done,
      ),
      gap,
      Text('Is your company registered for GST?', style: F1Text.label),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          F1ChoicePill(
            label: 'Yes',
            selected: _gst == true,
            onTap: () => _chooseGst(true),
          ),
          F1ChoicePill(
            label: 'No',
            selected: _gst == false,
            onTap: () => _chooseGst(false),
          ),
        ],
      ),
      if (_errors['gst'] case final error?) ...[
        const SizedBox(height: 6),
        Text(error, style: F1Text.sub.copyWith(color: F1Colors.red)),
      ],
      if (_gst == true) ...[
        gap,
        F1Field(
          label: 'GSTIN',
          controller: _gstin,
          error: _errors['gstin'],
          placeholder: '15 letters and numbers',
          maxLength: 15,
          autocorrect: false,
          textCapitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.done,
        ),
      ],
    ];
  }
}
