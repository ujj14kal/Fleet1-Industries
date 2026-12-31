import 'package:flutter/material.dart';

import '../../core/repositories/industry_repository.dart';
import '../widgets/async_load.dart';
import '../../core/errors/error_report.dart';

/// Loads a list one page at a time. Rows already shown stay on screen when a
/// refresh fails, and a slow old reply never replaces a newer one.
class PagedController<T> extends ChangeNotifier {
  PagedController(this._fetch);
  final Future<PageOf<T>> Function(PageCursor? after) _fetch;

  List<T> items = [];
  Object? error;
  bool loading = false, loaded = false;
  PageCursor? _next;
  int _run = 0;
  bool _disposed = false;

  bool get hasMore => _next != null;

  /// [clear] empties the list first, for a new filter or search.
  Future<void> refresh({bool clear = false}) {
    if (clear) {
      items = [];
      loaded = false;
    }
    return _load(null);
  }

  Future<void> loadMore() async {
    if (!_disposed && !loading && _next != null) await _load(_next);
  }

  Future<void> _load(PageCursor? after) async {
    final run = ++_run;
    loading = true;
    error = null;
    if (after == null) _next = null;
    notifyListeners();
    try {
      final page = await _fetch(after);
      if (run != _run || _disposed) return;
      items = after == null ? page.items : [...items, ...page.items];
      _next = page.next;
      loaded = true;
    } catch (e, s) {
      noteError(e, stack: s);
      if (run != _run || _disposed) return;
      error = e;
      if (after != null) _next = after;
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

/// Shows a [PagedController]. The next page is asked for as soon as the end of
/// the list is near, also when the list is too short to scroll.
class PagedListView<T> extends StatelessWidget {
  final PagedController<T> controller;
  final Widget Function(T item) itemBuilder;
  final String emptyText;

  /// Search and filters. Stays while the rows are loading.
  final Widget? header;
  final ScrollController? scroll;
  const PagedListView({
    super.key,
    required this.controller,
    required this.itemBuilder,
    required this.emptyText,
    this.header,
    this.scroll,
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final c = controller;
      final top = header == null ? 0 : 1;
      return RefreshIndicator(
        onRefresh: c.refresh,
        child: ListView.separated(
          controller: scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(16),
          itemCount: top + c.items.length + 1,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (_, i) {
            if (i < top) return header!;
            final row = i - top;
            // Five rows before the end, so scrolling does not have to wait.
            if (row >= c.items.length - 5) _more(c);
            return row < c.items.length
                ? itemBuilder(c.items[row])
                : _footer(c);
          },
        ),
      );
    },
  );

  void _more(PagedController<T> c) {
    // After an error, wait for the user to press Try again.
    if (!c.hasMore || c.loading || c.error != null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => c.loadMore());
  }

  Widget _footer(PagedController<T> c) {
    if (c.error != null) {
      return LoadError(
        error: c.error!,
        onRetry: c.hasMore ? c.loadMore : c.refresh,
      );
    }
    if (c.items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 80),
        child: Center(
          child: c.loaded
              ? Text(emptyText, textAlign: TextAlign.center)
              : const CircularProgressIndicator(),
        ),
      );
    }
    if (!c.hasMore) return const SizedBox.shrink();
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(12),
        child: CircularProgressIndicator(),
      ),
    );
  }
}
