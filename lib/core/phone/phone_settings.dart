import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum PhoneSetting { notifications }

/// What only the person can allow. [turnOn] shows the phone's own question, or
/// opens the page with the switch when the phone no longer asks.
abstract final class PhoneSettings {
  static const channel = MethodChannel('fleet1/phone_settings');

  static Future<bool> allowed(PhoneSetting what) async =>
      defaultTargetPlatform != TargetPlatform.android ||
      (await channel.invokeMethod<bool>('allowed', what.name) ?? true);

  static Future<void> turnOn(PhoneSetting what) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    await channel.invokeMethod<void>('turnOn', what.name);
  }
}
