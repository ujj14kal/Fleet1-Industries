import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/repositories/industry_repository.dart';

/// Loads a screen again when its data changed or the app was reopened, but only
/// while someone is looking at it. A hidden tab, a page under another page or an
/// app in the background asks the server for nothing; it catches up when seen.
mixin FreshWhenSeen<W extends StatefulWidget> on State<W> {
  bool _onTop = false, _inFront = true, _stale = false;
  bool get seen => _onTop && _inFront;

  late final AppLifecycleListener _app;

  void refresh();

  /// Something may change unseen: the screen loads again when it is seen.
  void markStale() => _stale = true;

  /// For work that must stop while nobody looks, such as asking for GPS.
  void onSeenChanged() {}

  @override
  void initState() {
    super.initState();
    industryDataChanged.addListener(_changed);
    _app = AppLifecycleListener(
      onHide: () => _set(inFront: false),
      onShow: () {
        _stale = true;
        _set(inFront: true);
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Flutter switches tickers off for hidden tabs and covered pages.
    _set(onTop: TickerMode.valuesOf(context).enabled);
  }

  @override
  void dispose() {
    industryDataChanged.removeListener(_changed);
    _app.dispose();
    super.dispose();
  }

  void _set({bool? onTop, bool? inFront}) {
    final before = seen;
    _onTop = onTop ?? _onTop;
    _inFront = inFront ?? _inFront;
    if (seen == before) return;
    // This may run while widgets are being built, so act just after that.
    scheduleMicrotask(() {
      if (!mounted) return;
      onSeenChanged();
      if (seen && _stale) _changed();
    });
  }

  void _changed() {
    _stale = !seen;
    if (seen) refresh();
  }
}
