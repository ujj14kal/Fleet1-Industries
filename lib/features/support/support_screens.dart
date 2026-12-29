import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../design/design.dart';
import 'support.dart';

/// What the screens need from the app they are in.
class SupportKit {
  final SupportDesk desk;

  /// Where this person's pages start: `/m`, `/t` or `/d`.
  final String home;
  final String Function() newKey;
  final String Function(Object error) errorText;

  /// Fires when the app was opened again or a notification came.
  final Listenable fresh;
  const SupportKit({
    required this.desk,
    required this.home,
    required this.newKey,
    required this.errorText,
    required this.fresh,
  });
}

/// `/m/support`, `/m/support/new` and `/m/support/<id>`. The server puts the
/// last one in its notification.
List<GoRoute> supportRoutes(
  String home,
  SupportKit Function(BuildContext) kit,
) => [
  GoRoute(
    path: '$home/support',
    builder: (context, _) => SupportScreen(kit: kit(context)),
  ),
  GoRoute(
    path: '$home/support/new',
    builder: (context, s) => NewSupportScreen(
      kit: kit(context),
      shipmentId: s.uri.queryParameters['shipment'],
      shipmentCode: s.uri.queryParameters['code'],
    ),
  ),
  GoRoute(
    path: '$home/support/:id',
    builder: (context, s) {
      final id = s.pathParameters['id']!;
      return SupportTalkScreen(key: ValueKey(id), kit: kit(context), id: id);
    },
  ),
];

/// Opens the form for a question about one shipment.
void askAboutShipment(
  BuildContext context,
  String home,
  String id,
  String code,
) => context.push(
  Uri(
    path: '$home/support/new',
    queryParameters: {'shipment': id, 'code': code},
  ).toString(),
);

void _back(BuildContext context, SupportKit kit) =>
    context.canPop() ? context.pop() : context.go('${kit.home}/support');

/// One key for one message. It is kept until the message has arrived, so that
/// pressing Send again after a lost answer does not send it twice.
class _Keys {
  _Keys(this._make);
  final String Function() _make;
  String? _key, _for;
  String of(String request) {
    if (_for != request) {
      _for = request;
      _key = _make();
    }
    return _key!;
  }

  void done() => _for = null;
}

/// `22 Dec, 9:05 am`
String supportTime(DateTime time) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final t = time.toLocal();
  final minutes = t.minute.toString().padLeft(2, '0');
  return '${t.day} ${months[t.month - 1]}, ${(t.hour + 11) % 12 + 1}:$minutes '
      '${t.hour < 12 ? 'am' : 'pm'}';
}

class _StatusText extends StatelessWidget {
  const _StatusText(this.status);
  final SupportStatus status;

  @override
  Widget build(BuildContext context) {
    final (fill, ink) = switch (status) {
      SupportStatus.open => (F1Colors.amberTint, F1Colors.amberInk),
      SupportStatus.answered => (F1Colors.navyTint, F1Colors.navy),
      SupportStatus.solved => (F1Colors.greenTint, F1Colors.greenInk),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: fill, borderRadius: F1Radius.sm),
      child: Text(status.label, style: F1Text.badge.copyWith(color: ink)),
    );
  }
}

/// All requests of this person.
class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key, required this.kit});
  final SupportKit kit;

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  List<SupportRequest>? _rows;
  Object? _error;
  bool _more = false, _loadingMore = false, _onTop = true;
  int _run = 0;

  @override
  void initState() {
    super.initState();
    widget.kit.fresh.addListener(_load);
    _load();
  }

  /// Back from a request or the form: show what changed there.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final onTop = ModalRoute.isCurrentOf(context) ?? true;
    if (onTop && !_onTop) _load();
    _onTop = onTop;
  }

  @override
  void dispose() {
    widget.kit.fresh.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final run = ++_run;
    try {
      final rows = await widget.kit.desk.list();
      if (!mounted || run != _run) return;
      setState(() {
        _rows = rows;
        _more = rows.length >= kSupportPage;
        _loadingMore = false;
        _error = null;
      });
    } catch (e) {
      if (mounted && run == _run) setState(() => _error = e);
    }
  }

  Future<void> _loadMore() async {
    final run = _run;
    setState(() => _loadingMore = true);
    try {
      final page = await widget.kit.desk.list(after: _rows!.last);
      if (!mounted || run != _run) return;
      setState(() {
        _rows = [..._rows!, ...page];
        _more = page.length >= kSupportPage;
      });
    } catch (e) {
      if (mounted) showF1Toast(context, widget.kit.errorText(e));
    }
    if (mounted) setState(() => _loadingMore = false);
  }

  void _open(String page) => context.push('${widget.kit.home}/support/$page');

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: F1Colors.background,
    body: Column(
      children: [
        F1Header.bar(
          title: 'Help and support',
          onBack: () => context.canPop()
              ? context.pop()
              : context.go('${widget.kit.home}/profile'),
        ),
        Expanded(
          child: _rows == null && _error != null
              ? F1LoadFailed(
                  title: 'This did not load',
                  body: widget.kit.errorText(_error!),
                  onRetry: () {
                    setState(() => _error = null);
                    _load();
                  },
                )
              : RefreshIndicator(
                  color: F1Colors.navy,
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(F1Space.gutter),
                    children: _content(),
                  ),
                ),
        ),
      ],
    ),
  );

  List<Widget> _content() {
    final rows = _rows;
    return [
      Text(
        'Tell us what is wrong. FLEET1 answers here, and you get a '
        'notification.',
        style: F1Text.body.copyWith(color: F1Colors.ink2),
      ),
      const SizedBox(height: 16),
      F1Button.go('Ask for help', onPressed: () => _open('new')),
      const SizedBox(height: 16),
      if (rows == null)
        Semantics(
          label: 'Loading',
          child: const F1Panel(zones: [F1Skeleton(), F1Skeleton()]),
        )
      else if (rows.isEmpty)
        const F1Empty(
          icon: F1Icons.bell,
          title: 'No requests yet',
          body: 'What you ask FLEET1 and the answers will show here.',
        )
      else ...[
        const F1ListHead('Your requests'),
        F1Panel(
          padding: EdgeInsets.zero,
          zones: [for (final r in rows) _row(r)],
        ),
        if (_more)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: F1Button(
              'Show more',
              kind: F1ButtonKind.soft,
              loading: _loadingMore,
              onPressed: _loadMore,
            ),
          ),
      ],
    ];
  }

  Widget _row(SupportRequest r) => InkWell(
    onTap: () => _open(r.id),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Text(r.topic.label, style: F1Text.rowName),
          Text(
            r.lastMessage,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: F1Text.sub,
          ),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _StatusText(r.status),
              Text(
                supportTime(r.lastMessageAt),
                style: F1Text.fine.copyWith(color: F1Colors.ink3),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// A new question to FLEET1.
class NewSupportScreen extends StatefulWidget {
  const NewSupportScreen({
    super.key,
    required this.kit,
    this.shipmentId,
    this.shipmentCode,
  });
  final SupportKit kit;
  final String? shipmentId, shipmentCode;

  @override
  State<NewSupportScreen> createState() => _NewSupportScreenState();
}

class _NewSupportScreenState extends State<NewSupportScreen> {
  late SupportTopic? _topic = widget.shipmentId == null
      ? null
      : SupportTopic.booking;
  late final _keys = _Keys(widget.kit.newKey);
  final _message = TextEditingController();
  String? _error;
  bool _sending = false;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final topic = _topic, text = _message.text.trim();
    if (topic == null) {
      return setState(() => _error = 'Choose what it is about.');
    }
    if (text.isEmpty) return setState(() => _error = 'Write what is wrong.');
    setState(() {
      _error = null;
      _sending = true;
    });
    try {
      final r = await widget.kit.desk.open(
        topic,
        text,
        shipmentId: widget.shipmentId,
        key: _keys.of('${topic.name}|$text'),
      );
      _keys.done();
      if (mounted) {
        context.pushReplacement('${widget.kit.home}/support/${r.id}');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = widget.kit.errorText(e);
          _sending = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: F1Colors.background,
    body: Column(
      children: [
        F1Header.bar(
          title: 'Ask for help',
          onBack: () => _back(context, widget.kit),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(F1Space.gutter),
            children: [
              if (widget.shipmentCode case final code?)
                F1Panel(zones: [Text('About $code', style: F1Text.rowName)])
              else ...[
                Text('What is it about?', style: F1Text.label),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final t in SupportTopic.choices)
                      F1ChoicePill(
                        label: t.label,
                        selected: t == _topic,
                        onTap: () => setState(() => _topic = t),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              F1Field(
                label: 'What is wrong?',
                controller: _message,
                minLines: 4,
                maxLines: 8,
                error: _error,
                hint: 'Do not write passwords, codes or bank details here.',
                textCapitalization: TextCapitalization.sentences,
                inputFormatters: [LengthLimitingTextInputFormatter(2000)],
              ),
              const SizedBox(height: 16),
              F1Button('Send', loading: _sending, onPressed: _send),
            ],
          ),
        ),
      ],
    ),
  );
}

/// The conversation about one request.
class SupportTalkScreen extends StatefulWidget {
  const SupportTalkScreen({super.key, required this.kit, required this.id});
  final SupportKit kit;
  final String id;

  @override
  State<SupportTalkScreen> createState() => _SupportTalkScreenState();
}

class _SupportTalkScreenState extends State<SupportTalkScreen> {
  static const _every = Duration(seconds: 15);
  late final _keys = _Keys(widget.kit.newKey);
  late final _solveKey = widget.kit.newKey();
  final _message = TextEditingController();
  late final Timer _timer;
  SupportRequest? _request;
  Object? _error;

  /// Why the last message did not go. A toast would cover the Send button.
  String? _notSent;
  bool _sending = false, _onTop = true;
  int _run = 0;

  @override
  void initState() {
    super.initState();
    widget.kit.fresh.addListener(_load);
    // Only while someone looks at it.
    _timer = Timer.periodic(_every, (_) {
      final state = WidgetsBinding.instance.lifecycleState;
      final inFront = state == null || state == AppLifecycleState.resumed;
      if (_onTop && inFront && !_sending && _request != null) _load();
    });
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _onTop = TickerMode.valuesOf(context).enabled;
  }

  @override
  void dispose() {
    _timer.cancel();
    widget.kit.fresh.removeListener(_load);
    _message.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final run = ++_run;
    try {
      final r = await widget.kit.desk.get(widget.id);
      if (!mounted || run != _run) return;
      setState(() {
        _request = r;
        _error = null;
      });
    } catch (e) {
      // What is already on screen stays.
      if (mounted && run == _run) setState(() => _error = e);
    }
  }

  /// An older answer of [_load] must not replace what this brings.
  Future<bool> _change(Future<SupportRequest> Function() work) async {
    if (_sending) return false;
    _run++;
    setState(() {
      _sending = true;
      _notSent = null;
    });
    var done = false;
    try {
      final r = await work();
      _run++;
      if (mounted) setState(() => _request = r);
      done = true;
    } catch (e) {
      if (mounted) setState(() => _notSent = widget.kit.errorText(e));
    }
    if (mounted) setState(() => _sending = false);
    return done;
  }

  Future<void> _send() async {
    final text = _message.text.trim();
    if (text.isEmpty) return;
    final sent = await _change(
      () => widget.kit.desk.send(widget.id, text, key: _keys.of(text)),
    );
    if (!sent) return;
    _keys.done();
    if (mounted && _message.text.trim() == text) _message.clear();
  }

  @override
  Widget build(BuildContext context) {
    final r = _request;
    return Scaffold(
      backgroundColor: F1Colors.background,
      body: Column(
        children: [
          F1Header.bar(
            title: r?.topic.label ?? 'Help and support',
            subtitle: r?.code,
            onBack: () => _back(context, widget.kit),
          ),
          Expanded(
            child: r != null
                ? _talk(r)
                : _error != null
                ? F1LoadFailed(
                    title: 'This did not load',
                    body: widget.kit.errorText(_error!),
                    onRetry: () {
                      setState(() => _error = null);
                      _load();
                    },
                  )
                : const Center(child: CircularProgressIndicator()),
          ),
          if (r != null) _writeBar(),
        ],
      ),
    );
  }

  /// Turned upside down, so that the newest message is in view.
  Widget _talk(SupportRequest r) {
    final rows = <Widget>[
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        children: [
          _StatusText(r.status),
          if (r.shipmentId case final id?)
            F1Link(
              'Open ${r.shipmentCode ?? 'shipment'}',
              onTap: () => context.push('${widget.kit.home}/shipment/$id'),
            ),
        ],
      ),
      if (r.reported case final q?) _reported(q),
      for (final m in r.messages)
        _bubble(m, r.topic == SupportTopic.api ? 'Your company' : 'You'),
      if (r.status == SupportStatus.solved)
        const F1Notice(
          kind: F1NoticeKind.news,
          icon: F1Icons.check,
          title: 'Solved',
          body: 'Still need help? Write again below.',
        )
      else if (r.status == SupportStatus.answered)
        Align(
          alignment: Alignment.center,
          child: F1Link(
            'My problem is solved',
            onTap: () =>
                _change(() => widget.kit.desk.solve(r.id, key: _solveKey)),
          ),
        ),
    ];
    return Align(
      alignment: Alignment.topCenter,
      child: ListView.separated(
        reverse: true,
        shrinkWrap: true,
        padding: const EdgeInsets.all(F1Space.gutter),
        itemCount: rows.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, i) => rows[rows.length - 1 - i],
      ),
    );
  }

  Widget _reported(ReportedRequest q) => F1Panel(
    padding: EdgeInsets.zero,
    zones: [
      F1Fact('Request', q.live ? q.what : '${q.what} (test)'),
      if (q.orderNumber case final n?) F1Fact('Order', n),
      F1Fact('Time', supportTime(q.at)),
      if (q.reason case final why?) F1Fact('Reason', why),
      if (q.message case final text?) F1Fact('Message', text),
      if (q.requestId case final id?) F1Fact('Request id', id),
    ],
  );

  Widget _bubble(SupportMessage m, String you) => Align(
    alignment: m.fromFleet1 ? Alignment.centerLeft : Alignment.centerRight,
    child: FractionallySizedBox(
      widthFactor: .85,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: m.fromFleet1 ? F1Colors.surface : F1Colors.navyTint,
          borderRadius: F1Radius.md,
          border: Border.all(color: F1Colors.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Text(m.fromFleet1 ? 'FLEET1' : you, style: F1Text.label),
            Text(m.body, style: F1Text.body),
            Text(
              supportTime(m.at),
              style: F1Text.fine.copyWith(color: F1Colors.ink3),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _writeBar() => DecoratedBox(
    decoration: const BoxDecoration(
      color: F1Colors.surface,
      border: Border(top: BorderSide(color: F1Colors.line)),
      boxShadow: F1Shadow.docked,
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: F1Space.gutter,
          vertical: 12,
        ),
        child: Column(
          spacing: 10,
          children: [
            F1Field(
              label: 'Your message',
              controller: _message,
              minLines: 1,
              maxLines: 4,
              error: _notSent,
              textCapitalization: TextCapitalization.sentences,
              inputFormatters: [LengthLimitingTextInputFormatter(2000)],
            ),
            F1Button('Send', loading: _sending, onPressed: _send),
          ],
        ),
      ),
    ),
  );
}
