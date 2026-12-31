import 'package:flutter/material.dart';

import '../../design/design.dart';

/// Rows shown at once: three bookings, five of anything else. Every list in the
/// app is made of these parts, so a list that grows gets its buttons by itself.
const int kBookings = 3, kRows = 5;

/// `1–3 of 506`, or `1–3 of 20+` while the server has more.
String pageText(int page, int size, int here, {int? total, bool more = false}) {
  final from = page * size + 1, to = (page + 1) * size;
  final all = total != null && total >= here ? '$total' : '$here';
  return '$from–${to < here ? to : here} of $all'
      '${more && total == null ? '+' : ''}';
}

/// "1–3 of 506", Back and See next, under a list.
class PageBar extends StatelessWidget {
  const PageBar({
    super.key,
    required this.text,
    required this.onBack,
    required this.onNext,
    this.turning = false,
    this.padding = EdgeInsets.zero,
  });
  final String text;

  /// Null on the first page, and on the last one.
  final VoidCallback? onBack, onNext;

  /// The next rows are on their way.
  final bool turning;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Padding(
    padding: padding,
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            text,
            style: F1Text.sub.copyWith(fontFeatures: F1Text.tabular),
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            if (onBack != null) F1Link('Back', onTap: onBack!),
            Flexible(
              child: F1Button(
                'See next',
                kind: F1ButtonKind.soft,
                small: true,
                expand: false,
                loading: turning,
                onPressed: onNext,
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

/// [size] of [items] at a time. Short lists look as if this was not there.
class Pages<T> extends StatefulWidget {
  const Pages({
    super.key,
    required this.items,
    required this.builder,
    this.size = kRows,
    this.of,
    this.padding = const EdgeInsets.only(top: 8),
  });
  final List<T> items;
  final int size;

  /// The search or filter. Another one starts at the first page.
  final Object? of;
  final EdgeInsets padding;
  final Widget Function(List<T> rows) builder;

  @override
  State<Pages<T>> createState() => _PagesState<T>();
}

class _PagesState<T> extends State<Pages<T>> {
  int _page = 0;

  @override
  void didUpdateWidget(covariant Pages<T> old) {
    super.didUpdateWidget(old);
    if (old.of != widget.of) _page = 0;
  }

  @override
  Widget build(BuildContext context) {
    final all = widget.items, size = widget.size;
    if (all.length <= size) return widget.builder(all);
    final last = (all.length - 1) ~/ size;
    if (_page > last) _page = last;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        widget.builder(all.skip(_page * size).take(size).toList()),
        PageBar(
          text: pageText(_page, size, all.length),
          padding: widget.padding,
          onBack: _page == 0 ? null : () => setState(() => _page--),
          onNext: _page == last ? null : () => setState(() => _page++),
        ),
      ],
    );
  }
}
