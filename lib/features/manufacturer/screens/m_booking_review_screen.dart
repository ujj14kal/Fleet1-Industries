import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/models/shipment_model.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/repositories/request_key.dart';
import '../../../core/services/auth_service.dart';
import '../../../design/design.dart';
import '../../../shared/constants/truck_catalogue.dart';
import '../../../shared/widgets/industry_widgets.dart';
import 'm_insure.dart';
import 'm_edit_profile_screen.dart';
import 'm_shipment_cancel.dart';
import '../../../core/errors/error_report.dart';

/// A booking with the newest details of its saved places, already checked.
typedef NewerBooking = ({
  Map<String, dynamic> booking,
  BookingQuote quote,
  List<String> names,
});

/// Shows what will be booked. Nothing is booked until the user confirms here.
/// FLEET1 adds the price later, on the bill.
/// Pops with the new shipment, or with the refusal when a booking that is being
/// changed is no longer what the person saw.
class MBookingReviewScreen extends StatefulWidget {
  final Map<String, dynamic> booking;

  /// Null for a booking made again: it is checked when confirmed.
  final BookingQuote? quote;

  /// The booking that is made again. Its day and e-way bill can be changed here.
  final ShipmentModel? again;

  /// The booking that is changed, and what is new in it. Null for a new one.
  final ShipmentModel? editing;
  final List<String> changed;

  /// Asks for the newest saved places before the first try. Null when nothing
  /// in the booking is old.
  final Future<NewerBooking?> Function()? recheck;
  const MBookingReviewScreen({
    super.key,
    required this.booking,
    required this.quote,
    this.again,
    this.editing,
    this.changed = const [],
    this.recheck,
  });
  @override
  State<MBookingReviewScreen> createState() => _MBookingReviewScreenState();
}

/// Asked for in place of a shipment: the same booking in the form.
enum BookingReviewResult { edit }

class _MBookingReviewScreenState extends State<MBookingReviewScreen> {
  /// Bookings made again whose answer was lost, by the old booking. The same one
  /// is asked for again after the page was closed, so nothing is booked twice.
  static final _unsure =
      <
        String,
        ({Map<String, dynamic> booking, BookingQuote quote, String key})
      >{};

  late final _eway = TextEditingController(
    text: '${_booking['eway_bill'] ?? ''}',
  );
  late final _day = TextEditingController(
    text: formatDate(DateTime.parse(_booking['pickup_date'] as String)),
  );
  String? _ewayError;

  @override
  void initState() {
    super.initState();
    if (_unsure[widget.again?.id] case final sent?) {
      _booking = sent.booking;
      _quote = sent.quote;
      _key = sent.key;
      _sent = true;
      _error = _lost;
    } else if (!_isChange) {
      _findTwin();
    }
  }

  /// The same goods on the same road, booked already and not delivered yet. Only
  /// a warning: two trucks can be meant. Without an answer there is none.
  ShipmentModel? _twin;
  Future<void> _findTwin() async {
    final b = _booking;
    String plain(Object? text) => '$text'.trim().toLowerCase();
    final goods = plain(b['goods_description']);
    final search = goods.length < 3 ? plain(b['receiver_city']) : goods;
    try {
      final page = await industryRepository.listShipments(
        group: ShipmentGroup.active,
        search: search.length > 100 ? search.substring(0, 100) : search,
        limit: 100,
      );
      final twin = page.items
          .where(
            (s) =>
                plain(s.goodsDescription) == goods &&
                s.weight == b['weight'] &&
                s.quantity == b['quantity'] &&
                s.pickupCity == b['pickup_city'] &&
                s.receiverCity == b['receiver_city'] &&
                s.receiverPhone == b['receiver_phone'],
          )
          .firstOrNull;
      if (twin != null && mounted) setState(() => _twin = twin);
    } catch (_) {}
  }

  static const _lost =
      'We could not confirm your booking. Please try again: it will not '
      'be booked twice.';

  /// A new day or e-way bill is a new booking, to be checked again.
  void _put(String field, Object? value) => setState(() {
    _booking = {..._booking, field: value};
    _quote = null;
    _key = newRequestKey();
    _ewayError = null;
  });

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.parse(_booking['pickup_date'] as String),
      firstDate: today,
      lastDate: today.add(const Duration(days: 90)),
    );
    if (date == null || !mounted) return;
    _day.text = formatDate(date);
    _put('pickup_date', date.toIso8601String());
  }

  /// Kept for every retry, so this booking can only be made once.
  String _key = newRequestKey();
  late BookingQuote? _quote = widget.quote;
  late Map<String, dynamic> _booking = widget.booking;

  /// Sent once: a lost answer must not turn into another booking.
  bool _sent = false;

  /// The saved places that had new details.
  List<String> _newer = const [];
  final _scroll = ScrollController();
  bool _saving = false;
  String? _error;

  bool get _isChange => widget.editing != null;

  @override
  void dispose() {
    _eway.dispose();
    _day.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _confirm({bool again = false}) async {
    if (_saving) return;
    final bill = _booking['eway_bill'] as String?;
    if (bill != null && bill.length != 12) {
      return setState(() => _ewayError = 'An e-way bill number has 12 digits.');
    }
    setState(() {
      _saving = true;
      _error = null;
      _newer = const [];
    });
    String message;
    try {
      if (!_sent && widget.recheck != null) {
        final newer = await widget.recheck!();
        if (!mounted) return;
        if (newer != null) {
          setState(() {
            _booking = newer.booking;
            _quote = newer.quote;
            _key = newRequestKey();
            _newer = newer.names;
            _saving = false;
          });
          if (_scroll.hasClients) _scroll.jumpTo(0);
          return;
        }
      }
      final quote = _quote ??= await industryRepository.quoteBooking(_booking);
      _sent = true;
      if (widget.again case final old?) {
        _unsure[old.id] = (booking: _booking, quote: quote, key: _key);
      }
      final shipment = switch (widget.editing) {
        final old? => await industryRepository.editBooking(old, quote.id, _key),
        null => await industryRepository.createBooking(quote.id, _key),
      };
      _unsure.remove(widget.again?.id);
      if (mounted) Navigator.pop(context, shipment);
      return;
    } on RepositoryException catch (e) {
      _sent = false; // The server said no, so nothing was saved.
      _unsure.remove(widget.again?.id);
      if (widget.editing != null &&
          const {
            RepositoryException.changed,
            RepositoryException.invalidStatus,
          }.contains(e.code)) {
        if (mounted) Navigator.pop(context, e);
        return;
      }
      if (e.code == RepositoryException.profileIncomplete) {
        if (await _completeProfile()) return _confirmAgain();
      }
      if (e.code == RepositoryException.quoteExpired) {
        // The page was open for a long time. Nothing in it changed, so it is
        // checked and sent once more.
        final problem = again
            ? 'We could not ${_isChange ? 'save your changes' : 'confirm your booking'}. Please try again.'
            : await _checkAgain();
        if (problem == null) return _confirmAgain(again: true);
        message = problem;
      } else {
        message = e.message;
      }
    } catch (e, s) {
      noteError(
        e,
        stack: s,
        what: _isChange ? 'edit_booking' : 'create_booking',
      );
      message = _isChange
          ? 'We could not save your changes. Please try again.'
          : _lost;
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
      _quote = await industryRepository.quoteBooking(_booking);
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
    final b = _booking;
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
              title: _isChange
                  ? 'Review your changes'
                  : widget.again != null
                  ? 'Book this again'
                  : 'Review your booking',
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
                  if (_newer.isNotEmpty) ...[
                    F1Notice(
                      title: 'A saved place has new details',
                      body:
                          '${_newer.join(' and ')} was changed after you chose '
                          'it. The new details are in now. Check them and '
                          'confirm again.',
                      kind: F1NoticeKind.warn,
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (_isChange) ...[
                    F1Notice(
                      title: 'You are changing',
                      body: widget.changed.join(', '),
                    ),
                    const SizedBox(height: 16),
                  ],
                  // Only the owner can check these details. Nobody else is
                  // kept from booking by that.
                  if (AuthService.profile.value case final me?
                      when !_isChange &&
                          !me.isOwner &&
                          me.company.isComplete &&
                          !me.company.reviewed) ...[
                    F1Notice(
                      title: 'Your bills will go to',
                      body:
                          '${[?me.companyName, ?me.company.address, ?me.company.city, ?me.company.state, ?me.company.pincode].join(', ')}. '
                          'If this is wrong, ask the owner of your company to '
                          'correct it.',
                    ),
                    const SizedBox(height: 16),
                  ],
                  const F1Notice(
                    title: 'Nothing to pay now',
                    icon: F1Icons.check,
                    body:
                        'FLEET1 adds the price later. The bill will come on '
                        'your Billing and payments page.',
                  ),
                  if (_twin case final twin? when !_sent) ...[
                    const SizedBox(height: 16),
                    F1Notice(
                      title: 'You already have this booking open',
                      icon: F1Icons.alert,
                      body:
                          '${twin.displayCode} has the same goods and route and '
                          'is not delivered yet. Confirm only if you need '
                          'another truck.',
                    ),
                  ],
                  if (!_isChange) ...[
                    if (widget.again != null &&
                        needsEway(
                          b['goods_value'] as int?,
                          b['eway_bill'] as String?,
                        )) ...[
                      const SizedBox(height: 16),
                      const EwayNotice(),
                    ],
                    const SizedBox(height: 16),
                    InsureNotice(b['goods_value'] as int?),
                    const SizedBox(height: 16),
                    const NoCancelling(),
                  ],
                  const SizedBox(height: F1Space.s24),
                  if (widget.again case final old?) ...[
                    F1ListHead('New for this trip'),
                    F1Panel(
                      zones: [
                        F1Field(
                          label: 'Pickup date',
                          controller: _day,
                          readOnly: true,
                          enabled: !_saving && !_sent,
                          onTap: _pickDate,
                        ),
                        F1Field(
                          label: 'E-way bill number (if you have it)',
                          controller: _eway,
                          enabled: !_saving && !_sent,
                          error: _ewayError,
                          hint: 'Each trip needs its own.',
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(12),
                          ],
                          onChanged: (text) =>
                              _put('eway_bill', text.isEmpty ? null : text),
                        ),
                      ],
                    ),
                    const SizedBox(height: F1Space.s12),
                    Text(
                      'Everything else is the same as ${old.displayCode}.',
                      style: F1Text.sub,
                    ),
                    const SizedBox(height: F1Space.s24),
                  ],
                  _section('Pickup', [
                    F1Fact(
                      'Address',
                      '${b['pickup_address']}, ${b['pickup_city']} ${b['pickup_pincode']}',
                    ),
                    F1Fact(
                      'Contact',
                      '${b['pickup_contact_name']} · ${b['pickup_contact_phone']}',
                    ),
                    if (widget.again == null)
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
                    if (b['eway_bill'] != null && widget.again == null)
                      F1Fact('E-way bill', '${b['eway_bill']}'),
                    F1Fact('Travels as', full ? 'Full truck' : 'Part load'),
                    if (truck != null) F1Fact('Truck', '${truck['name']}'),
                  ]),
                  const SizedBox(height: F1Space.s24),
                  if (widget.again == null)
                    F1Button(
                      'Edit details',
                      kind: F1ButtonKind.ghost,
                      onPressed: _saving ? null : _leave,
                    )
                  else if (!_sent)
                    F1Button(
                      'Change details',
                      kind: F1ButtonKind.ghost,
                      onPressed: _saving
                          ? null
                          : () => Navigator.pop(
                              context,
                              BookingReviewResult.edit,
                            ),
                    ),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: F1ActionBar(
          action: F1Button.go(
            _isChange ? 'Save changes' : 'Confirm booking',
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
