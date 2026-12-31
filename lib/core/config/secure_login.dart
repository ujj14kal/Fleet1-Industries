import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../errors/error_report.dart';

/// Keeps the login in the protected storage of the phone (Android Keystore,
/// iPhone Keychain) and not in a plain file. A login that an older version left
/// in the plain file is moved, so nobody has to sign in again.
class SecureLogin extends LocalStorage {
  final String key;
  final FlutterSecureStorage _safe;
  SecureLogin(
    String url, {
    FlutterSecureStorage safe = const FlutterSecureStorage(
      iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
    ),
  }) : _safe = safe,
       key = 'sb-${Uri.parse(url).host.split('.').first}-auth-token';

  String? _login;

  @override
  Future<void> initialize() async {
    final plain = await SharedPreferences.getInstance();
    final old = plain.getString(key);
    if (old != null) {
      _login = old;
      await _save(old);
      return;
    }
    try {
      _login = await _safe.read(key: key);
    } catch (e, s) {
      // Unreadable, for example after a repair of the phone: sign in again.
      noteError(e, stack: s, what: 'read_login');
      await _forget();
    }
  }

  /// Some phones have a broken safe. Then the login stays in the plain file, as
  /// before, because otherwise the person could not stay signed in at all.
  Future<void> _save(String login) async {
    final plain = await SharedPreferences.getInstance();
    try {
      await _safe.write(key: key, value: login);
      await plain.remove(key);
    } catch (e, s) {
      noteError(e, stack: s, what: 'keep_login');
      await plain.setString(key, login);
    }
  }

  Future<void> _forget() async {
    try {
      await _safe.delete(key: key);
    } catch (e, s) {
      // Nothing can be read from it either.
      noteError(e, stack: s, what: 'forget_login');
    }
  }

  @override
  Future<bool> hasAccessToken() async => _login != null;

  @override
  Future<String?> accessToken() async => _login;

  @override
  Future<void> persistSession(String persistSessionString) {
    _login = persistSessionString;
    return _save(persistSessionString);
  }

  @override
  Future<void> removePersistedSession() async {
    _login = null;
    await (await SharedPreferences.getInstance()).remove(key);
    await _forget();
  }
}
