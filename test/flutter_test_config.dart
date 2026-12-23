import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

/// Runs before every test file. Screens are tested with the real letters: the
/// ones tests use by default are much wider.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  final files = [
    for (final w in ['Regular', 'SemiBold', 'ExtraBold'])
      rootBundle.load('assets/fonts/Inter-$w.ttf'),
  ];
  for (final family in [
    'Inter',
    'Roboto',
    for (final w in ['regular', '300', '500', '600', '700', '800', '900'])
      'Inter_$w',
  ]) {
    final loader = FontLoader(family);
    files.forEach(loader.addFont);
    await loader.load();
  }
  // The design kit's own letters.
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
  await testMain();
}
