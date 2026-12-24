import 'package:flutter/material.dart';

import '../../../core/config/app_config.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/repositories/request_key.dart';
import '../../../core/services/auth_service.dart';
import '../../../design/design.dart';
import '../../../shared/constants/truck_catalogue.dart';
import '../../../shared/widgets/industry_widgets.dart';
import 'm_edit_profile_screen.dart';

/// Shows the FLEET1 price. Nothing is booked until the user confirms here.
/// Pops with the new shipment.
class MBookingReviewScreen extends StatefulWidget {
  final Map<String, dynamic> booking;
  final BookingQuote quote;
  const MBookingReviewScreen({
    super.key,
    required this.booking,
    required this.quote,
  });
  @override
  State<MBookingReviewScreen> createState() => _MBookingReviewScreenState();
}

class _MBookingReviewScreenState extends State<MBookingReviewScreen> {
  /// Kept for every retry, so this booking can only be made once.
  String _key = newRequestKey();
  late BookingQuote _quote = widget.quote;
  final _scroll = ScrollController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    String message;
    try {
      final shipment = await industryRepository.createBooking(_quote.id, _key);
      if (mounted) Navigator.pop(context, shipment);
      return;
    } on RepositoryException catch (e) {
      if (e.code == RepositoryException.profileIncomplete) {
        if (await _completeProfile()) return _confirmAgain();
      }
      message = e.code == RepositoryException.quoteExpired
          ? await _newPrice()
          : e.message;
    } catch (_) {
      message =
          'We could not confirm your booking. Please try again: it will not '
          'be booked twice.';
    }
    if (mounted) {
      setState(() {
        _saving = false;
        _error = message;
      });
      // The message and the price are at the top.
      if (_scroll.hasClients) _scroll.jumpTo(0);
    }
  }

  /// Opens the profile for the owner. True once nothing is missing.
  Future<bool> _completeProfile() async {
    try {
      await AuthService.refreshCompany();
    } catch (_) {
      // The form opens with what is known.
    }
    final me = AuthService.profile.value;
    if (!mounted || me == null || !me.isOwner) return false;
    final saved = await openProfileEditor(context, me);
    return saved?.company.isComplete ?? false;
  }

  Future<void> _confirmAgain() async {
    if (!mounted) return;
    setState(() => _saving = false);
    await _confirm();
  }

  Future<String> _newPrice() async {
    try {
      _quote = await industryRepository.quoteBooking(widget.booking);
      _key = newRequestKey();
      return 'The price had expired. Check the new price and confirm again.';
    } catch (e) {
      return errorMessage(e);
    }
  }

  void _leave() {
    if (!_saving) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.booking, q = _quote.price;
    final full = b['load_type_required'] == 'full_load';
    final truck = kTruckCatalogue
        .where((t) => t['id'] == b['truck_type_required'])
        .firstOrNull;
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        backgroundColor: F1Colors.background,
        body: Column(
          children: [
            F1Header.bar(
              title: 'Review and price',
              subtitle: '${b['pickup_city']} to ${b['receiver_city']}',
              onBack: _leave,
            ),
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
                children: [
                  if (_error != null) ...[
                    F1Notice(title: _error!, kind: F1NoticeKind.error),
                    const SizedBox(height: 16),
                  ],
                  _section('FLEET1 price', [
                    // A fixed route price has no distance.
                    if (q.distanceKm > 0)
                      F1Fact(
                        AppConfig.useSampleData
                            ? 'Road distance'
                            : 'Road distance (Google Maps)',
                        '${q.distanceKm} km',
                      ),
                    F1Fact(
                      full ? 'Full truck freight' : 'Part load freight',
                      formatRupees(q.freight),
                    ),
                    if (q.handling > 0)
                      F1Fact('Package handling', formatRupees(q.handling)),
                    if (q.hasGst) F1Fact(q.gstLabel, formatRupees(q.gst)),
                    F1Fact('Total', formatRupees(q.total)),
                  ]),
                  if (AppConfig.useSampleData) ...[
                    const SizedBox(height: 12),
                    const F1Notice(
                      title: 'Sample rates',
                      body: 'Not the final FLEET1 price list.',
                      kind: F1NoticeKind.warn,
                    ),
                  ],
                  const SizedBox(height: F1Space.s24),
                  _section('Pickup', [
                    F1Fact(
                      'Address',
                      '${b['pickup_address']}, ${b['pickup_city']} ${b['pickup_pincode']}',
                    ),
                    F1Fact(
                      'Contact',
                      '${b['pickup_contact_name']} · ${b['pickup_contact_phone']}',
                    ),
                    F1Fact(
                      'Date',
                      formatDate(DateTime.parse(b['pickup_date'] as String)),
                    ),
                    if (b['pickup_instructions'] != null)
                      F1Fact('Address details', '${b['pickup_instructions']}'),
                  ]),
                  const SizedBox(height: F1Space.s24),
                  _section('Delivery', [
                    F1Fact(
                      'Address',
                      '${b['receiver_address']}, ${b['receiver_city']} ${b['receiver_pincode']}',
                    ),
                    if (b['receiver_instructions'] != null)
                      F1Fact(
                        'Address details',
                        '${b['receiver_instructions']}',
                      ),
                    F1Fact(
                      'Receiver',
                      '${b['receiver_name']} · ${b['receiver_phone']}',
                    ),
                  ]),
                  const SizedBox(height: F1Space.s24),
                  _section('Load', [
                    F1Fact('Goods', '${b['goods_description']}'),
                    F1Fact(
                      'Units',
                      '${b['quantity']} × ${b['packaging_type']}',
                    ),
                    F1Fact('Total weight', formatKg(b['weight'] as num?)),
                    if (b['goods_value'] case final int value)
                      F1Fact('Goods value', formatRupees(value)),
                    if (b['eway_bill'] != null)
                      F1Fact('E-way bill', '${b['eway_bill']}'),
                    F1Fact('Travels as', full ? 'Full truck' : 'Part load'),
                    if (truck != null) F1Fact('Truck', '${truck['name']}'),
                  ]),
                  const SizedBox(height: F1Space.s24),
                  F1Button(
                    'Edit details',
                    kind: F1ButtonKind.ghost,
                    onPressed: _saving ? null : _leave,
                  ),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: F1ActionBar(
          action: F1Button.go(
            'Confirm booking · ${formatRupees(q.total)}',
            loading: _saving,
            onPressed: _confirm,
          ),
        ),
      ),
    );
  }

  Widget _section(String title, List<Widget> facts) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      F1ListHead(title),
      F1Panel(padding: EdgeInsets.zero, zones: facts),
    ],
  );
}
