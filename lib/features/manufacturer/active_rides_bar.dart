import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/shipment_model.dart';
import '../../core/repositories/industry_repository.dart';
import '../../core/services/slide_hint.dart';
import '../../design/design.dart';
import '../../shared/widgets/fresh_when_seen.dart';
import '../../core/errors/error_report.dart';

/// The shipments on their way, just above the tabs. One at a time; a slide
/// to the side shows the next one and a tap opens it.
class ActiveRidesBar extends StatefulWidget {
  const ActiveRidesBar({super.key});

  @override
  State<ActiveRidesBar> createState() => _ActiveRidesBarState();
}

class _ActiveRidesBarState extends State<ActiveRidesBar>
    with FreshWhenSeen<ActiveRidesBar>, SingleTickerProviderStateMixin {
  /// More than anyone slides through. The rest is behind the last card.
  static const _most = 20;

  final _pages = PageController();
  List<ShipmentModel> _rides = const [];
  bool _more = false;
  int _at = 0, _run = 0;
  bool _large = false;

  /// How long the hint that the bar slides stays, and when it moves. Not a
  /// timer, so that it waits while nobody looks.
  late final AnimationController _hint;

  /// The next booking looks round the corner and settles back: where to, and
  /// how long that takes.
  static const _peek = [(52.0, 340), (0.0, 380), (14.0, 180), (0.0, 240)];
  static const _peekAt = [.14, .52];
  bool _asked = false, _hinting = false;
  int _peeks = 0;

  @override
  void initState() {
    super.initState();
    _hint =
        AnimationController(
            vsync: this,
            duration: const Duration(milliseconds: 5200),
            animationBehavior: AnimationBehavior.preserve,
          )
          ..addListener(_peekInTime)
          ..addStatusListener((status) {
            if (status.isCompleted) setState(() => _hinting = false);
          });
    refresh();
  }

  @override
  void dispose() {
    _hint.dispose();
    _pages.dispose();
    super.dispose();
  }

  @override
  Future<void> refresh() async {
    final run = ++_run;
    final List<ShipmentModel> rides;
    final bool more;
    try {
      final page = await industryRepository.listShipments(
        group: ShipmentGroup.active,
        limit: _most,
      );
      // Trucks on the road first, each part newest first as it came.
      rides = [
        ...page.items.where((s) => s.isTrackable),
        ...page.items.where((s) => !s.isTrackable),
      ];
      more = page.next != null;
    } catch (e, s) {
      noteError(e, stack: s, what: 'active_shipments');
      return; // What is shown stays. The page above says what went wrong.
    }
    if (!mounted || run != _run) return;
    // Stay on the ride that is being looked at, also when the list moved.
    final seen = _at < _rides.length ? _rides[_at].id : null;
    final now = rides.indexWhere((s) => s.id == seen);
    setState(() {
      _rides = rides;
      _more = more;
      _at = now < 0 ? 0 : now;
    });
    if (_pages.hasClients && _pages.page?.round() != _at) {
      _pages.jumpToPage(_at);
    }
    _hintOnce();
  }

  // ── The hint that it slides ──────────────────────────────
  Future<void> _hintOnce() async {
    if (_asked || _rides.length < 2) return;
    _asked = true;
    if (!await SlideHint.wanted() || !mounted || _rides.length < 2) return;
    SlideHint.shown();
    setState(() => _hinting = true);
    // Whoever switched animations off only reads it.
    if (MediaQuery.disableAnimationsOf(context)) _peeks = _peekAt.length;
    _hint.forward(from: 0);
  }

  Future<void> _peekInTime() async {
    if (_peeks >= _peekAt.length || _hint.value < _peekAt[_peeks]) return;
    _peeks++;
    for (final (to, ms) in _peek) {
      // Nothing to show on the right of the last one.
      if (!_hinting || !_pages.hasClients || _at >= _rides.length - 1) return;
      await _pages.animateTo(
        _at * _pages.position.viewportDimension + to,
        duration: Duration(milliseconds: ms),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  /// A finger on the bar: the person decides now.
  void _stopHint() {
    if (!_hinting) return;
    setState(() => _hinting = false);
    _hint.stop();
  }

  void _turned(int n) {
    // The list moved, not the person.
    if (n == _at) return;
    _stopHint();
    SlideHint.learned();
    setState(() => _at = n);
  }

  void _turnTo(int n) {
    _stopHint();
    SlideHint.learned();
    final time = F1Motion.of(context, F1Motion.page);
    time == Duration.zero
        ? _pages.jumpToPage(n)
        : _pages.animateToPage(n, duration: time, curve: F1Motion.curve);
  }

  bool get _several => _rides.length > 1;

  void _open(ShipmentModel s) => s.isTrackable
      ? context.go('/m/tracking?id=${s.id}')
      : context.push('/m/shipment/${s.id}');

  @override
  Widget build(BuildContext context) {
    // Room for the lines of text at the size the person chose.
    final scaler = MediaQuery.textScalerOf(context);
    // A small phone with large letters has no room for it.
    final fits = MediaQuery.sizeOf(context).height > scaler.scale(16) * 20;
    final count = fits ? _rides.length + (_more ? 1 : 0) : 0;
    // With large letters one line, so that the page above keeps its room.
    _large = scaler.scale(16) > 21;
    final height = scaler.scale(_large ? 20 : 38) + (_large ? 20 : 24);
    final bar = count == 0
        ? const SizedBox(width: double.infinity)
        : ColoredBox(
            color: F1Colors.background,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
              child: Material(
                color: F1Colors.navy,
                borderRadius: F1Radius.md,
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      height: height,
                      child: Row(
                        children: [
                          if (count > 1)
                            _turn(-1, 'Previous active shipment', count),
                          Expanded(
                            child: Listener(
                              onPointerDown: (_) => _stopHint(),
                              child: PageView.builder(
                                controller: _pages,
                                itemCount: count,
                                onPageChanged: _turned,
                                itemBuilder: (_, n) => n < _rides.length
                                    ? _ride(_rides[n], n, count)
                                    : _all(),
                              ),
                            ),
                          ),
                          if (count > 1)
                            _turn(1, 'Next active shipment', count),
                        ],
                      ),
                    ),
                    if (count > 1 && !_large)
                      ExcludeSemantics(
                        child: SizedBox(
                          height: scaler.scale(16) + 8,
                          child: AnimatedSwitcher(
                            duration: F1Motion.of(context, F1Motion.quick),
                            child: _hinting
                                ? Text(
                                    'Slide to see your next booking',
                                    maxLines: 1,
                                    style: F1Text.fine.copyWith(
                                      color: F1Colors.amber,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  )
                                : Align(
                                    alignment: Alignment.topCenter,
                                    child: _dots(count),
                                  ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
    // It cannot change its size in no time.
    if (MediaQuery.disableAnimationsOf(context)) return bar;
    return AnimatedSize(
      duration: F1Motion.quick,
      curve: F1Motion.curve,
      alignment: Alignment.bottomCenter,
      child: bar,
    );
  }

  /// The arrow that stays, for the one before (-1) or after (1).
  Widget _turn(int way, String label, int count) {
    final to = _at + way;
    final there = to >= 0 && to < count;
    return Semantics(
      button: true,
      enabled: there,
      label: label,
      child: InkWell(
        onTap: there ? () => _turnTo(to) : null,
        child: SizedBox(
          width: 44,
          height: double.infinity,
          child: Center(
            child: Opacity(
              opacity: there ? 1 : .3,
              child: RotatedBox(
                quarterTurns: way < 0 ? 2 : 0,
                child: const F1Icon(
                  F1Icons.chevron,
                  size: 20,
                  color: F1Colors.onNavy,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _card({
    required F1Icons icon,
    required Widget title,
    required String sub,
    required VoidCallback onTap,
  }) => Semantics(
    button: true,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: _several ? 4 : 16),
        child: Row(
          spacing: 12,
          children: [
            F1Icon(icon, size: 22, color: F1Colors.amber),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  title,
                  if (!_large)
                    Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: F1Text.sub.copyWith(color: F1Colors.onNavy),
                    ),
                ],
              ),
            ),
            // With several, the arrows at the sides are for the next one.
            if (!_several)
              const F1Icon(F1Icons.chevron, size: 18, color: F1Colors.onNavy),
          ],
        ),
      ),
    ),
  );

  Widget _name(String text) => Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: F1Text.rowName.copyWith(color: F1Colors.onNavy),
  );

  Widget _ride(ShipmentModel s, int n, int count) => _card(
    icon: F1Icons.fullTruck,
    title: Semantics(
      label: '${s.pickupCity} to ${s.receiverCity}',
      excludeSemantics: true,
      child: _name(s.route),
    ),
    sub: [
      F1Status.of(s.status).label,
      if (s.isTrackable) 'Track live' else s.displayCode,
      if (count > 1) '${n + 1} of ${_more ? '$_most+' : count}',
    ].join(' · '),
    onTap: () => _open(s),
  );

  Widget _all() => _card(
    icon: F1Icons.shipments,
    title: _name('See all active shipments'),
    sub: 'More than $_most on their way',
    onTap: () => context.go('/m/shipments?tab=1'),
  );

  /// At most five, so that many rides do not fill the bar.
  Widget _dots(int count) {
    final shown = count > 5 ? 5 : count;
    final first = (_at - 2).clamp(0, count - shown);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: 5,
      children: [
        for (var i = first; i < first + shown; i++)
          AnimatedContainer(
            duration: F1Motion.of(context, F1Motion.quick),
            width: i == _at ? 16 : 5,
            height: 5,
            decoration: BoxDecoration(
              color: i == _at ? F1Colors.amber : F1Colors.navyMid,
              borderRadius: F1Radius.pill,
            ),
          ),
      ],
    );
  }
}
