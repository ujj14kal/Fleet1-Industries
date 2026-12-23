import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'tokens.dart';

/// The FLEET1 icons, drawn on a 24px grid with a 1.75px line. The `cargo`
/// part is the amber block; [F1Icon] fills it only when asked.
enum F1Icons {
  home(
    '<path d="M4 10.8a2 2 0 0 1 .74-1.55l6-4.9a2 2 0 0 1 2.52 0l6 4.9A2 2 0 0 1 20 10.8V18a2.5 2.5 0 0 1-2.5 2.5h-11A2.5 2.5 0 0 1 4 18z"/>',
    '<path d="M9.25 20.5v-4a2.75 2.75 0 0 1 5.5 0v4z"/>',
  ),
  shipments(
    '<path d="M10.9 3.4a2.2 2.2 0 0 1 2.2 0l6 3.4a2.2 2.2 0 0 1 1.1 1.9v6.6a2.2 2.2 0 0 1-1.1 1.9l-6 3.4a2.2 2.2 0 0 1-2.2 0l-6-3.4a2.2 2.2 0 0 1-1.1-1.9V8.7a2.2 2.2 0 0 1 1.1-1.9z"/><path d="M4.2 7.7 12 12.1l7.8-4.4M12 12.1v8.5"/>',
    '<path d="M12 3.2 19.8 7.7 12 12.1 4.2 7.7z"/>',
  ),
  create('<path d="M12 5v14M5 12h14"/>'),
  tracking(
    '<circle cx="5.75" cy="18.5" r="2.25"/><path d="M8 18.5h7.75a3.25 3.25 0 0 0 0-6.5h-7.5a3.25 3.25 0 0 1 0-6.5h6"/><circle cx="17.25" cy="5.5" r="2.75"/>',
    '<circle cx="17.25" cy="5.5" r="2.75"/>',
  ),
  profile(
    '<circle cx="12" cy="7.75" r="3.75"/><path d="M4.75 19.2c.5-3.1 3.5-4.7 7.25-4.7s6.75 1.6 7.25 4.7a1.1 1.1 0 0 1-1.1 1.3H5.85a1.1 1.1 0 0 1-1.1-1.3z"/>',
    '<path d="M4.75 19.2c.5-3.1 3.5-4.7 7.25-4.7s6.75 1.6 7.25 4.7a1.1 1.1 0 0 1-1.1 1.3H5.85a1.1 1.1 0 0 1-1.1-1.3z"/>',
  ),
  partLoad(_lorry, '<rect x="4" y="9.5" width="3.75" height="4.5" rx="1.1"/>'),
  fullTruck(_lorry, '<rect x="4" y="7" width="8" height="7" rx="1.1"/>'),
  pickup(
    '<path d="M12 14.75V4.5M8.25 8 12 4.25 15.75 8M4.5 14v2.5A3.5 3.5 0 0 0 8 20h8a3.5 3.5 0 0 0 3.5-3.5V14"/>',
  ),
  delivery(
    '<path d="M12 4v10.5M8.25 11 12 14.75 15.75 11M4.5 14v2.5A3.5 3.5 0 0 0 8 20h8a3.5 3.5 0 0 0 3.5-3.5V14"/>',
  ),
  location(
    '<path d="M12 21.25S5 15.5 5 9.75a7 7 0 0 1 14 0c0 5.75-7 11.5-7 11.5z"/><circle cx="12" cy="9.75" r="2.5"/>',
    '<circle cx="12" cy="9.75" r="2.5"/>',
  ),
  weight(
    '<path d="M7.6 9h8.8a2 2 0 0 1 1.95 1.55l1.8 7.5a2 2 0 0 1-1.95 2.45H5.8a2 2 0 0 1-1.95-2.45l1.8-7.5A2 2 0 0 1 7.6 9z"/><circle cx="12" cy="6.1" r="2.9"/>',
    '<rect x="8.75" y="12.5" width="6.5" height="4.5" rx="1.5"/>',
  ),
  units(
    '<rect x="3.5" y="12" width="8.5" height="8.5" rx="2"/><rect x="12" y="12" width="8.5" height="8.5" rx="2"/><rect x="7.75" y="3.5" width="8.5" height="8.5" rx="2"/>',
    '<rect x="7.75" y="3.5" width="8.5" height="8.5" rx="2"/>',
  ),
  time('<circle cx="12" cy="12" r="8.5"/><path d="M12 7.25V12l3.1 1.9"/>'),
  driver(
    '<circle cx="12" cy="12" r="8.5"/><circle cx="12" cy="12.75" r="2.4"/><path d="M3.9 10.4c2-.6 4 .1 5.9 1.2M20.1 10.4c-2-.6-4 .1-5.9 1.2M12 15.2v5.2"/>',
    '<circle cx="12" cy="12.75" r="2.4"/>',
  ),
  phone(
    '<path d="M6.2 4h2.3a1.6 1.6 0 0 1 1.55 1.2l.7 2.7a1.6 1.6 0 0 1-.5 1.6l-1.35 1.1a12 12 0 0 0 4.5 4.5l1.1-1.35a1.6 1.6 0 0 1 1.6-.5l2.7.7A1.6 1.6 0 0 1 20 15.5v2.3a2.2 2.2 0 0 1-2.2 2.2A13.8 13.8 0 0 1 4 6.2 2.2 2.2 0 0 1 6.2 4z"/>',
  ),
  alert(
    '<path d="M10.2 4.6a2.1 2.1 0 0 1 3.6 0l7 12.2a2.1 2.1 0 0 1-1.8 3.2H5a2.1 2.1 0 0 1-1.8-3.2zM12 9.25v4.25M12 16.6v.01"/>',
  ),
  check('<path d="M5 12.75 9.25 17 19 7.25"/>'),
  close('<path d="M6.5 6.5l11 11M17.5 6.5l-11 11"/>'),
  back('<path d="M14.5 5.5 8 12l6.5 6.5"/>'),
  arrow('<path d="M4.5 12h15M13.5 6l6 6-6 6"/>'),
  chevron('<path d="m9.5 6 6 6-6 6"/>'),
  search(
    '<path d="M11 4.5a6.5 6.5 0 1 0 0 13 6.5 6.5 0 0 0 0-13zM16 16l4 4"/>',
  ),
  bell(
    '<path d="M6 16.5V11a6 6 0 0 1 12 0v5.5l1.5 1.5h-15zM10 20.5a2 2 0 0 0 4 0"/>',
  ),
  bookmark('<path d="M6.5 4.5h11v15.5L12 16.2 6.5 20z"/>'),
  settings(
    '<path d="M10.14 5.05L10.5 2.52L13.5 2.52L13.86 5.05L15.6 5.76L17.64 4.23L19.77 6.36L18.24 8.4L18.95 10.14L21.48 10.5L21.48 13.5L18.95 13.86L18.24 15.6L19.77 17.64L17.64 19.77L15.6 18.24L13.86 18.95L13.5 21.48L10.5 21.48L10.14 18.95L8.4 18.24L6.36 19.77L4.23 17.64L5.76 15.6L5.05 13.86L2.52 13.5L2.52 10.5L5.05 10.14L5.76 8.4L4.23 6.36L6.36 4.23L8.4 5.76z"/><circle cx="12" cy="12" r="3.2"/>',
  ),
  offline(
    '<path d="M2 8.5a15 15 0 0 1 20 0M5.5 12.5a10 10 0 0 1 13 0M9 16.3a5 5 0 0 1 6 0M12 20h.01M4 3l16 18"/>',
  );

  const F1Icons(this.lines, [this.cargo = '']);
  final String lines;
  final String cargo;

  static const _lorry =
      '<path d="M5 17.25h-.5A2.5 2.5 0 0 1 2 14.75V7.5A2.5 2.5 0 0 1 4.5 5h7A2.5 2.5 0 0 1 14 7.5v9.75H9.5"/><path d="M14 8.5h3.1a2.5 2.5 0 0 1 2.05 1.07l2.4 3.4c.3.42.45.92.45 1.43v.85a2 2 0 0 1-2 2h-.25M14 17.25h1.25"/><circle cx="7.25" cy="17.25" r="2.25"/><circle cx="17.5" cy="17.25" r="2.25"/>';
}

String _hex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

class F1Icon extends StatelessWidget {
  const F1Icon(
    this.icon, {
    super.key,
    this.size = 24,
    this.color,
    this.cargo = false,
  });

  final F1Icons icon;
  final double size;

  /// Defaults to the surrounding [IconTheme], as [Icon] does.
  final Color? color;

  /// Fills the amber part: the chosen tab, or an icon standing on its own.
  final bool cargo;

  @override
  Widget build(BuildContext context) {
    final line = _hex(color ?? IconTheme.of(context).color ?? F1Colors.navy);
    return SvgPicture.string(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">'
      '${cargo ? '<g fill="#ffa800">${icon.cargo}</g>' : ''}'
      '<g stroke="$line" stroke-width="1.75" stroke-linecap="round" '
      'stroke-linejoin="round">${icon.lines}</g></svg>',
      width: size,
      height: size,
      excludeFromSemantics: true,
    );
  }
}

/// Mark and wordmark. White on navy grounds, navy on light ones.
class F1Logo extends StatelessWidget {
  const F1Logo({super.key, this.height = 28, this.onNavy = true});
  final double height;
  final bool onNavy;

  @override
  Widget build(BuildContext context) {
    final (main, inner) = onNavy
        ? ('#ffffff', '#1f2f58')
        : ('#1f2f58', '#ffffff');
    return SvgPicture.string(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 2227 620">'
      '<rect width="620" height="620" rx="62" fill="$main"/>'
      '<path d="M187 161H434V467H326V270H187Z" fill="$inner"/>'
      '<path d="M758 169H986V230H839V291H969V355H839V456H758ZM1026 169H1107V391H1247V456H1026ZM1278 169H1507V230H1359V279H1488V341H1359V391H1510V456H1278ZM1557 169H1786V230H1638V279H1767V341H1638V391H1789V456H1557ZM1809 169H2069V230H1980V456H1899V230H1809ZM2090 169H2227V456H2146V230H2090Z" fill="$main"/></svg>',
      height: height,
      width: height * 2227 / 620,
      semanticsLabel: 'FLEET1',
    );
  }
}

/// The small lorry that drives along progress roads.
class F1Rig extends StatelessWidget {
  const F1Rig({
    super.key,
    this.width = 56,
    this.partLoad = false,
    this.onNavy = false,
  });

  final double width;

  /// Half the box empty, for a part load.
  final bool partLoad;
  final bool onNavy;

  @override
  Widget build(BuildContext context) {
    final cab = onNavy ? '#ffffff' : '#1f2f58';
    final glass = onNavy ? '#6f7fae' : '#cbd5e1';
    String wheel(int x) =>
        '<circle cx="$x" cy="26" r="5" fill="#0f172a" stroke="#ffffff" stroke-width="1.5"/>'
        '<circle cx="$x" cy="26" r="1.8" fill="#ffffff"/>';
    final box = partLoad
        ? '<rect x="1.8" y="2.8" width="31.4" height="18.4" rx="2.4" fill="#ffffff" stroke="$cab" stroke-width="1.6"/>'
              '<path d="M17.5 2H31a3 3 0 0 1 3 3v14a3 3 0 0 1-3 3H17.5z" fill="#ffa800"/>'
              '<path d="M25.5 6v12" stroke="#8a5a00" stroke-opacity=".45" stroke-width="1.5" stroke-linecap="round"/>'
        : '<rect x="1" y="2" width="33" height="20" rx="3" fill="#ffa800"/>'
              '<path d="M9.5 6v12M17.5 6v12M25.5 6v12" stroke="#8a5a00" stroke-opacity=".45" stroke-width="1.5" stroke-linecap="round" fill="none"/>';
    return SvgPicture.string(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 56 32">$box'
      '<path fill="$cab" d="M36 8h9.2a3 3 0 0 1 2.5 1.4l5.6 8.6a4 4 0 0 1 .7 2.2V25H36z"/>'
      '<path fill="$glass" d="M39 11h6l4.6 7H39z"/>'
      '<rect fill="#ffa800" x="51.5" y="20.5" width="2.5" height="3" rx="1"/>'
      '<rect fill="$cab" x="1" y="22" width="53" height="3" rx="1.5"/>'
      '${wheel(9)}${wheel(21)}${wheel(46)}</svg>',
      width: width,
      height: width * 32 / 56,
      excludeFromSemantics: true,
    );
  }
}
