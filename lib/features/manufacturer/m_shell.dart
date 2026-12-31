import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/push/app_push.dart';
import '../../core/services/auth_service.dart';
import '../../design/design.dart';
import 'active_rides_bar.dart';
// Tab screens exported here for router
export 'screens/m_home_screen.dart';
export 'screens/m_shipments_screen.dart';
export 'screens/m_create_shipment_screen.dart';
export 'screens/m_tracking_screen.dart';
export 'screens/m_profile_screen.dart';

class MShell extends StatefulWidget {
  final StatefulNavigationShell shell;
  const MShell({super.key, required this.shell});

  @override
  State<MShell> createState() => _MShellState();
}

class _MShellState extends State<MShell> {
  StatefulNavigationShell get shell => widget.shell;

  // The person may have changed the phone's settings meanwhile.
  late final _lifecycle = AppLifecycleListener(onResume: appPush.start);

  @override
  void initState() {
    super.initState();
    _lifecycle;
    // After the first page, so that a tapped notification opens above it.
    WidgetsBinding.instance.addPostFrameCallback((_) => appPush.start());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  static const _create = 2, _tracking = 3;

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
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // The booking form has its own bar there, and Tracking already
            // shows the rides. It stays alive, so nothing is loaded again.
            Visibility(
              visible: !const {_create, _tracking}.contains(shell.currentIndex),
              maintainState: true,
              child: const ActiveRidesBar(),
            ),
            F1TabBar(
              index: shown.indexOf(shell.currentIndex),
              tabs: [for (final i in shown) _tabs[i]],
              onTap: (n) => shell.goBranch(
                shown[n],
                initialLocation: shown[n] == shell.currentIndex,
              ),
            ),
          ],
        ),
      );
    },
  );
}
