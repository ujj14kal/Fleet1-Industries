import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/industry_models.dart';

/// Saved pickup and delivery locations. Used only by the sample version, on
/// this phone. The backend keeps them for the whole company.
class LocationBookService {
  LocationBookService._();

  static const _key = 'fleet1_saved_locations';
  static const _oldKey = 'fleet1_saved_addresses';

  static Future<List<SavedLocation>> getAll({String? type}) async {
    final prefs = await SharedPreferences.getInstance();
    var raw = prefs.getStringList(_key);
    if (raw == null) {
      raw = _convertOld(prefs.getStringList(_oldKey) ?? const []);
      await prefs.setStringList(_key, raw);
    }
    return raw
        .map((s) => SavedLocation.fromJson(jsonDecode(s)))
        .where((l) => type == null || l.type == type)
        .toList();
  }

  /// Adds the location, or replaces the one with the same id.
  static Future<void> save(SavedLocation location) async {
    final all = await getAll();
    final index = all.indexWhere((l) => l.id == location.id);
    index < 0 ? all.insert(0, location) : all[index] = location;
    await _write(all);
  }

  static Future<void> delete(String id) async =>
      _write((await getAll()).where((l) => l.id != id).toList());

  static Future<void> _write(List<SavedLocation> all) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _key,
      all.map((l) => jsonEncode(l.toJson())).toList(),
    );
  }

  /// Carries over receiver addresses saved by earlier versions of the app.
  static List<String> _convertOld(List<String> old) => [
    for (final (i, s) in old.indexed)
      if (jsonDecode(s) case final Map<String, dynamic> j)
        jsonEncode({
          'id': 'old-$i',
          'label': j['name'],
          'type': 'delivery',
          'contact_name': j['name'],
          'phone': j['phone'],
          'address': j['address'],
          'city': j['city'],
          'pincode': j['pincode'],
        }),
  ];
}
