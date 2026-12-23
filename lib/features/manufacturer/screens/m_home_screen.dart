import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/models/profile_model.dart';
import '../../../core/models/shipment_model.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../shared/widgets/async_load.dart';
import '../../../shared/widgets/industry_widgets.dart';
import '../../../shared/widgets/list_tools.dart';
import '../../../core/services/session_service.dart';
import '../../../shared/widgets/stat_card.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/truck_loader.dart';
import '../../../shared/widgets/fresh_when_seen.dart';

class MHomeTab extends StatefulWidget {
  const MHomeTab({super.key});
  @override
  State<MHomeTab> createState() => _MHomeTabState();
}

class _MHomeTabState extends State<MHomeTab> with FreshWhenSeen {
  @override
  void refresh() => _load();

  ProfileModel? _profile;
  List<ShipmentModel> _shipments = [];
  bool _loading = true;
  Object? _error;
  DashboardSummary _summary = const DashboardSummary();
  DateTime _now = DateTime.now();
  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();
    _startClock();
    _load();
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  void _startClock() {
    _clockTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  Future<void> _load() async {
    await SessionService.touch();
    try {
      _profile = await AuthService.getCurrentProfile();
      if (_profile == null) {
        if (mounted) context.go('/login');
        return;
      }
      final (summary, recent) = await together(
        industryRepository.dashboardSummary(),
        industryRepository.listShipments(limit: 3),
      );
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _shipments = recent.items;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      // Keep the last figures on screen if only a refresh failed.
      setState(() {
        if (_loading) _error = e;
        _loading = false;
      });
    }
  }

  void _retry() {
    setState(() {
      _error = null;
      _loading = true;
    });
    _load();
  }

  String _count(int n) => _loading ? '—' : '$n';

  String _greeting() {
    final h = _now.hour;
    if (h >= 5 && h < 12) return 'Good morning';
    if (h >= 12 && h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final name = _profile?.fullName?.split(' ').first ?? '';
    final recent = _shipments;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: _error != null
          ? LoadError(error: _error!, onRetry: _retry)
          : RefreshIndicator(
              color: AppColors.primaryAmber,
              onRefresh: _load,
              child: CustomScrollView(
                slivers: [
                  // Header
                  SliverToBoxAdapter(
                    child: Container(
                      color: AppColors.primaryNavy,
                      padding: EdgeInsets.only(
                        top: MediaQuery.of(context).padding.top + 16,
                        left: 20,
                        right: 20,
                        bottom: 24,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${_greeting()}, ${name.isEmpty ? "there" : name} 👋',
                                      style: GoogleFonts.inter(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                      maxLines: 1,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      DateFormat(
                                        'EEEE, d MMMM yyyy',
                                      ).format(_now),
                                      style: GoogleFonts.inter(
                                        fontSize: 12,
                                        color: Colors.white.withValues(
                                          alpha: 0.6,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: _summary.unread == 0
                                    ? 'Notifications'
                                    : 'Notifications, ${_summary.unread} unread',
                                onPressed: () =>
                                    context.push('/m/notifications'),
                                icon: Badge(
                                  isLabelVisible: _summary.unread > 0,
                                  label: Text('${_summary.unread}'),
                                  child: const Icon(
                                    Icons.notifications_outlined,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              // Avatar
                              GestureDetector(
                                onTap: () => context.go('/m/profile'),
                                child: Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    color: AppColors.primaryAmber,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Center(
                                    child: Text(
                                      _profile?.initials ?? '--',
                                      style: GoogleFonts.inter(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.supportDark,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          // Quick book buttons
                          if (_profile?.canBook ?? false)
                            IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    child: _QuickBookBtn(
                                      label: 'Create Shipment',
                                      icon: Icons.add_box_rounded,
                                      onTap: () => context.go(
                                        '/m/create?type=part_load',
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: _QuickBookBtn(
                                      label: 'Book Full Truck',
                                      icon: Icons.local_shipping_rounded,
                                      amber: false,
                                      onTap: () => context.go(
                                        '/m/create?type=full_load',
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),

                  SliverPadding(
                    padding: const EdgeInsets.all(20),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([
                        // Stats grid
                        EvenGrid(
                          minWidth: 130,
                          perRow: const [4, 2],
                          children: [
                            StatCard(
                              value: _count(_summary.active),
                              label: 'Active Shipments',
                              icon: Icons.inventory_2_rounded,
                              color: AppColors.primaryAmber,
                              onTap: () => context.go('/m/shipments?tab=1'),
                            ),
                            StatCard(
                              value: _count(_summary.inTransit),
                              label: 'In Transit',
                              icon: Icons.local_shipping_rounded,
                              color: const Color(0xFF8B5CF6),
                              onTap: () => context.go('/m/shipments?tab=1'),
                            ),
                            StatCard(
                              value: _count(_summary.delivered),
                              label: 'Delivered',
                              icon: Icons.check_circle_rounded,
                              color: AppColors.supportGreen,
                              onTap: () => context.go('/m/shipments?tab=2'),
                            ),
                            StatCard(
                              value: _count(_summary.pending),
                              label: 'Pending Assignment',
                              icon: Icons.hourglass_top_rounded,
                              color: AppColors.secondaryRed,
                              onTap: () => context.go('/m/shipments?tab=0'),
                            ),
                          ],
                        ),

                        const SizedBox(height: 28),
                        const SectionLabel('Expenses'),
                        AppCard(
                          onTap: () => context.push('/m/billing'),
                          child: Column(
                            children: [
                              InfoRow(
                                'Booked this month',
                                _loading
                                    ? '—'
                                    : formatRupees(_summary.monthSpend),
                              ),
                              InfoRow(
                                'Invoices to pay',
                                _loading ? '—' : formatRupees(_summary.toPay),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 28),
                        // Recent shipments
                        Row(
                          children: [
                            const Expanded(
                              child: SectionLabel('Recent shipments', gap: 0),
                            ),
                            TextButton(
                              onPressed: () => context.go('/m/shipments'),
                              child: const Text('See all'),
                            ),
                          ],
                        ),
                        if (_loading)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 32),
                            child: Center(
                              child: TruckLoader(
                                message: 'Fetching shipments...',
                              ),
                            ),
                          )
                        else if (recent.isEmpty)
                          Container(
                            padding: const EdgeInsets.all(32),
                            decoration: BoxDecoration(
                              color: AppColors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Column(
                              children: [
                                const Icon(
                                  Icons.inventory_2_outlined,
                                  color: AppColors.textMuted,
                                  size: 36,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'No shipments yet',
                                  style: GoogleFonts.inter(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  _profile?.canBook ?? false
                                      ? 'Create your first shipment to get started'
                                      : 'Bookings made by your company will appear here',
                                  style: GoogleFonts.inter(
                                    fontSize: 12,
                                    color: AppColors.textMuted,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                if (_profile?.canBook ?? false) ...[
                                  const SizedBox(height: 20),
                                  SecondaryButton(
                                    label: 'Create Shipment',
                                    onTap: () => context.go('/m/create'),
                                    icon: Icons.add_rounded,
                                  ),
                                ],
                              ],
                            ),
                          )
                        else
                          ...recent.map(
                            (s) => Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: ShipmentCard(shipment: s),
                            ),
                          ),
                      ]),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

// ── Quick Book Button ─────────────────────────────────────
class _QuickBookBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool amber;

  const _QuickBookBtn({
    required this.label,
    required this.icon,
    required this.onTap,
    this.amber = true,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = amber
        ? AppColors.primaryAmber
        : Colors.white.withValues(alpha: 0.12);
    final fgColor = amber ? AppColors.supportDark : Colors.white;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(icon, color: fgColor, size: 16),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: fgColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
