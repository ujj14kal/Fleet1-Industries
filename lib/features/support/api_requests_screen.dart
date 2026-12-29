import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../design/design.dart';
import 'api_requests.dart';
import 'support.dart';
import 'support_screens.dart';

/// `/m/api-requests`: what the company's own system sent to the order API.
class ApiRequestsScreen extends StatefulWidget {
  const ApiRequestsScreen({super.key, required this.desk, required this.kit});
  final ApiDesk desk;
  final SupportKit kit;

  @override
  State<ApiRequestsScreen> createState() => _ApiRequestsScreenState();
}

class _ApiRequestsScreenState extends State<ApiRequestsScreen> {
  List<ApiRequest>? _rows;
  Object? _error;
  bool _live = true, _problems = false;
  bool _more = false, _loadingMore = false, _onTop = true;
  int _run = 0;

  @override
  void initState() {
    super.initState();
    widget.kit.fresh.addListener(_load);
    _load();
  }

  /// Back from a report: show what changed there.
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

  Future<List<ApiRequest>> _page([ApiRequest? after]) =>
      widget.desk.list(live: _live, problems: _problems, after: after);

  Future<void> _load() async {
    final run = ++_run;
    try {
      final rows = await _page();
      if (!mounted || run != _run) return;
      setState(() {
        _rows = rows;
        _more = rows.length >= kApiPage;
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
      final page = await _page(_rows!.last);
      if (!mounted || run != _run) return;
      setState(() {
        _rows = [..._rows!, ...page];
        _more = page.length >= kApiPage;
      });
    } catch (e) {
      if (mounted && run == _run) {
        showF1Toast(context, widget.kit.errorText(e));
      }
    }
    if (mounted && run == _run) setState(() => _loadingMore = false);
  }

  /// Another choice: the old rows do not belong under it.
  void _choose({bool? live, bool? problems}) {
    setState(() {
      _live = live ?? _live;
      _problems = problems ?? _problems;
      _rows = null;
      _error = null;
      _more = _loadingMore = false;
    });
    _load();
  }

  Future<void> _report(ApiRequest r) async {
    final help = await showF1Sheet<SupportRequest>(
      context,
      title: 'Report a problem',
      builder: (_) =>
          _ReportForm(request: r, desk: widget.desk, kit: widget.kit),
    );
    if (help != null && mounted) _open(help.id);
  }

  void _open(String id) => context.push('${widget.kit.home}/support/$id');

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: F1Colors.background,
    body: Column(
      children: [
        F1Header.bar(
          title: 'API requests',
          onBack: () => context.canPop()
              ? context.pop()
              : context.go('${widget.kit.home}/profile'),
        ),
        Expanded(
          child: RefreshIndicator(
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
        'What your own system sent to FLEET1 in the last 30 days, and what '
        'went wrong.',
        style: F1Text.body.copyWith(color: F1Colors.ink2),
      ),
      const SizedBox(height: 16),
      F1Segments(
        labels: const ['All', 'Problems'],
        index: _problems ? 1 : 0,
        onChanged: (i) => _choose(problems: i == 1),
      ),
      const SizedBox(height: 8),
      F1Segments(
        labels: const ['Live', 'Test'],
        index: _live ? 0 : 1,
        onChanged: (i) => _choose(live: i == 0),
      ),
      const SizedBox(height: 16),
      if (rows == null && _error != null) ...[
        F1Notice(
          kind: F1NoticeKind.error,
          icon: F1Icons.alert,
          title: 'This did not load',
          body: widget.kit.errorText(_error!),
        ),
        const SizedBox(height: 12),
        F1Button('Try again', onPressed: _choose),
      ] else if (rows == null)
        Semantics(
          label: 'Loading',
          child: const F1Panel(zones: [F1Skeleton(), F1Skeleton()]),
        )
      else if (rows.isEmpty)
        F1Empty(
          icon: F1Icons.check,
          title: _problems ? 'No problems' : 'No requests yet',
          body: _problems
              ? 'Nothing went wrong in the last 30 days.'
              : 'They show here as soon as your system sends one.',
        )
      else ...[
        F1Panel(zones: [for (final r in rows) _row(r)]),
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

  Widget _row(ApiRequest r) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 6,
    children: [
      Wrap(
        spacing: 10,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(r.what, style: F1Text.rowName),
          _ResultText(r.result),
        ],
      ),
      Text(
        [
          if (r.orderNumber case final n?) 'Order $n',
          supportTime(r.at),
          if (r.times > 1) '${r.times} times at once',
        ].join(' · '),
        style: F1Text.fine.copyWith(color: F1Colors.ink3),
      ),
      if (r.reason case final why?) ...[
        Text(why, style: F1Text.label),
        if (r.message case final text?) Text(text, style: F1Text.sub),
        Text('What to do: ${r.todo}', style: F1Text.sub),
      ],
      Transform.translate(
        // The words of the link stand on the left edge of the row.
        offset: const Offset(-4, 0),
        child: switch (r.reportStatus) {
          null => F1Link('Report a problem', onTap: () => _report(r)),
          final status => F1Link(switch (status) {
            SupportStatus.open => 'Reported to FLEET1',
            SupportStatus.answered => 'FLEET1 answered',
            SupportStatus.solved => 'Report solved',
          }, onTap: () => _open(r.reportId!)),
        },
      ),
    ],
  );
}

class _ResultText extends StatelessWidget {
  const _ResultText(this.result);
  final ApiResult result;

  @override
  Widget build(BuildContext context) {
    final (fill, ink) = switch (result) {
      ApiResult.ok => (F1Colors.greenTint, F1Colors.greenInk),
      ApiResult.incomplete => (F1Colors.amberTint, F1Colors.amberInk),
      ApiResult.failed => (F1Colors.redTint, F1Colors.red),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: fill, borderRadius: F1Radius.sm),
      child: Text(result.label, style: F1Text.badge.copyWith(color: ink)),
    );
  }
}

class _ReportForm extends StatefulWidget {
  const _ReportForm({
    required this.request,
    required this.desk,
    required this.kit,
  });
  final ApiRequest request;
  final ApiDesk desk;
  final SupportKit kit;

  @override
  State<_ReportForm> createState() => _ReportFormState();
}

class _ReportFormState extends State<_ReportForm> {
  final _message = TextEditingController();
  late String _key = widget.kit.newKey();
  String? _sent, _error;
  bool _sending = false;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _message.text.trim();
    // The same words after a lost answer keep their key, so that they are not
    // sent twice.
    if (_sent != null && _sent != text) _key = widget.kit.newKey();
    _sent = text;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final help = await widget.desk.report(widget.request.id, text, key: _key);
      if (mounted) Navigator.pop(context, help);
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
  Widget build(BuildContext context) {
    final r = widget.request;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Text(
          '${[r.what, if (r.orderNumber case final n?) 'order $n', supportTime(r.at)].join(', ')}. '
          'FLEET1 gets these details and the reason by itself.',
          style: F1Text.body.copyWith(color: F1Colors.ink2),
        ),
        F1Field(
          label: 'Anything to add? (optional)',
          controller: _message,
          minLines: 3,
          maxLines: 6,
          error: _error,
          hint: 'Do not write keys, passwords or bank details here.',
          textCapitalization: TextCapitalization.sentences,
          inputFormatters: [LengthLimitingTextInputFormatter(2000)],
        ),
        F1Button('Send to FLEET1', loading: _sending, onPressed: _send),
      ],
    );
  }
}
