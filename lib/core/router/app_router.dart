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
import '../../features/manufacturer/screens/m_pay_screen.dart';
import '../../features/manufacturer/screens/m_quotation_screen.dart';
import '../../features/manufacturer/screens/m_locations_screen.dart';
import '../../features/manufacturer/screens/m_notifications_screen.dart';
import '../../features/manufacturer/screens/m_shipment_detail_screen.dart';
import '../../features/manufacturer/screens/m_tags_screen.dart';
import '../../features/manufacturer/screens/m_team_screen.dart';
import '../../features/manufacturer/screens/m_transporter_orders_screen.dart';
import '../../features/manufacturer/screens/m_transporters_screen.dart';
import '../../features/auth/forgot_password_screen.dart';
import '../../features/auth/opening/opening.dart';
import '../../features/support/api_requests_screen.dart';
import '../../features/support/support_screens.dart';
import '../../features/terms/industry_terms.dart';
import '../models/shipment_model.dart';
import '../repositories/industry_repository.dart';
import '../repositories/request_key.dart';
import '../services/auth_service.dart';
import '../errors/error_report.dart';

final rootKey = GlobalKey<NavigatorState>();

SupportKit get _supportKit => SupportKit(
  desk: industryRepository.support,
  home: '/m',
  newKey: newRequestKey,
  errorText: errorMessage,
  fresh: industryDataChanged,
  person: AuthService.profile.value?.id ?? '',
  signedInAs: [
    ?AuthService.profile.value?.fullName,
    ?AuthService.profile.value?.companyName,
  ].join(', '),
  email: AuthService.profile.value?.email ?? '',
  agreed: AuthService.profile.value?.terms.agreed ?? true,
  bookings: () async => [
    for (final s in (await industryRepository.listShipments(limit: 20)).items)
      (
        id: s.id,
        code: s.displayCode,
        route: '${s.pickupCity} to ${s.receiverCity}',
        status: s.status,
      ),
  ],
);

final appRouter = GoRouter(
  navigatorKey: rootKey,
  initialLocation: '/splash',
  // Who has not agreed to the terms sees only them and the help pages,
  // whatever was asked for.
  refreshListenable: AuthService.profile,
  redirect: (_, state) {
    final me = AuthService.profile.value, path = state.uri.path;
    if (me != null && !me.terms.agreed) {
      final help = path == '/m/support' || path.startsWith('/m/support/');
      return path.startsWith('/m/') && !help ? '/terms' : null;
    }
    return path == '/terms' ? (me == null ? '/login' : '/m/home') : null;
  },
  // An address that is no page, for example from an old notification.
  onException: (_, state, router) {
    noteError(
      state.error ?? StateError('No page'),
      what: 'open_page',
      code: 'NO_PAGE',
    );
    router.go('/splash');
  },
  routes: [
    GoRoute(
      path: '/splash',
      pageBuilder: (_, _) => const OpeningPage(SplashScreen()),
    ),

    // ── Login ─────────────────────────────────────────────
    GoRoute(
      path: '/login',
      pageBuilder: (_, _) =>
          const OpeningPage(SplashScreen(login: MLoginScreen())),
    ),
    GoRoute(
      path: '/intro',
      pageBuilder: (_, _) => const OpeningPage(SplashScreen(welcome: true)),
    ),

    GoRoute(path: '/terms', builder: (_, _) => const IndustryTerms()),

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
      builder: (_, s) => ForgotPasswordScreen(
        email: s.extra is String ? s.extra! as String : '',
      ),
    ),
    GoRoute(path: '/m/locations', builder: (_, _) => const MLocationsScreen()),
    GoRoute(path: '/m/team', builder: (_, _) => const MTeamScreen()),
    GoRoute(path: '/m/billing', builder: (_, _) => const MBillingScreen()),
    GoRoute(path: '/m/quotation', builder: (_, _) => const MQuotationScreen()),
    GoRoute(
      path: '/m/pay',
      builder: (_, state) => MPayScreen(
        invoiceIds: (state.uri.queryParameters['bills'] ?? '').split(','),
      ),
    ),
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
      path: '/m/transporters',
      builder: (_, _) => const MTransportersScreen(),
      routes: [
        GoRoute(
          path: ':id',
          builder: (_, state) => MTransporterOrdersScreen(
            transporterId: state.pathParameters['id']!,
            search: state.uri.queryParameters['q'] ?? '',
          ),
        ),
      ],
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

    ...supportRoutes('/m', (_) => _supportKit),
    GoRoute(
      path: '/m/api-requests',
      redirect: (_, _) =>
          (AuthService.profile.value?.canBook ?? true) ? null : '/m/profile',
      builder: (_, _) => ApiRequestsScreen(
        desk: industryRepository.orderApi,
        kit: _supportKit,
      ),
    ),

    // ── Manufacturer shell with bottom nav ────────────────
    StatefulShellRoute.indexedStack(
      builder: (_, _, shell) => MShell(shell: shell),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/m/home', builder: (_, _) => const MHomeTab()),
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
                initialFrom: state.uri.queryParameters['from'],
                initialTo: state.uri.queryParameters['to'],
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
            GoRoute(path: '/m/profile', builder: (_, _) => const MProfileTab()),
          ],
        ),
      ],
    ),
  ],
);

/// The page that is open, for error reports: `/m/shipments/:id`, without ids.
String openPage() {
  final list = appRouter.routerDelegate.currentConfiguration;
  final top = list.lastOrNull;
  return top is ImperativeRouteMatch ? top.matches.fullPath : list.fullPath;
}
