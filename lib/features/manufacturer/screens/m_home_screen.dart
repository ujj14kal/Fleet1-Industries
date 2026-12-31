import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/profile_model.dart';
import '../../../core/models/shipment_model.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/session_service.dart';
import '../../../design/design.dart';
import '../../../shared/constants/cities.dart';
import '../../../shared/widgets/async_load.dart';
import '../../../shared/widgets/fresh_when_seen.dart';
import '../../../shared/widgets/industry_widgets.dart' show formatRupees;
import '../../../shared/widgets/notifications_off.dart';
import 'home/city_picker.dart';
import 'm_edit_profile_screen.dart';
import 'm_shipment_parts.dart';
import '../../../core/errors/error_report.dart';

class MHomeTab extends StatefulWidget {
  const MHomeTab({super.key});
  @override
  State<MHomeTab> createState() => _MHomeTabState();
}

class _MHomeTabState extends State<MHomeTab> with FreshWhenSeen {
  @override
  void refresh() => _load();

  /// How far the first card reaches up over the navy header.
  static const _overlap = 36.0;

  ProfileModel? _profile = AuthService.profile.value;
  DashboardSummary? _summary;
  List<ShipmentModel> _recent = [];
  Object? _error;
  int _run = 0;

  final _from = TextEditingController();
  final _to = TextEditingController();
  bool _cityMissing = false;

  DateTime _now = DateTime.now();
  Timer? _clockTimer;

  bool get _canBook => _profile?.canBook ?? false;

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
      // An open page asks again by itself, but only while somebody looks.
      if (seen && _now.minute.isEven) industryDataChanged.value++;
    });
    _load();
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final run = ++_run;
    try {
      await SessionService.touch();
      final profile = await AuthService.getCurrentProfile();
      if (!mounted || run != _run) return;
      if (profile == null) {
        context.go('/login');
        return;
      }
      setState(() {
        // Most goods leave from the company's own city. It can be changed.
        if (_summary == null &&
            _from.text.isEmpty &&
            kCities.containsKey(profile.company.city)) {
          _from.text = profile.company.city!;
        }
        _profile = profile;
      });
      unawaited(_checkCompany(run));
      final (summary, recent) = await together(
        industryRepository.dashboardSummary(),
        industryRepository.listShipments(limit: 3),
      );
      if (!mounted || run != _run) return;
      setState(() {
        _summary = summary;
        _recent = recent.items;
        _error = null;
      });
    } catch (e, s) {
      noteError(e, stack: s);
      if (!mounted || run != _run) return;
      // Keep the last figures on screen if only a refresh failed.
      if (_summary == null) setState(() => _error = e);
    }
  }

  Future<void> _checkCompany(int run) async {
    try {
      await AuthService.refreshCompany();
    } catch (e, s) {
      noteError(e, stack: s, what: 'refresh_company');
      return; // The banner stays, and is asked for again next time.
    }
    if (mounted && run == _run) {
      setState(() => _profile = AuthService.profile.value ?? _profile);
    }
  }

  Future<void> _completeProfile() async {
    final saved = await openProfileEditor(context, _profile!);
    if (saved != null && mounted) setState(() => _profile = saved);
  }

  void _retry() {
    setState(() => _error = null);
    _load();
  }

  String get _greeting {
    final h = _now.hour;
    final part = h >= 5 && h < 12
        ? 'morning'
        : h >= 12 && h < 17
        ? 'afternoon'
        : 'evening';
    final name = _profile?.fullName?.trim().split(' ').first ?? '';
    return name.isEmpty ? 'Good $part' : 'Good $part, $name';
  }

  Future<void> _pick(TextEditingController field, String title) async {
    final city = await pickCity(context, title);
    if (city == null || !mounted) return;
    setState(() {
      field.text = city;
      _cityMissing = false;
    });
  }

  void _findTrucks() {
    if (_from.text.isEmpty || _to.text.isEmpty) {
      setState(() => _cityMissing = true);
      showF1Toast(
        context,
        _from.text.isEmpty ? 'Choose the pickup city' : 'Choose the drop city',
      );
      return;
    }
    context.go(
      Uri(
        path: '/m/create',
        queryParameters: {'from': _from.text, 'to': _to.text},
      ).toString(),
    );
  }

  void _openShipments(int tab) => context.go('/m/shipments?tab=$tab');

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    // Dark clock and battery once the navy header has scrolled away.
    value: SystemUiOverlayStyle.dark,
    child: Scaffold(
      backgroundColor: F1Colors.background,
      body: _error != null
          ? Column(
              children: [
                _header(),
                Expanded(
                  child: F1LoadFailed(
                    title: 'Could not load',
                    body: errorMessage(_error!),
                    onRetry: _retry,
                  ),
                ),
              ],
            )
          : RefreshIndicator(
              color: F1Colors.navy,
              onRefresh: _load,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [_header(), _body()],
                ),
              ),
            ),
    ),
  );

  Widget _header() {
    final unread = _summary?.unread ?? 0;
    return F1Header(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          F1Space.gutter,
          0,
          F1Space.gutter,
          // Room for the booking card, which only bookers have.
          _canBook && _error == null ? _overlap + 16 : 0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              spacing: 8,
              children: [
                const F1Logo(),
                const Spacer(),
                F1IconButton(
                  F1Icons.bell,
                  label: 'Notifications',
                  filled: F1Colors.navyMid,
                  badge: unread,
                  onTap: () => context.push('/m/notifications'),
                ),
                F1Avatar(
                  _profile?.displayName ?? '',
                  onTap: () => context.go('/m/profile'),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(_greeting, style: F1Text.sub.copyWith(color: F1Colors.onNavy)),
            const SizedBox(height: 4),
            Semantics(
              header: true,
              child: Text(
                _profile == null || _canBook
                    ? 'Where is it going?'
                    : 'Your shipments',
                style: F1Text.claim.copyWith(color: F1Colors.onNavy),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    final summary = _summary;
    final page = Padding(
      padding: EdgeInsets.fromLTRB(
        F1Space.gutter,
        _canBook ? 0 : F1Space.s12,
        F1Space.gutter,
        // Moving the page up leaves a gap of its own below it.
        _canBook ? 0 : F1Space.s24,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_canBook) ...[_bookingCard(), const SizedBox(height: 24)],
          const NotificationsOffNotice(),
          if (_profile case final p? when !p.company.isComplete) ...[
            ProfileBanner(p, onOpen: p.isOwner ? _completeProfile : null),
            const SizedBox(height: 24),
          ],
          if (summary == null) const _Loading() else ..._sections(summary),
        ],
      ),
    );
    if (!_canBook) return page;
    // Up over the header. The card can be tapped there too.
    return Transform.translate(offset: const Offset(0, -_overlap), child: page);
  }

  Widget _bookingCard() => F1Panel(
    zones: [
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          _route(),
          F1Button.go('Find trucks', onPressed: _findTrucks),
        ],
      ),
    ],
  );

  Widget _route() => F1RouteField(
    from: _from,
    to: _to,
    error: _cityMissing,
    onTapFrom: () => _pick(_from, 'Pickup city'),
    onTapTo: () => _pick(_to, 'Drop city'),
  );

  List<Widget> _sections(DashboardSummary summary) => [
    const F1ListHead('Overview'),
    F1Panel(
      padding: EdgeInsets.zero,
      zones: [
        for (final (title, count, tab) in [
          ('Active shipments', summary.active, 1),
          ('On the way', summary.inTransit, 1),
          ('Delivered', summary.delivered, 2),
        ])
          _CountRow(
            title: title,
            count: count,
            onTap: () => _openShipments(tab),
          ),
        _CountRow(
          title: 'Waiting for a truck',
          count: summary.pending,
          color: summary.pending > 0 ? F1Colors.amberInk : null,
          onTap: () => _openShipments(0),
        ),
      ],
    ),
    const SizedBox(height: 24),
    const F1ListHead('Money'),
    F1Panel(
      padding: EdgeInsets.zero,
      zones: [
        for (final (title, amount) in [('Invoices to pay', summary.toPay)])
          F1Row(
            title: title,
            value: formatRupees(amount),
            onTap: () => context.push('/m/billing'),
          ),
      ],
    ),
    const SizedBox(height: 24),
    F1ListHead(
      'Recent shipments',
      link: 'See all',
      onLink: () => context.go('/m/shipments'),
    ),
    if (_recent.isEmpty)
      F1Empty(
        icon: F1Icons.shipments,
        title: 'No shipments yet',
        body: _canBook
            ? 'Choose two cities above to book your first truck.'
            : 'Bookings made by your company will show here.',
      )
    else
      F1Panel(
        padding: EdgeInsets.zero,
        zones: [
          for (final s in _recent)
            F1ShipmentRow(
              from: s.pickupCity,
              to: s.receiverCity,
              sub:
                  '${s.displayCode} · ${s.goodsDescription} · '
                  '${shipmentWhen(s.createdAt)}',
              status: F1Status.of(s.status),
              onTap: () => context.push('/m/shipment/${s.id}'),
            ),
        ],
      ),
  ];
}

/// A row that ends in a large count and opens the list behind it.
class _CountRow extends StatelessWidget {
  const _CountRow({
    required this.title,
    required this.count,
    required this.onTap,
    this.color,
  });

  final String title;
  final int count;
  final Color? color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => F1Row(
    title: title,
    onTap: onTap,
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 12,
      children: [
        Flexible(
          child: Text(
            '$count',
            style: F1Text.heading.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const F1Icon(F1Icons.chevron, size: 18, color: F1Colors.ink3),
      ],
    ),
  );
}

/// Grey shapes where the sections will be.
class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Getting your shipments',
    child: const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(height: 12),
        F1Skeleton(width: 140, height: 24),
        SizedBox(height: 12),
        F1Skeleton(height: 240, radius: F1Radius.card),
        SizedBox(height: 36),
        F1Skeleton(width: 110, height: 24),
        SizedBox(height: 12),
        F1Skeleton(height: 120, radius: F1Radius.card),
        SizedBox(height: 36),
        F1Skeleton(width: 120, height: 24),
        SizedBox(height: 12),
        F1Skeleton(height: 180, radius: F1Radius.card),
      ],
    ),
  );
}
