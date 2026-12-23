import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../design/design.dart';
import '../../../shared/constants/cities.dart';

/// The lorry on its road, one dot for each step.
class SignUpRoad extends StatelessWidget {
  const SignUpRoad({super.key, required this.steps, required this.index});
  final int steps;
  final int index;

  @override
  Widget build(BuildContext context) {
    final drive = F1Motion.of(context, const Duration(milliseconds: 550));
    // The bar's subtitle says the same in words.
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 44),
        child: SizedBox(
          height: 41,
          child: LayoutBuilder(
            builder: (context, box) {
              final gap = box.maxWidth / (steps - 1);
              Widget line(Color c, double width) => AnimatedPositioned(
                duration: drive,
                curve: F1Motion.curve,
                left: 0,
                top: 33,
                width: width,
                height: 6,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: c,
                    borderRadius: F1Radius.pill,
                  ),
                ),
              );
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  line(F1Colors.navyMid, box.maxWidth),
                  line(F1Colors.amber, gap * index),
                  for (var i = 0; i < steps; i++)
                    Positioned(
                      left: gap * i - 5,
                      top: 31,
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i <= index ? F1Colors.amber : F1Colors.navy,
                          border: Border.all(
                            width: 2,
                            color: i <= index
                                ? F1Colors.amber
                                : F1Colors.navyMid,
                          ),
                        ),
                      ),
                    ),
                  AnimatedPositioned(
                    duration: drive,
                    curve: F1Motion.curve,
                    left: gap * index - 28,
                    top: 0,
                    child: const F1Rig(onNavy: true),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// A card that is chosen or not, with a navy edge when it is.
class PickCard extends StatelessWidget {
  const PickCard({
    super.key,
    required this.selected,
    required this.onTap,
    required this.child,
    this.below,
    this.tint = false,
  });
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  /// Inside the card, but not part of the button.
  final Widget? below;
  final bool tint;

  @override
  Widget build(BuildContext context) => Material(
    color: tint && selected ? F1Colors.navyTint : F1Colors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: F1Radius.card,
      side: BorderSide(
        color: selected ? F1Colors.navy : F1Colors.line,
        width: selected ? 2 : 1,
      ),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MergeSemantics(
          child: Semantics(
            button: true,
            selected: selected,
            child: InkWell(onTap: onTap, child: child),
          ),
        ),
        ?below,
      ],
    ),
  );
}

/// Manufacturer or transporter: a person on the left, words on the right.
class RoleCard extends StatelessWidget {
  const RoleCard({
    super.key,
    required this.picture,
    required this.title,
    required this.body,
    required this.selected,
    required this.onTap,
  });
  final String picture;
  final String title;
  final String body;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => PickCard(
    selected: selected,
    onTap: onTap,
    tint: true,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 208),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 56,
              child: Align(
                alignment: Alignment.bottomLeft,
                child: Transform.translate(
                  offset: const Offset(-4, 0),
                  child: AnimatedScale(
                    scale: selected ? 1.035 : 1,
                    alignment: Alignment.bottomCenter,
                    duration: F1Motion.of(context, F1Motion.page),
                    curve: F1Motion.curve,
                    child: Image.asset(
                      picture,
                      width: 192,
                      height: 192,
                      fit: BoxFit.contain,
                      alignment: Alignment.bottomLeft,
                      excludeFromSemantics: true,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              flex: 44,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 20, 12, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: F1Text.name.copyWith(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(body, style: F1Text.sub),
                    const SizedBox(height: 12),
                    const Spacer(),
                    Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: selected ? F1Colors.navy : F1Colors.surface,
                        border: Border.all(
                          color: selected ? F1Colors.navy : F1Colors.lineStrong,
                          width: 2,
                        ),
                      ),
                      child: selected
                          ? const F1Icon(
                              F1Icons.check,
                              size: 18,
                              color: F1Colors.onNavy,
                            )
                          : null,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Part load, full load or both.
class LoadCard extends StatelessWidget {
  const LoadCard({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    required this.selected,
    required this.onTap,
  });

  /// The lines of a 24px drawing.
  final String icon;
  final String title;
  final String body;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => PickCard(
    selected: selected,
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      child: Row(
        spacing: 14,
        children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: selected ? F1Colors.navy : F1Colors.navyTint,
            ),
            child: SvgPicture.string(
              '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" '
              'fill="none" stroke="${selected ? '#ffffff' : '#1f2f58'}" '
              'stroke-width="1.75" stroke-linecap="round" '
              'stroke-linejoin="round"><path d="$icon"/></svg>',
              width: 24,
              height: 24,
              excludeFromSemantics: true,
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  title,
                  style: F1Text.name.copyWith(fontWeight: FontWeight.w800),
                ),
                Text(body, style: F1Text.sub),
              ],
            ),
          ),
          F1Radio(selected: selected),
        ],
      ),
    ),
  );
}

/// One kind of truck. When chosen, it asks for the number plate.
class TruckPick extends StatelessWidget {
  const TruckPick({
    super.key,
    required this.truck,
    required this.plate,
    required this.onTap,
    required this.onPlate,
  });

  /// A row of `kTruckCatalogue`.
  final Map<String, dynamic> truck;

  /// Null when this truck is not chosen.
  final String? plate;
  final VoidCallback onTap;
  final ValueChanged<String> onPlate;

  static String _thousands(int n) =>
      '$n'.replaceAll(RegExp(r'(?<=\d)(?=(\d{3})+$)'), ',');

  @override
  Widget build(BuildContext context) {
    final name = (truck['name'] as String)
        .replaceFirst(' · ', ', ')
        .replaceFirst(RegExp(r'ft$'), ' ft');
    return PickCard(
      selected: plate != null,
      onTap: onTap,
      below: plate == null
          ? null
          : Container(
              margin: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: const BoxDecoration(
                color: F1Colors.navyTint,
                borderRadius: F1Radius.pill,
              ),
              child: Row(
                spacing: 8,
                children: [
                  const ExcludeSemantics(child: _PlateMark()),
                  Expanded(
                    child: Semantics(
                      label: 'Number plate of $name',
                      child: TextFormField(
                        initialValue: plate,
                        onChanged: (t) => onPlate(t.toUpperCase()),
                        textCapitalization: TextCapitalization.characters,
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(14),
                          TextInputFormatter.withFunction(
                            (_, v) => v.copyWith(text: v.text.toUpperCase()),
                          ),
                        ],
                        style: F1Text.link.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        cursorColor: F1Colors.navy,
                        decoration: InputDecoration(
                          hintText: 'Number plate (optional)',
                          hintStyle: F1Text.link.copyWith(
                            color: F1Colors.ink2,
                            fontWeight: FontWeight.w500,
                          ),
                          filled: false,
                          isDense: true,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 14,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 16, 10),
        child: Row(
          spacing: 12,
          children: [
            Image.asset(
              truck['img'] as String,
              width: 80,
              height: 56,
              fit: BoxFit.contain,
              excludeFromSemantics: true,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: F1Text.rowName),
                  Text(
                    '${_thousands(truck['cap_kg'] as int)} kg · '
                    '${truck['cat'] == 'part_load' ? 'Part' : 'Full'} load',
                    style: F1Text.sub,
                  ),
                ],
              ),
            ),
            F1Radio(selected: plate != null),
          ],
        ),
      ),
    );
  }
}

/// The blue corner of an Indian number plate.
class _PlateMark extends StatelessWidget {
  const _PlateMark();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
    decoration: BoxDecoration(
      color: F1Colors.plate,
      borderRadius: const BorderRadius.all(Radius.circular(6)),
      border: Border.all(color: F1Colors.ink, width: 1.5),
    ),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
      decoration: const BoxDecoration(
        color: F1Colors.navy,
        borderRadius: BorderRadius.all(Radius.circular(3)),
      ),
      child: Text(
        'IND',
        textScaler: TextScaler.noScaling,
        style: F1Text.badge.copyWith(
          fontSize: 7,
          height: 10 / 7,
          color: F1Colors.onNavy,
        ),
      ),
    ),
  );
}

/// Opens the list of cities. Null when it is closed without a choice.
Future<String?> pickCity(BuildContext context, String? chosen) =>
    showF1Sheet<String>(
      context,
      title: 'Base city',
      builder: (sheet) => Column(
        children: [
          for (final city in kCities.keys)
            F1Row(
              title: city,
              trailing: F1Radio(selected: city == chosen),
              onTap: () => Navigator.pop(sheet, city),
            ),
        ],
      ),
    );
