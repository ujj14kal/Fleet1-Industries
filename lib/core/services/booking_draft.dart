import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// The half-filled booking form, kept on this phone for the case that the phone
/// closes the app. Only for the same person, for some days, until sign-out.
abstract final class BookingDraft {
  static const _key = 'fleet1_booking_draft';
  static const _days = 3;

  static Future<Map<String, dynamic>?> load(String user) async {
    try {
      final text = (await SharedPreferences.getInstance()).getString(_key);
      if (text == null) return null;
      final kept = jsonDecode(text) as Map<String, dynamic>;
      final at = DateTime.parse(kept['at'] as String);
      if (kept['user'] != user ||
          DateTime.now().difference(at).inDays >= _days) {
        await clear();
        return null;
      }
      return kept['form'] as Map<String, dynamic>;
    } catch (_) {
      return null; // The form starts empty.
    }
  }

  static Future<void> save(String user, Map<String, dynamic> form) async {
    try {
      await (await SharedPreferences.getInstance()).setString(
        _key,
        jsonEncode({
          'user': user,
          'at': DateTime.now().toIso8601String(),
          'form': form,
        }),
      );
    } catch (_) {
      // The form on the screen is still there.
    }
  }

  static Future<void> clear() async {
    try {
      await (await SharedPreferences.getInstance()).remove(_key);
    } catch (_) {}
  }
}
