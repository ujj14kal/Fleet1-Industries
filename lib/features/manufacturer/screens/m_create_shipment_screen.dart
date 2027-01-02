import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/industry_models.dart';
import '../../../core/models/place.dart';
import '../../../core/models/shipment_model.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/repositories/request_key.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/booking_draft.dart';
import '../../../design/design.dart';
import '../../../shared/constants/cities.dart';
import '../../../shared/constants/truck_catalogue.dart';
import '../../../shared/constants/truck_suggestions.dart';
import '../../../shared/constants/weight_limits.dart';
import '../../../shared/widgets/address_entry.dart';
import '../../../shared/widgets/async_load.dart' show together;
import '../../../shared/widgets/pick_one.dart';
import '../../../shared/widgets/industry_widgets.dart';
import '../../../shared/widgets/truck_asset_image.dart';
import '../../../shared/widgets/truck_load_status.dart';
import '../../../shared/widgets/weight_rule_link.dart';
import 'create_shipment/create_pieces.dart';
import '../account/account_parts.dart' show confirmSheet;
import 'm_booking_review_screen.dart';
import 'm_check_company_screen.dart';
import 'm_edit_profile_screen.dart' show tenDigits;
import 'm_rebook.dart' show tomorrow;
import '../../../core/errors/error_report.dart';

/// Every package gets its own QR tag, so keep one booking to a sane size.
const kMaxPackages = 1000;

/// Around the full load threshold, both ways to travel are fine.
bool _bothWork(double kg) => kg >= 4000 && kg <= 6000;

/// The booking form in four steps. Each asks for all there is to know about one
/// thing, so that no address or person comes up twice. Everything typed lives here, not in the
/// steps, so going back and forth keeps it.
class MCreateTab extends StatefulWidget {
  /// Starting values from the address. Used once, then taken off it.
  final String? initialLoadType, initialFrom, initialTo;

  /// The booking to change, as the person saw it. Null for a new one. The page
  /// then pops with the changed shipment, or with why it was not changed.
  final ShipmentModel? editing;

  /// An old booking to make again, with changes. The page then pops with the
  /// new shipment.
  final ShipmentModel? again;
  const MCreateTab({
    super.key,
    this.initialLoadType,
    this.initialFrom,
    this.initialTo,
    this.editing,
    this.again,
  });
  @override
  State<MCreateTab> createState() => _MCreateTabState();
}

/// Contact and address fields for one end of the trip.
class _Stop {
  _Stop(this.type);

  /// 'pickup' or 'delivery'.
  final String type;
  final name = TextEditingController();
  final phone = TextEditingController();
  final place = AddressEntry();
  bool save = false;

  /// Name and phone came from the person's own profile, and nobody changed them.
  bool mine = false;

  /// The saved location this was filled from.
  SavedLocation? saved;

  String? get city => place.city;

  void clear() {
    name.clear();
    phone.clear();
    place.clear();
    save = false;
    mine = false;
    saved = null;
  }

  /// The person who books is the contact until they say otherwise.
  void useMe() {
    final me = AuthService.profile.value;
    if (me == null || name.text.isNotEmpty || phone.text.isNotEmpty) return;
    final number = tenDigits(me.phone ?? '');
    name.text = me.fullName?.trim() ?? '';
    phone.text = RegExp(r'^\d{10}$').hasMatch(number) ? number : '';
    mine = name.text.isNotEmpty || phone.text.isNotEmpty;
  }

  Map<String, dynamic> toJson() => {
    'name': name.text,
    'phone': phone.text,
    'mine': mine,
    'save': save,
    'address': place.address.text,
    'pincode': place.pincode.text,
    'city': place.city,
    'state': place.state,
    'place': place.placeId,
    'ask': place.askPincode,
    'details': place.details.text,
    if (saved case final l?) 'saved': l.toJson(),
  };

  void restore(Map<String, dynamic> j) {
    fill(
      name: j['name'] as String?,
      phone: j['phone'] as String?,
      address: j['address'] as String?,
      pincode: j['pincode'] as String?,
      city: j['city'] as String?,
      state: j['state'] as String?,
      placeId: j['place'] as String?,
      details: j['details'] as String?,
    );
    place.askPincode = j['ask'] == true;
    mine = j['mine'] == true;
    save = j['save'] == true;
    saved = switch (j['saved']) {
      final Map<String, dynamic> l => SavedLocation.fromJson(l),
      _ => null,
    };
  }

  void dispose() {
    name.dispose();
    phone.dispose();
    place.dispose();
  }

  /// What is wrong, by field. Each field goes through the check that saved
  /// locations use, with the others filled in.
  String? _check({
    String name = 'x',
    String phone = '0000000000',
    String? placeId = 'x',
    String? city = 'x',
    String pincode = '000000',
  }) => addressProblem(
    who: type,
    name: name,
    phone: phone,
    placeId: placeId,
    city: city,
    pincode: pincode,
  );

  Map<String, String> whereProblems() => {
    '$type address': ?_check(
      placeId: place.placeId,
      // Without a town Google only knows a state or the country.
      city: city,
    ),
    if (place.placeId != null)
      '$type pincode': ?_check(pincode: place.pincode.text),
  };

  Map<String, String> whoProblems() => {
    'name': ?_check(name: name.text),
    'phone': ?_check(phone: phone.text),
  };

  void fill({
    String? name,
    String? phone,
    String? address,
    String? pincode,
    String? city,
    String? state,
    String? placeId,
    String? details,
  }) {
    this.name.text = name ?? '';
    this.phone.text = phone ?? '';
    place
      ..address.text = address ?? ''
      ..pincode.text = pincode ?? ''
      ..city = city
      ..state = state
      ..placeId = placeId
      ..details.text = details ?? '';
  }

  void use(SavedLocation l) {
    saved = l;
    mine = false;
    name.text = l.contactName;
    phone.text = l.phone;
  }

  /// The person kept everything as the saved place had it.
  bool get _asSaved {
    final l = saved;
    return l != null &&
        l.placeId != null &&
        l.placeId == place.placeId &&
        l.contactName == name.text.trim() &&
        l.phone == phone.text.trim() &&
        l.address == place.address.text.trim() &&
        l.pincode == place.pincode.text.trim() &&
        (l.instructions ?? '') == (place.instructions ?? '');
  }

  /// This place in [all], when somebody changed it after it was chosen.
  SavedLocation? newerIn(List<SavedLocation> all) {
    if (!_asSaved) return null;
    final now = all.where((l) => l.id == saved!.id).firstOrNull;
    if (now?.placeId == null) return null;
    String says(SavedLocation l) => [
      l.placeId,
      l.contactName,
      l.phone,
      l.address,
      l.city,
      l.pincode,
      l.instructions ?? '',
    ].join('|');
    return says(now!) == says(saved!) ? null : now;
  }

  /// What to keep for next time, or null. A location saved by an older version
  /// gets its Google place, so it is looked up only once.
  SavedLocation? toSave() {
    final old = saved?.placeId == null ? saved : null;
    if (old == null && !save) return null;
    return SavedLocation(
      id: old?.id ?? newRequestKey(),
      label: old?.label ?? '${name.text.trim()}, $city',
      type: type,
      contactName: name.text.trim(),
      phone: phone.text.trim(),
      address: place.address.text.trim(),
      city: city!,
      pincode: place.pincode.text.trim(),
      placeId: place.placeId,
      instructions: place.instructions,
      state: place.state,
    );
  }
}

class _MCreateTabState extends State<MCreateTab> {
  static const _steps = ['Pickup', 'Delivery', 'Load', 'Truck'];

  final _goods = TextEditingController();
  final _units = TextEditingController();
  final _weight = TextEditingController();
  final _value = TextEditingController();
  final _eway = TextEditingController();

  /// The longest piece in feet: only for the suggestions, never sent.
  final _piece = TextEditingController();
  bool _suggest = false;
  final _dateText = TextEditingController();
  final _pickup = _Stop('pickup');
  final _delivery = _Stop('delivery');
  final _scroll = ScrollController();

  /// Marks fields, so that the first one with a problem can be scrolled to.
  final _marks = <String, GlobalKey>{};

  int _step = 0;
  String _loadType = 'part_load';
  String _packaging = 'Box';
  String? _truckId;
  DateTime? _pickupDate;

  /// Problems of the step on screen, by field.
  Map<String, String> _errors = {};

  /// Why it cannot be booked, and whether that is about weight. The link
  /// to the government rule is shown with a weight refusal.
  String? _refusal;
  bool _tooHeavy = false;
  bool _checking = false;

  int get _goodsValue => int.tryParse(_value.text) ?? 0;

  double get _weightKg {
    final kg = double.tryParse(_weight.text.trim()) ?? 0;
    return kg.isFinite ? kg : 0;
  }

  bool get _full => _loadType == 'full_load';

  /// As it was before anything was changed.
  late final Map<String, dynamic> _before;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(onHide: _keep);
    if (widget.editing ?? widget.again case final s?) {
      _fillFrom(s);
      if (widget.again != null) _newTrip();
      _before = _booking();
    } else {
      _pickup.useMe();
      _useStartingValues();
      _restore();
    }
  }

  // ── Kept on the phone ────────────────────────────────────
  /// The phone may close the app while it is in the background.
  late final AppLifecycleListener _life;

  /// Confirm was pressed for what is in the form. It must not come back as a
  /// new booking when the app is closed before the answer.
  bool _sent = false;

  Map<String, dynamic> _form() => {
    'pickup': _pickup.toJson(),
    'delivery': _delivery.toJson(),
    'goods': _goods.text,
    'units': _units.text,
    'weight': _weight.text,
    'value': _value.text,
    'eway': _eway.text,
    'packaging': _packaging,
    'load': _loadType,
    'truck': _truckId,
    'date': _pickupDate?.toIso8601String(),
  };

  void _keep() {
    final me = AuthService.profile.value;
    if (_ownPage || _sent || me == null || !_begun) return;
    BookingDraft.save(me.id, _form());
  }

  Future<void> _restore() async {
    final me = AuthService.profile.value;
    if (me == null) return;
    final asked = (
      widget.initialLoadType,
      widget.initialFrom,
      widget.initialTo,
    );
    final before = jsonEncode(_form());
    final kept = await BookingDraft.load(me.id);
    // What the person did meanwhile counts more.
    if (kept == null || !mounted || jsonEncode(_form()) != before) return;
    setState(() {
      try {
        _pickup.restore(kept['pickup'] as Map<String, dynamic>);
        _delivery.restore(kept['delivery'] as Map<String, dynamic>);
        _goods.text = kept['goods'] as String;
        _units.text = kept['units'] as String;
        _weight.text = kept['weight'] as String;
        _value.text = kept['value'] as String;
        _eway.text = kept['eway'] as String;
        _packaging = kept['packaging'] as String;
        _loadType = kept['load'] as String;
        _truckId = kept['truck'] as String?;
        _pickupDate = DateTime.tryParse(kept['date'] as String? ?? '');
        _dateText.text = switch (_pickupDate) {
          final d? => formatDate(d),
          null => '',
        };
      } catch (_) {
        _reset(); // From another version of the app.
      }
      // A trip asked for on the home page replaces only the addresses.
      _putStartingValues(asked.$1, asked.$2, asked.$3);
    });
  }

  /// A page of its own, not the tab: nothing of it is kept on the phone.
  bool get _ownPage => widget.editing != null || widget.again != null;

  /// What belongs to the old trip only.
  void _newTrip() {
    _eway.clear();
    _pickupDate = tomorrow();
    _dateText.text = formatDate(_pickupDate!);
  }

  void _fillFrom(ShipmentModel s) {
    String? known(String city) => city == '—' ? null : city;
    _pickup.fill(
      name: s.pickupContactName,
      phone: s.pickupContactPhone,
      address: s.pickupAddress,
      pincode: s.pickupPincode,
      city: known(s.pickupCity),
      state: s.pickupState,
      placeId: s.pickupPlaceId,
      details: s.pickupInstructions,
    );
    _delivery.fill(
      name: s.receiverName,
      phone: s.receiverPhone,
      address: s.receiverAddress,
      pincode: s.receiverPincode,
      city: known(s.receiverCity),
      state: s.receiverState,
      placeId: s.receiverPlaceId,
      details: s.receiverInstructions,
    );
    _goods.text = s.goodsDescription;
    _units.text = '${s.quantity ?? ''}';
    _weight.text = '${s.weight ?? ''}'.replaceFirst(RegExp(r'\.0$'), '');
    _value.text = '${s.goodsValue ?? ''}';
    _eway.text = s.ewayBill ?? '';
    _packaging = s.packagingType ?? 'Box';
    _loadType = s.loadTypeRequired ?? 'part_load';
    _truckId = s.truckTypeRequired;
    if (s.pickupDate case final date?) {
      _pickupDate = DateUtils.dateOnly(date);
      _dateText.text = formatDate(date);
    }
  }

  static const _parts = {
    'Pickup address': [
      'pickup_address',
      'pickup_city',
      'pickup_pincode',
      'pickup_place_id',
      'pickup_instructions',
    ],
    'Pickup contact': ['pickup_contact_name', 'pickup_contact_phone'],
    'Pickup date': ['pickup_date'],
    'Delivery address': [
      'receiver_address',
      'receiver_city',
      'receiver_pincode',
      'receiver_place_id',
      'receiver_instructions',
    ],
    'Receiver': ['receiver_name', 'receiver_phone'],
    'Goods': ['goods_description', 'packaging_type'],
    'Units': ['quantity'],
    'Weight': ['weight'],
    'Goods value': ['goods_value'],
    'E-way bill': ['eway_bill'],
    'Truck': ['load_type_required', 'truck_type_required'],
  };

  /// What the person changed, in the words of the form.
  List<String> _changed(Map<String, dynamic> now) => [
    for (final MapEntry(key: name, value: fields) in _parts.entries)
      if (fields.any((f) => now[f] != _before[f])) name,
  ];

  /// Off the page of a booking that is being changed.
  Future<void> _leave() async {
    if (_checking) return;
    if (_changed(_booking()).isNotEmpty) {
      final leave = await confirmSheet(
        context,
        title: 'Leave without saving?',
        body: widget.again == null
            ? 'Your changes to this booking will be lost.'
            : 'Nothing is booked yet, and your changes will be lost.',
        stay: 'Stay',
        go: 'Leave',
      );
      if (!leave) return;
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  void didUpdateWidget(covariant MCreateTab old) {
    super.didUpdateWidget(old);
    if (widget.initialLoadType != old.initialLoadType ||
        widget.initialFrom != old.initialFrom ||
        widget.initialTo != old.initialTo) {
      _useStartingValues();
    }
  }

  @override
  void dispose() {
    _life.dispose();
    for (final c in [
      _goods,
      _units,
      _weight,
      _value,
      _eway,
      _piece,
      _dateText,
    ]) {
      c.dispose();
    }
    _pickup.dispose();
    _delivery.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ── Filling in ───────────────────────────────────────────
  void _useStartingValues() {
    final type = widget.initialLoadType;
    if (type == null &&
        widget.initialFrom == null &&
        widget.initialTo == null) {
      return;
    }
    _putStartingValues(type, widget.initialFrom, widget.initialTo);
    // From the top, so that every step is checked against the new values.
    _step = 0;
    _errors = {};
    _refusal = null;
    // Off the address again: coming back to this tab must not undo changes,
    // and asking for the same trip twice must work twice.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final router = GoRouter.maybeOf(context);
      if (router?.state.uri.path == '/m/create') router!.go('/m/create');
    });
  }

  void _putStartingValues(String? type, String? from, String? to) {
    if (type == 'part_load' || type == 'full_load') {
      _loadType = type!;
      if (!_full) _truckId = null;
    }
    for (final (stop, asked) in [(_pickup, from), (_delivery, to)]) {
      final wanted = asked?.trim() ?? '';
      if (wanted.isEmpty) continue;
      final city = kCities.keys
          .where((c) => c.toLowerCase() == wanted.toLowerCase())
          .firstOrNull;
      if (city != null && city == stop.city) continue;
      // An address in another city does not belong to this trip.
      stop.place.clear();
      stop.saved = null;
      stop.place.city = city;
    }
  }

  Future<void> _chooseAddress(_Stop stop) async {
    final picked = await stop.place.choose(context, stop.type, showSaved: true);
    if (picked == null || !mounted) return;
    // A contact that the person typed is never replaced by one they did not
    // choose.
    final free =
        stop.mine ||
        (stop.name.text.trim().isEmpty && stop.phone.text.trim().isEmpty);
    final from = picked.saved ?? (free ? picked.known : null);
    setState(() {
      stop.saved = from;
      if (from != null) {
        stop.use(from);
        stop.place.use(picked, from: from);
        stop.save = false;
      }
      _errors = {};
      _refusal = null;
    });
  }

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final earlier = _pickupDate;
    final date = await showDatePicker(
      context: context,
      // The form can stay open past midnight.
      initialDate: earlier == null || earlier.isBefore(today) ? today : earlier,
      firstDate: today,
      lastDate: today.add(const Duration(days: 90)),
    );
    if (date != null && mounted) {
      setState(() {
        _pickupDate = date;
        _dateText.text = formatDate(date);
        _errors.remove('date');
      });
    }
  }

  void _setLoadType(String type) => setState(() {
    _loadType = type;
    if (type == 'part_load') _truckId = null;
    _errors = {};
    _refusal = null;
  });

  /// Redraws the bar at the bottom and takes the red off [field].
  void _typed(String field) => setState(() {
    _errors.remove(field);
    _refusal = null;
  });

  // ── Checking and moving on ───────────────────────────────
  Map<String, String> _problems(int step) {
    switch (step) {
      case 0:
        final today = DateUtils.dateOnly(DateTime.now());
        return {
          ..._pickup.whereProblems(),
          ..._pickup.whoProblems(),
          if (_pickupDate == null)
            'date': 'Choose a pickup date.'
          else if (_pickupDate!.isBefore(today))
            'date': 'The pickup date has passed. Choose a new one.',
        };
      case 1:
        return {
          ..._delivery.whereProblems(),
          if (_delivery.place.placeId != null &&
              _delivery.place.placeId == _pickup.place.placeId)
            'delivery address':
                'This is the pickup address. Choose where the goods go.',
          ..._delivery.whoProblems(),
        };
      case 2:
        final units = int.tryParse(_units.text.trim()) ?? 0;
        return {
          if (_goods.text.trim().isEmpty) 'goods': 'Describe the goods.',
          if (units < 1 || units > kMaxPackages)
            'units': 'Enter between 1 and $kMaxPackages units.',
          if (_weightKg <= 0)
            'weight': 'Enter the total weight in kg.'
          else if (partLoadOverweightReason(_weightKg) != null)
            'weight': 'Too heavy for one truck.',
          if (_goodsValue < 1)
            'value': 'Enter what the goods are worth.'
          else if (_goodsValue > 1000000000)
            'value': 'Enter at most ₹100 crore.',
          if (_eway.text.isNotEmpty && _eway.text.length != 12)
            'eway': 'An e-way bill number has 12 digits.',
        };
      default:
        return {if (_full && _truckId == null) 'truck': 'Choose a truck.'};
    }
  }

  void _goTo(int step) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _step = step;
      _errors = {};
      _refusal = null;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _keep();
  }

  void _back() {
    if (_step > 0 && !_checking) _goTo(_step - 1);
  }

  /// Shows what is wrong on [step] and goes there. True when all is well.
  bool _passes(int step) {
    final problems = _problems(step);
    if (problems.isEmpty) return true;
    if (step != _step) _goTo(step);
    setState(() => _errors = problems);
    _show(problems.keys.first);
    return false;
  }

  /// Scrolls to a field after the next frame.
  void _show(String field) => WidgetsBinding.instance.addPostFrameCallback((_) {
    final at = _marks['$_step $field']?.currentContext;
    if (at == null || !at.mounted) return;
    Scrollable.ensureVisible(
      at,
      alignment: .2,
      duration: F1Motion.of(at, F1Motion.page),
      curve: F1Motion.curve,
    );
  });

  Future<void> _next() async {
    if (_checking || !_passes(_step)) return;
    if (_step < 3) return _goTo(_step + 1);
    if (await _checkLoadType() && mounted && _step == 3) return _review();
  }

  /// Warns when the weight suits the other booking type better.
  /// Returns true to carry on with the current choice.
  Future<bool> _checkLoadType() async {
    final better = _weightKg < kFullLoadThresholdKg ? 'part_load' : 'full_load';
    if (better == _loadType) return true;
    String name(String t) => t == 'full_load' ? 'full truck' : 'part load';
    final keep = await showF1Sheet<bool>(
      Navigator.of(context, rootNavigator: true).context,
      title: better == 'full_load'
          ? 'Full truck may suit this better'
          : 'Part load may suit this better',
      builder: (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(
            '${formatKg(_weightKg)} usually travels as ${name(better)}. '
            'You have chosen ${name(_loadType)}.',
            style: F1Text.body.copyWith(color: F1Colors.ink2),
          ),
          const SizedBox(height: 4),
          F1Button(
            'Switch to ${name(better)}',
            onPressed: () => Navigator.pop(sheet, false),
          ),
          F1Button(
            'Keep ${name(_loadType)}',
            kind: F1ButtonKind.ghost,
            onPressed: () => Navigator.pop(sheet, true),
          ),
        ],
      ),
    );
    if (keep == false && mounted) _setLoadType(better);
    return keep ?? false;
  }

  Map<String, dynamic> _booking() => {
    'goods_description': _goods.text.trim(),
    'quantity': int.tryParse(_units.text.trim()),
    'packaging_type': _packaging,
    'weight': _weightKg,
    'goods_value': _goodsValue,
    'eway_bill': _eway.text.isEmpty ? null : _eway.text,
    'pickup_contact_name': _pickup.name.text.trim(),
    'pickup_contact_phone': _pickup.phone.text.trim(),
    'pickup_address': _pickup.place.address.text.trim(),
    'pickup_place_id': _pickup.place.placeId,
    'pickup_city': _pickup.city,
    'pickup_state': _pickup.place.state,
    'pickup_pincode': _pickup.place.pincode.text.trim(),
    'pickup_date': _pickupDate?.toIso8601String(),
    'pickup_instructions': _pickup.place.instructions,
    'receiver_name': _delivery.name.text.trim(),
    'receiver_phone': _delivery.phone.text.trim(),
    'receiver_address': _delivery.place.address.text.trim(),
    'receiver_place_id': _delivery.place.placeId,
    'receiver_instructions': _delivery.place.instructions,
    'receiver_city': _delivery.city,
    'receiver_state': _delivery.place.state,
    'receiver_pincode': _delivery.place.pincode.text.trim(),
    'load_type_required': _loadType,
    'truck_type_required': _truckId,
  };

  Future<void> _review() async {
    // Every step again: the day may have changed since the first one.
    for (var step = 0; step < 4; step++) {
      if (!_passes(step)) return;
    }
    // Built before the page opens: the form is cleared while it closes.
    final booking = _booking();
    final old = widget.editing;
    final changed = old == null ? const <String>[] : _changed(booking);
    if (old != null && changed.isEmpty) {
      return showF1Toast(context, 'Nothing is different yet.');
    }
    final BookingQuote quote;
    setState(() {
      _checking = true;
      _refusal = null;
    });
    try {
      if (old == null) {
        quote = await industryRepository.quoteBooking(booking);
        // Another owner may have checked the company by now.
        if (AuthService.profile.value?.company.reviewed == false) {
          await AuthService.refreshCompany().catchError((_) {});
        }
      } else {
        // Both at once: whether it may still be changed, and the new details.
        final ShipmentModel? now;
        (quote, now) = await together(
          industryRepository.quoteBooking(booking),
          industryRepository.getShipment(old.id),
        );
        final refusal = now == null || !now.canEdit
            ? const RepositoryException(
                RepositoryException.invalidStatus,
                'A booking can be changed until a transporter has it.',
              )
            : now.editedAt != old.editedAt
            ? const RepositoryException(
                RepositoryException.changed,
                'Somebody else changed it while you had it open. These are '
                'the new details.',
              )
            : null;
        if (refusal != null) {
          if (mounted) Navigator.pop(context, refusal);
          return;
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _refusal = errorMessage(e);
          _tooHeavy =
              e is RepositoryException &&
              e.code == RepositoryException.overWeight;
        });
        _show('refusal');
      }
      return;
    } finally {
      if (mounted) setState(() => _checking = false);
    }
    if (!mounted) return;
    if (old == null && !await companyChecked(context)) return;
    if (!mounted) return;
    final root = Navigator.of(context, rootNavigator: true);
    final result = await root.push<Object>(
      MaterialPageRoute(
        builder: (_) => MBookingReviewScreen(
          quote: quote,
          booking: booking,
          editing: old,
          changed: changed,
          recheck: _ownPage
              ? null
              : () {
                  _sent = true;
                  BookingDraft.clear();
                  return _newerPlaces(booking);
                },
        ),
      ),
    );
    if (_ownPage) {
      if (result != null && mounted) Navigator.pop(context, result);
      return;
    }
    _sent = false;
    final shipment = result as ShipmentModel?;
    if (shipment == null || !mounted) return; // Went back to edit.
    final toSave = [?_pickup.toSave(), ?_delivery.toSave()];
    // Cleared and left at once: a filled form could be booked a second time
    // while the locations are being saved.
    _reset();
    context.go('/m/confirm', extra: shipment);
    List<SavedLocation>? saved; // Asked once for both.
    for (final location in toSave) {
      try {
        // The same place and person are not kept twice.
        saved ??= await industryRepository.listLocations();
        final known = saved.any(
          (l) =>
              l.type == location.type &&
              l.placeId == location.placeId &&
              l.phone == location.phone,
        );
        if (!known) await industryRepository.saveLocation(location);
      } catch (e, s) {
        noteError(e, stack: s, what: 'save_location');
        // The booking is made; only the shortcut for next time is missing.
        if (root.mounted) {
          showF1Toast(
            root.context,
            'Booked, but the ${location.type} location was not saved.',
          );
        }
      }
    }
  }

  /// Somebody may have corrected a saved place after it was chosen. The booking
  /// with the new details, checked again, or null when all is as it was.
  Future<NewerBooking?> _newerPlaces(Map<String, dynamic> booking) async {
    if (!_pickup._asSaved && !_delivery._asSaved) return null;
    final List<SavedLocation> all;
    try {
      all = await industryRepository.listLocations().timeout(
        const Duration(seconds: 3),
      );
    } catch (_) {
      return null; // Booking does not stop for this.
    }
    final newer = {
      for (final stop in [_pickup, _delivery]) stop: ?stop.newerIn(all),
    };
    if (newer.isEmpty) return null;
    final next = {...booking};
    newer.forEach((stop, l) {
      final end = stop == _pickup ? 'pickup' : 'receiver';
      final contact = stop == _pickup ? 'pickup_contact' : 'receiver';
      next.addAll({
        '${contact}_name': l.contactName,
        '${contact}_phone': l.phone,
        '${end}_address': l.address,
        '${end}_place_id': l.placeId,
        '${end}_city': l.city,
        '${end}_state': l.state,
        '${end}_pincode': l.pincode,
        '${end}_instructions': l.instructions,
      });
    });
    final quote = await industryRepository.quoteBooking(next);
    if (mounted) {
      setState(() {
        newer.forEach((stop, l) {
          stop
            ..use(l)
            ..place.use(
              PickedPlace(
                placeId: l.placeId!,
                address: l.address,
                pincode: l.pincode,
                city: l.city,
                state: l.state,
                saved: l,
              ),
            );
        });
      });
    }
    return (
      booking: next,
      quote: quote,
      names: [for (final l in newer.values) l.label],
    );
  }

  void _reset() {
    for (final c in [
      _goods,
      _units,
      _weight,
      _value,
      _eway,
      _piece,
      _dateText,
    ]) {
      c.clear();
    }
    _pickup.clear();
    _delivery.clear();
    _pickup.useMe();
    BookingDraft.clear();
    _truckId = null;
    _pickupDate = null;
    _packaging = 'Box';
    _suggest = false;
    _goTo(0);
  }

  /// Something is filled in, so there is something to clear.
  bool get _begun =>
      !_ownPage &&
      (_truckId != null ||
          _pickupDate != null ||
          [
            for (final c in [_goods, _units, _weight, _value, _eway]) c.text,
            for (final stop in [_pickup, _delivery]) ...[
              stop.city ?? '',
              if (!stop.mine) ...[stop.name.text, stop.phone.text],
            ],
          ].any((text) => text.trim().isNotEmpty));

  Future<void> _askReset() async {
    final clear = await confirmSheet(
      context,
      title: 'Clear the form?',
      body: 'Everything you filled in here will be removed.',
      stay: 'Keep it',
      go: 'Clear',
    );
    if (clear && mounted) _reset();
  }

  // ── The page ─────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // With little room, the header scrolls away with the page.
    final cramped = media.size.height < 640 || media.textScaler.scale(10) > 13;
    final page = Padding(
      padding: const EdgeInsets.fromLTRB(
        F1Space.gutter,
        20,
        F1Space.gutter,
        32,
      ),
      child: _StepIn(
        key: ValueKey(_step),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...switch (_step) {
              0 => _from(),
              1 => _to(),
              2 => _load(),
              _ => _truck(),
            },
            if (_begun) ...[
              const SizedBox(height: 24),
              F1Button(
                'Clear the form',
                kind: F1ButtonKind.ghost,
                small: true,
                onPressed: _checking ? null : _askReset,
              ),
            ],
          ],
        ),
      ),
    );
    return _PhoneBack(
      onBack: _step > 0
          ? _back
          : _ownPage
          ? _leave
          : null,
      child: Scaffold(
        backgroundColor: F1Colors.background,
        body: Column(
          children: [
            if (cramped)
              Container(height: media.padding.top, color: F1Colors.navy)
            else
              _header(),
            Expanded(
              child: SingleChildScrollView(
                controller: _scroll,
                child: cramped
                    ? Column(
                        children: [
                          MediaQuery.removePadding(
                            context: context,
                            removeTop: true,
                            child: _header(),
                          ),
                          page,
                        ],
                      )
                    : page,
              ),
            ),
            _bar(),
          ],
        ),
      ),
    );
  }

  Widget _header() => F1Header.bar(
    title: switch (widget.editing) {
      final s? => 'Change ${s.displayCode}',
      null => widget.again == null ? 'New shipment' : 'Book this again',
    },
    onBack: _ownPage ? _leave : null,
    subtitle: 'Step ${_step + 1} of 4 · ${_steps[_step]}',
    child: Stack(
      children: [
        F1Road(stops: _steps, index: _step, onNavy: true),
        // Steps already done can be tapped to go back to them.
        Positioned.fill(
          left: 16,
          right: 16,
          child: Row(
            children: [
              for (final (i, name) in _steps.indexed)
                Expanded(
                  child: i < _step
                      ? Semantics(
                          button: true,
                          label: 'Back to $name',
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: _checking ? null : () => _goTo(i),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _bar() {
    final from = _pickup.city, to = _delivery.city;
    final units = int.tryParse(_units.text.trim());
    final truck = kTruckCatalogue.where((t) => t['id'] == _truckId).firstOrNull;
    final weight = _weightKg > 0 ? formatKg(_weightKg) : null;
    final load = [
      ?weight,
      if (units != null) '$units ${units == 1 ? 'unit' : 'units'}',
    ].join(' · ');
    final (title, sub) = switch (_step) {
      0 || 1 => (
        from == null && to == null
            ? 'Your route'
            : '${from ?? '…'} → ${to ?? '…'}',
        'Pickup and delivery',
      ),
      2 => (
        _goods.text.trim().isEmpty ? 'Your goods' : _goods.text.trim(),
        load.isEmpty ? 'Weight and units' : load,
      ),
      _ when !_full => ('Part load', load),
      _ when truck == null => ('Full truck', 'Choose a truck'),
      _ => (
        _truckName(truck).join(', '),
        '$weight · '
            '${(_weightKg / (truck['cap_kg'] as int) * 100).round()}% full',
      ),
    };
    return F1ActionBar(
      title: title,
      sub: sub,
      onBack: _step == 0 ? null : _back,
      // The tab bar sits underneath, except when a booking is changed.
      safeBottom: _ownPage,
      action: F1Button.go(
        _step == 3 ? 'Review' : 'Next',
        expand: false,
        loading: _checking,
        onPressed: _next,
      ),
    );
  }

  /// `Open · 17ft` in the catalogue is `Open truck` and `17 ft` here.
  static List<String> _truckName(Map<String, dynamic> truck) {
    final [name, ...size] = (truck['name'] as String).split(' · ');
    return [
      name == 'Open' ? 'Open truck' : name,
      for (final s in size) s.replaceFirst('ft', ' ft'),
    ];
  }

  // ── Pieces the steps share ───────────────────────────────
  Widget _ask(String question) => Padding(
    padding: const EdgeInsets.only(bottom: F1Space.s32),
    child: Semantics(header: true, child: Text(question, style: F1Text.ask)),
  );

  Widget _mark(String field, Widget child) => KeyedSubtree(
    key: _marks.putIfAbsent('$_step $field', GlobalKey.new),
    child: child,
  );

  Widget _field(
    String field,
    String label,
    TextEditingController controller, {
    String? placeholder,
    String? hint,
    String? prefix,
    String? unit,
    TextInputType? keyboard,
    List<TextInputFormatter>? only,
    int? maxLength,
    bool last = false,
    VoidCallback? onTap,
    VoidCallback? onChanged,
  }) => _mark(
    field,
    F1Field(
      label: label,
      controller: controller,
      placeholder: placeholder,
      hint: hint,
      error: _errors[field],
      prefix: prefix,
      unit: unit,
      keyboardType: keyboard,
      inputFormatters: only,
      maxLength: maxLength,
      textInputAction: last ? TextInputAction.done : TextInputAction.next,
      readOnly: onTap != null,
      onTap: onTap,
      trailing: onTap == null
          ? null
          : const Padding(
              padding: EdgeInsets.only(right: 16),
              child: F1Icon(F1Icons.chevron, size: 18, color: F1Colors.ink3),
            ),
      onChanged: (_) {
        onChanged?.call();
        _typed(field);
      },
    ),
  );

  /// What Google did not know about the chosen place.
  Widget _extras(_Stop stop) => _mark(
    '${stop.type} pincode',
    AddressExtras(
      entry: stop.place,
      type: stop.type,
      pincodeError: _errors['${stop.type} pincode'],
      onChanged: () => _typed('${stop.type} pincode'),
    ),
  );

  Widget _address(_Stop stop, String label) => _mark(
    '${stop.type} address',
    AddressField(
      label: label,
      entry: stop.place,
      placeholder: stop.city == null
          ? 'Choose ${stop.type} address'
          : 'Choose address in ${stop.city}',
      error: _errors['${stop.type} address'],
      onTap: () => _chooseAddress(stop),
    ),
  );

  Widget _name(_Stop stop, String label) => _field(
    'name',
    label,
    stop.name,
    placeholder: 'Full name',
    hint: stop.mine
        ? 'From your profile. Change it if somebody else hands over the goods.'
        : null,
    onChanged: () => stop.mine = false,
  );

  Widget _phone(_Stop stop, {bool last = false}) => _field(
    'phone',
    'Phone',
    stop.phone,
    prefix: '+91',
    placeholder: '10-digit number',
    keyboard: TextInputType.phone,
    only: const [PhoneFormatter()],
    last: last,
    onChanged: () => stop.mine = false,
  );

  Widget _saveCheck(_Stop stop, String label) => F1Check(
    label: label,
    value: stop.save,
    onChanged: (v) => setState(() => stop.save = v),
  );

  static const _gap = SizedBox(height: 16);

  // ── Step 1: Pickup ───────────────────────────────────────
  List<Widget> _from() => [
    _ask('Where do we pick it up?'),
    _address(_pickup, 'Pickup address'),
    _extras(_pickup),
    _gap,
    AddressDetailsField(_pickup.place),
    _gap,
    _name(_pickup, 'Contact name'),
    _gap,
    _phone(_pickup),
    _gap,
    _field(
      'date',
      'Pickup date',
      _dateText,
      placeholder: 'Choose a date',
      onTap: _pickDate,
    ),
    if (_pickup.saved == null && !_ownPage) ...[
      _gap,
      _saveCheck(_pickup, 'Save this pickup location'),
    ],
  ];

  // ── Step 2: Delivery ─────────────────────────────────────
  List<Widget> _to() => [
    _ask('Where is it going?'),
    _address(_delivery, 'Delivery address'),
    _extras(_delivery),
    _gap,
    AddressDetailsField(_delivery.place),
    _gap,
    _name(_delivery, 'Receiver name'),
    _gap,
    _phone(_delivery, last: true),
    if (_delivery.saved == null && !_ownPage) ...[
      _gap,
      _saveCheck(_delivery, 'Save this receiver'),
    ],
  ];

  // ── Step 3: Load ─────────────────────────────────────────
  List<Widget> _load() {
    final tooHeavy = partLoadOverweightReason(_weightKg);
    return [
      _ask('What are you sending?'),
      _field(
        'goods',
        'Goods',
        _goods,
        placeholder: 'e.g. Electronic components',
      ),
      _gap,
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Expanded(
            child: _field(
              'units',
              'Units',
              _units,
              placeholder: '0',
              keyboard: TextInputType.number,
              only: [FilteringTextInputFormatter.digitsOnly],
            ),
          ),
          Expanded(
            child: _field(
              'weight',
              'Total weight',
              _weight,
              placeholder: '0',
              unit: 'kg',
              keyboard: const TextInputType.numberWithOptions(decimal: true),
              only: [FilteringTextInputFormatter.allow(RegExp('[0-9.]'))],
              last: true,
              // Another weight may not fit the truck that was chosen.
              onChanged: () => _truckId = null,
            ),
          ),
        ],
      ),
      if (tooHeavy != null) ...[
        _gap,
        F1Notice(
          title: 'Too heavy for one truck',
          body: tooHeavy,
          kind: F1NoticeKind.error,
        ),
        const WeightRuleLink(),
      ],
      _gap,
      _field(
        'value',
        'Value of the goods',
        _value,
        placeholder: 'As on your invoice',
        prefix: '₹',
        keyboard: TextInputType.number,
        only: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(10),
        ],
      ),
      _gap,
      _field(
        'eway',
        'E-way bill number (if you have it)',
        _eway,
        placeholder: '12 digits',
        keyboard: TextInputType.number,
        only: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(12),
        ],
        last: true,
      ),
      if (_goodsValue > 50000 && _eway.text.isEmpty) ...[
        _gap,
        const F1Notice(
          title: 'You may need an e-way bill',
          body:
              'Goods worth more than ₹50,000 usually need one. Make it on the '
              'government e-way bill website and give it to the driver at '
              'pickup.',
          kind: F1NoticeKind.warn,
        ),
      ],
      const SizedBox(height: 20),
      Text('Packaging', style: F1Text.label),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final p in const ['Box', 'Pallet', 'Bag', 'Drum', 'Other'])
            F1ChoicePill(
              label: p,
              selected: p == _packaging,
              onTap: () => setState(() => _packaging = p),
            ),
        ],
      ),
    ];
  }

  // ── Step 4: Truck ────────────────────────────────────────
  List<Widget> _truck() {
    final kg = _weightKg;
    final partBest = kg < kFullLoadThresholdKg;
    final apart = formatKg((kg - kFullLoadThresholdKg).abs());
    final limit = formatKg(kFullLoadThresholdKg);
    final fill = (kg / kFullLoadThresholdKg).clamp(0.0, 1.0);
    String verdict({required bool best, required String otherwise}) => best
        ? 'Best fit'
        : _bothWork(kg)
        ? 'Also works'
        : otherwise;
    return [
      _ask('How should it travel?'),
      F1TruckCard(
        picture: const CargoTruck(full: false),
        title: 'Part load',
        sub: 'Share a truck with other goods',
        fits: partBest ? true : null,
        fill: fill,
        verdict: verdict(best: partBest, otherwise: '$apart above'),
        detail: 'Up to $limit',
        selected: !_full,
        onTap: () => _setLoadType('part_load'),
      ),
      const SizedBox(height: 12),
      F1TruckCard(
        picture: const CargoTruck(full: true),
        title: 'Full truck',
        sub: 'The whole truck, only your goods',
        fits: partBest ? null : true,
        fill: fill,
        verdict: verdict(best: !partBest, otherwise: '$apart short'),
        detail: 'From $limit',
        selected: _full,
        onTap: () => _setLoadType('full_load'),
      ),
      if (_bothWork(kg)) ...[
        const SizedBox(height: 12),
        Text(
          'Both work for ${formatKg(kg)}. Part load can cost less. A full '
          'truck is only yours and can be faster.',
          style: F1Text.sub,
        ),
      ],
      if (_full) ..._truckList(kg),
      if (_refusal != null) ...[
        _gap,
        _mark(
          'refusal',
          F1Notice(
            title: 'We could not check this booking',
            body: _refusal,
            kind: F1NoticeKind.error,
          ),
        ),
        if (_tooHeavy) const WeightRuleLink(),
      ],
    ];
  }

  List<Widget> _truckList(double kg) {
    final trucks = [
      for (final t in kTruckCatalogue)
        if (t['cat'] == 'full_load')
          (
            truck: t,
            load: TruckLoadStatus(capacityKg: t['cap_kg'] as int, weightKg: kg),
          ),
    ];
    // Trucks that can take it first, the smallest at the top.
    trucks.sort((a, b) {
      if (a.load.isOver != b.load.isOver) return a.load.isOver ? 1 : -1;
      return a.load.capacityKg.compareTo(b.load.capacityKg);
    });
    final ft = int.tryParse(_piece.text) ?? 0;
    final suggested = _suggest ? suggestTrucks(kg, ft) : null;
    final others = suggested == null
        ? trucks
        : [
            for (final t in trucks)
              if (!suggested.any((s) => s.truck == t.truck)) t,
          ];
    return [
      const SizedBox(height: F1Space.s32),
      _mark('truck', const F1ListHead('Choose a truck')),
      if (_errors['truck'] case final wrong?) ...[
        _Wrong(wrong),
        const SizedBox(height: 12),
      ],
      F1Button(
        _suggest ? 'Back to the truck list' : 'See suggested trucks',
        kind: F1ButtonKind.soft,
        small: true,
        onPressed: () => setState(() => _suggest = !_suggest),
      ),
      const SizedBox(height: 16),
      if (suggested != null) ...[
        _field(
          'piece',
          'Longest piece (if you know it)',
          _piece,
          placeholder: '0',
          hint: 'Helps us leave out trucks that are too short.',
          unit: 'ft',
          keyboard: TextInputType.number,
          only: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(2),
          ],
          last: true,
          onChanged: () => setState(() {}),
        ),
        _gap,
        Text('Suggested for your load', style: F1Text.label),
        const SizedBox(height: 12),
        if (suggested.isEmpty)
          Text(
            'No truck in our list fits this load. Check the weight and the '
            'longest piece, or write to support@fleet1.in.',
            style: F1Text.sub,
          ),
        for (final (i, (:truck, :why)) in suggested.indexed) ...[
          if (i > 0) const SizedBox(height: 12),
          _truckCard(
            truck,
            TruckLoadStatus(capacityKg: truck['cap_kg'] as int, weightKg: kg),
            best: i == 0,
            why: why,
          ),
        ],
        _gap,
        Text('Other trucks', style: F1Text.label),
        const SizedBox(height: 12),
      ],
      if (others.any((t) => t.load.isOver)) ...[
        Text(
          'Red trucks are too small for this weight. Tap one to see why.',
          style: F1Text.sub,
        ),
        const SizedBox(height: 12),
      ],
      for (final (i, (:truck, :load)) in others.indexed) ...[
        if (i > 0) const SizedBox(height: 12),
        _truckCard(
          truck,
          load,
          best: !_suggest && i == 0 && !load.isOver,
          short: _suggest && truckLengthFt(truck) < ft,
        ),
      ],
    ];
  }

  Widget _truckCard(
    Map<String, dynamic> truck,
    TruckLoadStatus load, {
    required bool best,
    bool short = false,
    String? why,
  }) {
    final id = truck['id'] as String;
    final [name, ...size] = _truckName(truck);
    final apart = formatKg((load.capacityKg - load.loadKg).abs());
    final card = F1TruckCard(
      picture: TruckAssetImage(asset: truckImage(id)),
      title: name,
      tag: best ? 'Best fit' : null,
      sub: [
        [...size, 'carries about ${formatKg(load.capacityKg)}'].join(' · '),
        ?why,
      ].join('\n'),
      fits: load.isOver
          ? false
          : short
          ? null
          : true,
      fill: load.loadKg / load.capacityKg,
      verdict: load.isOver
          ? 'Over limit'
          : short
          ? 'Too short'
          : 'Under limit',
      detail: load.isOver ? '$apart over' : '$apart spare',
      selected: id == _truckId,
      onTap: () => setState(() {
        _truckId = id;
        _errors.remove('truck');
      }),
    );
    if (!load.isOver) return card;
    return GestureDetector(
      onTap: () {
        HapticFeedback.heavyImpact();
        showOverweight(context, overweightReason(truck, _weightKg)!);
      },
      child: card,
    );
  }
}

/// A problem with a choice, in the same look as under a text field.
class _Wrong extends StatelessWidget {
  const _Wrong(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Semantics(
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          const F1Icon(F1Icons.alert, size: 18, color: F1Colors.red),
          Expanded(
            child: Text(text, style: F1Text.sub.copyWith(color: F1Colors.red)),
          ),
        ],
      ),
    ),
  );
}

/// Takes the phone's own back button while [onBack] is given.
class _PhoneBack extends StatelessWidget {
  const _PhoneBack({required this.onBack, required this.child});
  final VoidCallback? onBack;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // [PopScope] tells the phone that there is something to go back to, but
    // the router never asks it on the first page of a tab.
    final page = PopScope(
      canPop: onBack == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) onBack?.call();
      },
      child: child,
    );
    return BackButtonListener(
      onBackButtonPressed: () async {
        final here = GoRouter.of(context).state.uri.path == '/m/create';
        // A sheet or the review page on top goes first.
        final covered = Navigator.of(context, rootNavigator: true).canPop();
        if (onBack == null || !here || covered) return false;
        onBack!();
        return true;
      },
      child: page,
    );
  }
}

/// Slides a step in when it opens.
class _StepIn extends StatelessWidget {
  const _StepIn({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween(begin: 0.0, end: 1.0),
    duration: F1Motion.of(context, F1Motion.page),
    curve: F1Motion.curve,
    builder: (_, value, child) => Opacity(
      opacity: value.clamp(0, 1),
      child: Transform.translate(
        offset: Offset(24 * (1 - value), 0),
        child: child,
      ),
    ),
    child: child,
  );
}
