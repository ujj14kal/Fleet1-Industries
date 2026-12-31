import 'package:fleet1_app/core/phone/phone_settings.dart';
import 'package:fleet1_app/core/push/app_push.dart';
import 'package:fleet1_app/core/theme/app_theme.dart';
import 'package:fleet1_app/shared/widgets/notifications_off.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('notifications off: one tap to turn them on, then it goes', (
    t,
  ) async {
    MethodCall? asked;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      PhoneSettings.channel,
      (call) async {
        asked = call;
        return null;
      },
    );
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const Scaffold(body: NotificationsOffNotice()),
      ),
    );
    expect(find.text('Turn on'), findsNothing);
    appPush.off.value = true;
    await t.pump();
    await t.tap(find.text('Turn on'));
    await t.pump();
    expect((asked?.method, asked?.arguments), ('turnOn', 'notifications'));
    appPush.off.value = false;
    await t.pump();
    expect(find.text('Turn on'), findsNothing);
  });
}
