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
import '../../../shared/widgets/fresh_when_seen.dart';
import '../../../shared/widgets/industry_widgets.dart'
    show formatKg, formatRupees;
import 'home/city_picker.dart';
import 'home/home_data.dart';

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
  HomeData? _data;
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
      if (mounted) setState(() => _now = DateTime.now());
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
        if (_data == null &&
            _from.text.isEmpty &&
            kCities.containsKey(profile.city)) {
          _from.text = profile.city!;
        }
        _profile = profile;
      });
      final data = await HomeData.load(
        industryRepository,
        canBook: profile.canBook,
      );
      if (!mounted || run != _run) return;
      setState(() {
        _data = data;
        _error = null;
      });
    } catch (e) {
      if (!mounted || run != _run) return;
      // Keep the last figures on screen if only a refresh failed.
      if (_data == null) setState(() => _error = e);
    }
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
    _book(_from.text, _to.text);
  }

  void _book(String from, String to) => context.go(
    Uri(
      path: '/m/create',
      queryParameters: {'from': from, 'to': to},
    ).toString(),
  );

  void _openShipments(int tab) => context.go('/m/shipments?tab=$tab');

  /// The list has one tab for all moving shipments and one for delivered.
  void _openStage(int stage) =>
      _openShipments(stage == F1Status.delivered.stage ? 2 : 1);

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
    final unread = _data?.summary.unread ?? 0;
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
    final data = _data;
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
          if (data == null) const _Loading() else ..._sections(data),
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

  /// The kit's field only hears taps on the city's name. Here each half does.
  Widget _route() {
    void from() => _pick(_from, 'Pickup city');
    void to() => _pick(_to, 'Drop city');
    return Stack(
      children: [
        F1RouteField(
          from: _from,
          to: _to,
          error: _cityMissing,
          onTapFrom: from,
          onTapTo: to,
        ),
        Positioned.fill(
          child: ExcludeSemantics(
            child: Column(
              children: [
                for (final open in [from, to])
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: open,
                      child: const SizedBox.expand(),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _sections(HomeData data) => [
    F1ListHead(
      'On the road',
      count: data.summary.active,
      link: 'All shipments',
      onLink: () => _openShipments(0),
    ),
    if (data.summary.total == 0)
      F1Empty(
        icon: F1Icons.shipments,
        title: 'No shipments yet',
        body: _canBook
            ? 'Choose two cities above to book your first truck.'
            : 'Bookings made by your company will show here.',
      )
    else
      _road(data),
    if (data.waiting > 0) ...[
      const SizedBox(height: 24),
      const F1ListHead('Needs you'),
      F1Panel(
        padding: EdgeInsets.zero,
        zones: [
          _CountRow(
            title: 'Waiting for pickup',
            sub: 'Booked, not collected yet',
            count: data.waiting,
            color: F1Colors.amberInk,
            onTap: () => _openShipments(1),
          ),
        ],
      ),
    ],
    if (_canBook && data.sendAgain.isNotEmpty) ...[
      const SizedBox(height: 24),
      const F1ListHead('Send again'),
      F1Panel(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        zones: [for (final s in data.sendAgain) _again(s)],
      ),
    ],
    const SizedBox(height: 24),
    const F1ListHead('Money'),
    F1Panel(
      padding: EdgeInsets.zero,
      zones: [
        for (final (title, amount) in [
          ('Booked this month', data.summary.monthSpend),
          ('Invoices to pay', data.summary.toPay),
        ])
          F1Row(
            title: title,
            value: formatRupees(amount),
            onTap: () => context.push('/m/billing'),
          ),
      ],
    ),
  ];

  Widget _road(HomeData data) {
    final stages = data.stages;
    return F1Panel(
      padding: EdgeInsets.zero,
      zones: stages != null
          ? [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: F1Stages(counts: stages, onTap: _openStage),
              ),
            ]
          : [
              // STATIC: five steps for a very busy company need a count per step
              // in the server's dashboard summary. Until then, its three totals.
              for (final (title, count, stage) in [
                ('Booked', data.waiting, F1Status.booked),
                ('On the way', data.summary.inTransit, F1Status.moving),
                ('Delivered', data.summary.delivered, F1Status.delivered),
              ])
                _CountRow(
                  title: title,
                  count: count,
                  onTap: () => _openStage(stage.stage),
                ),
            ],
    );
  }

  Widget _again(ShipmentModel s) => Row(
    spacing: 12,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            F1Route(s.pickupCity, s.receiverCity),
            Text(
              [
                s.goodsDescription,
                if (s.weight != null) formatKg(s.weight),
              ].join(' · '),
              style: F1Text.sub,
            ),
          ],
        ),
      ),
      Semantics(
        label: '${s.pickupCity} to ${s.receiverCity}',
        child: F1Button(
          'Book',
          kind: F1ButtonKind.ghost,
          small: true,
          expand: false,
          onPressed: () => _book(s.pickupCity, s.receiverCity),
        ),
      ),
    ],
  );
}

/// A row that ends in a large count and opens the list behind it.
class _CountRow extends StatelessWidget {
  const _CountRow({
    required this.title,
    required this.count,
    required this.onTap,
    this.sub,
    this.color,
  });

  final String title;
  final String? sub;
  final int count;
  final Color? color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => F1Row(
    title: title,
    sub: sub,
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
        F1Skeleton(height: 92, radius: F1Radius.card),
        SizedBox(height: 36),
        F1Skeleton(width: 110, height: 24),
        SizedBox(height: 12),
        F1Skeleton(height: 66, radius: F1Radius.card),
        SizedBox(height: 36),
        F1Skeleton(width: 120, height: 24),
        SizedBox(height: 12),
        F1Skeleton(height: 144, radius: F1Radius.card),
      ],
    ),
  );
}
