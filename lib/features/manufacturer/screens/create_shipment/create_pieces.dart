import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../design/design.dart';

/// A pill-shaped row that opens a list and fills in the form from it.
class FillFromRow extends StatelessWidget {
  const FillFromRow({
    super.key,
    required this.icon,
    required this.title,
    required this.sub,
    required this.onTap,
  });

  final F1Icons icon;
  final String title;
  final String sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Material(
      color: F1Colors.surface,
      shape: const StadiumBorder(side: BorderSide(color: F1Colors.line)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            spacing: 12,
            children: [
              F1Icon(icon, color: F1Colors.ink),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title, style: F1Text.rowName),
                    Text(sub, style: F1Text.sub),
                  ],
                ),
              ),
              const F1Icon(F1Icons.chevron, color: F1Colors.ink),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The truck on the "How should it travel?" cards, with its boxes: all yours,
/// or half of the space left for other goods.
class CargoTruck extends StatelessWidget {
  const CargoTruck({super.key, required this.full});
  final bool full;

  @override
  Widget build(BuildContext context) {
    final boxes = StringBuffer();
    for (var row = 0; row < 2; row++) {
      for (var i = 0; i < 4; i++) {
        final x = 6 + i * 17.75, y = 11.5 + row * 19.5;
        boxes.write(
          full || i >= 2
              ? '<rect x="$x" y="$y" width="16.75" height="18.5" rx="2" fill="#ffa800"/>'
                    '<path d="M${x + 6} ${y}h4.75v7h-4.75z" fill="#8a5a00"/>'
              : '<rect x="${x + .75}" y="${y + .75}" width="15.25" height="17" rx="2" '
                    'fill="none" stroke="#64748b" stroke-width="1.25" stroke-dasharray="3 2.5"/>',
        );
      }
    }
    final wheels = [
      for (final x in const [17, 35, 94])
        '<circle cx="$x" cy="58" r="8" fill="#0f172a"/>'
            '<circle cx="$x" cy="58" r="3" fill="#ffffff"/>',
    ].join();
    return SvgPicture.string(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 112 70">'
      '<rect x="3" y="8" width="76" height="44" rx="4" fill="#ffffff" '
      'stroke="#1f2f58" stroke-width="2.5"/>$boxes'
      '<path fill="#1f2f58" d="M82 19h12.5a5 5 0 0 1 4.2 2.3l8.6 13.4a6 6 0 0 1 .9 3.2V53H82zM2 51h106.2v5H2z"/>'
      '<path fill="#eef1f9" d="M86 24h8.5l6.5 10.5H86z"/>'
      '<path fill="#ffa800" d="M103.5 42h4.7v5h-4.7z"/>$wheels'
      '<path d="M2 68h108" stroke="#64748b" stroke-width="1.5" stroke-linecap="round"/></svg>',
      width: 96,
      excludeFromSemantics: true,
    );
  }
}
