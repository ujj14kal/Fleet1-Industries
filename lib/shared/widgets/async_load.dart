import 'package:flutter/material.dart';

import '../../core/repositories/industry_repository.dart';
import '../../design/design.dart';
import '../../core/errors/error_report.dart';

class LoadError extends StatelessWidget {
  final Object error;
  final VoidCallback onRetry;
  const LoadError({super.key, required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) => F1LoadFailed(
    title: 'This did not load',
    body: errorMessage(error),
    onRetry: onRetry,
  );
}

/// Two requests at the same time. Fails with the first original error, which
/// the record `.wait` would hide from [errorMessage].
Future<(A, B)> together<A, B>(Future<A> a, Future<B> b) async {
  await Future.wait([a, b]);
  return (await a, await b);
}

/// Loading, error and retry for a screen that shows one thing.
mixin AsyncLoad<W extends StatefulWidget> on State<W> {
  bool loading = true;
  Object? error;
  int _run = 0;

  /// Gets the data and returns a function that stores it in the state.
  Future<VoidCallback> fetch();

  Future<void> load() async {
    final run = ++_run;
    if (error != null) {
      setState(() {
        error = null;
        loading = true;
      });
    }
    try {
      final apply = await fetch();
      if (!mounted || run != _run) return;
      setState(() {
        apply();
        loading = false;
        error = null;
      });
    } catch (e, s) {
      noteError(e, stack: s);
      if (!mounted || run != _run) return;
      // Keep showing what is already there if only a refresh failed.
      setState(() {
        if (loading) error = e;
        loading = false;
      });
    }
  }

  Widget whenLoaded(Widget Function() builder) => loading
      ? const Center(child: CircularProgressIndicator())
      : error != null
      ? LoadError(error: error!, onRetry: load)
      : builder();
}
