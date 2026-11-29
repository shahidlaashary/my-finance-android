import 'package:flutter/material.dart';

/// Shared visual language for all Studio destinations.
/// The dashboard provides this inherited theme to every screen it opens,
/// keeping presentation consistent without changing feature logic.
abstract final class StudioDesignSystem {
  static Widget wrap(BuildContext context, {required Widget child}) {
    final base = Theme.of(context);
    final colors = base.colorScheme;
    final radius = BorderRadius.circular(16);
    final outline = colors.outlineVariant.withValues(alpha: 0.58);

    return Theme(
      data: base.copyWith(
        scaffoldBackgroundColor: colors.surfaceContainerLowest,
        appBarTheme: base.appBarTheme.copyWith(
          backgroundColor: colors.surfaceContainerLowest,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
          titleTextStyle: base.textTheme.titleLarge?.copyWith(
            color: colors.onSurface,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.35,
          ),
          iconTheme: IconThemeData(color: colors.onSurfaceVariant),
        ),
        cardTheme: base.cardTheme.copyWith(
          color: colors.surfaceContainerLow,
          elevation: 0,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: outline),
          ),
        ),
        inputDecorationTheme: base.inputDecorationTheme.copyWith(
          filled: true,
          fillColor: colors.surfaceContainerLow,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          border: OutlineInputBorder(
            borderRadius: radius,
            borderSide: BorderSide(color: outline),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: radius,
            borderSide: BorderSide(color: outline),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: radius,
            borderSide: BorderSide(color: colors.primary, width: 1.5),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: radius,
            borderSide: BorderSide(color: colors.error),
          ),
          focusedErrorBorder: OutlineInputBorder(
            borderRadius: radius,
            borderSide: BorderSide(color: colors.error, width: 1.5),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize: const Size(48, 44),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            textStyle: base.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(48, 44),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            textStyle: base.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
            side: BorderSide(color: outline),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            textStyle: base.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        chipTheme: base.chipTheme.copyWith(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          side: BorderSide(color: outline),
          labelStyle: base.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        ),
        dialogTheme: base.dialogTheme.copyWith(
          backgroundColor: colors.surfaceContainerLow,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        ),
        bottomSheetTheme: base.bottomSheetTheme.copyWith(
          backgroundColor: colors.surface,
          surfaceTintColor: Colors.transparent,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
        ),
        popupMenuTheme: base.popupMenuTheme.copyWith(
          color: colors.surfaceContainerLow,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        progressIndicatorTheme: base.progressIndicatorTheme.copyWith(
          color: colors.primary,
          linearTrackColor: outline,
          circularTrackColor: outline,
        ),
        dividerTheme: base.dividerTheme.copyWith(
          color: outline,
          thickness: 1,
          space: 20,
        ),
        tabBarTheme: base.tabBarTheme.copyWith(
          labelStyle: base.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800),
          unselectedLabelStyle: base.textTheme.labelLarge,
          indicatorSize: TabBarIndicatorSize.tab,
          dividerColor: outline,
        ),
        listTileTheme: base.listTileTheme.copyWith(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        floatingActionButtonTheme: base.floatingActionButtonTheme.copyWith(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        snackBarTheme: base.snackBarTheme.copyWith(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      child: child,
    );
  }
}
