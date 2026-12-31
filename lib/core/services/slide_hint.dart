import 'package:shared_preferences/shared_preferences.dart';

/// Whether the bar with the active rides still shows that it slides: the first
/// three times the app is opened, and never again once somebody has moved it.
abstract final class SlideHint {
  static const _key = 'fleet1_slide_hint';
  static const _most = 3;

  static Future<bool> wanted() async {
    try {
      final kept = await SharedPreferences.getInstance();
      return (kept.getInt(_key) ?? 0) < _most;
    } catch (_) {
      return false; // Without a memory it would come back each time.
    }
  }

  static Future<void> shown() => _count(done: false);
  static Future<void> learned() => _count(done: true);

  static Future<void> _count({required bool done}) async {
    try {
      final kept = await SharedPreferences.getInstance();
      final before = kept.getInt(_key) ?? 0;
      if (before < _most) await kept.setInt(_key, done ? _most : before + 1);
    } catch (_) {}
  }
}
