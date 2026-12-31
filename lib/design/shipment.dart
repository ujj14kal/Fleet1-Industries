import 'package:flutter/material.dart';

import 'controls.dart';
import 'icons.dart';
import 'layout.dart';
import 'tokens.dart';

/// Where a shipment is, in the words and colours of the design. [stage] is its
/// place on the five-step road: Booked, Picked up, At hub, Moving, Delivered.
enum F1Status {
  booked('Booked', 0, F1Colors.amberTint, F1Colors.amberInk),
  assigned('Assigned', 0, F1Colors.navyTint, F1Colors.navy),
  pickedUp('Picked up', 1, F1Colors.navyTint, F1Colors.navy),
  toHub('To hub', 1, F1Colors.navy, F1Colors.onNavy),
  atHub('At hub', 2, F1Colors.navyTint, F1Colors.navy),
  moving('In transit', 3, F1Colors.navy, F1Colors.onNavy),
  delivered('Delivered', 4, F1Colors.greenTint, F1Colors.greenInk),
  cancelled('Cancelled', -1, F1Colors.redTint, F1Colors.red);

  const F1Status(this.label, this.stage, this.fill, this.text);
  final String label;
  final int stage;
  final Color fill;
  final Color text;

  /// The names of the five steps, in order.
  static const stages = [
    'Booked',
    'Picked up',
    'At hub',
    'Moving',
    'Delivered',
  ];

  /// From the status saved in the database.
  static F1Status of(String code) => switch (code) {
    'assigned' => assigned,
    'picked_up' || 'picked_up_by_ops' => pickedUp,
    'in_transit_to_transporter' => toHub,
    'at_hub' || 'arrived_at_hub' || 'handover' => atHub,
    'in_transit' ||
    'in_transit_to_receiver' ||
    'handed_to_transporter' => moving,
    'delivered' => delivered,
    'cancelled' => cancelled,
    _ => booked,
  };
}

/// The mark fills up as the shipment moves on, so the state can be read
/// without colour.
class F1Badge extends StatelessWidget {
  const F1Badge(this.status, {super.key, this.label});
  final F1Status status;

  /// Replaces the usual word.
  final String? label;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 24),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(color: status.fill, borderRadius: F1Radius.sm),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        _mark,
        Flexible(
          child: Text(
            label ?? status.label,
            style: F1Text.badge.copyWith(color: status.text),
          ),
        ),
      ],
    ),
  );

  Widget get _mark => switch (status) {
    F1Status.delivered => F1Icon(F1Icons.check, size: 12, color: status.text),
    F1Status.cancelled => F1Icon(F1Icons.close, size: 12, color: status.text),
    _ => Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: status.fill == F1Colors.navy ? F1Colors.amber : status.text,
          width: 2,
        ),
        color: status.fill == F1Colors.navy ? F1Colors.amber : null,
        gradient: status.fill == F1Colors.navyTint
            ? LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [
                  status.text,
                  status.text,
                  const Color(0x00000000),
                  const Color(0x00000000),
                ],
                stops: const [0, .5, .5, 1],
              )
            : null,
      ),
    ),
  };
}

/// Five short bars: navy behind, amber now, grey ahead. All navy when
/// delivered, all grey when cancelled.
class F1Steps extends StatelessWidget {
  const F1Steps(this.status, {super.key, this.width = 64, this.height = 4});
  final F1Status status;
  final double? width;
  final double height;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: width,
      height: height,
      child: Row(
        spacing: height > 4 ? 3 : 2,
        children: [
          for (var i = 0; i < 5; i++)
            Expanded(
              child: AnimatedContainer(
                duration: F1Motion.of(context, F1Motion.page),
                decoration: BoxDecoration(
                  borderRadius: F1Radius.pill,
                  color: i < status.stage || status == F1Status.delivered
                      ? F1Colors.navy
                      : i == status.stage
                      ? F1Colors.amber
                      : F1Colors.line,
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// One shipment in a list. Put these in an `F1Panel` with no padding.
class F1ShipmentRow extends StatelessWidget {
  const F1ShipmentRow({
    super.key,
    required this.from,
    required this.to,
    required this.sub,
    required this.status,
    this.statusLabel,
    this.onTap,
  });

  final String from;
  final String to;

  /// Code, goods and time: `F11234 · Electronics · 9:05 am`.
  final String sub;
  final F1Status status;
  final String? statusLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          spacing: 12,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  F1Route(from, to),
                  Text(sub, style: F1Text.sub),
                ],
              ),
            ),
            F1AtMost(
              share: .4,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: 8,
                children: [
                  F1Badge(status, label: statusLabel),
                  F1Steps(status),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// `Bengaluru → Mumbai`, read aloud as "Bengaluru to Mumbai".
class F1Route extends StatelessWidget {
  const F1Route(this.from, this.to, {super.key, this.style});
  final String from;
  final String to;

  /// [F1Text.rowName] unless given.
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final look = style ?? F1Text.rowName;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '$from '),
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: F1Icon(F1Icons.arrow, size: 14, color: look.color),
          ),
          TextSpan(text: ' $to'),
        ],
      ),
      semanticsLabel: '$from to $to',
      style: look,
    );
  }
}

/// How full a truck is, from 0 to 1. Above 1 the extra part turns red.
class F1Meter extends StatelessWidget {
  const F1Meter(this.fill, {super.key, this.color = F1Colors.navy, this.track});
  final double fill;
  final Color color;
  final Color? track;

  @override
  Widget build(BuildContext context) {
    final over = fill > 1;
    return Semantics(
      label: '${(fill * 100).round()}% full',
      child: ClipRRect(
        borderRadius: F1Radius.pill,
        child: Container(
          height: 8,
          color: over ? F1Colors.red : track ?? F1Colors.line,
          alignment: Alignment.centerLeft,
          child: TweenAnimationBuilder(
            tween: Tween(begin: 0.0, end: over ? 1 / fill : fill.clamp(0, 1)),
            duration: F1Motion.of(context, const Duration(milliseconds: 500)),
            curve: F1Motion.curve,
            builder: (_, value, _) => FractionallySizedBox(
              widthFactor: value.toDouble(),
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: over ? F1Colors.navy : color,
                  borderRadius: over ? null : F1Radius.pill,
                  border: over
                      ? const Border(
                          right: BorderSide(color: F1Colors.surface, width: 2),
                        )
                      : null,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A truck, or a way to travel, that can be picked. Green when the load is
/// under its limit, red and not pickable when over.
class F1TruckCard extends StatelessWidget {
  const F1TruckCard({
    super.key,
    required this.picture,
    required this.title,
    required this.sub,
    required this.selected,
    required this.onTap,
    this.fits,
    this.tag,
    this.fill,
    this.verdict,
    this.detail,
  });

  /// A truck photo, or an [F1Rig].
  final Widget picture;
  final String title;

  /// `8 ft · carries 1,000 kg`.
  final String sub;
  final bool selected;
  final VoidCallback? onTap;

  /// True for under the limit, false for over, null when it is not known.
  final bool? fits;

  /// A green word after the title: "Best fit".
  final String? tag;

  /// How full, from 0. Leave out to hide the meter.
  final double? fill;

  /// Left of the meter: "Under limit".
  final String? verdict;

  /// Right of the meter: `100 kg spare`.
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final over = fits == false;
    final tone = over
        ? F1Colors.red
        : fits == true
        ? F1Colors.greenInk
        : F1Colors.ink;
    final edge = over
        ? F1Colors.red
        : selected
        ? F1Colors.navy
        : F1Colors.line;
    final narrow = MediaQuery.sizeOf(context).width < 380;
    return Semantics(
      button: !over,
      selected: selected,
      enabled: !over,
      child: Material(
        color: over
            ? F1Colors.redTint
            : fits == true
            ? F1Colors.greenTint
            : F1Colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: F1Radius.card,
          side: BorderSide(color: edge, width: selected && !over ? 2 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: over ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: narrow ? 80 : 104,
                  height: narrow ? 72 : 90,
                  clipBehavior: Clip.antiAlias,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: F1Colors.navyTint,
                    borderRadius: F1Radius.md,
                  ),
                  child: Opacity(opacity: over ? .5 : 1, child: picture),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text.rich(
                                  TextSpan(
                                    text: title,
                                    children: [
                                      if (tag != null)
                                        TextSpan(
                                          text: '  $tag',
                                          style: F1Text.badge.copyWith(
                                            color: F1Colors.greenInk,
                                          ),
                                        ),
                                    ],
                                  ),
                                  style: F1Text.name,
                                ),
                                Text(sub, style: F1Text.sub),
                              ],
                            ),
                          ),
                          if (!over) F1Radio(selected: selected),
                        ],
                      ),
                      if (verdict != null || detail != null) ...[
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          spacing: 8,
                          children: [
                            if (verdict != null)
                              Flexible(
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  spacing: 6,
                                  children: [
                                    if (fits != null)
                                      F1Icon(
                                        over ? F1Icons.alert : F1Icons.check,
                                        size: 14,
                                        color: tone,
                                      ),
                                    Flexible(
                                      child: Text(
                                        verdict!,
                                        style: F1Text.badge.copyWith(
                                          fontSize: 13,
                                          color: tone,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            if (detail != null)
                              Flexible(
                                child: Text(
                                  detail!,
                                  textAlign: TextAlign.end,
                                  style: F1Text.sub.copyWith(
                                    color: over ? F1Colors.red : null,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                      if (fill != null) ...[
                        const SizedBox(height: 6),
                        F1Meter(
                          fill!,
                          color: fits == true
                              ? F1Colors.greenInk
                              : F1Colors.navy,
                          track: fits == true ? F1Colors.surface : null,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Goods, units and weight side by side. The first gets the most room. More
/// than three go on a second line, so that an amount is never cut in two. Put
/// it in an `F1Panel` with no padding.
class F1Specs extends StatelessWidget {
  const F1Specs(this.items, {super.key});
  final List<(String label, String value)> items;

  @override
  Widget build(BuildContext context) {
    final perLine = items.length == 4 ? 2 : 3;
    return Column(
      children: [
        for (var at = 0; at < items.length; at += perLine)
          DecoratedBox(
            decoration: BoxDecoration(
              border: at == 0
                  ? null
                  : const Border(top: BorderSide(color: F1Colors.line)),
            ),
            child: _line(items.skip(at).take(perLine).toList()),
          ),
      ],
    );
  }

  Widget _line(List<(String, String)> items) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, (label, value)) in items.indexed)
          Expanded(
            flex: i == 0 && items.length > 2 ? 5 : 4,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
              decoration: BoxDecoration(
                border: i == 0
                    ? null
                    : const Border(left: BorderSide(color: F1Colors.line)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(
                    label,
                    style: F1Text.fine.copyWith(color: F1Colors.ink3),
                  ),
                  Text(value, style: F1Text.rowName),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

enum F1When { done, now, next }

/// One line of an [F1Timeline].
typedef F1Event = ({
  String time,
  String? date,
  String title,
  String? body,
  F1When when,
});

/// What has happened to a shipment and what comes next.
class F1Timeline extends StatelessWidget {
  const F1Timeline(this.events, {super.key});
  final List<F1Event> events;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final (i, e) in events.indexed)
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              SizedBox(
                width: MediaQuery.textScalerOf(context).scale(60).clamp(60, 96),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      e.time,
                      textAlign: TextAlign.end,
                      style: F1Text.sub.copyWith(
                        height: 22 / 13,
                        fontWeight: FontWeight.w600,
                        color: F1Colors.ink,
                        fontFeatures: F1Text.tabular,
                      ),
                    ),
                    if (e.date != null)
                      Text(
                        e.date!,
                        textAlign: TextAlign.end,
                        style: F1Text.fine.copyWith(
                          color: F1Colors.ink3,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                  ],
                ),
              ),
              CustomPaint(
                size: const Size(12, 0),
                painter: _TimelineMark(e.when, last: i == events.length - 1),
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    bottom: i == events.length - 1 ? 0 : 20,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.title,
                        style: F1Text.name.copyWith(
                          color: e.when == F1When.next ? F1Colors.ink3 : null,
                        ),
                      ),
                      if (e.body != null) Text(e.body!, style: F1Text.sub),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

class _TimelineMark extends CustomPainter {
  const _TimelineMark(this.when, {required this.last});
  final F1When when;
  final bool last;

  @override
  void paint(Canvas canvas, Size size) {
    const centre = Offset(6, 11);
    if (!last) {
      final pen = Paint()
        ..strokeWidth = 2
        ..color = when == F1When.done ? F1Colors.navy : F1Colors.lineStrong;
      final end = size.height + 5;
      if (when == F1When.done) {
        canvas.drawLine(centre, Offset(6, end), pen);
      } else {
        for (var y = 19.0; y < end; y += 8) {
          canvas.drawLine(Offset(6, y), Offset(6, (y + 4).clamp(0, end)), pen);
        }
      }
    }
    switch (when) {
      case F1When.done:
        canvas.drawCircle(centre, 6, Paint()..color = F1Colors.navy);
      case F1When.now:
        canvas
          ..drawCircle(centre, 10, Paint()..color = F1Colors.amberTint)
          ..drawCircle(centre, 6, Paint()..color = F1Colors.amber);
      case F1When.next:
        canvas
          ..drawCircle(centre, 6, Paint()..color = F1Colors.lineStrong)
          ..drawCircle(centre, 4, Paint()..color = F1Colors.surface);
    }
  }

  @override
  bool shouldRepaint(_TimelineMark old) => old.when != when || old.last != last;
}

/// A road with a truck that drives to the current stop. On navy it shows the
/// steps of a form; on white, a shipment on its way.
class F1Road extends StatelessWidget {
  const F1Road({
    super.key,
    required this.stops,
    required this.index,
    this.onNavy = false,
    this.partLoad = false,
  });

  final List<String> stops;
  final int index;
  final bool onNavy;
  final bool partLoad;

  @override
  Widget build(BuildContext context) {
    final drive = F1Motion.of(context, const Duration(milliseconds: 550));
    final done = onNavy ? F1Colors.amber : F1Colors.navy;
    return Semantics(
      label: 'Step ${index + 1} of ${stops.length}: ${stops[index]}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: LayoutBuilder(
          builder: (context, box) {
            // The stops sit at the middle of equal columns, over their names.
            final slot = box.maxWidth / stops.length;
            final reach = box.maxWidth - slot;
            final part = stops.length < 2 ? 0.0 : index / (stops.length - 1);
            Widget bar(Color c, double width) => AnimatedPositioned(
              duration: drive,
              curve: F1Motion.curve,
              left: slot / 2,
              width: width,
              top: 34,
              height: 4,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: F1Radius.pill,
                ),
              ),
            );
            return Column(
              children: [
                SizedBox(
                  height: 44,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      bar(onNavy ? F1Colors.navyMid : F1Colors.line, reach),
                      bar(done, reach * part),
                      for (var i = 0; i < stops.length; i++)
                        Positioned(
                          left: slot * (i + .5) - 5,
                          top: 31,
                          child: AnimatedContainer(
                            duration: drive,
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: i <= index
                                  ? done
                                  : onNavy
                                  ? F1Colors.navy
                                  : F1Colors.surface,
                              border: Border.all(
                                width: 2,
                                color: i <= index
                                    ? done
                                    : onNavy
                                    ? F1Colors.navyMid
                                    : F1Colors.lineStrong,
                              ),
                            ),
                          ),
                        ),
                      AnimatedPositioned(
                        duration: drive,
                        curve: F1Motion.curve,
                        left: slot / 2 + reach * part - 27,
                        bottom: 14,
                        child: F1Rig(
                          width: 54,
                          partLoad: partLoad,
                          onNavy: onNavy,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    for (final (i, stop) in stops.indexed)
                      Expanded(
                        child: Text(
                          stop,
                          textAlign: TextAlign.center,
                          style: F1Text.fine.copyWith(
                            color: onNavy
                                ? (i == index
                                      ? F1Colors.amber
                                      : F1Colors.onNavy)
                                : (i == index ? F1Colors.ink : F1Colors.ink3),
                            fontWeight: i == index ? FontWeight.w700 : null,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// How many shipments are at each stage. Tapping one opens that list.
class F1Stages extends StatelessWidget {
  const F1Stages({super.key, required this.counts, required this.onTap});

  /// Five counts, in the order of [F1Status.stages].
  final List<int> counts;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (i, stage) in F1Status.stages.indexed)
        Expanded(
          child: Semantics(
            button: true,
            label: '$stage, ${counts[i]}',
            excludeSemantics: true,
            onTap: () => onTap(i),
            child: InkWell(
              onTap: () => onTap(i),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  spacing: 8,
                  children: [
                    Text(
                      '${counts[i]}',
                      style: F1Text.label.copyWith(
                        color: F1Colors.ink2,
                        fontFeatures: F1Text.tabular,
                      ),
                    ),
                    SizedBox(
                      height: 12,
                      child: Row(
                        children: [
                          Expanded(child: _line(i > 0)),
                          Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _dot(i),
                              border: Border.all(
                                width: 2,
                                color: _dot(i) ?? F1Colors.navy,
                              ),
                            ),
                          ),
                          Expanded(child: _line(i < 4)),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          stage,
                          style: F1Text.fine.copyWith(
                            color: F1Colors.ink2,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
    ],
  );

  static Color? _dot(int i) => switch (i) {
    3 => F1Colors.amber,
    4 => F1Colors.greenInk,
    _ => null,
  };

  static Widget _line(bool shown) =>
      Container(height: 4, color: shown ? F1Colors.line : null);
}

/// An Indian number plate, as painted on the truck.
class F1Plate extends StatelessWidget {
  const F1Plate(this.number, {super.key});
  final String number;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Truck number $number',
    excludeSemantics: true,
    child: Container(
      padding: const EdgeInsets.fromLTRB(3, 1, 8, 1),
      decoration: BoxDecoration(
        color: F1Colors.plate,
        borderRadius: const BorderRadius.all(Radius.circular(6)),
        border: Border.all(color: F1Colors.ink, width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
            decoration: const BoxDecoration(
              color: F1Colors.navy,
              borderRadius: BorderRadius.all(Radius.circular(3)),
            ),
            child: Text(
              'IND',
              textScaler: TextScaler.noScaling,
              style: F1Text.badge.copyWith(
                fontSize: 8,
                height: 1.25,
                color: F1Colors.onNavy,
              ),
            ),
          ),
          Flexible(
            child: Text(
              number,
              style: F1Text.badge.copyWith(
                fontSize: 13,
                height: 18 / 13,
                fontWeight: FontWeight.w800,
                letterSpacing: .5,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Grey shapes that stand where text will be. Give it the same size as what
/// it stands for, so nothing jumps when the real thing arrives.
class F1Skeleton extends StatefulWidget {
  const F1Skeleton({
    super.key,
    this.width = double.infinity,
    this.height = 16,
    this.radius = F1Radius.sm,
  });

  final double width;
  final double height;
  final BorderRadius radius;

  @override
  State<F1Skeleton> createState() => _F1SkeletonState();
}

class _F1SkeletonState extends State<F1Skeleton>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AnimatedBuilder(
      animation: _pulse,
      builder: (_, _) => Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: Color.lerp(
            const Color(0xFFE3E7EF),
            const Color(0xFFF3F5F9),
            _pulse.value,
          ),
          borderRadius: widget.radius,
        ),
      ),
    ),
  );
}
