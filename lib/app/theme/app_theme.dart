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
    final activePrimary = p.brightness == Brightness.dark
        ? Color.lerp(selectedAccent, Colors.white, 0.28)!
        : selectedAccent;
    final activeOnPrimary = _onColor(activePrimary);
    final activePrimaryContainer = Color.lerp(
      p.surface,
      selectedAccent,
      p.brightness == Brightness.dark ? 0.34 : 0.14,
    )!;
    final activeOnPrimaryContainer = _onColor(activePrimaryContainer);

    final baseScheme = ColorScheme.fromSeed(
      seedColor: activePrimary, brightness: p.brightness,
      surface: p.surface,
    ).copyWith(
      primary: activePrimary, onPrimary: activeOnPrimary,
      secondary: p.secondary, onSecondary: p.onSecondary,
      surface: p.surface, onSurface: p.text,
      surfaceContainer: p.surfaceContainer,
      surfaceContainerHighest: p.surfaceContainer,
      outline: p.outline, outlineVariant: p.outline.withOpacity(.55),
      error: p.expense, onError: Colors.white,
    );

    // Explicit Material 3 tonal roles keep every dark component on one
    // coherent neutral-blue surface scale instead of mixing generated tones.
    final presetScheme = p.brightness == Brightness.dark
        ? baseScheme.copyWith(
            primary: const Color(0xFF174253),
            onPrimary: const Color(0xFF402719),
            primaryContainer: const Color(0xFF65412F),
            onPrimaryContainer: const Color(0xFFFFDCC8),
            secondary: const Color(0xFFD4B4CC),
            onSecondary: const Color(0xFF382638),
            secondaryContainer: const Color(0xFF523D50),
            onSecondaryContainer: const Color(0xFFF3DDEC),
            tertiary: const Color(0xFFE7C77E),
            onTertiary: const Color(0xFF3B2E0D),
            tertiaryContainer: const Color(0xFF55451F),
            onTertiaryContainer: const Color(0xFFFFE8B5),
            error: const Color(0xFFFF8A8A),
            onError: const Color(0xFF601414),
            errorContainer: const Color(0xFF5C2525),
            onErrorContainer: const Color(0xFFFFDAD6),
            surface: const Color(0xFF182326),
            onSurface: const Color(0xFFE8F0F1),
            surfaceDim: const Color(0xFF10191C),
            surfaceBright: const Color(0xFF35464A),
            surfaceContainerLowest: const Color(0xFF141F22),
            surfaceContainerLow: const Color(0xFF1D2A2E),
            surfaceContainer: const Color(0xFF243337),
            surfaceContainerHigh: const Color(0xFF2B3B3F),
            surfaceContainerHighest: const Color(0xFF33464B),
            onSurfaceVariant: const Color(0xFFAAB9BC),
            outline: const Color(0xFF53666B),
            outlineVariant: const Color(0xFF3C5055),
            inverseSurface: const Color(0xFFE8F0F1),
            onInverseSurface: const Color(0xFF24363A),
            inversePrimary: const Color(0xFF174253),
            scrim: Colors.black,
            shadow: Colors.black,
            surfaceTint: const Color(0xFF174253),
          )
        : p.brightness == Brightness.light &&
                preset == AppThemePreset.lightMode
            ? baseScheme.copyWith(
                primary: const Color(0xFF174253),
                onPrimary: Colors.white,
                primaryContainer: const Color(0xFFF0DED3),
                onPrimaryContainer: const Color(0xFF442515),
                secondary: const Color(0xFF76566F),
                onSecondary: Colors.white,
                secondaryContainer: const Color(0xFFEADDE7),
                onSecondaryContainer: const Color(0xFF382638),
                tertiary: const Color(0xFF805B18),
                onTertiary: Colors.white,
                tertiaryContainer: const Color(0xFFF4E3BD),
                onTertiaryContainer: const Color(0xFF382707),
                error: const Color(0xFFB3261E),
                onError: Colors.white,
                errorContainer: const Color(0xFFF9DEDC),
                onErrorContainer: const Color(0xFF410E0B),
                surface: const Color(0xFFFFFFFF),
                onSurface: const Color(0xFF24363A),
                surfaceDim: const Color(0xFFE4EBE8),
                surfaceBright: const Color(0xFFFFFFFF),
                surfaceContainerLowest: const Color(0xFFFFFFFF),
                surfaceContainerLow: const Color(0xFFF2F3F1),
                surfaceContainer: const Color(0xFFE4EBE8),
                surfaceContainerHigh: const Color(0xFFD8E2DE),
                surfaceContainerHighest: const Color(0xFFCFDAD5),
                onSurfaceVariant: const Color(0xFF657773),
                outline: const Color(0xFFA7B8B2),
                outlineVariant: const Color(0xFFC5D1CC),
                inverseSurface: const Color(0xFF243337),
                onInverseSurface: const Color(0xFFE8F0F1),
                inversePrimary: const Color(0xFF174253),
                scrim: Colors.black,
                shadow: Colors.black,
                surfaceTint: const Color(0xFF174253),
              )
            : baseScheme;

    // Shared 15% primary tint for icon containers and other primary-container surfaces.
    // Deriving it from the active preset keeps the color consistent across themes.
    final scheme = presetScheme.copyWith(
      primary: activePrimary,
      onPrimary: activeOnPrimary,
      primaryContainer: activePrimaryContainer,
      onPrimaryContainer: activeOnPrimaryContainer,
      secondary: activePrimary,
      onSecondary: activeOnPrimary,
      secondaryContainer: activePrimaryContainer,
      onSecondaryContainer: activeOnPrimaryContainer,
      surfaceTint: activePrimary,
      inversePrimary: selectedAccent,
    );

    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(13),
      borderSide: BorderSide(color: p.outline),
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: fontFamily,
      colorScheme: scheme,
      brightness: p.brightness,
      scaffoldBackgroundColor: p.background,
      canvasColor: p.surface,
      cardColor: p.surface,
      dividerColor: p.outline.withOpacity(.55),
      hintColor: p.muted,
      extensions: <ThemeExtension<dynamic>>[
        FinanceThemeColors(
          income: p.income, expense: p.expense, warning: p.warning,
          success: p.success, muted: p.muted,
          subtleSurface: p.surfaceContainer, cardBorder: p.outline,
        ),
      ],
      appBarTheme: AppBarTheme(
        titleSpacing: AppPagePadding.defaultHorizontal,
        backgroundColor: p.surface, foregroundColor: p.text,
        surfaceTintColor: Colors.transparent, elevation: 0,
        centerTitle: false, iconTheme: IconThemeData(color: activePrimary),
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: p.brightness == Brightness.dark ? Brightness.light : Brightness.dark,
          systemNavigationBarColor: p.background,
          systemNavigationBarIconBrightness: p.brightness == Brightness.dark ? Brightness.light : Brightness.dark,
        ),
        titleTextStyle: TextStyle(color: p.text, fontSize: 20,
          fontWeight: FontWeight.w700, fontFamily: fontFamily),
      ),
      cardTheme: CardThemeData(
        color: p.surface, surfaceTintColor: Colors.transparent,
        shadowColor: Colors.black.withOpacity(p.brightness == Brightness.dark ? .16 : .045),
        elevation: p.brightness == Brightness.dark ? 0 : 1.2,
        margin: const EdgeInsets.symmetric(vertical: 5),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: p.outline.withOpacity(.45)),
        ),
      ),
      textTheme: Typography.material2021().black.apply(
        bodyColor: p.text, displayColor: p.text, fontFamily: fontFamily,
      ),
      iconTheme: IconThemeData(color: activePrimary),
      listTileTheme: ListTileThemeData(
        iconColor: activePrimary, textColor: p.text,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
        shape: shape,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.surfaceContainer,
        selectedColor: activePrimary.withOpacity(.18),
        side: BorderSide(color: p.outline.withOpacity(.65)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        labelStyle: TextStyle(color: p.text, fontWeight: FontWeight.w600),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true, fillColor: p.input,
        border: border, enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: BorderSide(color: activePrimary, width: 1.7),
        ),
        labelStyle: TextStyle(color: p.muted),
        hintStyle: TextStyle(color: p.muted),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surface, modalBackgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(BottomSheet.sheetRadius)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface, surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(color: p.text, fontSize: 20,
          fontWeight: FontWeight.w700, fontFamily: fontFamily),
        contentTextStyle: TextStyle(color: p.text, fontFamily: fontFamily),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.surface, surfaceTintColor: Colors.transparent,
        textStyle: TextStyle(color: p.text, fontFamily: fontFamily),
      ),
      drawerTheme: DrawerThemeData(backgroundColor: p.surface),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.surface,
        indicatorColor: activePrimary.withOpacity(.14),
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStatePropertyAll(
          TextStyle(color: p.text, fontSize: 11, fontWeight: FontWeight.w600),
        ),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: p.surface, selectedItemColor: activePrimary,
        unselectedItemColor: p.muted, type: BottomNavigationBarType.fixed,
        elevation: 0,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: activePrimary, unselectedLabelColor: p.muted,
        indicatorColor: activePrimary,
      ),
      switchTheme: SwitchThemeData(
        thumbIcon: WidgetStateProperty.resolveWith<Icon?>((states) =>
          states.contains(WidgetState.selected)
              ? const Icon(Icons.check, size: 14)
              : null),
        thumbColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected) ? activeOnPrimary : p.muted),
        trackColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected) ? activePrimary : p.surfaceContainer),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected) ? activePrimary : Colors.transparent),
        checkColor: WidgetStatePropertyAll(activeOnPrimary),
        side: BorderSide(color: p.outline),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStatePropertyAll(activePrimary),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: activePrimary, foregroundColor: activeOnPrimary,
          disabledBackgroundColor: p.surfaceContainer,
          disabledForegroundColor: p.muted,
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
        backgroundColor: p.surfaceContainer, contentTextStyle: TextStyle(color: p.text),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: activePrimary, linearTrackColor: p.surfaceContainer,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: p.text, borderRadius: BorderRadius.circular(8)),
        textStyle: TextStyle(color: p.surface),
      ),
      dividerTheme: DividerThemeData(color: p.outline.withOpacity(.55), thickness: 1),

    );
  }
}
