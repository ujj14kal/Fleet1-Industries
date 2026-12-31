import 'package:flutter/foundation.dart';

import 'login_config.dart';

/// App-wide switches.
class AppConfig {
  AppConfig._();

  /// While true, the Industry app runs on in-memory sample data and never
  /// calls the backend. Build with `--dart-define=USE_SAMPLE_DATA=false`
  /// once the backend is ready (see docs/BACKEND_TODO.md).
  static const bool useSampleData = bool.fromEnvironment(
    'USE_SAMPLE_DATA',
    // An app for a phone is the real one, also when somebody forgets the switch.
    defaultValue: !bool.fromEnvironment('dart.vm.product'),
  );

  /// Whether this build has a Google Maps key. The same value reaches Android's
  /// manifest through `android/app/build.gradle.kts`. The map crashes without
  /// one, so screens check this first. The iPhone build has no key yet.
  static bool get hasGoogleMap =>
      const String.fromEnvironment('GOOGLE_MAPS_ANDROID_KEY') != '' &&
      defaultTargetPlatform == TargetPlatform.android;

  /// The sample version shows every way to sign in.
  static bool get hasPhoneLogin => useSampleData || LoginConfig.hasPhone;
  static bool get hasGoogleLogin => useSampleData || LoginConfig.hasGoogle;
}
