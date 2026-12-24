import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Runs before every test file. Screens are tested with the real letters: the
/// ones tests use by default are much wider.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final (family, file, weights) in [
    ('PlusJakartaSans', 'PlusJakartaSans', [600, 700, 800]),
    ('DMSans', 'DMSans', [400, 500, 600, 700]),
    ('Poppins', 'Poppins', [400, 500, 600]),
  ]) {
    final loader = FontLoader(family);
    for (final w in weights) {
      loader.addFont(rootBundle.load('assets/fonts/$file-$w.ttf'));
    }
    await loader.load();
  }
  await (FontLoader(
    'Inter',
  )..addFont(rootBundle.load('assets/fonts/Inter-ExtraBold.ttf'))).load();
  await testMain();
}
