import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'controls.dart';
import 'icons.dart';
import 'tokens.dart';

/// The navy block at the top of every screen. It paints behind the status bar,
/// so put it first in a [Column] and do not wrap it in a [SafeArea].
class F1Header extends StatelessWidget {
  /// A home or profile header, with rounded bottom corners.
  const F1Header({super.key, required this.child, this.rounded = true})
    : title = null,
      subtitle = null,
      onBack = null,
      action = null;

  /// Title bar for a list, a form or an inner screen. [child] goes under the
  /// title: a search box, chips or the progress road.
  const F1Header.bar({
    super.key,
    required String this.title,
    this.subtitle,
    this.onBack,
    this.action,
    this.child,
  }) : rounded = false;

  final String? title;
  final String? subtitle;
  final VoidCallback? onBack;
  final Widget? action;
  final Widget? child;
  final bool rounded;

  @override
  Widget build(BuildContext context) {
    final bar = title != null;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: F1Colors.navy,
          borderRadius: rounded ? F1Radius.header : null,
        ),
        padding: EdgeInsets.only(
          top: MediaQuery.paddingOf(context).top + (bar ? 8 : 16),
          bottom: bar ? 12 : 24,
        ),
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: F1Colors.onNavy),
          child: IconTheme.merge(
            data: const IconThemeData(color: F1Colors.onNavy),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (bar)
                  Padding(
                    padding: EdgeInsets.only(
                      left: onBack == null ? F1Space.gutter : 8,
                      right: action == null ? F1Space.gutter : 8,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Row(
                        children: [
                          if (onBack != null)
                            F1IconButton(
                              F1Icons.back,
                              label: 'Back',
                              onTap: onBack,
                            ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Semantics(
                                  header: true,
                                  child: Text(
                                    title!,
                                    style: F1Text.title.copyWith(
                                      color: F1Colors.onNavy,
                                    ),
                                  ),
                                ),
                                if (subtitle != null)
                                  Text(
                                    subtitle!,
                                    style: F1Text.sub.copyWith(
                                      color: F1Colors.onNavy,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          ?action,
                        ],
                      ),
                    ),
                  ),
                if (bar && child != null) const SizedBox(height: 8),
                ?child,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A round, 48px icon button. [filled] puts a pale disc behind it.
class F1IconButton extends StatelessWidget {
  const F1IconButton(
    this.icon, {
    super.key,
    required this.label,
    required this.onTap,
    this.filled,
    this.color,
    this.badge = 0,
  });

  final F1Icons icon;

  /// Read aloud by screen readers.
  final String label;
  final VoidCallback? onTap;
  final Color? filled;
  final Color? color;

  /// A count in a red dot, hidden at zero.
  final int badge;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: badge > 0 ? '$label, $badge new' : label,
    excludeSemantics: true,
    onTap: onTap,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Material(
          color: filled ?? Colors.transparent,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox.square(
              dimension: 48,
              child: Center(child: F1Icon(icon, color: color)),
            ),
          ),
        ),
        if (badge > 0)
          Positioned(
            top: -4,
            right: -4,
            child: Container(
              constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: F1Colors.red,
                borderRadius: F1Radius.pill,
              ),
              child: Text(
                badge > 99 ? '99+' : '$badge',
                textScaler: TextScaler.noScaling,
                style: F1Text.fine.copyWith(
                  fontSize: 11,
                  height: 1.4,
                  color: F1Colors.onNavy,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// A person's initials. Amber for the signed-in person, navy for others.
class F1Avatar extends StatelessWidget {
  const F1Avatar(
    this.name, {
    super.key,
    this.size = 48,
    this.round = true,
    this.navy = false,
    this.onTap,
  });

  final String name;
  final double size;

  /// Square with soft corners on the profile header, round elsewhere.
  final bool round;
  final bool navy;
  final VoidCallback? onTap;

  String get _initials {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return words.take(2).map((w) => w.characters.first.toUpperCase()).join();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null,
    label: onTap != null ? 'Profile' : name,
    excludeSemantics: true,
    onTap: onTap,
    child: Material(
      color: navy ? F1Colors.navy : F1Colors.amber,
      shape: round
          ? const CircleBorder()
          : const RoundedRectangleBorder(borderRadius: F1Radius.md),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox.square(
          dimension: size,
          child: Center(
            child: Text(
              _initials,
              textScaler: TextScaler.noScaling,
              style: F1Text.label.copyWith(
                fontSize: size * .3,
                height: 1,
                color: navy ? F1Colors.onNavy : F1Colors.ink,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The one container. Its [zones] are stacked and split by thin lines, so
/// cards never sit inside cards.
class F1Panel extends StatelessWidget {
  const F1Panel({
    super.key,
    required this.zones,
    this.padding = const EdgeInsets.all(16),
    this.color = F1Colors.surface,
  });

  final List<Widget> zones;

  /// Inside each zone. Use [EdgeInsets.zero] for rows with their own padding.
  final EdgeInsets padding;
  final Color color;

  @override
  Widget build(BuildContext context) => Material(
    color: color,
    shape: const RoundedRectangleBorder(
      borderRadius: F1Radius.card,
      side: BorderSide(color: F1Colors.line),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, zone) in zones.indexed) ...[
          if (i > 0)
            const Divider(height: 1, thickness: 1, color: F1Colors.line),
          Padding(padding: padding, child: zone),
        ],
      ],
    ),
  );
}

/// A section heading, a count beside it, and at most one link at the right.
class F1ListHead extends StatelessWidget {
  const F1ListHead(this.title, {super.key, this.count, this.link, this.onLink});
  final String title;
  final int? count;
  final String? link;
  final VoidCallback? onLink;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 48),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text.rich(
              TextSpan(
                text: title,
                children: [
                  if (count != null)
                    TextSpan(
                      text: '  $count',
                      style: const TextStyle(
                        color: F1Colors.ink3,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
              style: F1Text.heading,
            ),
          ),
        ),
        if (link != null) F1Link(link!, onTap: onLink),
      ],
    ),
  );
}

/// A row that opens something or holds a switch: name, line under it, then
/// one thing at the right edge. Put it in an [F1Panel] with no padding.
class F1Row extends StatelessWidget {
  const F1Row({
    super.key,
    required this.title,
    this.sub,
    this.leading,
    this.trailing,
    this.value,
    this.onTap,
  });

  final String title;
  final String? sub;
  final Widget? leading;

  /// Defaults to an arrow when the row can be tapped.
  final Widget? trailing;

  /// The current choice, before the arrow: "English".
  final String? value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 64),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          spacing: 12,
          children: [
            ?leading,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: F1Text.rowName),
                  if (sub != null) Text(sub!, style: F1Text.sub),
                ],
              ),
            ),
            if (value != null)
              F1AtMost(
                child: Text(
                  value!,
                  textAlign: TextAlign.end,
                  style: F1Text.body.copyWith(
                    color: F1Colors.ink2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            if (trailing != null)
              F1AtMost(child: trailing!)
            else if (onTap != null)
              const F1Icon(F1Icons.chevron, size: 18, color: F1Colors.ink3),
          ],
        ),
      ),
    ),
  );
}

/// A label at the left edge and its value at the right.
class F1Fact extends StatelessWidget {
  const F1Fact(this.label, this.value, {super.key});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 16,
      children: [
        F1AtMost(
          share: .4,
          child: Text(label, style: F1Text.body.copyWith(color: F1Colors.ink2)),
        ),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: F1Text.body.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}

enum F1NoticeKind {
  news(F1Colors.surface, F1Colors.line, F1Colors.navy),
  warn(F1Colors.amberTint, F1Colors.amber, F1Colors.amberInk),
  error(F1Colors.redTint, F1Colors.red, F1Colors.red);

  const F1NoticeKind(this.fill, this.edge, this.mark);
  final Color fill;
  final Color edge;
  final Color mark;
}

/// What happened, what to do about it, and one action.
class F1Notice extends StatelessWidget {
  const F1Notice({
    super.key,
    required this.title,
    this.body,
    this.kind = F1NoticeKind.news,
    this.icon = F1Icons.alert,
    this.action,
    this.onAction,
  });

  final String title;
  final String? body;
  final F1NoticeKind kind;
  final F1Icons icon;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: kind == F1NoticeKind.error,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: kind.fill,
        borderRadius: F1Radius.md,
        border: Border.all(color: kind.edge),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          F1Icon(icon, color: kind.mark),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: F1Text.rowName.copyWith(
                    height: 22 / 15,
                    color: kind == F1NoticeKind.error ? F1Colors.red : null,
                  ),
                ),
                if (body != null) Text(body!, style: F1Text.sub),
              ],
            ),
          ),
          if (action != null)
            F1AtMost(share: .35, child: F1Link(action!, onTap: onAction)),
        ],
      ),
    ),
  );
}

/// Shown where the first item will appear: what is missing and what to do.
class F1Empty extends StatelessWidget {
  const F1Empty({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.action,
    this.onAction,
  });

  final F1Icons icon;
  final String title;
  final String body;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: const _Dashes(),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: F1Colors.navyTint,
                  borderRadius: F1Radius.md,
                ),
                child: F1Icon(icon, color: F1Colors.navy, cargo: true),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: F1Text.name),
                    Text(body, style: F1Text.sub),
                  ],
                ),
              ),
            ],
          ),
          if (action != null) F1Button.go(action!, onPressed: onAction),
        ],
      ),
    ),
  );
}

class _Dashes extends CustomPainter {
  const _Dashes();

  @override
  void paint(Canvas canvas, Size size) {
    final shape = F1Radius.card.toRRect(Offset.zero & size).deflate(.75);
    canvas.drawRRect(shape, Paint()..color = F1Colors.surface);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = F1Colors.lineStrong;
    for (final edge in (Path()..addRRect(shape)).computeMetrics()) {
      for (var at = 0.0; at < edge.length; at += 9) {
        canvas.drawPath(edge.extractPath(at, at + 5), pen);
      }
    }
  }

  @override
  bool shouldRepaint(_Dashes old) => false;
}

/// "No internet", or anything else that stopped a whole page from loading.
class F1LoadFailed extends StatelessWidget {
  const F1LoadFailed({
    super.key,
    required this.onRetry,
    this.title = 'No internet',
    this.body = 'Check your connection, then try again.',
    this.onBack,
  });

  final VoidCallback onRetry;
  final String title;
  final String body;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 24),
      child: Column(
        spacing: 12,
        children: [
          Container(
            width: 96,
            height: 96,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: F1Colors.navyTint,
              shape: BoxShape.circle,
            ),
            child: const F1Icon(
              F1Icons.offline,
              size: 48,
              color: F1Colors.navy,
            ),
          ),
          Text(title, textAlign: TextAlign.center, style: F1Text.title),
          Text(
            body,
            textAlign: TextAlign.center,
            style: F1Text.body.copyWith(color: F1Colors.ink2),
          ),
          F1Button.go('Try again', onPressed: onRetry),
          if (onBack != null)
            F1Button('Go back', kind: F1ButtonKind.soft, onPressed: onBack),
        ],
      ),
    ),
  );
}

/// Docked to the bottom of a form: the current choice on the left, the one
/// amber button on the right. Give it to a [Scaffold.bottomNavigationBar] or
/// put it last in a [Column].
class F1ActionBar extends StatelessWidget {
  const F1ActionBar({
    super.key,
    required this.action,
    this.title,
    this.sub,
    this.onBack,
    this.safeBottom = true,
  });

  /// Usually an [F1Button.go] with `expand: false`, or a full-width one when
  /// there is no [title].
  final Widget action;
  final String? title;
  final String? sub;
  final VoidCallback? onBack;

  /// Turn off when the tab bar sits underneath.
  final bool safeBottom;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: F1Colors.surface,
      border: Border(top: BorderSide(color: F1Colors.line)),
      boxShadow: F1Shadow.docked,
    ),
    child: SafeArea(
      top: false,
      bottom: safeBottom,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: F1Space.gutter,
          vertical: 12,
        ),
        child: Row(
          spacing: 12,
          children: [
            if (onBack != null)
              Semantics(
                button: true,
                label: 'Back',
                excludeSemantics: true,
                onTap: onBack,
                child: Material(
                  color: F1Colors.surface,
                  shape: const CircleBorder(
                    side: BorderSide(color: F1Colors.navy, width: 1.5),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: onBack,
                    child: const SizedBox.square(
                      dimension: 52,
                      child: Center(
                        child: F1Icon(F1Icons.back, color: F1Colors.navy),
                      ),
                    ),
                  ),
                ),
              ),
            if (title != null) ...[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: F1Text.name,
                    ),
                    if (sub != null)
                      Text(
                        sub!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: F1Text.sub,
                      ),
                  ],
                ),
              ),
              // Large letters may need the button to give way.
              F1AtMost(child: action),
            ] else
              Expanded(child: action),
          ],
        ),
      ),
    ),
  );
}

typedef F1Tab = ({F1Icons icon, String label, bool isAction});

/// The floating tab bar. A navy pill slides to the chosen tab. The tab with
/// `isAction` (Create) is amber, because it does something and the others are
/// places.
class F1TabBar extends StatelessWidget {
  const F1TabBar({
    super.key,
    required this.tabs,
    required this.index,
    required this.onTap,
  });

  final List<F1Tab> tabs;
  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: F1Colors.background,
    child: SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
        child: Container(
          constraints: const BoxConstraints(minHeight: 66),
          decoration: BoxDecoration(
            color: F1Colors.surface,
            borderRadius: F1Radius.pill,
            border: Border.all(color: F1Colors.line),
            boxShadow: F1Shadow.floating,
          ),
          child: LayoutBuilder(
            builder: (context, box) {
              final slot = box.maxWidth / tabs.length;
              final wide = slot < 60 ? slot - 8 : 52.0;
              return Stack(
                children: [
                  if (index >= 0)
                    AnimatedPositioned(
                      duration: F1Motion.of(context, F1Motion.page),
                      curve: F1Motion.curve,
                      left: slot * index + (slot - wide) / 2,
                      top: 7,
                      width: wide,
                      height: 30,
                      child: const DecoratedBox(
                        decoration: BoxDecoration(
                          color: F1Colors.navy,
                          borderRadius: F1Radius.pill,
                        ),
                      ),
                    ),
                  Row(
                    children: [
                      for (final (i, tab) in tabs.indexed)
                        Expanded(child: _tab(context, i, tab, wide)),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );

  Widget _tab(BuildContext context, int i, F1Tab tab, double wide) {
    final on = i == index;
    return Semantics(
      button: true,
      selected: on,
      label: tab.label,
      excludeSemantics: true,
      onTap: () => onTap(i),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onTap(i),
        child: Padding(
          padding: const EdgeInsets.only(top: 7, bottom: 7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: wide,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: tab.isAction && !on ? F1Colors.amber : null,
                  borderRadius: F1Radius.pill,
                ),
                child: F1Icon(
                  tab.icon,
                  cargo: on,
                  color: on
                      ? F1Colors.onNavy
                      : tab.isAction
                      ? F1Colors.ink
                      : F1Colors.ink3,
                ),
              ),
              const SizedBox(height: 4),
              // The names stay on one line, however large the letters.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  tab.label,
                  style: F1Text.fine.copyWith(
                    color: on || tab.isAction ? F1Colors.navy : F1Colors.ink3,
                    fontWeight: on || tab.isAction ? FontWeight.w700 : null,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens a bottom sheet with a grab handle and a heading.
Future<T?> showF1Sheet<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: F1Colors.surface,
  barrierColor: F1Colors.scrim,
  shape: const RoundedRectangleBorder(borderRadius: F1Radius.sheet),
  builder: (context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const F1Handle(),
            const SizedBox(height: 12),
            Text(title, style: F1Text.heading),
            const SizedBox(height: 12),
            builder(context),
          ],
        ),
      ),
    ),
  ),
);

/// The short bar at the top of a sheet that says it can be pulled.
class F1Handle extends StatelessWidget {
  const F1Handle({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 40,
      height: 4,
      decoration: const BoxDecoration(
        color: F1Colors.line,
        borderRadius: F1Radius.pill,
      ),
    ),
  );
}

/// A short message that goes away by itself.
void showF1Toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: F1Text.link.copyWith(color: F1Colors.onNavy),
        ),
        behavior: SnackBarBehavior.floating,
        backgroundColor: F1Colors.ink,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(24)),
        ),
        margin: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        duration: const Duration(milliseconds: 2400),
      ),
    );
}

/// Keeps the right side of a row to a share of the screen, so that with very
/// large letters it wraps and leaves room for the words on the left.
class F1AtMost extends StatelessWidget {
  const F1AtMost({super.key, this.share = .5, required this.child});
  final double share;
  final Widget child;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      maxWidth: MediaQuery.sizeOf(context).width * share,
    ),
    child: child,
  );
}
