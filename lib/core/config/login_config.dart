import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart';

/// The Google and Firebase project behind phone and Google sign-in. The values
/// come from `--dart-define-from-file=login.json`, which is in no public file.
/// A build without them has email login only. The iPhone build has none yet.
abstract final class LoginConfig {
  static const _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const _appId = String.fromEnvironment('FIREBASE_APP_ID');
  static const _sender = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const _project = String.fromEnvironment('FIREBASE_PROJECT_ID');

  /// The *web* client id: it tells Google that the login is for our server.
  static const googleClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

  static bool get _android => defaultTargetPlatform == TargetPlatform.android;
  static bool get hasPhone => _appId != '' && _android;
  static bool get hasGoogle => googleClientId != '' && _android;

  static const firebase = FirebaseOptions(
    apiKey: _apiKey,
    appId: _appId,
    messagingSenderId: _sender,
    projectId: _project,
  );
}
