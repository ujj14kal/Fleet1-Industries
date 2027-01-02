import 'dart:io';
import 'dart:ui' as ui;

import 'package:fleet1_app/core/data/sample_store.dart';
import 'package:fleet1_app/core/repositories/industry_repository.dart';
import 'package:fleet1_app/core/repositories/sample_industry_repository.dart';
import 'package:fleet1_app/core/router/app_router.dart';
import 'package:fleet1_app/core/services/auth_service.dart';
import 'package:fleet1_app/core/theme/app_theme.dart';
import 'package:fleet1_app/features/terms/terms_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'gallery.dart';

/// Takes pictures of screens, to hold next to the ones in `docs/design/ref`.
/// Does nothing in a normal test run.
///
///     flutter test test/design/shots_test.dart \
///       --dart-define=SHOTS=/login,/m/home@600
///
/// Pictures go to `build/shots`. `@600` scrolls down 600 first. `kit` is a
/// page with every piece of the design kit, `first-shipment` stands for the
/// code of the first sample shipment.
const shots = String.fromEnvironment('SHOTS');

/// The part that shows in the Play Store pictures: `--dart-define=STORE=true`.
const store = bool.fromEnvironment('STORE');

/// 500 more orders, as a big shop would see it: `--dart-define=MANY=true`.
const many = bool.fromEnvironment('MANY');

void main() {
  // The old screens still use Material's icons.
  setUpAll(
    () => (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load(),
  );
  for (final shot in shots.split(',').where((s) => s.isNotEmpty)) {
    testWidgets('picture of $shot', (tester) async {
      SharedPreferences.setMockInitialValues({});
      SampleStore.instance.seed();
      if (many) SampleStore.instance.seedMany();
      industryRepository = SampleIndustryRepository();
      final kit = shot == 'kit';
      tester.view
        ..physicalSize = store
            ? const Size(1170, 1665)
            : Size(390, kit ? 4900 : 844) * 2
        ..devicePixelRatio = store ? 3 : 2
        // Room for the status bar and the home bar, as on a phone.
        ..padding = const FakeViewPadding(top: 94, bottom: 0)
        ..viewPadding = const FakeViewPadding(top: 94, bottom: 0);
      addTearDown(tester.view.reset);
      debugDisableShadows = false;

      final edge = GlobalKey();
      final [route, ...rest] = shot.split('@');
      if (!kit) {
        // The page that comes before everything else.
        AuthService.profile.value =
            route.endsWith('/terms') || route.endsWith('?before')
            ? SampleStore.instance.profile!.change(
                terms: const Terms(agreed: false),
              )
            : null;
        appRouter.go(
          route
              .replaceFirst(
                'first-shipment',
                SampleStore.instance.shipments.first.id,
              )
              .replaceFirst(
                'first-bill',
                SampleStore.instance.invoices.firstWhere((i) => !i.isPaid).id,
              ),
        );
      }
      await tester.pumpWidget(
        RepaintBoundary(
          key: edge,
          child: kit
              ? MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: AppTheme.lightTheme,
                  home: const Gallery(),
                )
              : MaterialApp.router(
                  debugShowCheckedModeBanner: false,
                  theme: AppTheme.lightTheme,
                  routerConfig: appRouter,
                ),
        ),
      );
      Future<void> settle() async {
        for (var i = 0; i < 12; i++) {
          // Real time, so that pictures on the page can load.
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await settle();
      if (rest.isNotEmpty) {
        await tester.drag(
          find
              .byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
              )
              .first,
          Offset(0, -double.parse(rest.first)),
          warnIfMissed: false,
        );
        await settle();
      }
      await tester.runAsync(() async {
        final box =
            edge.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await box.toImage(
          pixelRatio: kit
              ? 1
              : store
              ? 3
              : 2,
        );
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        final name = shot.replaceAll(RegExp('[^a-zA-Z0-9]+'), '_');
        final file = File('build/shots/$name.png')..createSync(recursive: true);
        file.writeAsBytesSync(png!.buffer.asUint8List());
      });
      debugDisableShadows = true;
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 6));
    });
  }
}
