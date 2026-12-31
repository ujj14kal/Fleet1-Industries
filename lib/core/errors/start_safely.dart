import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'error_report.dart';

// The same file is in both apps.

/// Listens for everything that nobody else has caught.
void listenForErrors() {
  final before = FlutterError.onError;
  FlutterError.onError = (details) {
    // In the log, as always.
    (before ?? FlutterError.presentError)(details);
    // A picture that did not come has its own place holder.
    final picture = details.library == 'image resource service';
    noteError(
      details.exception,
      stack: details.stack,
      what: picture ? 'load_picture' : 'page',
      kind: picture ? 'network' : 'crash',
      expected: picture ? true : null,
    );
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('$error\n$stack');
    final fault = !describeError(error).expected;
    noteError(error, stack: stack, kind: fault ? 'crash' : null);
    if (fault && errorReporter?.refusal(error) == null) errorReporter?.tell();
    return true;
  };
  // While building the app the red page is more useful.
  if (!kDebugMode) ErrorWidget.builder = (_) => const BrokenPart();
}

/// Shows the app that [open] makes. If it cannot start, the person is told and
/// can try again, instead of an empty screen.
Future<void> startSafely(Future<Widget> Function() open) async {
  try {
    runApp(await open());
  } catch (e, s) {
    noteError(e, stack: s, what: 'start', kind: 'crash');
    runApp(StartFailed(again: () => unawaited(startSafely(open))));
  }
}

/// In the place of a part of a page that broke. It may stand anywhere, so it
/// needs nothing around it.
class BrokenPart extends StatelessWidget {
  const BrokenPart({super.key});

  @override
  Widget build(BuildContext context) => const Directionality(
    textDirection: TextDirection.ltr,
    child: ColoredBox(
      color: Color(0xFFF1F4F9),
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(12),
          child: Text(
            'This part could not be shown. Go back and open it again.',
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            maxLines: 4,
            style: TextStyle(color: Color(0xFF475569), fontSize: 14),
          ),
        ),
      ),
    ),
  );
}

class StartFailed extends StatelessWidget {
  final VoidCallback again;
  const StartFailed({super.key, required this.again});

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    home: Scaffold(
      backgroundColor: const Color(0xFF14213D),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 24,
            children: [
              const Text(
                'The app could not start. Please try again.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: 18),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFE8A33D),
                  foregroundColor: const Color(0xFF14213D),
                  minimumSize: const Size(160, 48),
                ),
                onPressed: again,
                child: const Text('Try again'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
