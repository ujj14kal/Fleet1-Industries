import 'package:flutter/widgets.dart';

/// The FLEET1 design system in code. Names match the design system's tokens,
/// so `navy-tint` there is [F1Colors.navyTint] here. Use these instead of
/// writing a colour, size or radius by hand.
abstract final class F1Colors {
  // Primary: navy for structure, amber for the one main action per screen.
  static const navy = Color(0xFF1F2F58);
  static const navyMid = Color(0xFF6F7FAE);
  static const navyTint = Color(0xFFEEF1F9);
  static const amber = Color(0xFFFFA800);
  static const amberTint = Color(0xFFFFF7E6);

  /// Amber-family text on [amberTint]. Never use [amber] itself for text.
  static const amberInk = Color(0xFF8A5A00);

  static const red = Color(0xFFAF0000);
  static const redTint = Color(0xFFFCEBEB);
  static const green = Color(0xFF00BF63);
  static const greenTint = Color(0xFFE6F9EF);

  /// Green-family text on light grounds.
  static const greenInk = Color(0xFF00703A);

  static const background = Color(0xFFF8FAFC);
  static const surface = Color(0xFFFFFFFF);
  static const onNavy = Color(0xFFFFFFFF);

  static const ink = Color(0xFF0F172A);
  static const ink2 = Color(0xFF475569);
  static const ink3 = Color(0xFF64748B);
  static const line = Color(0xFFE2E8F0);
  static const lineStrong = Color(0xFF64748B);

  /// Yellow of an Indian commercial number plate. Only for [F1Plate].
  static const plate = Color(0xFFFFD21E);

  /// Behind sheets and dialogs.
  static const scrim = Color(0x730F172A);
}

/// A 4px grid.
abstract final class F1Space {
  static const s4 = 4.0;
  static const s8 = 8.0;
  static const s12 = 12.0;
  static const s16 = 16.0;

  /// Left and right edge of every screen.
  static const gutter = 20.0;
  static const s24 = 24.0;

  /// Between sections.
  static const s32 = 32.0;

  /// Smallest tap target.
  static const touch = 48.0;
}

abstract final class F1Radius {
  /// Badges.
  static const sm = BorderRadius.all(Radius.circular(8));

  /// Inputs, notices and picture wells.
  static const md = BorderRadius.all(Radius.circular(14));

  /// Panels, truck cards and big choices.
  static const card = BorderRadius.all(Radius.circular(28));

  /// Bottom sheets.
  static const sheet = BorderRadius.vertical(top: Radius.circular(24));

  /// Rounded bottom of a home or profile header.
  static const header = BorderRadius.vertical(bottom: Radius.circular(28));

  /// Buttons, chips, search and meters.
  static const pill = BorderRadius.all(Radius.circular(999));
}

abstract final class F1Shadow {
  /// Bars docked to the bottom. Cards have no shadow, only a line.
  static const docked = [
    BoxShadow(
      color: Color(0x2E0F172A),
      blurRadius: 24,
      spreadRadius: -12,
      offset: Offset(0, -8),
    ),
  ];

  /// Things floating over the page or a map.
  static const floating = [
    BoxShadow(color: Color(0x290F172A), blurRadius: 20, offset: Offset(0, 6)),
  ];
}

/// Plus Jakarta Sans for claims, names and numbers; DM Sans for the rest.
/// Change the colour with `.copyWith(color: ...)`.
abstract final class F1Text {
  static const display = 'PlusJakartaSans';
  static const text = 'DMSans';

  static TextStyle _d(double size, double line, int weight, double track) =>
      TextStyle(
        fontFamily: display,
        fontSize: size,
        height: line / size,
        fontWeight: FontWeight.values[weight ~/ 100 - 1],
        letterSpacing: size * track,
        color: F1Colors.ink,
      );

  static TextStyle _t(double size, double line, int weight) => TextStyle(
    fontFamily: text,
    fontSize: size,
    height: line / size,
    fontWeight: FontWeight.values[weight ~/ 100 - 1],
    letterSpacing: 0,
    color: F1Colors.ink,
  );

  /// The one big claim on a screen: "Where is it going?".
  static final claim = _d(32, 36, 800, -.035);

  /// The question at the top of a form step.
  static final ask = _d(26, 30, 800, -.03);

  /// The title in a navy bar.
  static final title = _d(22, 28, 800, -.025);

  /// Section and sheet headings.
  static final heading = _d(20, 25, 700, -.02);

  /// The name of a thing: a truck, a shipment, a status.
  static final name = _d(17, 22, 700, -.015);

  /// The name in a dense row.
  static final rowName = _d(15, 20, 700, -.01);

  /// Field labels.
  static final label = _d(14, 18, 700, -.01);
  static final badge = _d(12, 16, 700, 0);

  static final body = _t(15, 22, 400);
  static final input = _t(16, 22, 500);
  static final button = _t(16, 20, 600);
  static final link = _t(14, 20, 600);

  /// Captions and the line under a name.
  static final sub = _t(13, 18, 400).copyWith(color: F1Colors.ink2);
  static final fine = _t(12, 16, 500);

  /// Digits of equal width, for numbers that stack or change.
  static const tabular = [FontFeature.tabularFigures()];
}

/// How things move. Pass through [F1Motion.of] so that people who ask their
/// phone for less movement get none.
abstract final class F1Motion {
  static const quick = Duration(milliseconds: 200);
  static const page = Duration(milliseconds: 320);
  static const curve = Cubic(.2, .8, .2, 1);

  static Duration of(BuildContext context, Duration d) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : d;
}
