// The newer register() gives an installation id. Our server sends to tokens.
// ignore_for_file: deprecated_member_use
import 'package:firebase_messaging/firebase_messaging.dart';

import '../config/firebase_start.dart';
import '../config/login_config.dart';
import '../phone/phone_settings.dart';

typedef PhoneNews = ({String title, String body, String? route});

/// What the phone does for notifications.
abstract interface class PhoneMessages {
  Future<void> ready();

  /// Whether the person allows notifications.
  Future<bool> allowed();

  /// The phone's own question, on phones that have one.
  Future<void> ask();

  /// The address of this app on this phone.
  Future<String?> token();
  Stream<String> get newTokens;
  Future<void> dropToken();

  Stream<PhoneNews> get arrived;
  Stream<PhoneNews> get opened;

  /// The notification that started the app, once.
  Future<PhoneNews?> openedWith();
}

class FirebaseMessages implements PhoneMessages {
  const FirebaseMessages._();

  /// Null in a build without the Firebase project, and on iPhone.
  static PhoneMessages? orNull() =>
      LoginConfig.hasPhone ? const FirebaseMessages._() : null;

  @override
  Future<void> ready() => startFirebase();

  @override
  Future<bool> allowed() => PhoneSettings.allowed(PhoneSetting.notifications);

  @override
  Future<void> ask() => FirebaseMessaging.instance.requestPermission();

  @override
  Future<String?> token() => FirebaseMessaging.instance.getToken();

  @override
  Stream<String> get newTokens => FirebaseMessaging.instance.onTokenRefresh;
  @override
  Future<void> dropToken() => FirebaseMessaging.instance.deleteToken();

  @override
  Stream<PhoneNews> get arrived => FirebaseMessaging.onMessage.map(_news);
  @override
  Stream<PhoneNews> get opened =>
      FirebaseMessaging.onMessageOpenedApp.map(_news);
  @override
  Future<PhoneNews?> openedWith() async {
    final first = await FirebaseMessaging.instance.getInitialMessage();
    return first == null ? null : _news(first);
  }

  static PhoneNews _news(RemoteMessage m) => (
    title: m.notification?.title ?? '',
    body: m.notification?.body ?? '',
    route: m.data['route'] as String?,
  );
}
