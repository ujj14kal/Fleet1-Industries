import 'package:flutter/material.dart';

import '../../core/repositories/industry_repository.dart';
import '../../design/design.dart';
import '../widgets/async_load.dart';
import 'pages.dart';
import '../../core/errors/error_report.dart';

export 'pages.dart';

/// Loads a list one page at a time, and shows a few [rows] of it at once. Rows
/// already shown stay on screen when a refresh fails, and a slow old reply
/// never replaces a newer one.
class PagedController<T> extends ChangeNotifier {
  PagedController(this._fetch, {this.size = kRows});
  final Future<PageOf<T>> Function(PageCursor? after) _fetch;

  /// Rows on screen at once.
  final int size;

  /// Everything loaded so far.
  List<T> items = [];
  Object? error;
  bool loading = false, loaded = false;

  /// Somebody pressed "See next" and the rows are not here yet.
  bool turning = false;
  PageCursor? _next;
  int _run = 0, _list = 0, _page = 0;
  bool _disposed = false, _refreshFailed = false;
  Future<void>? _current;

  bool get hasMore => _next != null;

  /// The rows on screen.
  List<T> get rows => items.skip(_page * size).take(size).toList();
  bool get canGoBack => _page > 0;
  bool get canGoOn => items.length > (_page + 1) * size || hasMore;
  bool get needsPages => canGoBack || canGoOn;
  String text([int? total]) =>
      pageText(_page, size, items.length, total: total, more: hasMore);

  /// [clear] empties the list first, for a new filter or search.
  Future<void> refresh({bool clear = false}) {
    if (clear) {
      items = [];
      loaded = turning = false;
      _next = null;
      _page = 0;
      _list++;
    }
    return _load(null);
  }

  Future<void> loadMore() async {
    if (_disposed || _next == null) return;
    await (loading ? _current : _load(_next));
  }

  void back() {
    if (!canGoBack) return;
    _page--;
    notifyListeners();
  }

  Future<void> next() async {
    if (turning || !canGoOn) return;
    final list = _list;
    bool gone() => _disposed || list != _list;
    if (_missing(1)) {
      turning = true;
      error = null;
      notifyListeners();
      while (_missing(1) && error == null) {
        await loadMore();
        if (gone()) return;
      }
      turning = false;
    }
    // Never half a page that fills up later.
    if (!_missing(1) && items.length > (_page + 1) * size) _page++;
    notifyListeners();
    // The rows after these are fetched before somebody asks for them.
    if (!_missing(1) || error != null) return;
    await loadMore();
    if (gone() || turning || error == null || _refreshFailed) return;
    error = null; // Asked again, and told, when they are really needed.
    notifyListeners();
  }

  /// After an error: whatever failed, once more.
  Future<void> retry() => _refreshFailed || items.isEmpty ? refresh() : next();

  /// The page [ahead] of this one is not completely here.
  bool _missing(int ahead) =>
      hasMore && items.length < (_page + ahead + 1) * size;

  Future<void> _load(PageCursor? after) => _current = _fetchPage(after);

  Future<void> _fetchPage(PageCursor? after) async {
    final run = ++_run;
    loading = true;
    error = null;
    _refreshFailed = false;
    notifyListeners();
    try {
      var page = await _fetch(after);
      if (run != _run || _disposed) return;
      var all = after == null ? page.items : [...items, ...page.items];
      // A refresh brings back as much as is needed to stay on this page.
      while (page.next != null && all.length < (_page + 1) * size) {
        page = await _fetch(page.next);
        if (run != _run || _disposed) return;
        all = [...all, ...page.items];
      }
      items = all;
      _next = page.next;
      loaded = true;
      if (_page * size >= items.length) {
        _page = items.isEmpty ? 0 : (items.length - 1) ~/ size;
      }
    } catch (e, s) {
      noteError(e, stack: s);
      if (run != _run || _disposed) return;
      error = e;
      _refreshFailed = after == null;
    }
    loading = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Under the rows of a [PagedController]: what went wrong, and the buttons.
class PagedEnd extends StatelessWidget {
  const PagedEnd(
    this.controller, {
    super.key,
    this.total,
    this.padding = EdgeInsets.zero,
  });
  final PagedController<Object?> controller;

  /// When the server has counted them.
  final int? total;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (c.error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: F1Notice(
              kind: F1NoticeKind.error,
              title: 'Could not load',
              body: errorMessage(c.error!),
              action: 'Try again',
              onAction: c.retry,
            ),
          ),
        if (c.needsPages)
          PageBar(
            text: c.text(total),
            padding: padding,
            turning: c.turning,
            onBack: c.canGoBack ? c.back : null,
            onNext: c.canGoOn ? c.next : null,
          ),
      ],
    );
  }
}

/// Shows a [PagedController] as a page of its own.
class PagedListView<T> extends StatelessWidget {
  final PagedController<T> controller;
  final Widget Function(T item) itemBuilder;
  final String emptyText;

  /// Search and filters. Stays while the rows are loading.
  final Widget? header;
  final ScrollController? scroll;
  final int? total;
  const PagedListView({
    super.key,
    required this.controller,
    required this.itemBuilder,
    required this.emptyText,
    this.header,
    this.scroll,
    this.total,
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => RefreshIndicator(
      onRefresh: controller.refresh,
      child: ListView(
        controller: scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.all(16),
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              ?header,
              for (final item in controller.rows) itemBuilder(item),
              _footer(controller),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _footer(PagedController<T> c) {
    if (c.items.isNotEmpty) return PagedEnd(c, total: total);
    if (c.error != null) return LoadError(error: c.error!, onRetry: c.retry);
    return Padding(
      padding: const EdgeInsets.only(top: 80),
      child: Center(
        child: c.loaded
            ? Text(emptyText, textAlign: TextAlign.center)
            : const CircularProgressIndicator(),
      ),
    );
  }
}
