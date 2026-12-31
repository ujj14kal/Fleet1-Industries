import 'package:flutter/material.dart';

import '../../core/phone/phone_settings.dart';
import '../../core/push/app_push.dart';
import '../../design/design.dart';

/// Only while the phone keeps this app's notifications back. Goes away by
/// itself when the person has turned them on.
class NotificationsOffNotice extends StatelessWidget {
  const NotificationsOffNotice({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: appPush.off,
    builder: (_, off, _) => off
        ? Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: F1Notice(
              title: 'Notifications are off',
              body: 'You will not hear about your shipments and bills.',
              kind: F1NoticeKind.warn,
              icon: F1Icons.bell,
              action: 'Turn on',
              onAction: () => PhoneSettings.turnOn(PhoneSetting.notifications),
            ),
          )
        : const SizedBox.shrink(),
  );
}
