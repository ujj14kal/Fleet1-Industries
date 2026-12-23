import 'package:flutter/material.dart';

import '../../../../core/config/app_config.dart';
import '../../../../design/design.dart';
import 'create_pieces.dart';

/// Parts of the design that have no backend yet. They look and open as
/// designed, but nothing here is stored or reaches a booking.

typedef Gate = ({String name, String note, Offset shift});

// STATIC: needs a table of loading gates per pickup address (name, note,
// position) and a gate column on bookings. These are examples from the design
// and are shown with sample data only.
const _gates = <Gate>[
  (
    name: 'Gate 1 · Main entrance',
    note: 'Visitor parking, security check',
    shift: Offset.zero,
  ),
  (
    name: 'Gate 2 · Loading dock',
    note: 'Wide gate, trucks up to 22 ft',
    shift: Offset(-48, 36),
  ),
  (
    name: 'Gate 3 · Warehouse',
    note: 'Narrow lane, small trucks only',
    shift: Offset(40, -42),
  ),
];

// STATIC: needs a table of saved shipments (a name and all form fields) with
// calls to list and save them. These are examples from the design and are
// shown with sample data only.
const _shipments = [
  (
    name: 'Weekly electronics',
    sub: 'Bengaluru → Mumbai\n480 kg · Part load · Priya Nair',
  ),
  (
    name: 'Textile run',
    sub: 'Surat → Jaipur\n1,200 kg · Full truck · Anil Mehta',
  ),
  (
    name: 'Office furniture',
    sub: 'Chennai → Hyderabad\n1,200 kg · Part load · Sana Ali',
  ),
];

/// "Use a saved shipment" on the first step.
class SavedShipmentRow extends StatelessWidget {
  const SavedShipmentRow({super.key, this.examples = AppConfig.useSampleData});
  final bool examples;

  Future<void> _open(BuildContext context) async {
    final picked = await showF1Sheet<bool>(
      Navigator.of(context, rootNavigator: true).context,
      title: 'Saved shipments',
      builder: (sheet) => examples
          ? F1Panel(
              padding: EdgeInsets.zero,
              zones: [
                for (final s in _shipments)
                  F1Row(
                    title: s.name,
                    sub: s.sub,
                    trailing: const SizedBox.shrink(),
                    onTap: () => Navigator.pop(sheet, true),
                  ),
              ],
            )
          : const F1Empty(
              icon: F1Icons.bookmark,
              title: 'No saved shipments yet',
              body: 'Saving shipments is coming soon.',
            ),
    );
    // STATIC: fill the form from the chosen shipment once they are stored.
    if (picked == true && context.mounted) {
      showF1Toast(context, 'Coming soon. Nothing was filled in.');
    }
  }

  @override
  Widget build(BuildContext context) => FillFromRow(
    icon: F1Icons.bookmark,
    title: 'Use a saved shipment',
    sub: examples
        ? '${_shipments.length} examples. Coming soon'
        : 'None saved yet',
    onTap: () => _open(context),
  );
}

/// "Save this shipment" on the last step.
class SaveShipmentBox extends StatelessWidget {
  const SaveShipmentBox({
    super.key,
    required this.value,
    required this.name,
    required this.onChanged,
  });

  final bool value;
  final TextEditingController name;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => F1Panel(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    zones: [
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // STATIC: needs the table of saved shipments described above.
          F1Check(
            label: 'Save this shipment',
            sub: value
                ? 'Coming soon. It will not be saved yet'
                : 'Reuse all these details next time',
            value: value,
            onChanged: onChanged,
          ),
          if (value) ...[
            const SizedBox(height: 8),
            F1Field(label: 'Name it (optional)', controller: name),
            const SizedBox(height: 8),
          ],
        ],
      ),
    ],
  );
}

/// "Set loading gate on map" on the first step.
class GateRow extends StatelessWidget {
  const GateRow({
    super.key,
    required this.gate,
    required this.city,
    required this.onPicked,
  });

  final String? gate;
  final String? city;
  final ValueChanged<String> onPicked;

  @override
  Widget build(BuildContext context) => FillFromRow(
    icon: F1Icons.location,
    title: gate ?? 'Set loading gate on map',
    sub: gate == null
        ? 'So the truck comes to the right gate'
        : 'Not sent with the booking yet. Write it in the notes below',
    onTap: () async {
      final picked = await Navigator.of(context, rootNavigator: true)
          .push<String>(
            MaterialPageRoute(
              builder: (_) => LoadingGatePage(city: city, picked: gate),
            ),
          );
      if (picked == null || !context.mounted) return;
      onPicked(picked);
      // STATIC: send the gate with the booking once bookings can hold one.
      showF1Toast(context, 'Coming soon. The gate is not sent yet.');
    },
  );
}

/// Pick the gate the truck comes to. Pops with its name.
class LoadingGatePage extends StatefulWidget {
  const LoadingGatePage({
    super.key,
    required this.city,
    this.picked,
    this.examples = AppConfig.useSampleData,
  });

  final String? city;
  final String? picked;
  final bool examples;

  @override
  State<LoadingGatePage> createState() => _LoadingGatePageState();
}

class _LoadingGatePageState extends State<LoadingGatePage> {
  late int _at = () {
    final at = _gates.indexWhere((g) => g.name == widget.picked);
    return at < 0 ? 1 : at;
  }();

  @override
  Widget build(BuildContext context) {
    final shift = widget.examples ? _gates[_at].shift : Offset.zero;
    return Scaffold(
      backgroundColor: F1Colors.background,
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                // STATIC: a drawing. Needs the pickup address's position and
                // a real map with the gates on it.
                Positioned.fill(
                  child: ClipRect(
                    child: TweenAnimationBuilder(
                      tween: Tween(end: shift),
                      duration: F1Motion.of(
                        context,
                        const Duration(milliseconds: 600),
                      ),
                      curve: F1Motion.curve,
                      builder: (_, at, _) =>
                          CustomPaint(painter: _DrawnMap(at)),
                    ),
                  ),
                ),
                if (widget.examples)
                  const Center(
                    child: SingleChildScrollView(
                      physics: NeverScrollableScrollPhysics(),
                      child: _Pin(),
                    ),
                  ),
                SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      spacing: 12,
                      children: [
                        DecoratedBox(
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            boxShadow: F1Shadow.floating,
                          ),
                          child: F1IconButton(
                            F1Icons.back,
                            label: 'Back',
                            filled: F1Colors.surface,
                            color: F1Colors.ink,
                            onTap: () => Navigator.pop(context),
                          ),
                        ),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            decoration: const BoxDecoration(
                              color: F1Colors.surface,
                              borderRadius: F1Radius.pill,
                              boxShadow: F1Shadow.floating,
                            ),
                            child: Text(
                              'Loading gate in ${widget.city ?? 'your city'}',
                              style: F1Text.label,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          // As tall as its choices, and the map gets the rest.
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .6,
            ),
            child: DecoratedBox(
              decoration: const BoxDecoration(
                color: F1Colors.background,
                borderRadius: F1Radius.sheet,
                boxShadow: F1Shadow.docked,
              ),
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: _choices(),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _choices() => [
    if (widget.examples)
      F1Panel(
        padding: EdgeInsets.zero,
        zones: [
          for (final (i, g) in _gates.indexed)
            Semantics(
              selected: i == _at,
              child: F1Row(
                title: g.name,
                sub: g.note,
                trailing: F1Radio(selected: i == _at),
                onTap: () => setState(() => _at = i),
              ),
            ),
        ],
      )
    else
      const F1Empty(
        icon: F1Icons.location,
        title: 'No gates yet',
        body: 'Choosing a gate on the map is coming soon.',
      ),
    Text(
      widget.examples
          ? 'Example gates. Your choice is not sent with the booking yet.'
          : 'Until then, write the gate in the pickup notes.',
      style: F1Text.sub,
    ),
    if (widget.examples)
      F1Button.go(
        'Confirm this gate',
        onPressed: () => Navigator.pop(context, _gates[_at].name),
      )
    else
      F1Button.go('Go back', onPressed: () => Navigator.pop(context)),
  ];
}

class _Pin extends StatelessWidget {
  const _Pin();

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: const BoxDecoration(
          color: F1Colors.ink,
          borderRadius: F1Radius.pill,
        ),
        child: Text(
          'Truck comes here',
          style: F1Text.badge.copyWith(color: F1Colors.onNavy),
        ),
      ),
      const SizedBox(height: 6),
      Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: F1Colors.amber,
          border: Border.all(color: F1Colors.navy, width: 7),
        ),
      ),
      Container(width: 3, height: 20, color: F1Colors.navy),
    ],
  );
}

/// A few streets and a park, moved by [shift].
class _DrawnMap extends CustomPainter {
  const _DrawnMap(this.shift);
  final Offset shift;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(const Color(0xFFE6ECEE), BlendMode.src);
    canvas.translate(shift.dx, shift.dy);
    final w = size.width, h = size.height;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * .55, h * .6, 92, 82),
        const Radius.circular(10),
      ),
      Paint()..color = const Color(0xFFD3E8D3),
    );
    void road(double width, double x1, double y1, double x2, double y2) =>
        canvas.drawLine(
          Offset(w * x1, h * y1),
          Offset(w * x2, h * y2),
          Paint()
            ..color = F1Colors.surface
            ..strokeWidth = width,
        );
    road(16, -.3, .28, 1.3, .02);
    road(12, -.3, .7, 1.3, .48);
    road(16, .74, -.2, .92, 1.2);
    road(9, .38, -.2, .45, 1.2);
    road(9, -.3, .4, 1.3, .92);
    road(12, -.02, .3, .08, 1.2);
  }

  @override
  bool shouldRepaint(_DrawnMap old) => old.shift != shift;
}
