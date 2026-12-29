import 'package:fleet1_app/core/config/secure_login.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _url = 'https://abc.example.co', _key = 'sb-abc-auth-token';

class _BrokenSafe extends Fake implements FlutterSecureStorage {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw PlatformException(code: 'broken');
}

Future<SecureLogin> _open([FlutterSecureStorage? safe]) async {
  final login = safe == null
      ? SecureLogin(_url)
      : SecureLogin(_url, safe: safe);
  await login.initialize();
  return login;
}

Future<String?> _plain() async =>
    (await SharedPreferences.getInstance()).getString(_key);

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('the login is kept in the safe and nowhere else', () async {
    final login = await _open();
    expect(await login.hasAccessToken(), isFalse);
    await login.persistSession('one');
    expect(await _plain(), isNull);
    expect(await (await _open()).accessToken(), 'one');
    await login.removePersistedSession();
    expect(await (await _open()).hasAccessToken(), isFalse);
  });

  test('a login of the older version is moved', () async {
    SharedPreferences.setMockInitialValues({_key: 'old'});
    expect(await (await _open()).accessToken(), 'old');
    expect(await _plain(), isNull);
    expect(await (await _open()).accessToken(), 'old');
  });

  test('a phone with a broken safe still stays signed in', () async {
    final login = await _open(_BrokenSafe());
    await login.persistSession('one');
    expect(await (await _open(_BrokenSafe())).accessToken(), 'one');
    await login.removePersistedSession();
    expect(await (await _open(_BrokenSafe())).hasAccessToken(), isFalse);
  });
}
