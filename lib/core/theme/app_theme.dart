import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import '../../design/tokens.dart';
import '../constants/app_colors.dart';

class AppTheme {
  AppTheme._();

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primaryNavy,
        primary: AppColors.primaryNavy,
        secondary: AppColors.primaryAmber,
        error: AppColors.secondaryRed,
        surface: AppColors.cardBg,
        brightness: Brightness.light,
      ),
      fontFamily: F1Text.text,
      iconTheme: const IconThemeData(color: AppColors.primaryNavy),
      // Ensure Cupertino widgets follow the same brand styling on iOS
      cupertinoOverrideTheme: CupertinoThemeData(
        primaryColor: AppColors.primaryNavy,
        scaffoldBackgroundColor: AppColors.background,
        barBackgroundColor: AppColors.primaryNavy,
        textTheme: CupertinoTextThemeData(
          textStyle: F1Text.body,
          navTitleTextStyle: F1Text.title.copyWith(color: AppColors.white),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.primaryNavy,
        foregroundColor: AppColors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: F1Text.title.copyWith(color: AppColors.white),
        iconTheme: const IconThemeData(color: AppColors.white),
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
      cardTheme: CardThemeData(
        color: AppColors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: F1Radius.card,
          side: const BorderSide(color: AppColors.border),
        ),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.white,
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
          borderSide: const BorderSide(color: AppColors.primaryNavy, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: F1Radius.md,
          borderSide: const BorderSide(color: AppColors.secondaryRed, width: 2),
        ),
        labelStyle: F1Text.input.copyWith(color: F1Colors.ink3),
        hintStyle: F1Text.input.copyWith(color: F1Colors.ink3),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primaryAmber,
          foregroundColor: AppColors.supportDark,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: const StadiumBorder(),
          textStyle: F1Text.button,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primaryNavy,
          side: const BorderSide(color: AppColors.primaryNavy, width: 1.5),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: const StadiumBorder(),
          textStyle: F1Text.button,
        ),
      ),
      chipTheme: ChipThemeData(
        color: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.primaryNavy
              : AppColors.navyLight,
        ),
        labelStyle: F1Text.badge.copyWith(
          color: WidgetStateColor.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? AppColors.white
                : AppColors.primaryNavy,
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        shape: RoundedRectangleBorder(borderRadius: F1Radius.pill),
        side: BorderSide.none,
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.divider,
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
