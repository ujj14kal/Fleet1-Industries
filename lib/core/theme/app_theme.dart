import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import '../../design/tokens.dart';

class AppTheme {
  AppTheme._();

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: F1Colors.background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: F1Colors.navy,
        primary: F1Colors.navy,
        secondary: F1Colors.amber,
        error: F1Colors.red,
        surface: F1Colors.surface,
        brightness: Brightness.light,
      ),
      fontFamily: F1Text.text,
      iconTheme: const IconThemeData(color: F1Colors.navy),
      // Ensure Cupertino widgets follow the same brand styling on iOS
      cupertinoOverrideTheme: CupertinoThemeData(
        primaryColor: F1Colors.navy,
        scaffoldBackgroundColor: F1Colors.background,
        barBackgroundColor: F1Colors.navy,
        textTheme: CupertinoTextThemeData(
          textStyle: F1Text.body,
          navTitleTextStyle: F1Text.title.copyWith(color: F1Colors.surface),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: F1Colors.navy,
        foregroundColor: F1Colors.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: F1Text.title.copyWith(color: F1Colors.surface),
        iconTheme: const IconThemeData(color: F1Colors.surface),
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
      cardTheme: CardThemeData(
        color: F1Colors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: F1Radius.card,
          side: const BorderSide(color: F1Colors.line),
        ),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: F1Colors.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: F1Radius.md,
          borderSide: const BorderSide(color: F1Colors.lineStrong),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: F1Radius.md,
          borderSide: const BorderSide(color: F1Colors.lineStrong),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: F1Radius.md,
          borderSide: const BorderSide(color: F1Colors.navy, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: F1Radius.md,
          borderSide: const BorderSide(color: F1Colors.red, width: 2),
        ),
        labelStyle: F1Text.input.copyWith(color: F1Colors.ink3),
        hintStyle: F1Text.input.copyWith(color: F1Colors.ink3),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: F1Colors.amber,
          foregroundColor: F1Colors.ink,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: const StadiumBorder(),
          textStyle: F1Text.button,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: F1Colors.navy,
          side: const BorderSide(color: F1Colors.navy, width: 1.5),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: const StadiumBorder(),
          textStyle: F1Text.button,
        ),
      ),
      chipTheme: ChipThemeData(
        color: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? F1Colors.navy
              : F1Colors.navyTint,
        ),
        labelStyle: F1Text.badge.copyWith(
          color: WidgetStateColor.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? F1Colors.surface
                : F1Colors.navy,
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        shape: RoundedRectangleBorder(borderRadius: F1Radius.pill),
        side: BorderSide.none,
      ),
      dividerTheme: const DividerThemeData(
        color: F1Colors.line,
        thickness: 1,
        space: 0,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: F1Colors.ink,
        contentTextStyle: F1Text.link.copyWith(color: F1Colors.onNavy),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(24)),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: F1Colors.surface,
        shape: RoundedRectangleBorder(borderRadius: F1Radius.sheet),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
    );
  }
}
