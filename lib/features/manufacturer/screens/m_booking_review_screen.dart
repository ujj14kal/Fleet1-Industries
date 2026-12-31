import 'package:flutter/material.dart';

import '../../../core/repositories/industry_repository.dart';
import '../../../core/repositories/request_key.dart';
import '../../../core/services/auth_service.dart';
import '../../../design/design.dart';
import '../../../shared/constants/truck_catalogue.dart';
import '../../../shared/widgets/industry_widgets.dart';
import 'm_edit_profile_screen.dart';
import '../../../core/errors/error_report.dart';

/// Shows what will be booked. Nothing is booked until the user confirms here.
/// FLEET1 adds the price later, on the bill.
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

  Future<void> _confirm({bool again = false}) async {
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
      if (e.code == RepositoryException.quoteExpired) {
        // The page was open for a long time. Nothing in it changed, so it is
        // checked and sent once more.
        final problem = again
            ? 'We could not confirm your booking. Please try again.'
            : await _checkAgain();
        if (problem == null) return _confirmAgain(again: true);
        message = problem;
      } else {
        message = e.message;
      }
    } catch (e, s) {
      noteError(e, stack: s, what: 'create_booking');
      message =
          'We could not confirm your booking. Please try again: it will not '
          'be booked twice.';
    }
    if (mounted) {
      setState(() {
        _saving = false;
        _error = message;
      });
      // The message is at the top.
      if (_scroll.hasClients) _scroll.jumpTo(0);
    }
  }

  /// Opens the profile for the owner. True once nothing is missing.
  Future<bool> _completeProfile() async {
    try {
      await AuthService.refreshCompany();
    } catch (e, s) {
      noteError(e, stack: s, what: 'refresh_company');
      // The form opens with what is known.
    }
    final me = AuthService.profile.value;
    if (!mounted || me == null || !me.isOwner) return false;
    final saved = await openProfileEditor(context, me);
    return saved?.company.isComplete ?? false;
  }

  Future<void> _confirmAgain({bool again = false}) async {
    if (!mounted) return;
    setState(() => _saving = false);
    await _confirm(again: again);
  }

  /// What went wrong, or null when the booking can be sent again.
  Future<String?> _checkAgain() async {
    try {
      _quote = await industryRepository.quoteBooking(widget.booking);
      _key = newRequestKey();
      return null;
    } catch (e) {
      return errorMessage(e);
    }
  }

  void _leave() {
    if (!_saving) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.booking;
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
              title: 'Review your booking',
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
                  const F1Notice(
                    title: 'Nothing to pay now',
                    icon: F1Icons.check,
                    body:
                        'FLEET1 adds the price later. The bill will come on '
                        'your Billing and payments page.',
                  ),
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
            'Confirm booking',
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
