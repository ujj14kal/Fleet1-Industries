import 'package:firebase_core/firebase_core.dart';

import 'login_config.dart';

Future<FirebaseApp>? _starting;

/// Whether anything has started Firebase yet.
bool get firebaseStarted => _starting != null;

/// Starts Firebase once, when a login code or notifications first need it.
Future<void> startFirebase() async {
  try {
    await (_starting ??= Firebase.initializeApp(options: LoginConfig.firebase));
  } catch (_) {
    _starting = null;
    rethrow;
  }
}
