import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'icons.dart';
import 'tokens.dart';

enum F1ButtonKind {
  /// Amber: the one main action on a screen. Never two on one screen.
  main(F1Colors.amber, F1Colors.ink),

  /// A strong second action.
  navy(F1Colors.navy, F1Colors.onNavy),

  /// A quiet second action.
  soft(F1Colors.navyTint, F1Colors.navy),

  /// An outlined second action.
  ghost(F1Colors.surface, F1Colors.navy, F1Colors.navy),

  /// Cancelling or signing out.
  danger(F1Colors.surface, F1Colors.red, F1Colors.red),

  /// The last step of something that cannot be undone.
  dangerSolid(F1Colors.red, F1Colors.onNavy);

  const F1ButtonKind(this.fill, this.text, [this.edge]);
  final Color fill;
  final Color text;
  final Color? edge;
}

class F1Button extends StatelessWidget {
  const F1Button(
    this.label, {
    super.key,
    required this.onPressed,
    this.kind = F1ButtonKind.main,
    this.small = false,
    this.loading = false,
    this.leading,
    this.trailing,
    this.expand = true,
  }) : _go = false;

  /// Label on the left edge, arrow on the right: moves to the next step.
  const F1Button.go(
    this.label, {
    super.key,
    required this.onPressed,
    this.kind = F1ButtonKind.main,
    this.loading = false,
    this.expand = true,
  }) : _go = true,
       small = false,
       leading = null,
       trailing = F1Icons.arrow;

  final String label;
  final VoidCallback? onPressed;
  final F1ButtonKind kind;

  /// 48px high in place of 52px, for buttons inside a card.
  final bool small;

  /// Shows a spinner and ignores taps.
  final bool loading;
  final Widget? leading;
  final F1Icons? trailing;

  /// Fills the width. Turn off inside a row.
  final bool expand;
  final bool _go;

  @override
  Widget build(BuildContext context) {
    final style = F1Text.button.copyWith(
      color: null,
      inherit: true,
      fontSize: small ? 14 : 16,
    );
    final words = Text(
      label,
      textAlign: _go ? TextAlign.start : TextAlign.center,
    );
    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (leading != null) ...[leading!, const SizedBox(width: 12)],
        if (_go && expand) Expanded(child: words) else Flexible(child: words),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          F1Icon(
            trailing!,
            color: onPressed == null ? F1Colors.ink2 : kind.text,
          ),
        ],
      ],
    );
    final button = TextButton(
      onPressed: loading ? () {} : onPressed,
      style: TextButton.styleFrom(
        backgroundColor: kind.fill,
        foregroundColor: kind.text,
        disabledBackgroundColor: F1Colors.line,
        disabledForegroundColor: F1Colors.ink2,
        textStyle: style,
        minimumSize: Size(small ? 64 : 52, small ? 48 : 52),
        padding: EdgeInsets.symmetric(horizontal: small ? 16 : 20, vertical: 8),
        side: kind.edge == null || onPressed == null
            ? BorderSide.none
            : BorderSide(color: kind.edge!, width: 1.5),
        shape: const StadiumBorder(),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      // The words stay in place, so the button keeps its size.
      child: Stack(
        alignment: Alignment.center,
        children: [
          Visibility.maintain(visible: !loading, child: content),
          if (loading)
            SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(
                strokeWidth: 3,
                color: kind.text,
                semanticsLabel: '$label, working',
              ),
            ),
        ],
      ),
    );
    return IgnorePointer(ignoring: loading, child: button);
  }
}

/// A text link: "All shipments", "Forgot password?".
class F1Link extends StatelessWidget {
  const F1Link(this.label, {super.key, required this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      foregroundColor: F1Colors.navy,
      textStyle: F1Text.link.copyWith(color: null),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      minimumSize: const Size(48, 48),
    ),
    child: Text(label),
  );
}

/// Label above, input, then a hint or an error below on the same left edge.
class F1Field extends StatelessWidget {
  const F1Field({
    super.key,
    required this.label,
    this.controller,
    this.placeholder,
    this.hint,
    this.error,
    this.prefix,
    this.unit,
    this.trailing,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.inputFormatters,
    this.maxLength,
    this.maxLines = 1,
    this.minLines,
    this.textCapitalization = TextCapitalization.none,
    this.autocorrect = true,
    this.obscure = false,
    this.readOnly = false,
    this.enabled = true,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
  });

  final String label;
  final TextEditingController? controller;
  final String? placeholder;
  final String? hint;

  /// Says how to fix it. Replaces [hint] and turns the border red.
  final String? error;

  /// A tinted slot before the input: `+91`.
  final String? prefix;

  /// A tinted slot after the input: `kg`.
  final String? unit;
  final Widget? trailing;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;
  final int? maxLength;
  final int maxLines;
  final int? minLines;
  final TextCapitalization textCapitalization;

  /// Off for codes, emails and number plates.
  final bool autocorrect;
  final bool obscure;
  final bool readOnly;
  final bool enabled;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bad = error != null;
    Widget slot(String text, {required bool first}) => Container(
      constraints: const BoxConstraints(minWidth: 48),
      // Two in from the edge, so that the border stays whole when it is thick.
      margin: first
          ? const EdgeInsets.fromLTRB(2, 2, 14, 2)
          : const EdgeInsets.fromLTRB(8, 2, 2, 2),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: F1Colors.navyTint,
        borderRadius: BorderRadius.horizontal(
          left: first ? const Radius.circular(12) : Radius.zero,
          right: first ? Radius.zero : const Radius.circular(12),
        ),
      ),
      child: Text(text, style: F1Text.link.copyWith(color: F1Colors.ink2)),
    );
    OutlineInputBorder edge(Color c, double w) => OutlineInputBorder(
      borderRadius: F1Radius.md,
      borderSide: BorderSide(color: c, width: w),
    );
    final rest = bad ? edge(F1Colors.red, 2) : edge(F1Colors.lineStrong, 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(child: Text(label, style: F1Text.label)),
        const SizedBox(height: 8),
        Semantics(
          label: label,
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            keyboardType: keyboardType,
            textInputAction: textInputAction,
            autofillHints: autofillHints,
            inputFormatters: inputFormatters,
            maxLength: maxLength,
            maxLines: maxLines,
            minLines: minLines,
            textCapitalization: textCapitalization,
            autocorrect: autocorrect,
            enableSuggestions: autocorrect,
            obscureText: obscure,
            readOnly: readOnly,
            enabled: enabled,
            onChanged: onChanged,
            onSubmitted: onSubmitted,
            onTap: onTap,
            style: F1Text.input,
            cursorColor: F1Colors.navy,
            decoration: InputDecoration(
              hintText: placeholder,
              hintStyle: F1Text.input.copyWith(
                color: F1Colors.ink3,
                fontWeight: FontWeight.w400,
              ),
              counterText: '',
              filled: true,
              fillColor: F1Colors.surface,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 15,
              ),
              prefixIcon: prefix == null ? null : slot(prefix!, first: true),
              prefixIconConstraints: const BoxConstraints(),
              suffixIcon: unit == null ? trailing : slot(unit!, first: false),
              suffixIconConstraints: const BoxConstraints(),
              enabledBorder: rest,
              disabledBorder: rest,
              focusedBorder: edge(bad ? F1Colors.red : F1Colors.navy, 2),
            ),
          ),
        ),
        if (bad || hint != null) ...[
          const SizedBox(height: 6),
          Semantics(
            liveRegion: bad,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (bad) ...[
                  const F1Icon(F1Icons.alert, size: 18, color: F1Colors.red),
                  const SizedBox(width: 4),
                ],
                Expanded(
                  child: Text(
                    error ?? hint!,
                    style: F1Text.sub.copyWith(
                      color: bad ? F1Colors.red : F1Colors.ink3,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// [F1Field] for a password, with a Show / Hide button.
class F1PasswordField extends StatefulWidget {
  const F1PasswordField({
    super.key,
    this.label = 'Password',
    this.controller,
    this.placeholder,
    this.error,
    this.autofillHints = const [AutofillHints.password],
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController? controller;
  final String? placeholder;
  final String? error;
  final Iterable<String> autofillHints;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  State<F1PasswordField> createState() => _F1PasswordFieldState();
}

class _F1PasswordFieldState extends State<F1PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) => F1Field(
    label: widget.label,
    controller: widget.controller,
    placeholder: widget.placeholder,
    error: widget.error,
    autofillHints: widget.autofillHints,
    textInputAction: widget.textInputAction,
    onChanged: widget.onChanged,
    onSubmitted: widget.onSubmitted,
    obscure: _hidden,
    trailing: Padding(
      padding: const EdgeInsets.only(right: 8),
      child: F1Link(
        _hidden ? 'Show' : 'Hide',
        onTap: () => setState(() => _hidden = !_hidden),
      ),
    ),
  );
}

/// The two ends of a trip in one box, joined by a line. Give controllers to
/// let people type, or [onTapFrom] and [onTapTo] to open a picker instead.
class F1RouteField extends StatelessWidget {
  const F1RouteField({
    super.key,
    required this.from,
    required this.to,
    this.fromLabel = 'From',
    this.toLabel = 'To',
    this.fromPlaceholder = 'Pickup city',
    this.toPlaceholder = 'Drop city',
    this.onTapFrom,
    this.onTapTo,
    this.onChanged,
    this.error = false,
  });

  final TextEditingController from;
  final TextEditingController to;
  final String fromLabel;
  final String toLabel;
  final String fromPlaceholder;
  final String toPlaceholder;
  final VoidCallback? onTapFrom;
  final VoidCallback? onTapTo;
  final VoidCallback? onChanged;
  final bool error;

  @override
  Widget build(BuildContext context) {
    Widget end(
      String label,
      String placeholder,
      TextEditingController c,
      VoidCallback? onTap,
    ) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 10, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(child: Text(label, style: F1Text.sub)),
            Semantics(
              label: label,
              child: TextField(
                controller: c,
                readOnly: onTap != null,
                onTap: onTap,
                minLines: 1,
                maxLines: onTap == null ? 1 : 2,
                onChanged: (_) => onChanged?.call(),
                textCapitalization: TextCapitalization.words,
                style: F1Text.name,
                cursorColor: F1Colors.navy,
                decoration: InputDecoration(
                  isCollapsed: true,
                  contentPadding: EdgeInsets.zero,
                  filled: false,
                  hintText: placeholder,
                  hintStyle: F1Text.name.copyWith(color: F1Colors.ink3),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: F1Colors.surface,
        borderRadius: F1Radius.md,
        border: Border.all(
          color: error ? F1Colors.red : F1Colors.lineStrong,
          width: error ? 2 : 1,
        ),
      ),
      child: Stack(
        children: [
          const Positioned(
            left: 19,
            top: 25,
            bottom: 25,
            width: 10,
            child: F1RouteLine(),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 48),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                end(fromLabel, fromPlaceholder, from, onTapFrom),
                const Divider(height: 1, thickness: 1, color: F1Colors.line),
                end(toLabel, toPlaceholder, to, onTapTo),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Hollow dot for the pickup, a line, amber dot for the delivery.
class F1RouteLine extends StatelessWidget {
  const F1RouteLine({super.key});

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: F1Colors.navy, width: 2),
        ),
      ),
      Expanded(child: Container(width: 2, color: F1Colors.navy)),
      Container(
        width: 10,
        height: 10,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: F1Colors.amber,
        ),
      ),
    ],
  );
}

/// The pill-shaped search box at the top of a list.
class F1Search extends StatelessWidget {
  const F1Search({
    super.key,
    required this.placeholder,
    this.controller,
    this.onChanged,
    this.trailing,
  });

  final String placeholder;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;

  /// At the right edge: a button to clear the text.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder edge(Color c, double w) => OutlineInputBorder(
      borderRadius: F1Radius.pill,
      borderSide: BorderSide(color: c, width: w),
    );
    return Semantics(
      label: 'Search',
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        style: F1Text.input,
        cursorColor: F1Colors.navy,
        decoration: InputDecoration(
          hintText: placeholder,
          hintStyle: F1Text.input.copyWith(
            color: F1Colors.ink3,
            fontWeight: FontWeight.w400,
          ),
          filled: true,
          fillColor: F1Colors.surface,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 15),
          prefixIcon: const Padding(
            padding: EdgeInsets.only(left: 16, right: 8),
            child: F1Icon(F1Icons.search, color: F1Colors.ink3),
          ),
          prefixIconConstraints: const BoxConstraints(),
          suffixIcon: trailing,
          suffixIconConstraints: const BoxConstraints(),
          enabledBorder: edge(F1Colors.lineStrong, 1),
          focusedBorder: edge(F1Colors.amber, 2),
        ),
      ),
    );
  }
}

/// One choice for [F1Chips]. [count] comes from the database, not from the
/// rows loaded so far.
typedef F1Chip<T> = ({T value, String label, int? count});

/// A sideways row of filters, one chosen at a time.
class F1Chips<T> extends StatelessWidget {
  const F1Chips({
    super.key,
    required this.chips,
    required this.selected,
    required this.onSelected,
    this.onNavy = true,
    this.padding = const EdgeInsets.symmetric(horizontal: F1Space.gutter),
  });

  final List<F1Chip<T>> chips;
  final T selected;
  final ValueChanged<T> onSelected;

  /// In a navy bar the chosen chip is amber. On light ground it is navy.
  final bool onNavy;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: padding,
    child: Row(
      spacing: 8,
      children: [
        for (final c in chips)
          F1ChoicePill(
            label: c.label,
            count: c.count,
            selected: c.value == selected,
            onNavy: onNavy,
            onTap: () => onSelected(c.value),
          ),
      ],
    ),
  );
}

/// One pill. Use it alone in a [Wrap] to pick several, such as cities.
class F1ChoicePill extends StatelessWidget {
  const F1ChoicePill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.count,
    this.onNavy = false,
  });

  final String label;
  final int? count;
  final bool selected;
  final bool onNavy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (fill, text) = !selected
        ? (F1Colors.surface, F1Colors.ink)
        : onNavy
        ? (F1Colors.amber, F1Colors.ink)
        : (F1Colors.navy, F1Colors.onNavy);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: fill,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected
                ? fill
                : onNavy
                ? F1Colors.lineStrong
                : F1Colors.line,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  Flexible(
                    child: Text(
                      label,
                      style: F1Text.link.copyWith(
                        color: text,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  if (count != null)
                    Text(
                      '$count',
                      style: F1Text.link.copyWith(
                        color: text,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Two equal choices with a navy thumb that slides between them.
class F1Segments extends StatelessWidget {
  const F1Segments({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
  });

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: const BoxDecoration(
      color: F1Colors.navyTint,
      borderRadius: F1Radius.pill,
    ),
    child: Stack(
      children: [
        Positioned.fill(
          child: AnimatedAlign(
            duration: F1Motion.of(context, F1Motion.page),
            curve: F1Motion.curve,
            alignment: Alignment(
              labels.length < 2 ? 0 : index / (labels.length - 1) * 2 - 1,
              0,
            ),
            child: FractionallySizedBox(
              widthFactor: 1 / labels.length,
              heightFactor: 1,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  color: F1Colors.navy,
                  borderRadius: F1Radius.pill,
                ),
              ),
            ),
          ),
        ),
        Row(
          children: [
            for (final (i, label) in labels.indexed)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: i == index,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onChanged(i),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 40),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: F1Text.link.copyWith(
                          color: i == index ? F1Colors.onNavy : F1Colors.ink,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

/// The round mark at the right edge of a choice card.
class F1Radio extends StatelessWidget {
  const F1Radio({super.key, required this.selected});
  final bool selected;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: F1Motion.of(context, F1Motion.quick),
    width: 22,
    height: 22,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: F1Colors.surface,
      border: Border.all(
        color: selected ? F1Colors.navy : F1Colors.lineStrong,
        width: selected ? 7 : 2,
      ),
    ),
  );
}

/// The on/off switch, for a settings row.
class F1Switch extends StatelessWidget {
  const F1Switch({super.key, required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => Switch(
    value: value,
    onChanged: onChanged,
    activeTrackColor: F1Colors.navy,
    activeThumbColor: F1Colors.surface,
    inactiveTrackColor: F1Colors.lineStrong,
    inactiveThumbColor: F1Colors.surface,
    trackOutlineColor: const WidgetStatePropertyAll(Color(0x00000000)),
    // One size for the thumb, on or off.
    thumbIcon: const WidgetStatePropertyAll(Icon(null)),
  );
}

/// The look of [F1Check] without its label: the whole card is the button.
class F1Tick extends StatelessWidget {
  const F1Tick(this.on, {super.key});
  final bool on;

  @override
  Widget build(BuildContext context) => Semantics(
    label: on ? 'Chosen' : 'Not chosen',
    child: Container(
      width: 24,
      height: 24,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: on ? F1Colors.navy : F1Colors.surface,
        borderRadius: F1Radius.sm,
        border: Border.all(
          color: on ? F1Colors.navy : F1Colors.lineStrong,
          width: 1.5,
        ),
      ),
      child: on
          ? const F1Icon(F1Icons.check, size: 16, color: F1Colors.onNavy)
          : null,
    ),
  );
}

/// A tick box with its label: "Save this receiver".
class F1Check extends StatelessWidget {
  const F1Check({
    super.key,
    required this.label,
    this.sub,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String? sub;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
    checked: value,
    child: InkWell(
      onTap: () => onChanged(!value),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          spacing: 12,
          children: [
            Container(
              width: 20,
              height: 20,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: value ? F1Colors.navy : F1Colors.surface,
                borderRadius: const BorderRadius.all(Radius.circular(4)),
                border: Border.all(
                  color: value ? F1Colors.navy : F1Colors.lineStrong,
                  width: 1.5,
                ),
              ),
              child: value
                  ? const F1Icon(
                      F1Icons.check,
                      size: 14,
                      color: F1Colors.onNavy,
                    )
                  : null,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: sub == null ? F1Text.body : F1Text.rowName,
                  ),
                  if (sub != null) Text(sub!, style: F1Text.sub),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
