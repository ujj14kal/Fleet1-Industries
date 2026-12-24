import 'package:flutter/material.dart';

import '../../../../design/design.dart';
import '../../../../shared/constants/cities.dart';

/// Asks for one of the cities FLEET1 serves. Null when closed without a choice.
Future<String?> pickCity(BuildContext context, String title) =>
    showF1Sheet<String>(
      context,
      title: title,
      builder: (_) => const _CityPicker(),
    );

class _CityPicker extends StatefulWidget {
  const _CityPicker();

  @override
  State<_CityPicker> createState() => _CityPickerState();
}

class _CityPickerState extends State<_CityPicker> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final search = _search.trim().toLowerCase();
    final found = kCities.entries.where(
      (c) => c.key.toLowerCase().contains(search),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        F1Search(
          placeholder: 'Find a city',
          onChanged: (text) => setState(() => _search = text),
        ),
        if (found.isEmpty)
          const F1Empty(
            icon: F1Icons.location,
            title: 'No such city',
            body: 'Check the spelling. FLEET1 may not go there yet.',
          )
        else
          F1Panel(
            padding: EdgeInsets.zero,
            zones: [
              for (final MapEntry(key: city, value: info) in found)
                F1Row(
                  title: city,
                  sub: info.state,
                  onTap: () => Navigator.pop(context, city),
                ),
            ],
          ),
      ],
    );
  }
}
