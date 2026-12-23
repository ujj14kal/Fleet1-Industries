import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/app_config.dart';
import '../../../core/models/shipment_model.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../design/design.dart';

/// Pieces shared by the shipment screens: the list, the details, the tags and
/// the delivery proof.

/// Whether parts of the design that have no data yet may show an example. Only
/// with sample data: a real company must never see made-up facts. Tests turn
/// it off to see what a real company sees.
bool showDesignExamples = AppConfig.useSampleData;

/// `9:05 am`
String shipmentTime(DateTime at) =>
    DateFormat('h:mm a', 'en_US').format(at.toLocal()).toLowerCase();

/// `22 Dec`, with the year when it is not this one.
String shipmentDay(DateTime at) {
  final day = at.toLocal();
  final thisYear = day.year == DateTime.now().year;
  return DateFormat(thisYear ? 'd MMM' : 'd MMM yyyy', 'en_US').format(day);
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
  } catch (_) {
    // Falls through to the message below.
  }
  if (!opened && context.mounted) {
    showF1Toast(context, 'Could not open the phone app. Call $phone.');
  }
}

/// True for a real number. The model puts a dash where there is none.
bool canCall(String? phone) => phone != null && phone.contains(RegExp(r'\d'));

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
  F1Status.booked || F1Status.assigned => 'Waiting in ${s.pickupCity}',
  F1Status.pickedUp => 'Picked up in ${s.pickupCity}',
  F1Status.toHub => 'On the way to a hub',
  F1Status.atHub => 'At a hub',
  F1Status.moving => 'On the way',
  F1Status.delivered => 'Reached ${s.receiverCity}',
  F1Status.cancelled => 'Cancelled',
};

/// The line under [shipmentPlace] while the goods are on their way.
// STATIC: needs an arrival time for each shipment from the backend.
String get shipmentArrival => showDesignExamples
    ? 'Arrives today, 6:30 pm'
    : 'Arrival time not available yet';

/// What stands beside the pickup city.
// STATIC: needs the loading gate saved with the booking.
String get pickupGate =>
    showDesignExamples ? 'Pickup · Gate 2 · Loading dock' : 'Pickup';

/// The history as the design shows it: oldest first, then the one step that
/// surely follows. [updates] come oldest first.
List<F1Event> shipmentEvents(ShipmentModel s, List<StatusUpdate> updates) {
  final open = s.isActive;
  final next = switch (F1Status.of(s.status)) {
    F1Status.booked || F1Status.assigned => ('Picked up', s.pickupCity),
    F1Status.toHub => ('Arrived at hub', null),
    F1Status.pickedUp || F1Status.atHub => ('In transit', null),
    F1Status.moving => ('Delivered', s.receiverCity),
    F1Status.delivered || F1Status.cancelled => null,
  };
  return [
    for (final (i, u) in updates.indexed)
      (
        time: shipmentTime(u.createdAt),
        date: shipmentDay(u.createdAt),
        title: _eventName(u.status),
        body: joinFilled([u.city, u.note], ' · '),
        when: open && i == updates.length - 1 ? F1When.now : F1When.done,
      ),
    if (next case (final title, final place)?)
      (time: 'Next', date: null, title: title, body: place, when: F1When.next),
  ];
}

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
