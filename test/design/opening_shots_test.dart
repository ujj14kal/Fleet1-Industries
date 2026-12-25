import 'dart:io';
import 'dart:ui' as ui;

import 'package:fleet1_app/core/router/app_router.dart';
import 'package:fleet1_app/features/auth/opening/opening.dart';
import 'package:fleet1_app/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// flutter test --no-pub test/design/opening_shots_test.dart --dart-define=OPENING=true
/// Add --dart-define=FRAMES=true to save every frame at 60 Hz.
void main() {
  if (!const bool.fromEnvironment('OPENING')) return;
  const all = bool.fromEnvironment('FRAMES');
  testWidgets('opening, both handovers and login', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view
      ..physicalSize = const Size(780, 1688)
      ..devicePixelRatio = 2
      ..padding = const FakeViewPadding(top: 94, bottom: 48)
      ..viewPadding = const FakeViewPadding(top: 94, bottom: 48);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final edge = GlobalKey();
    appRouter.go('/splash');
    await tester.pumpWidget(
      RepaintBoundary(key: edge, child: const Fleet1App()),
    );
    Future<void> frameShot(String name) =>
        save(tester, edge, name, all ? 1 : 2);
    await frameShot('000');
    await loadArt(tester);
    for (var frame = 1; frame <= 218; frame++) {
      if (frame == 168) await tester.tap(find.text('Get started'));
      await tester.pump(const Duration(microseconds: 16667));
      if (all ||
          const [
            12,
            26,
            36,
            48,
            62,
            82,
            83,
            84,
            85,
            86,
            98,
            110,
            123,
            145,
            167,
            168,
            170,
            178,
            186,
            191,
            196,
            201,
            206,
            207,
            208,
            218,
          ].contains(frame)) {
        await frameShot(frame.toString().padLeft(3, '0'));
      }
    }
    expect(find.text('Welcome back'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('still frames for accessible layouts and sign-in', (
    tester,
  ) async {
    final edge = GlobalKey();
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    for (final (name, size, scale) in const [
      ('small', Size(320, 568), 1.0),
      ('large-type', Size(320, 568), 2.0),
      ('landscape', Size(568, 320), 1.0),
      ('tablet', Size(1024, 768), 1.0),
      ('sign-in', Size(390, 844), 1.0),
    ]) {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1
        ..padding = const FakeViewPadding(top: 24, bottom: 16);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await tester.pumpWidget(
        RepaintBoundary(
          key: edge,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: name == 'sign-in'
                ? const BootView.signIn()
                : const BootView('', welcome: true),
          ),
        ),
      );
      await loadArt(tester);
      await save(tester, edge, name, 1);
      if (scale > 1) {
        await tester.ensureVisible(find.text('Get started'));
        await tester.pump();
        await save(tester, edge, 'large-type-scrolled', 1);
      }
      await tester.pumpWidget(const SizedBox());
    }
  });
}

Future<void> save(
  WidgetTester tester,
  GlobalKey edge,
  String name,
  double ratio,
) async {
  await tester.runAsync(() async {
    final box =
        edge.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await box.toImage(pixelRatio: ratio);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final file = File('build/shots/opening/$name.png')
      ..createSync(recursive: true);
    file.writeAsBytesSync(png!.buffer.asUint8List());
  });
}

Future<void> loadArt(WidgetTester tester) async {
  // Resolve the bundle reads, shader and offscreen pictures at time zero.
  for (var i = 0; i < 12; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
}
