import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../design/design.dart';
import '../../../../shared/widgets/list_tools.dart';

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

/// Opens a sheet to pick one of [items]. Null when nothing was picked.
Future<T?> pickOne<T>(
  BuildContext context, {
  required String title,
  required List<T> items,
  required String Function(T) name,
  String Function(T)? sub,
  required String searchHint,
  T? selected,
}) => showF1Sheet<T>(
  // Above the tab bar as well.
  Navigator.of(context, rootNavigator: true).context,
  title: title,
  builder: (_) => _PickOne<T>(
    items: items,
    name: name,
    sub: sub,
    searchHint: searchHint,
    selected: selected,
  ),
);

class _PickOne<T> extends StatefulWidget {
  const _PickOne({
    required this.items,
    required this.name,
    required this.sub,
    required this.searchHint,
    required this.selected,
  });

  final List<T> items;
  final String Function(T) name;
  final String Function(T)? sub;
  final String searchHint;
  final T? selected;

  @override
  State<_PickOne<T>> createState() => _PickOneState<T>();
}

class _PickOneState<T> extends State<_PickOne<T>> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final searchable = widget.items.length > 5;
    final found = [
      for (final item in widget.items)
        if (matchesSearch(_search.trim(), [
          widget.name(item),
          widget.sub?.call(item),
        ]))
          item,
    ];
    final rows = [
      for (final item in found)
        F1Row(
          title: widget.name(item),
          sub: widget.sub?.call(item),
          trailing: item == widget.selected
              ? const F1Icon(F1Icons.check, color: F1Colors.navy)
              : const SizedBox.shrink(),
          onTap: () => Navigator.pop(context, item),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (searchable) ...[
          F1Search(
            placeholder: widget.searchHint,
            onChanged: (v) => setState(() => _search = v),
          ),
          const SizedBox(height: 8),
        ],
        // A fixed share of the screen, so the sheet stays still while typing.
        if (searchable)
          SizedBox(
            height: MediaQuery.sizeOf(context).height * .45,
            child: found.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text('Nothing matches.', style: F1Text.body),
                  )
                : Material(
                    color: F1Colors.surface,
                    child: ListView(padding: EdgeInsets.zero, children: rows),
                  ),
          )
        else
          Material(
            color: F1Colors.surface,
            child: Column(children: rows),
          ),
      ],
    );
  }
}

/// Ten digits. A number pasted with +91 or a 0 in front loses that part.
class PhoneFormatter extends TextInputFormatter {
  const PhoneFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 12 && digits.startsWith('91')) {
      digits = digits.substring(2);
    } else if (digits.length == 11 && digits.startsWith('0')) {
      digits = digits.substring(1);
    }
    if (digits.length > 10) return oldValue;
    if (digits == newValue.text) return newValue;
    return TextEditingValue(
      text: digits,
      selection: TextSelection.collapsed(offset: digits.length),
    );
  }
}
