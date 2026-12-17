import 'package:flutter/material.dart';
import 'package:my_finance/app/theme/app_theme.dart';

/// Purane defaults aur feature widgets ke liye theme-aware semantic colors.
/// Naye UI mein legacy constants ke bajaye AppColors.primaryOf(context) use karein.
class AppColors {
  AppColors._();

  // UI colors are resolved from the active ThemeData; no fixed palette defaults.

  static Color primaryOf(BuildContext context) =>
      Theme.of(context).colorScheme.primary;
  static Color backgroundOf(BuildContext context) =>
      Theme.of(context).scaffoldBackgroundColor;
  static Color surfaceOf(BuildContext context) =>
      Theme.of(context).colorScheme.surface;
  static Color textOf(BuildContext context) =>
      Theme.of(context).colorScheme.onSurface;
  static Color mutedOf(BuildContext context) =>
      Theme.of(context).extension<FinanceThemeColors>()?.muted ??
      Theme.of(context).hintColor;
  static Color incomeOf(BuildContext context) =>
      Theme.of(context).extension<FinanceThemeColors>()?.income ??
      Theme.of(context).colorScheme.primary;
  static Color expenseOf(BuildContext context) =>
      Theme.of(context).extension<FinanceThemeColors>()?.expense ??
      Theme.of(context).colorScheme.error;
  static Color warningOf(BuildContext context) =>
      Theme.of(context).extension<FinanceThemeColors>()?.warning ??
      Theme.of(context).colorScheme.tertiary;
}
