import 'package:flutter/material.dart' hide BottomSheet;
import 'package:flutter/services.dart';

import 'package:my_finance/core/theme/appearance_settings_service.dart';
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';

/// Material ColorScheme ke ilawa finance widgets ke semantic colors provide karta hai.
/// Inhein Theme.of(context).extension<FinanceThemeColors>() se hasil karein.
@immutable
class FinanceThemeColors extends ThemeExtension<FinanceThemeColors> {
  final Color income;
  final Color expense;
  final Color warning;
  final Color success;
  final Color muted;
  final Color subtleSurface;
  final Color cardBorder;

  const FinanceThemeColors({
    required this.income,
    required this.expense,
    required this.warning,
    required this.success,
    required this.muted,
    required this.subtleSurface,
    required this.cardBorder,
  });

  @override
  FinanceThemeColors copyWith({
    Color? income, Color? expense, Color? warning, Color? success,
    Color? muted, Color? subtleSurface, Color? cardBorder,
  }) => FinanceThemeColors(
    income: income ?? this.income,
    expense: expense ?? this.expense,
    warning: warning ?? this.warning,
    success: success ?? this.success,
    muted: muted ?? this.muted,
    subtleSurface: subtleSurface ?? this.subtleSurface,
    cardBorder: cardBorder ?? this.cardBorder,
  );

  @override
  FinanceThemeColors lerp(ThemeExtension<FinanceThemeColors>? other, double t) {
    if (other is! FinanceThemeColors) return this;
    return FinanceThemeColors(
      income: Color.lerp(income, other.income, t)!,
      expense: Color.lerp(expense, other.expense, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      success: Color.lerp(success, other.success, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      subtleSurface: Color.lerp(subtleSurface, other.subtleSurface, t)!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
    );
  }
}

class _AppThemePalette {
  final Color primary, secondary, onSecondary, background, surface, surfaceContainer;
  final Color text, input, onPrimary, outline, muted;
  final Color income, expense, warning, success;
  final Brightness brightness;

  const _AppThemePalette({
    required this.primary, required this.secondary, required this.onSecondary,
    required this.background, required this.surface,
    required this.surfaceContainer, required this.text,
    required this.input, required this.onPrimary, required this.outline,
    required this.muted, required this.income, required this.expense,
    required this.warning, required this.success, required this.brightness,
  });
}

class AppTheme {
  AppTheme._();

  static double _contrastRatio(Color foreground, Color background) {
    final values = [
      foreground.computeLuminance(),
      background.computeLuminance(),
    ]..sort((a, b) => b.compareTo(a));
    return (values.first + 0.05) / (values.last + 0.05);
  }

  static Color _onColor(Color background) {
    const darkText = Color(0xFF172326);
    return _contrastRatio(Colors.white, background) >=
            _contrastRatio(darkText, background)
        ? Colors.white
        : darkText;
  }

  static ThemeData get light => forPreset(AppThemePreset.deepTeal);

  /// Shared gradient for section overview cards; adapts to all four presets.
  static LinearGradient sectionCardGradient(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LinearGradient(
      colors: [
        scheme.primary,
        Color.lerp(scheme.primary, scheme.surface, 0.06)!,
      ],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    );
  }

  static ThemeData forPreset(AppThemePreset preset, {String? fontFamily, Color? accentColor}) {
    final p = switch (preset) {
      AppThemePreset.deepTeal => const _AppThemePalette(
        primary: Color(0xFF174253), secondary: Color(0xFFB56B45), onSecondary: Colors.white,
        background: Color(0xFFF2F3F1), surface: Color(0xFFFFFFFF),
        surfaceContainer: Color(0xFFE4EBE8), text: Color(0xFF24363A),
        input: Color(0xFFF8FAF8), onPrimary: Colors.white,
        outline: Color(0xFFA7B8B2), muted: Color(0xFF657773),
        income: Color(0xFF16836A), expense: Color(0xFFC94C55),
        warning: Color(0xFFB7791F), success: Color(0xFF557D3E),
        brightness: Brightness.light,
      ),
      AppThemePreset.lightMode => const _AppThemePalette(
        primary: Color(0xFF174253), secondary: Color(0xFFB56B45), onSecondary: Colors.white,
        background: Color(0xFFF2F3F1), surface: Color(0xFFFFFFFF),
        surfaceContainer: Color(0xFFE4EBE8), text: Color(0xFF24363A),
        input: Color(0xFFF8FAF8), onPrimary: Colors.white,
        outline: Color(0xFFA7B8B2), muted: Color(0xFF657773),
        income: Color(0xFF16836A), expense: Color(0xFFC94C55),
        warning: Color(0xFFB7791F), success: Color(0xFF557D3E),
        brightness: Brightness.light,
      ),
      AppThemePreset.darkMode => const _AppThemePalette(
        primary: Color(0xFF8AB9C8), secondary: Color(0xFFB56B45), onSecondary: Colors.white,
        background: Color(0xFF10191C), surface: Color(0xFF182326),
        surfaceContainer: Color(0xFF243337), text: Color(0xFFE8F0F1),
        input: Color(0xFF1D2A2E), onPrimary: Color(0xFF102024),
        outline: Color(0xFF53666B), muted: Color(0xFFAAB9BC),
        income: Color(0xFF81D6AE), expense: Color(0xFFFF8A8A),
        warning: Color(0xFFF2CC7D), success: Color(0xFF81D6AE),
        brightness: Brightness.dark,
      ),
    };

    // In dark mode use a lighter tonal variant of the selected swatch so
    // primary controls remain visible against the deep neutral surfaces.
    final selectedAccent = accentColor ?? p.primary;
    // Dark surfaces carry a restrained tint from the selected accent instead
    // of reusing one neutral palette for all six accent colors.
    final accentTone = HSLColor.fromColor(selectedAccent);
    final isDark = p.brightness == Brightness.dark;
    final background = isDark
        ? HSLColor.fromAHSL(1, accentTone.hue, 0.20, 0.075).toColor()
        : HSLColor.fromAHSL(1, accentTone.hue, 0.13, 0.975).toColor();
    final surface = isDark
        ? HSLColor.fromAHSL(1, accentTone.hue, 0.22, 0.105).toColor()
        : HSLColor.fromAHSL(1, accentTone.hue, 0.10, 0.998).toColor();
    final surfaceContainer = isDark
        ? HSLColor.fromAHSL(1, accentTone.hue, 0.24, 0.145).toColor()
        : HSLColor.fromAHSL(1, accentTone.hue, 0.18, 0.935).toColor();
    final inputSurface = isDark
        ? HSLColor.fromAHSL(1, accentTone.hue, 0.22, 0.125).toColor()
        : HSLColor.fromAHSL(1, accentTone.hue, 0.09, 0.985).toColor();
    final outline = isDark
        ? HSLColor.fromAHSL(1, accentTone.hue, 0.18, 0.31).toColor()
        : HSLColor.fromAHSL(1, accentTone.hue, 0.18, 0.72).toColor();
    final text = isDark ? const Color(0xFFEAF1F2) : const Color(0xFF263238);
    final muted = isDark ? const Color(0xFFB0BEC1) : const Color(0xFF667579);
    final activePrimary = isDark
        ? Color.lerp(selectedAccent, Colors.white, 0.28)!
        : selectedAccent;
    final activeOnPrimary = _onColor(activePrimary);
    final activePrimaryContainer = Color.lerp(
      surface,
      selectedAccent,
      p.brightness == Brightness.dark ? 0.34 : 0.14,
    )!;
    final activeOnPrimaryContainer = _onColor(activePrimaryContainer);

    // Generate the complete tonal palette from the selected swatch.
    // This keeps secondary/tertiary/container shades in the same color family
    // instead of mixing in fixed teal, rose, and gold preset colors.
    final baseScheme = ColorScheme.fromSeed(
      seedColor: selectedAccent,
      brightness: p.brightness,
      surface: surface,
    ).copyWith(
      primary: activePrimary,
      onPrimary: activeOnPrimary,
      surface: surface,
      onSurface: text,
      surfaceContainerLowest: isDark
          ? HSLColor.fromAHSL(1, accentTone.hue, 0.18, 0.09).toColor()
          : HSLColor.fromAHSL(1, accentTone.hue, 0.12, 0.965).toColor(),
      surfaceContainerLow: isDark
          ? HSLColor.fromAHSL(1, accentTone.hue, 0.21, 0.12).toColor()
          : HSLColor.fromAHSL(1, accentTone.hue, 0.15, 0.95).toColor(),
      surfaceContainer: surfaceContainer,
      surfaceContainerHigh: isDark
          ? HSLColor.fromAHSL(1, accentTone.hue, 0.24, 0.17).toColor()
          : HSLColor.fromAHSL(1, accentTone.hue, 0.20, 0.92).toColor(),
      surfaceContainerHighest: isDark
          ? HSLColor.fromAHSL(1, accentTone.hue, 0.24, 0.19).toColor()
          : surfaceContainer,
      outline: outline,
      outlineVariant: outline.withOpacity(.55),
      error: p.expense,
      onError: Colors.white,
    );

    // Keep the selected hue across all Material tonal roles while using
    // brightness-appropriate generated shades for secondary and tertiary UI.
    final scheme = baseScheme.copyWith(
      primary: activePrimary,
      onPrimary: activeOnPrimary,
      primaryContainer: activePrimaryContainer,
      onPrimaryContainer: activeOnPrimaryContainer,
      secondary: baseScheme.secondary,
      onSecondary: baseScheme.onSecondary,
      secondaryContainer: baseScheme.secondaryContainer,
      onSecondaryContainer: baseScheme.onSecondaryContainer,
      tertiary: baseScheme.tertiary,
      onTertiary: baseScheme.onTertiary,
      tertiaryContainer: baseScheme.tertiaryContainer,
      onTertiaryContainer: baseScheme.onTertiaryContainer,
      surfaceTint: activePrimary,
      inversePrimary: selectedAccent,
    );

    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(13),
      borderSide: BorderSide(color: outline),
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: fontFamily,
      colorScheme: scheme,
      brightness: p.brightness,
      scaffoldBackgroundColor: background,
      canvasColor: surface,
      cardColor: surface,
      dividerColor: outline.withOpacity(.55),
      hintColor: muted,
      extensions: <ThemeExtension<dynamic>>[
        FinanceThemeColors(
          income: p.income, expense: p.expense, warning: p.warning,
          success: p.success, muted: muted,
          subtleSurface: surfaceContainer, cardBorder: outline,
        ),
      ],
      appBarTheme: AppBarTheme(
        titleSpacing: AppPagePadding.defaultHorizontal,
        backgroundColor: surface, foregroundColor: text,
        surfaceTintColor: Colors.transparent, elevation: 0,
        centerTitle: false, iconTheme: IconThemeData(color: activePrimary),
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: p.brightness == Brightness.dark ? Brightness.light : Brightness.dark,
          systemNavigationBarColor: background,
          systemNavigationBarIconBrightness: p.brightness == Brightness.dark ? Brightness.light : Brightness.dark,
        ),
        titleTextStyle: TextStyle(color: text, fontSize: 20,
          fontWeight: FontWeight.w700, fontFamily: fontFamily),
      ),
      cardTheme: CardThemeData(
        color: surface, surfaceTintColor: Colors.transparent,
        shadowColor: Colors.black.withOpacity(p.brightness == Brightness.dark ? .16 : .045),
        elevation: p.brightness == Brightness.dark ? 0 : 1.2,
        margin: const EdgeInsets.symmetric(vertical: 5),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: outline.withOpacity(.45)),
        ),
      ),
      textTheme: Typography.material2021().black.apply(
        bodyColor: text, displayColor: text, fontFamily: fontFamily,
      ),
      iconTheme: IconThemeData(color: activePrimary),
      listTileTheme: ListTileThemeData(
        iconColor: activePrimary, textColor: text,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
        shape: shape,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceContainer,
        selectedColor: activePrimary.withOpacity(.18),
        side: BorderSide(color: outline.withOpacity(.65)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        labelStyle: TextStyle(color: text, fontWeight: FontWeight.w600),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true, fillColor: inputSurface,
        border: border, enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: BorderSide(color: activePrimary, width: 1.7),
        ),
        labelStyle: TextStyle(color: muted),
        hintStyle: TextStyle(color: muted),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface, modalBackgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(BottomSheet.sheetRadius)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface, surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(color: text, fontSize: 20,
          fontWeight: FontWeight.w700, fontFamily: fontFamily),
        contentTextStyle: TextStyle(color: text, fontFamily: fontFamily),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surface, surfaceTintColor: Colors.transparent,
        textStyle: TextStyle(color: text, fontFamily: fontFamily),
      ),
      drawerTheme: DrawerThemeData(backgroundColor: surface),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: activePrimary.withOpacity(.14),
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStatePropertyAll(
          TextStyle(color: text, fontSize: 11, fontWeight: FontWeight.w600),
        ),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: surface, selectedItemColor: activePrimary,
        unselectedItemColor: muted, type: BottomNavigationBarType.fixed,
        elevation: 0,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: activePrimary, unselectedLabelColor: muted,
        indicatorColor: activePrimary,
      ),
      switchTheme: SwitchThemeData(
        thumbIcon: WidgetStateProperty.resolveWith<Icon?>((states) =>
          states.contains(WidgetState.selected)
              ? const Icon(Icons.check, size: 14)
              : null),
        thumbColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected) ? activeOnPrimary : muted),
        trackColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected) ? activePrimary : surfaceContainer),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected) ? activePrimary : Colors.transparent),
        checkColor: WidgetStatePropertyAll(activeOnPrimary),
        side: BorderSide(color: outline),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStatePropertyAll(activePrimary),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: activePrimary, foregroundColor: activeOnPrimary,
          disabledBackgroundColor: surfaceContainer,
          disabledForegroundColor: muted,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
          minimumSize: const Size(0, 46),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: activePrimary, foregroundColor: activeOnPrimary,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
          minimumSize: const Size(0, 46),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: activePrimary, minimumSize: const Size(0, 46),
          side: BorderSide(color: activePrimary.withOpacity(.45)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: activePrimary),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: activePrimary, foregroundColor: activeOnPrimary,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: surfaceContainer, contentTextStyle: TextStyle(color: text),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: activePrimary, linearTrackColor: surfaceContainer,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: text, borderRadius: BorderRadius.circular(8)),
        textStyle: TextStyle(color: surface),
      ),
      dividerTheme: DividerThemeData(color: outline.withOpacity(.55), thickness: 1),

    );
  }
}
