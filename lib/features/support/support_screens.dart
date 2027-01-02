import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../design/design.dart';
import '../../shared/paging/pages.dart';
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

  /// Whose text is kept until it is sent.
  final String person;

  /// The newest bookings, for the question which one an issue is about.
  final Future<List<SupportBooking>> Function()? bookings;

  /// Name and company, so that people see whose account gets the answer.
  final String signedInAs;

  /// The one of the login, or empty. Filled in on the form.
  final String email;

  /// Before that, this is "Need help?" on the page with the terms, and
  /// nothing else of the app opens.
  final bool agreed;
  const SupportKit({
    required this.desk,
    required this.home,
    required this.newKey,
    required this.errorText,
    required this.fresh,
    this.person = '',
    this.bookings,
    this.signedInAs = '',
    this.email = '',
    this.agreed = true,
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
      shipmentStatus: s.uri.queryParameters['state'],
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

/// Opens the form for an issue of one booking. Nothing about it is asked again.
void reportShipmentIssue(
  BuildContext context,
  String home, {
  required String id,
  required String code,
  required String status,
}) => context.push(
  Uri(
    path: '$home/support/new',
    queryParameters: {'shipment': id, 'code': code, 'state': status},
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

/// All issues of this person.
class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key, required this.kit});
  final SupportKit kit;

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  static const _states = <(SupportStatus?, String)>[
    (null, 'All'),
    (SupportStatus.open, 'Waiting'),
    (SupportStatus.answered, 'Answered'),
    (SupportStatus.solved, 'Solved'),
  ];
  final _text = TextEditingController();
  Timer? _typing;
  SupportStatus? _state;
  String _search = '';

  /// Once shown, search and states stay, also when few or none match.
  bool _many = false;
  List<SupportRequest>? _rows;
  Object? _error;
  bool _more = false, _loadingMore = false, _onTop = true;

  /// "See next" was pressed and the rows are not here yet.
  bool _turning = false;
  int _run = 0, _page = 0;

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
    _typing?.cancel();
    _text.dispose();
    super.dispose();
  }

  bool get _filtered => _state != null || _search.isNotEmpty;

  void _typed(String text) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 350), () {
      if (text.trim() != _search) _filter(_state, text.trim());
    });
  }

  void _filter(SupportStatus? state, String search) {
    _typing?.cancel();
    setState(() {
      _state = state;
      _search = search;
      _rows = null;
      _error = null;
      _page = 0;
    });
    _load();
  }

  void _showAll() {
    _text.clear();
    _filter(null, '');
  }

  Future<List<SupportRequest>> _ask([SupportRequest? after]) =>
      widget.kit.desk.list(after: after, status: _state, search: _search);

  Future<void> _load() async {
    final run = ++_run;
    _loadingMore = _turning = false;
    try {
      var page = await _ask();
      var rows = page;
      // As much as is needed to stay on this page.
      while (page.length >= kSupportPage && rows.length < (_page + 1) * kRows) {
        if (!mounted || run != _run) return;
        page = await _ask(rows.last);
        rows = [...rows, ...page];
      }
      if (!mounted || run != _run) return;
      setState(() {
        _rows = rows;
        _many = _many || (!_filtered && rows.length > kRows);
        _more = page.length >= kSupportPage;
        _error = null;
        if (_page * kRows >= rows.length) {
          _page = rows.isEmpty ? 0 : (rows.length - 1) ~/ kRows;
        }
      });
      _ahead();
    } catch (e) {
      if (mounted && run == _run) setState(() => _error = e);
    }
  }

  /// The page after this one is not completely here.
  bool get _missing => _more && _rows!.length < (_page + 2) * kRows;

  /// Fetches the next rows before somebody asks for them.
  Future<void> _ahead() async {
    if (_turning && !_missing) setState(_turn);
    if (!_missing || _loadingMore) return;
    final run = _run, before = _rows!;
    _loadingMore = true;
    try {
      final page = await _ask(before.last);
      if (!mounted || run != _run) return;
      if (!identical(before, _rows)) {
        // Loaded again in the meantime: these rows no longer follow.
        _loadingMore = false;
        return _ahead();
      }
      setState(() {
        _rows = [...before, ...page];
        _more = page.length >= kSupportPage;
        _loadingMore = false;
        if (_turning) _turn();
      });
    } catch (e) {
      if (!mounted || run != _run) return;
      // Told only when the rows are really needed.
      if (_turning) showF1Toast(context, widget.kit.errorText(e));
      setState(() => _loadingMore = _turning = false);
    }
  }

  void _turn() {
    _turning = false;
    if (_rows!.length > (_page + 1) * kRows) _page++;
  }

  void _next() {
    setState(() => _missing ? _turning = true : _turn());
    _ahead();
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
          child: _rows == null && _error != null && !_many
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
      F1Button.go('Report an issue', onPressed: () => _open('new')),
      const SizedBox(height: 16),
      if (_many) ...[
        F1Search(
          placeholder: 'Number or words',
          controller: _text,
          onChanged: _typed,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (state, label) in _states)
              F1ChoicePill(
                label: label,
                selected: state == _state,
                onTap: () => _filter(state, _text.text.trim()),
              ),
          ],
        ),
        const SizedBox(height: 16),
      ],
      if (rows == null && _error != null)
        F1Empty(
          icon: F1Icons.offline,
          title: 'This did not load',
          body: widget.kit.errorText(_error!),
          action: 'Try again',
          onAction: () => _filter(_state, _search),
        )
      else if (rows == null)
        Semantics(
          label: 'Loading',
          child: const F1Panel(zones: [F1Skeleton(), F1Skeleton()]),
        )
      else if (rows.isEmpty && _filtered)
        F1Empty(
          icon: F1Icons.search,
          title: 'Nothing matches',
          body: 'Try another number, word or state.',
          action: 'Show all',
          onAction: _showAll,
        )
      else if (rows.isEmpty)
        const F1Empty(
          icon: F1Icons.bell,
          title: 'No issues yet',
          body: 'What you report to FLEET1 and the answers will show here.',
        )
      else ...[
        const F1ListHead('Your issues'),
        F1Panel(
          padding: EdgeInsets.zero,
          zones: [
            for (final r in rows.skip(_page * kRows).take(kRows)) _row(r),
          ],
        ),
        if (rows.length > kRows || _more)
          PageBar(
            text: pageText(_page, kRows, rows.length, more: _more),
            padding: const EdgeInsets.only(top: 12),
            turning: _turning,
            onBack: _page == 0
                ? null
                : () => setState(() {
                    _page--;
                    _turning = false;
                  }),
            onNext: _more || rows.length > (_page + 1) * kRows ? _next : null,
          ),
      ],
    ];
  }

  Widget _row(SupportRequest r) => _IssueRow(r, onTap: () => _open(r.id));
}

/// One issue in a list: what it is about, the last words, and its state.
class _IssueRow extends StatelessWidget {
  const _IssueRow(this.r, {required this.onTap});
  final SupportRequest r;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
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
                [r.code, supportTime(r.lastMessageAt)].join(', '),
                style: F1Text.fine.copyWith(color: F1Colors.ink3),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// What this person already reported about one booking. Nothing when there is
/// none, or when it does not load.
class ReportedIssues extends StatefulWidget {
  const ReportedIssues({
    super.key,
    required this.desk,
    required this.home,
    required this.fresh,
    required this.shipmentId,
  });
  final SupportDesk desk;
  final String home;
  final Listenable fresh;
  final String shipmentId;

  @override
  State<ReportedIssues> createState() => _ReportedIssuesState();
}

class _ReportedIssuesState extends State<ReportedIssues> {
  List<SupportRequest> _rows = const [];
  bool _onTop = true;

  @override
  void initState() {
    super.initState();
    widget.fresh.addListener(_load);
    _load();
  }

  /// Back from the form or a conversation.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final onTop = ModalRoute.isCurrentOf(context) ?? true;
    if (onTop && !_onTop) _load();
    _onTop = onTop;
  }

  @override
  void dispose() {
    widget.fresh.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rows = await widget.desk.list(shipmentId: widget.shipmentId);
      if (mounted) setState(() => _rows = rows);
    } catch (_) {
      // The rest of the page is still good without it.
    }
  }

  @override
  Widget build(BuildContext context) => _rows.isEmpty
      ? const SizedBox.shrink()
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const F1ListHead('Your issues'),
            Pages(
              items: _rows,
              of: widget.shipmentId,
              builder: (rows) => F1Panel(
                padding: EdgeInsets.zero,
                zones: [
                  for (final r in rows)
                    _IssueRow(
                      r,
                      onTap: () =>
                          context.push('${widget.home}/support/${r.id}'),
                    ),
                ],
              ),
            ),
          ],
        );
}

/// What is being written, kept on the phone until FLEET1 has it: after a failed
/// send, a look at another page, or when the phone closed the app. The key is
/// kept with what it was sent for, so that the same issue never arrives twice.
class _Draft {
  _Draft(String person, String? shipment)
    : _place = 'issue_draft:$person:${shipment ?? ''}';
  final String _place;
  String? topic, key, sent;

  /// Null until it is changed: then it is the one of the login.
  String? email;

  /// The chosen booking, with what the form shows of it.
  String? shipment, booking, status;
  String message = '';

  Future<void> load() async {
    try {
      final text = (await SharedPreferences.getInstance()).getString(_place);
      if (text == null) return;
      final j = jsonDecode(text) as Map<String, dynamic>;
      topic = j['topic'] as String?;
      shipment = j['shipment'] as String?;
      booking = j['booking'] as String?;
      status = j['status'] as String?;
      key = j['key'] as String?;
      sent = j['sent'] as String?;
      email = j['email'] as String?;
      message = j['message'] as String? ?? '';
    } catch (_) {
      // An unreadable draft is an empty form.
    }
  }

  Future<void> save() async {
    try {
      await (await SharedPreferences.getInstance()).setString(
        _place,
        jsonEncode({
          'topic': topic,
          'shipment': shipment,
          'booking': booking,
          'status': status,
          'key': key,
          'sent': sent,
          'email': email,
          'message': message,
        }),
      );
    } catch (_) {
      // A full phone must not stop someone from reporting.
    }
  }

  Future<void> forget() async {
    try {
      await (await SharedPreferences.getInstance()).remove(_place);
    } catch (_) {}
  }
}

/// "Report an issue".
class NewSupportScreen extends StatefulWidget {
  const NewSupportScreen({
    super.key,
    required this.kit,
    this.shipmentId,
    this.shipmentCode,
    this.shipmentStatus,
  });
  final SupportKit kit;

  /// Set when it was opened from a booking.
  final String? shipmentId, shipmentCode, shipmentStatus;

  @override
  State<NewSupportScreen> createState() => _NewSupportScreenState();
}

final _looksLikeEmail = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

class _NewSupportScreenState extends State<NewSupportScreen> {
  late final _draft = _Draft(widget.kit.person, widget.shipmentId);
  final _message = TextEditingController();
  late final _email = TextEditingController(text: widget.kit.email);
  List<SupportBooking> _bookings = const [];
  String? _error, _emailError;
  bool _sending = false, _sent = false;

  @override
  void initState() {
    super.initState();
    _message.addListener(_typed);
    _email.addListener(_typed);
    _start();
  }

  Future<void> _start() async {
    await _draft.load();
    if (!mounted) return;
    setState(() {
      final email = _draft.email;
      if (_message.text.isEmpty) _message.text = _draft.message;
      if (email != null) _email.text = email;
    });
    if (widget.shipmentId != null || !widget.kit.agreed) return;
    try {
      final rows = await widget.kit.bookings?.call();
      if (!mounted || rows == null) return;
      setState(() {
        _bookings = rows;
        for (final b in rows) {
          if (b.id == _draft.shipment) _draft.status = b.status;
        }
      });
    } catch (_) {
      // Then the issue is simply not about one booking.
    }
  }

  @override
  void dispose() {
    _message.dispose();
    _email.dispose();
    super.dispose();
  }

  void _typed() {
    final email = _email.text, was = _draft.email ?? widget.kit.email;
    if (_sent || (_draft.message == _message.text && email == was)) return;
    _draft.message = _message.text;
    if (email != was) _draft.email = email;
    _draft.save();
  }

  void _choose(VoidCallback change) {
    setState(change);
    _draft.save();
  }

  List<SupportTopic> get _topics => widget.kit.agreed
      ? SupportTopic.fitting(
          widget.shipmentId == null
              ? _draft.status
              : widget.shipmentStatus ?? 'unknown',
        )
      : SupportTopic.beforeTerms;

  /// Null when the booking has moved on and the choice no longer fits.
  SupportTopic? get _topic =>
      _topics.where((t) => t.code == _draft.topic).firstOrNull ??
      (widget.kit.agreed ? null : SupportTopic.terms);

  Future<void> _send() async {
    if (_sending || _sent) return;
    final topic = _topic, text = _message.text.trim();
    final email = _email.text.trim();
    if (topic == null) {
      return setState(() => _error = 'Choose what it is about.');
    }
    if (text.isEmpty) return setState(() => _error = 'Write what is wrong.');
    if (email.isNotEmpty && !_looksLikeEmail.hasMatch(email)) {
      return setState(() {
        _error = null;
        _emailError = 'Enter a valid email address, or leave it empty.';
      });
    }
    setState(() {
      _error = _emailError = null;
      _sending = true;
    });
    final shipment = widget.shipmentId ?? _draft.shipment;
    final what = '${topic.code}|$shipment|$email|$text';
    if (_draft.sent != what || _draft.key == null) {
      _draft
        ..sent = what
        ..key = widget.kit.newKey();
      await _draft.save();
    }
    try {
      final r = await widget.kit.desk.open(
        topic,
        text,
        shipmentId: shipment,
        email: email,
        key: _draft.key!,
      );
      _sent = true;
      await _draft.forget();
      if (mounted) {
        context.pushReplacement('${widget.kit.home}/support/${r.id}');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error =
              'Not sent yet. ${widget.kit.errorText(e)} Your text is kept.';
          _sending = false;
        });
      }
    }
  }

  Future<void> _pickBooking() async {
    final picked = await showF1Sheet<(SupportBooking?,)>(
      context,
      title: 'Which booking?',
      builder: (context) => F1Panel(
        padding: EdgeInsets.zero,
        zones: [
          F1Row(
            title: 'Not about one booking',
            onTap: () => Navigator.pop(context, (null,)),
          ),
          for (final b in _bookings)
            F1Row(
              title: b.code,
              sub: b.route,
              onTap: () => Navigator.pop(context, (b,)),
            ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    final b = picked.$1;
    _choose(
      () => _draft
        ..shipment = b?.id
        ..booking = b == null ? null : '${b.code}, ${b.route}'
        ..status = b?.status,
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: F1Colors.background,
    body: Column(
      children: [
        F1Header.bar(
          title: widget.kit.agreed ? 'Report an issue' : 'Need help?',
          onBack: () => _back(context, widget.kit),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(F1Space.gutter),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.shipmentId case final id?) ...[
                  F1Panel(
                    zones: [
                      Text(
                        'About ${widget.shipmentCode ?? 'your booking'}',
                        style: F1Text.rowName,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  ReportedIssues(
                    desk: widget.kit.desk,
                    home: widget.kit.home,
                    fresh: widget.kit.fresh,
                    shipmentId: id,
                  ),
                  const SizedBox(height: 16),
                ] else if (_bookings.isNotEmpty || _draft.shipment != null) ...[
                  F1Panel(
                    padding: EdgeInsets.zero,
                    zones: [
                      F1Row(
                        title: 'Which booking?',
                        sub: _draft.booking ?? 'Not about one booking',
                        onTap: _pickBooking,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],
                if (widget.kit.signedInAs case final who when who.isNotEmpty)
                  Text('Signed in as $who', style: F1Text.label),
                Text(
                  'FLEET1 answers in this app, under Help and support.',
                  style: F1Text.body.copyWith(color: F1Colors.ink2),
                ),
                if (widget.kit.agreed)
                  const SizedBox(height: 16)
                else ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: F1Link(
                      'See your requests and answers',
                      onTap: () => context.push('${widget.kit.home}/support'),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                Text('What is it about?', style: F1Text.label),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final t in _topics)
                      F1ChoicePill(
                        label: t.label,
                        selected: t == _topic,
                        onTap: () => _choose(() => _draft.topic = t.code),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                F1Field(
                  label: widget.kit.agreed
                      ? 'What is wrong?'
                      : 'How can we help?',
                  controller: _message,
                  minLines: 4,
                  maxLines: 8,
                  error: _error,
                  hint: 'Do not write passwords, codes or bank details here.',
                  textCapitalization: TextCapitalization.sentences,
                  inputFormatters: [LengthLimitingTextInputFormatter(2000)],
                ),
                const SizedBox(height: 16),
                ListenableBuilder(
                  listenable: _email,
                  builder: (_, _) => F1Field(
                    label: 'Your email (optional)',
                    controller: _email,
                    placeholder: 'name@company.com',
                    error: _emailError,
                    hint: _email.text.trim().isEmpty
                        ? 'Without an email, the answer comes only in this app.'
                        : 'The answer also comes to this email.',
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    autocorrect: false,
                    inputFormatters: [LengthLimitingTextInputFormatter(254)],
                  ),
                ),
                const SizedBox(height: 16),
                F1Button('Send to FLEET1', loading: _sending, onPressed: _send),
              ],
            ),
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
      if (r.status == SupportStatus.open &&
          !r.messages.any((m) => m.fromFleet1))
        F1Notice(
          kind: F1NoticeKind.news,
          icon: F1Icons.check,
          title: 'FLEET1 has your issue',
          body:
              'The number is ${r.code}. ${r.email == null ? 'The answer comes here.' : 'The answer comes here and to ${r.email}.'} ${widget.kit.agreed ? 'You also get a notification.' : 'You find it again under Need help?'}',
        ),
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
