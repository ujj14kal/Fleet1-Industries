import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/services/auth_service.dart';
import '../../design/design.dart';
// Tab screens exported here for router
export 'screens/m_home_screen.dart';
export 'screens/m_shipments_screen.dart';
export 'screens/m_create_shipment_screen.dart';
export 'screens/m_tracking_screen.dart';
export 'screens/m_profile_screen.dart';

class MShell extends StatelessWidget {
  final StatefulNavigationShell shell;
  const MShell({super.key, required this.shell});

  static const _create = 2;

  static const _tabs = <F1Tab>[
    (icon: F1Icons.home, label: 'Home', isAction: false),
    (icon: F1Icons.shipments, label: 'Shipments', isAction: false),
    (icon: F1Icons.create, label: 'Create', isAction: true),
    (icon: F1Icons.tracking, label: 'Tracking', isAction: false),
    (icon: F1Icons.profile, label: 'Profile', isAction: false),
  ];

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: AuthService.profile,
    builder: (_, profile, _) {
      // Someone who may only look has no Create tab. The server refuses too.
      final shown = [
        for (var i = 0; i < _tabs.length; i++)
          if (i != _create || (profile?.canBook ?? true)) i,
      ];
      return Scaffold(
        body: shell,
        bottomNavigationBar: F1TabBar(
          index: shown.indexOf(shell.currentIndex),
          tabs: [for (final i in shown) _tabs[i]],
          onTap: (n) => shell.goBranch(
            shown[n],
            initialLocation: shown[n] == shell.currentIndex,
          ),
        ),
      );
    },
  );
}
