import 'package:flutter/material.dart';

import '../../core/repositories/industry_repository.dart';

class LoadError extends StatelessWidget {
  final Object error;
  final VoidCallback onRetry;
  const LoadError({super.key, required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(errorMessage(error), textAlign: TextAlign.center),
          const SizedBox(height: 8),
          TextButton(onPressed: onRetry, child: const Text('Try again')),
        ],
      ),
    ),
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
    } catch (e) {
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
