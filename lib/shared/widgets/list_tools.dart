import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';

/// Search box that searches once the user pauses, not on every letter.
class SearchBox extends StatefulWidget {
  final String hint;
  final ValueChanged<String> onSearch;

  /// Kept by the screen, so the text survives when the box scrolls away.
  final TextEditingController controller;
  const SearchBox({
    super.key,
    required this.hint,
    required this.controller,
    required this.onSearch,
  });

  @override
  State<SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<SearchBox> {
  Timer? _typing;
  String _last = '';

  @override
  void initState() {
    super.initState();
    _last = widget.controller.text.trim();
  }

  @override
  void dispose() {
    _typing?.cancel();
    super.dispose();
  }

  void _search() {
    _typing?.cancel();
    final text = widget.controller.text.trim();
    if (text == _last) return;
    _last = text;
    widget.onSearch(text);
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: widget.controller,
    onChanged: (_) {
      _typing?.cancel();
      _typing = Timer(const Duration(milliseconds: 350), _search);
    },
    onSubmitted: (_) => _search(),
    textInputAction: TextInputAction.search,
    decoration: InputDecoration(
      hintText: widget.hint,
      hintMaxLines: 1,
      prefixIcon: const Icon(
        Icons.search_rounded,
        color: AppColors.textMuted,
        size: 20,
      ),
      suffixIcon: ValueListenableBuilder(
        valueListenable: widget.controller,
        builder: (_, text, _) => text.text.isEmpty
            ? const SizedBox.shrink()
            : IconButton(
                tooltip: 'Clear search',
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: () {
                  widget.controller.clear();
                  _search();
                },
              ),
      ),
      filled: true,
      fillColor: AppColors.white,
      border: _border,
      enabledBorder: _border,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    ),
  );

  static final _border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: AppColors.border),
  );
}

/// One choice out of a few. Goes on to the next line when there is no room.
class FilterChips<T> extends StatelessWidget {
  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onSelected;
  const FilterChips({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    children: [
      for (final MapEntry(key: value, value: label) in options.entries)
        ChoiceChip(
          label: Text(label),
          selected: value == selected,
          showCheckmark: false,
          onSelected: (_) {
            if (value != selected) onSelected(value);
          },
        ),
    ],
  );
}

/// True when every word of [search] is somewhere in [texts].
bool matchesSearch(String search, Iterable<String?> texts) {
  final all = texts.whereType<String>().join(' ').toLowerCase();
  return search
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .every((word) => all.contains(word));
}

/// Equal boxes in rows. The number per row follows the width of the screen and
/// the size of the letters, and all boxes of a row are as tall as the tallest.
class EvenGrid extends StatelessWidget {
  final List<Widget> children;

  /// The narrowest a box may be with normal letters.
  final double minWidth;
  final double gap;

  /// Rows may only have these many boxes, largest first.
  final List<int> perRow;
  const EvenGrid({
    super.key,
    required this.children,
    required this.minWidth,
    this.gap = 12,
    this.perRow = const [4, 3, 2, 1],
  });

  @override
  Widget build(BuildContext context) {
    final least = MediaQuery.textScalerOf(context).scale(minWidth);
    return LayoutBuilder(
      builder: (context, box) {
        final fit = (box.maxWidth + gap) ~/ (least + gap);
        final columns = perRow.firstWhere((n) => n <= fit, orElse: () => 1);
        return Column(
          children: [
            for (var i = 0; i < children.length; i += columns)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : gap),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var c = 0; c < columns; c++) ...[
                        if (c > 0) SizedBox(width: gap),
                        Expanded(
                          child: i + c < children.length
                              ? children[i + c]
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
