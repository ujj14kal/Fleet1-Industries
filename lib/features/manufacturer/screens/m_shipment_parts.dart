import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/models/shipment_model.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../design/design.dart';
import '../../../core/errors/error_report.dart';

/// Pieces shared by the shipment screens: the list, the details, the tags and
/// the delivery proof.

/// `9:05 am`
String shipmentTime(DateTime at) =>
    DateFormat('h:mm a', 'en_US').format(at.toLocal()).toLowerCase();

/// `22 Dec`, with the year when it is not this one.
String shipmentDay(DateTime at) {
  final day = at.toLocal();
  final thisYear = day.year == DateTime.now().year;
  return DateFormat(thisYear ? 'd MMM' : 'd MMM yyyy', 'en_US').format(day);
}

/// `Today, about 4:35 pm`: the driving time after the truck's last report, up to
/// the next five minutes.
String arrivalWords(DateTime from, int minutes, {DateTime? now}) {
  const step = 5 * 60 * 1000;
  final end = from.add(Duration(minutes: minutes)).millisecondsSinceEpoch;
  final at = DateTime.fromMillisecondsSinceEpoch((end / step).ceil() * step);
  final today = now ?? DateTime.now();
  final day = DateUtils.isSameDay(at, today)
      ? 'Today'
      : DateUtils.isSameDay(at, DateUtils.addDaysToDate(today, 1))
      ? 'Tomorrow'
      : shipmentDay(at);
  return '$day, about ${shipmentTime(at)}';
}

/// The time for today, the day for anything older. Never split over two lines.
String shipmentWhen(DateTime at) =>
    (DateUtils.isSameDay(at.toLocal(), DateTime.now())
            ? shipmentTime(at)
            : shipmentDay(at))
        .replaceAll(' ', '\u00a0');

/// Opens the phone's dialler with [phone] filled in. Nothing is called until
/// the person presses the green button there.
Future<void> callPhone(BuildContext context, String phone) async {
  var opened = false;
  try {
    final digits = phone.replaceAll(RegExp(r'[^\d+]'), '');
    opened = await launchUrl(Uri(scheme: 'tel', path: digits));
  } catch (e, s) {
    noteError(e, stack: s, what: 'open_phone_app');
    // Falls through to the message below.
  }
  if (!opened && context.mounted) {
    showF1Toast(context, 'Could not open the phone app. Call $phone.');
  }
}

/// True for a real number. The model puts a dash where there is none.
bool canCall(String? phone) => phone != null && phone.contains(RegExp(r'\d'));

/// Opens the phone's dialler, or says the number when there is no phone app.
class CallButton extends StatelessWidget {
  const CallButton(this.who, this.phone, {super.key});
  final String who;
  final String phone;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Call $who',
    excludeSemantics: true,
    onTap: () => callPhone(context, phone),
    child: F1Button(
      'Call',
      kind: F1ButtonKind.ghost,
      small: true,
      expand: false,
      onPressed: () => callPhone(context, phone),
    ),
  );
}

/// The whole page could not load. A refusal from the server has its own
/// words; anything else is most likely the internet.
class ShipmentLoadFailed extends StatelessWidget {
  const ShipmentLoadFailed({
    super.key,
    required this.error,
    required this.onRetry,
  });
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => error is RepositoryException
      ? F1LoadFailed(
          title: 'Could not load this',
          body: errorMessage(error),
          onRetry: onRetry,
        )
      : F1LoadFailed(onRetry: onRetry);
}

/// The kit's search box. It searches once the person pauses, not on every
/// letter, and can be cleared.
class ShipmentSearch extends StatefulWidget {
  const ShipmentSearch({
    super.key,
    required this.placeholder,
    required this.controller,
    required this.onSearch,
  });
  final String placeholder;

  /// Kept by the screen, so it can also empty the box.
  final TextEditingController controller;
  final ValueChanged<String> onSearch;

  @override
  State<ShipmentSearch> createState() => _ShipmentSearchState();
}

class _ShipmentSearchState extends State<ShipmentSearch> {
  Timer? _typing;
  late String _last = widget.controller.text.trim();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _typing?.cancel();
    super.dispose();
  }

  void _changed() {
    _typing?.cancel();
    // An emptied box shows everything again without a wait.
    if (widget.controller.text.isEmpty) return _search();
    _typing = Timer(const Duration(milliseconds: 350), _search);
  }

  void _search() {
    final text = widget.controller.text.trim();
    if (text == _last) return;
    _last = text;
    widget.onSearch(text);
  }

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.centerRight,
    children: [
      F1Search(placeholder: widget.placeholder, controller: widget.controller),
      ValueListenableBuilder(
        valueListenable: widget.controller,
        builder: (_, value, _) => value.text.isEmpty
            ? const SizedBox.shrink()
            : Padding(
                padding: const EdgeInsets.only(right: 3),
                child: Tooltip(
                  message: 'Clear search',
                  excludeFromSemantics: true,
                  child: F1IconButton(
                    F1Icons.close,
                    label: 'Clear search',
                    // Solid, so long text does not show through.
                    filled: F1Colors.surface,
                    color: F1Colors.ink3,
                    onTap: widget.controller.clear,
                  ),
                ),
              ),
      ),
    ],
  );
}

/// One row's slice of an `F1Panel`. A panel builds all its rows at once; a
/// list of thousands must build only those on screen, so each row draws its
/// own part of the panel's edge.
class PanelSlice extends StatelessWidget {
  const PanelSlice({
    super.key,
    required this.first,
    required this.last,
    required this.child,
  });
  final bool first;
  final bool last;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    const line = BorderSide(color: F1Colors.line);
    final corners = BorderRadius.vertical(
      top: first ? F1Radius.card.topLeft : Radius.zero,
      bottom: last ? F1Radius.card.bottomLeft : Radius.zero,
    );
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: corners,
        border: Border(
          left: line,
          right: line,
          top: line,
          bottom: last ? line : BorderSide.none,
        ),
      ),
      child: Material(
        color: F1Colors.surface,
        borderRadius: corners,
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}

/// The place on the road in words, for the top of the details.
String shipmentPlace(ShipmentModel s) => switch (F1Status.of(s.status)) {
  _ when s.isComing => 'Truck is coming to ${s.pickupCity}',
  _ when s.isAtPickup => 'Truck is at the pickup',
  F1Status.booked || F1Status.assigned => 'Waiting in ${s.pickupCity}',
  F1Status.pickedUp => 'Picked up in ${s.pickupCity}',
  F1Status.toHub => 'On the way to a hub',
  F1Status.atHub => 'At a hub',
  F1Status.moving => 'On the way',
  F1Status.delivered => 'Reached ${s.receiverCity}',
  F1Status.cancelled => 'Cancelled',
};

/// What has happened, oldest first, as the server recorded it.
List<F1Event> shipmentEvents(ShipmentModel s, List<StatusUpdate> updates) => [
  for (final (i, u) in updates.indexed)
    (
      time: shipmentTime(u.createdAt),
      date: shipmentDay(u.createdAt),
      // The way to the pickup has no status of its own, only these words.
      title: _isPickupTrip(u)
          ? u.note!
          : _isChange(u)
          ? 'Booking changed'
          : _eventName(u.status),
      body: _isPickupTrip(u)
          ? u.city
          : _isChange(u)
          ? u.note!.replaceFirst(RegExp('^Booking changed(: )?'), '')
          : joinFilled([u.city, u.note], ' · '),
      when: s.isActive && i == updates.length - 1 ? F1When.now : F1When.done,
    ),
];

bool _isChange(StatusUpdate u) =>
    u.status == 'pending' && (u.note?.startsWith('Booking changed') ?? false);

bool _isPickupTrip(StatusUpdate u) =>
    u.status == 'assigned' && (u.note?.endsWith('the pickup') ?? false);

String _eventName(String code) => switch (code) {
  'pending' => 'Booked',
  'assigned' => 'Truck assigned',
  'picked_up' || 'picked_up_by_ops' => 'Picked up',
  'in_transit_to_transporter' => 'On the way to hub',
  'at_hub' || 'arrived_at_hub' => 'Arrived at hub',
  'handed_to_transporter' => 'Handed to transporter',
  'in_transit' || 'in_transit_to_receiver' => 'In transit',
  'delivered' => 'Delivered',
  'cancelled' => 'Cancelled',
  // A status this version does not know yet: show the server's own word.
  _ when code.isEmpty => 'Update',
  _ => '${code[0].toUpperCase()}${code.substring(1).replaceAll('_', ' ')}',
};

/// The parts that have text, or null when none has.
String? joinFilled(List<String?> parts, [String between = ', ']) {
  final filled = parts.where((p) => p != null && p.isNotEmpty);
  return filled.isEmpty ? null : filled.join(between);
}
