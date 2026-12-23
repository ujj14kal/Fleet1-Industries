import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../features/splash/splash_screen.dart';
import '../../features/auth/manufacturer/m_login_screen.dart';
// MShell and all tab screens exported from m_shell.dart
import '../../features/manufacturer/m_shell.dart';
import '../../features/manufacturer/screens/m_shipment_confirmation_screen.dart';
import '../../features/manufacturer/screens/m_billing_screen.dart';
import '../../features/manufacturer/screens/m_delivery_proof_screen.dart';
import '../../features/manufacturer/screens/m_invoice_screen.dart';
import '../../features/manufacturer/screens/m_locations_screen.dart';
import '../../features/manufacturer/screens/m_notifications_screen.dart';
import '../../features/manufacturer/screens/m_shipment_detail_screen.dart';
import '../../features/manufacturer/screens/m_tags_screen.dart';
import '../../features/manufacturer/screens/m_team_screen.dart';
import '../../features/auth/forgot_password_screen.dart';
import '../../features/auth/intro_screen.dart';
import '../../features/auth/phone_login_screen.dart';
import '../../features/auth/signup/sign_up_screen.dart';
import '../models/shipment_model.dart';
import '../services/auth_service.dart';
import '../../features/demo/demo_ios_screen.dart';
import '../../features/demo/demo_android_screen.dart';

final _rootKey = GlobalKey<NavigatorState>();

final appRouter = GoRouter(
  navigatorKey: _rootKey,
  initialLocation: '/splash',
  routes: [
    GoRoute(path: '/splash', builder: (_, __) => const SplashScreen()),

    // ── Login ─────────────────────────────────────────────
    GoRoute(path: '/login', builder: (_, __) => const MLoginScreen()),
    GoRoute(path: '/intro', builder: (_, _) => const IntroScreen()),
    GoRoute(
      path: '/sign-in/phone',
      builder: (_, _) => const PhoneLoginScreen(),
    ),
    GoRoute(path: '/signup', builder: (_, _) => const SignUpScreen()),

    // ── Shipment confirmation (outside shell) ─────────────
    GoRoute(
      path: '/m/confirm',
      redirect: (_, state) =>
          state.extra is ShipmentModel ? null : '/m/shipments',
      builder: (_, state) =>
          ShipmentConfirmationScreen(shipment: state.extra as ShipmentModel),
    ),

    // ── Manufacturer screens opened above the tabs ────────
    GoRoute(
      path: '/forgot-password',
      builder: (_, _) => const ForgotPasswordScreen(),
    ),
    GoRoute(path: '/m/locations', builder: (_, _) => const MLocationsScreen()),
    GoRoute(path: '/m/team', builder: (_, _) => const MTeamScreen()),
    GoRoute(path: '/m/billing', builder: (_, _) => const MBillingScreen()),
    GoRoute(
      path: '/m/notifications',
      builder: (_, _) => const MNotificationsScreen(),
    ),
    GoRoute(
      path: '/m/invoice/:id',
      builder: (_, state) =>
          MInvoiceScreen(invoiceId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/m/shipment/:id',
      builder: (_, state) =>
          MShipmentDetailScreen(shipmentId: state.pathParameters['id']!),
      routes: [
        GoRoute(
          path: 'tags',
          builder: (_, state) =>
              MTagsScreen(shipmentId: state.pathParameters['id']!),
        ),
        GoRoute(
          path: 'proof',
          builder: (_, state) =>
              MDeliveryProofScreen(shipmentId: state.pathParameters['id']!),
        ),
      ],
    ),

    // ── Manufacturer shell with bottom nav ────────────────
    StatefulShellRoute.indexedStack(
      builder: (_, __, shell) => MShell(shell: shell),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/m/home', builder: (_, __) => const MHomeTab()),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/m/shipments',
              builder: (_, state) => MShipmentsTab(
                initialTab:
                    int.tryParse(state.uri.queryParameters['tab'] ?? '') ?? 0,
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/m/create',
              redirect: (_, _) => (AuthService.profile.value?.canBook ?? true)
                  ? null
                  : '/m/home',
              builder: (_, state) => MCreateTab(
                initialLoadType: state.uri.queryParameters['type'],
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/m/tracking',
              builder: (_, state) =>
                  MTrackingTab(shipmentId: state.uri.queryParameters['id']),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/m/profile',
              builder: (_, __) => const MProfileTab(),
            ),
          ],
        ),
      ],
    ),

    // ── Demo preview routes (non-production) ──────────────
    GoRoute(path: '/demo/ios', builder: (_, __) => const DemoIosScreen()),
    GoRoute(
      path: '/demo/android',
      builder: (_, __) => const DemoAndroidScreen(),
    ),
  ],
);
