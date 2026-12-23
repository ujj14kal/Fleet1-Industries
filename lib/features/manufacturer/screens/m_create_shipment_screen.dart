import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/models/industry_models.dart';
import '../../../core/models/shipment_model.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/repositories/request_key.dart';
import '../../../shared/constants/cities.dart';
import '../../../shared/constants/truck_catalogue.dart';
import '../../../shared/constants/weight_limits.dart';
import '../../../shared/widgets/custom_text_field.dart';
import '../../../shared/widgets/fleet1_app_bar.dart';
import '../../../shared/widgets/industry_widgets.dart';
import '../../../shared/widgets/list_tools.dart';
import '../../../shared/widgets/location_form_sheet.dart';
import '../../../shared/widgets/place_search.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/truck_asset_image.dart';
import '../../../shared/widgets/truck_load_status.dart';
import '../../../shared/widgets/weight_rule_link.dart';
import 'm_booking_review_screen.dart';

/// Every package gets its own QR tag, so keep one booking to a sane size.
const kMaxPackages = 1000;

class MCreateTab extends StatefulWidget {
  final String? initialLoadType;
  const MCreateTab({super.key, this.initialLoadType});
  @override
  State<MCreateTab> createState() => _MCreateTabState();
}

/// Contact and address fields for one end of the trip.
class _Stop {
  final name = TextEditingController();
  final phone = TextEditingController();
  final address = TextEditingController();
  final pincode = TextEditingController();
  String? city;
  bool save = false;

  List<TextEditingController> get controllers => [
    name,
    phone,
    address,
    pincode,
  ];

  void fill(SavedLocation l) {
    name.text = l.contactName;
    phone.text = l.phone;
    address.text = l.address;
    pincode.text = l.pincode;
    city = kCities.containsKey(l.city) ? l.city : null;
    save = false;
  }

  void clear() {
    for (final c in controllers) {
      c.clear();
    }
    city = null;
    save = false;
  }

  String? problem(String who) => addressProblem(
    who: who,
    name: name.text,
    phone: phone.text,
    address: address.text,
    city: city,
    pincode: pincode.text,
  );
}

class _MCreateTabState extends State<MCreateTab> {
  final _goods = TextEditingController();
  final _packages = TextEditingController();
  final _weight = TextEditingController();
  final _instructions = TextEditingController();
  final _pickup = _Stop();
  final _delivery = _Stop();
  final _scroll = ScrollController();

  String _loadType = 'part_load';
  String _packaging = 'Box';
  String? _truckId;
  DateTime? _pickupDate;
  String? _error;

  /// The refusal is about weight, so the link to the rule is shown with it.
  bool _tooHeavy = false;
  List<SavedLocation> _saved = [];

  double get _weightKg {
    final kg = double.tryParse(_weight.text.trim()) ?? 0;
    return kg.isFinite ? kg : 0;
  }

  @override
  void initState() {
    super.initState();
    _loadType = widget.initialLoadType ?? 'part_load';
    _loadSaved();
  }

  @override
  void didUpdateWidget(covariant MCreateTab old) {
    super.didUpdateWidget(old);
    final type = widget.initialLoadType;
    if (type != null && type != old.initialLoadType) _loadType = type;
  }

  @override
  void dispose() {
    for (final c in [
      _goods,
      _packages,
      _weight,
      _instructions,
      ..._pickup.controllers,
      ..._delivery.controllers,
    ]) {
      c.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadSaved() async {
    try {
      final saved = await industryRepository.listLocations();
      if (mounted) setState(() => _saved = saved);
    } catch (_) {
      // Addresses can still be typed in.
    }
  }

  Future<void> _useSaved(_Stop stop, String type) async {
    // Read again: locations may have been edited on the profile screen.
    await _loadSaved();
    if (!mounted) return;
    final options = _saved.where((l) => l.type == type).toList();
    if (options.isEmpty) {
      return showMessage(context, 'You have no saved $type locations yet.');
    }
    final picked = await pickLocation(context, options);
    if (picked != null && mounted) setState(() => stop.fill(picked));
  }

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final date = await showDatePicker(
      context: context,
      initialDate: _pickupDate ?? today,
      firstDate: today,
      lastDate: today.add(const Duration(days: 90)),
    );
    if (date != null && mounted) setState(() => _pickupDate = date);
  }

  List<Map<String, dynamic>> _trucks() {
    final trucks = kTruckCatalogue
        .where((t) => t['cat'] == 'full_load')
        .map(
          (t) => {
            'truck_type': t['id'],
            'truck_label': t['name'],
            'capacity_kg': t['cap_kg'],
            'overweight': overweightReason(t, _weightKg),
          },
        )
        .toList();
    int rank(Map<String, dynamic> t) =>
        (t['capacity_kg'] as int) >= _weightKg ? 0 : 1;
    trucks.sort((a, b) {
      final byFit = rank(a).compareTo(rank(b));
      return byFit != 0
          ? byFit
          : (a['capacity_kg'] as int).compareTo(b['capacity_kg'] as int);
    });
    return trucks;
  }

  void _setLoadType(String type) => setState(() {
    _loadType = type;
    if (type == 'part_load') _truckId = null;
  });

  String? _problem(int packages) {
    if (_goods.text.trim().isEmpty) return 'Describe the goods.';
    if (packages < 1 || packages > kMaxPackages) {
      return 'Enter between 1 and $kMaxPackages packages.';
    }
    if (_weightKg <= 0) return 'Enter the total weight in kg.';
    if (_loadType == 'full_load' && _truckId == null) {
      return 'Select a truck type.';
    }
    final pickup = _pickup.problem('pickup');
    if (pickup != null) return pickup;
    if (_pickupDate == null) return 'Choose a pickup date.';
    // The form can stay open past midnight.
    if (_pickupDate!.isBefore(DateUtils.dateOnly(DateTime.now()))) {
      return 'The pickup date has passed. Choose a new one.';
    }
    return _delivery.problem('delivery');
  }

  bool _pricing = false;

  Future<void> _seePrice() async {
    final packages = int.tryParse(_packages.text.trim()) ?? 0;
    final tooHeavy = _loadType == 'part_load'
        ? partLoadOverweightReason(_weightKg)
        : null;
    final problem = _problem(packages) ?? tooHeavy;
    setState(() {
      _error = problem;
      _tooHeavy = problem != null && problem == tooHeavy;
    });
    if (problem != null) return;

    if (!await _checkLoadType() || !mounted) return;

    final instructions = _instructions.text.trim();
    // Built before the page opens: the form is cleared while it closes.
    final booking = {
      'goods_description': _goods.text.trim(),
      'quantity': packages,
      'packaging_type': _packaging,
      'weight': _weightKg,
      'pickup_contact_name': _pickup.name.text.trim(),
      'pickup_contact_phone': _pickup.phone.text.trim(),
      'pickup_address': _pickup.address.text.trim(),
      'pickup_city': _pickup.city,
      'pickup_state': kCities[_pickup.city]!.state,
      'pickup_pincode': _pickup.pincode.text.trim(),
      'pickup_date': _pickupDate!.toIso8601String(),
      'pickup_instructions': instructions.isEmpty ? null : instructions,
      'receiver_name': _delivery.name.text.trim(),
      'receiver_phone': _delivery.phone.text.trim(),
      'receiver_address': _delivery.address.text.trim(),
      'receiver_city': _delivery.city,
      'receiver_state': kCities[_delivery.city]!.state,
      'receiver_pincode': _delivery.pincode.text.trim(),
      'load_type_required': _loadType,
      'truck_type_required': _truckId,
    };
    final BookingQuote quote;
    setState(() => _pricing = true);
    try {
      quote = await industryRepository.quoteBooking(booking);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = errorMessage(e);
          _tooHeavy =
              e is RepositoryException &&
              e.code == RepositoryException.overWeight;
        });
      }
      return;
    } finally {
      if (mounted) setState(() => _pricing = false);
    }
    if (!mounted) return;
    final shipment = await Navigator.of(context, rootNavigator: true)
        .push<ShipmentModel>(
          MaterialPageRoute(
            builder: (_) =>
                MBookingReviewScreen(quote: quote, booking: booking),
          ),
        );
    if (shipment == null) return; // Went back to edit.
    await _saveStop(_pickup, 'pickup');
    await _saveStop(_delivery, 'delivery');
    if (!mounted) return;
    _reset();
    context.go('/m/confirm', extra: shipment);
  }

  Future<void> _saveStop(_Stop stop, String type) async {
    if (!stop.save) return;
    final location = SavedLocation(
      id: newRequestKey(),
      label: '${stop.name.text.trim()}, ${stop.city}',
      type: type,
      contactName: stop.name.text.trim(),
      phone: stop.phone.text.trim(),
      address: stop.address.text.trim(),
      city: stop.city!,
      pincode: stop.pincode.text.trim(),
    );
    try {
      await industryRepository.saveLocation(location);
    } catch (_) {
      // The booking is made; only the shortcut for next time is missing.
      if (mounted) {
        showMessage(context, 'Booked, but the $type location was not saved.');
      }
    }
  }

  void _reset() => setState(() {
    for (final c in [_goods, _packages, _weight, _instructions]) {
      c.clear();
    }
    _pickup.clear();
    _delivery.clear();
    _truckId = null;
    _pickupDate = null;
    _packaging = 'Box';
    _error = null;
    if (_scroll.hasClients) _scroll.jumpTo(0);
  });

  /// Warns when the weight suits the other booking type better.
  /// Returns true to carry on with the current choice.
  Future<bool> _checkLoadType() async {
    final better = _weightKg < kFullLoadThresholdKg ? 'part_load' : 'full_load';
    if (better == _loadType) return true;
    String name(String t) => t == 'full_load' ? 'Full Truck' : 'Part Load';
    final keep = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('${name(better)} may suit this better'),
        content: Text(
          '${formatKg(_weightKg)} usually travels as '
          '${name(better)}. You have chosen ${name(_loadType)}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: Text('Switch to ${name(better)}'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text('Keep ${name(_loadType)}'),
          ),
        ],
      ),
    );
    if (keep == false && mounted) _setLoadType(better);
    return keep ?? false;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: Fleet1AppBar(
      title: 'New Booking',
      onBack: () => context.go('/m/home'),
    ),
    body: SingleChildScrollView(
      controller: _scroll,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'part_load', label: Text('Part Load')),
                ButtonSegment(value: 'full_load', label: Text('Full Truck')),
              ],
              selected: {_loadType},
              showSelectedIcon: false,
              onSelectionChanged: (s) => _setLoadType(s.first),
            ),
          ),
          const SizedBox(height: 12),
          _WeightModeHint(weightKg: _weightKg, loadType: _loadType),
          const SizedBox(height: 12),
          _ModeBanner(loadType: _loadType),

          const SizedBox(height: 24),
          const SectionLabel('Goods'),
          Fleet1TextField(
            label: 'Goods Description *',
            hint: 'e.g. Electronic components',
            controller: _goods,
            prefixIcon: Icons.inventory_2_outlined,
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Fleet1TextField(
                  label: 'Packages *',
                  hint: '10',
                  controller: _packages,
                  keyboardType: TextInputType.number,
                  prefixIcon: Icons.numbers_rounded,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Fleet1TextField(
                  label: 'Total weight (kg) *',
                  hint: '500',
                  controller: _weight,
                  keyboardType: TextInputType.number,
                  prefixIcon: Icons.scale_outlined,
                  onChanged: (_) => setState(() => _truckId = null),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          AppDropdown(
            label: 'Packaging *',
            value: _packaging,
            options: const ['Box', 'Pallet', 'Bag', 'Drum', 'Other'],
            icon: Icons.widgets_outlined,
            onChanged: (v) => setState(() => _packaging = v!),
          ),

          if (_loadType == 'full_load') ...[
            const SizedBox(height: 24),
            const SectionLabel('Vehicle *'),
            if (_weightKg <= 0)
              const Notice('Enter the weight above to see suitable trucks.')
            else
              _TruckGrid(
                trucks: _trucks(),
                weightKg: _weightKg,
                selectedId: _truckId,
                onSelect: (id) => setState(() => _truckId = id),
              ),
          ],

          const SizedBox(height: 28),
          ..._stopFields(_pickup, 'pickup', 'Pickup'),
          const SizedBox(height: 14),
          ActionTile(
            icon: Icons.calendar_today_outlined,
            title: _pickupDate == null
                ? 'Choose pickup date *'
                : 'Pickup on ${formatDate(_pickupDate!)}',
            onTap: _pickDate,
          ),
          const SizedBox(height: 14),
          Fleet1TextField(
            label: 'Pickup instructions',
            hint: 'Gate number, loading hours...',
            controller: _instructions,
            prefixIcon: Icons.notes_rounded,
          ),

          const SizedBox(height: 28),
          ..._stopFields(_delivery, 'delivery', 'Delivery'),

          if (_error != null) ...[
            const SizedBox(height: 16),
            Notice(
              _error!,
              kind: NoticeKind.error,
              action: _tooHeavy ? const WeightRuleLink() : null,
            ),
          ],
          const SizedBox(height: 28),
          PrimaryButton(
            label: 'See Price',
            loading: _pricing,
            onTap: _seePrice,
            icon: Icons.currency_rupee_rounded,
          ),
          const SizedBox(height: 32),
        ],
      ),
    ),
  );

  List<Widget> _stopFields(_Stop stop, String type, String title) => [
    SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SectionLabel(title, gap: 0),
          TextButton.icon(
            onPressed: () => _useSaved(stop, type),
            icon: const Icon(Icons.bookmark_outline_rounded, size: 16),
            label: Text('Use saved $type'),
          ),
        ],
      ),
    ),
    Fleet1TextField(
      label: '$title contact name *',
      hint: 'Full name',
      controller: stop.name,
      prefixIcon: Icons.person_outline_rounded,
    ),
    const SizedBox(height: 14),
    Fleet1TextField(
      label: '$title phone *',
      hint: '10-digit number',
      controller: stop.phone,
      keyboardType: TextInputType.phone,
      maxLength: 10,
      prefixIcon: Icons.phone_outlined,
    ),
    const SizedBox(height: 14),
    PlaceSearchButton(
      onPicked: (p) => setState(() {
        stop.address.text = p.address;
        stop.pincode.text = p.pincode;
        stop.city = kCities.containsKey(p.city) ? p.city : null;
      }),
    ),
    Fleet1TextField(
      label: '$title address *',
      hint: 'Plot 23, Sector 5',
      controller: stop.address,
      prefixIcon: Icons.home_outlined,
    ),
    const SizedBox(height: 14),
    AppDropdown.city(
      label: '$title city *',
      value: stop.city,
      onChanged: (v) => setState(() => stop.city = v),
    ),
    const SizedBox(height: 14),
    Fleet1TextField(
      label: '$title PIN code *',
      hint: '110001',
      controller: stop.pincode,
      keyboardType: TextInputType.number,
      maxLength: 6,
      prefixIcon: Icons.pin_drop_outlined,
    ),
    CheckboxListTile(
      value: stop.save,
      onChanged: (v) => setState(() => stop.save = v ?? false),
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      dense: true,
      title: Text('Save this $type location'),
    ),
  ];
}

class _WeightModeHint extends StatelessWidget {
  final double weightKg;
  final String? loadType;

  const _WeightModeHint({required this.weightKg, required this.loadType});

  @override
  Widget build(BuildContext context) {
    if (weightKg <= 0) return const SizedBox.shrink();

    final inBoundary = weightKg >= 4000 && weightKg <= 6000;
    final recommended = weightKg < kFullLoadThresholdKg
        ? 'part_load'
        : 'full_load';
    final isFull = recommended == 'full_load';
    final color = isFull ? AppColors.primaryAmber : AppColors.primaryNavy;
    final title = inBoundary
        ? 'Both booking modes work for ${formatKg(weightKg)}'
        : isFull
        ? 'Full truck recommended'
        : 'Part load recommended';
    final body = inBoundary
        ? 'Part load can save cost; full truck gives dedicated space and faster movement.'
        : isFull
        ? 'This weight is better handled by a dedicated truck.'
        : 'This weight fits comfortably in shared truck space.';

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.24)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isFull
                      ? Icons.local_shipping_rounded
                      : Icons.inventory_2_outlined,
                  color: color,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              body,
              style: GoogleFonts.inter(
                fontSize: 11,
                color: AppColors.textSecondary,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeBanner extends StatelessWidget {
  final String loadType;
  const _ModeBanner({required this.loadType});

  @override
  Widget build(BuildContext context) {
    final isFull = loadType == 'full_load';
    final color = isFull ? AppColors.primaryAmber : AppColors.primaryNavy;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isFull ? AppColors.amberLight : AppColors.navyLight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.26)),
      ),
      child: Row(
        children: [
          Icon(
            isFull ? Icons.local_shipping_rounded : Icons.inventory_2_outlined,
            color: color,
            size: 24,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isFull ? 'Full Truck Booking' : 'Partial Load Booking',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isFull
                      ? 'Dedicated truck booked exclusively for heavy or time-sensitive cargo.'
                      : 'Shared truck space for boxes, bags, and smaller quantities.',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TruckGrid extends StatelessWidget {
  final List<Map<String, dynamic>> trucks;
  final double weightKg;
  final String? selectedId;
  final ValueChanged<String> onSelect;
  const _TruckGrid({
    required this.trucks,
    required this.weightKg,
    required this.selectedId,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    if (trucks.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.search_off_rounded,
              color: AppColors.textMuted,
              size: 28,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                'No trucks found for ${formatKg(weightKg)}',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: AppColors.textMuted,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final hasOverloaded = trucks.any(
      (t) => TruckLoadStatus(
        capacityKg: t['capacity_kg'] as int? ?? 0,
        weightKg: weightKg,
      ).isOver,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${trucks.length} truck types available for ${formatKg(weightKg)}',
          style: GoogleFonts.inter(fontSize: 11, color: AppColors.textMuted),
        ),
        if (hasOverloaded) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.redLight,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.redBorder),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.warning_rounded,
                  color: AppColors.secondaryRed,
                  size: 14,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Red trucks are too small for this weight and cannot be selected. Tap one to see why.',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      color: AppColors.secondaryRed,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 10),
        EvenGrid(
          minWidth: 125,
          gap: 10,
          children: List.generate(trucks.length, (i) {
            final t = trucks[i];
            final type = t['truck_type'] as String? ?? '';
            final label = t['truck_label'] as String? ?? type;
            final capKg = t['capacity_kg'] as int? ?? 0;
            final reason = t['overweight'] as String?;
            final isSelected = selectedId == type;
            final load = TruckLoadStatus(capacityKg: capKg, weightKg: weightKg);
            final img = truckImage(type);

            return GestureDetector(
              onTap: reason != null
                  ? () {
                      HapticFeedback.heavyImpact();
                      showOverweight(context, reason);
                    }
                  : () => onSelect(type),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: !load.hasCapacity
                      ? AppColors.white
                      : load.isOver
                      ? AppColors.redLight
                      : AppColors.greenLight,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isSelected
                        ? AppColors.primaryAmber
                        : !load.hasCapacity
                        ? AppColors.border
                        : load.isOver
                        ? AppColors.redBorder
                        : AppColors.greenBorder,
                    width: isSelected ? 2 : 1,
                  ),
                ),
                child: Column(
                  children: [
                    if (isSelected)
                      Align(
                        alignment: Alignment.topRight,
                        child: Container(
                          width: 18,
                          height: 18,
                          decoration: const BoxDecoration(
                            color: AppColors.primaryAmber,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.check_rounded,
                            color: Colors.white,
                            size: 12,
                          ),
                        ),
                      )
                    else
                      const SizedBox(height: 18),
                    SizedBox(
                      height: 58,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: TruckAssetImage(
                          asset: img,
                          scale: 1.38,
                          fallbackSize: 38,
                          fallbackColor: AppColors.textMuted,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      label,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    if (load.hasCapacity)
                      Text(
                        'Up to about ${formatKg(capKg)}',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                          fontSize: 9,
                          color: AppColors.textMuted,
                        ),
                      ),
                    const SizedBox(height: 3),
                    TruckLoadBadge(status: load),
                  ],
                ),
              ),
            );
          }),
        ),
      ],
    );
  }
}
