import 'package:flutter/material.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';

/// One shared shell for modal form sheets across app modules.
/// Shared modal shell for add/edit forms across feature modules.
///
/// Centralizes sheet sizing, keyboard insets and presentation so individual
/// forms only define their own content and validation behavior.
class AppFormSheet extends StatelessWidget {
  const AppFormSheet({
    super.key,
    required this.child,
    this.maxHeightFactor = .70,
    this.keyboardHeightFactor = .80,
    this.cornerRadius = 24,
    this.backgroundColor,
    this.manageKeyboardInsets = true,
  });

  final Widget child;
  final double maxHeightFactor;
  final double keyboardHeightFactor;
  final double cornerRadius;
  final Color? backgroundColor;
  final bool manageKeyboardInsets;

  static Future<T?> show<T>({
    required BuildContext context,
    required WidgetBuilder builder,
    double maxHeightFactor = .70,
    double keyboardHeightFactor = .80,
    double cornerRadius = 24,
    Color? backgroundColor,
    bool manageKeyboardInsets = true,
    bool isScrollControlled = true,
    bool useSafeArea = true,
    bool showDragHandle = false,
    bool isDismissible = true,
    bool enableDrag = true,
    double? elevation,
    bool useRootNavigator = true,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      useRootNavigator: useRootNavigator,
      isScrollControlled: true,
      useSafeArea: useSafeArea,
      showDragHandle: false,
      isDismissible: isDismissible,
      enableDrag: enableDrag,
      elevation: elevation,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => AppFormSheet(
        maxHeightFactor: maxHeightFactor,
        keyboardHeightFactor: keyboardHeightFactor,
        cornerRadius: cornerRadius,
        backgroundColor: backgroundColor == Colors.transparent ? null : backgroundColor,
        manageKeyboardInsets: manageKeyboardInsets,
        child: builder(sheetContext),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final keyboardHeight = MediaQuery.viewInsetsOf(context).bottom;
    // Sheet geometry is app-wide; per-form constructor values are retained
    // only for source compatibility and do not create screen-specific layouts.
    const sheetMaxHeightFactor = .70;
    const sheetKeyboardHeightFactor = .80;
    const sheetCornerRadius = 20.0;
    // Keyboard insets are owned by the shared sheet. Legacy forms that still
    // contain their own inset padding receive a zero viewInsets MediaQuery so
    // they cannot apply the same keyboard offset a second time.
    final availableHeight =
        (screenHeight - keyboardHeight).clamp(0.0, screenHeight).toDouble();
    final maxHeight = keyboardHeight > 0
        ? availableHeight * sheetKeyboardHeightFactor
        : screenHeight * sheetMaxHeightFactor;

    final sheetChild = manageKeyboardInsets
        ? child
        : MediaQuery(
            data: MediaQuery.of(context).copyWith(viewInsets: EdgeInsets.zero),
            child: child,
          );

    return AnimatedPadding(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: keyboardHeight),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Container(
            decoration: BoxDecoration(
              color: backgroundColor ?? Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(sheetCornerRadius),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: sheetChild,
          ),
        ),
      ),
    );
  }
}


/// Shared entry point for every modal bottom sheet in the app.
/// Content keeps its natural height and is capped by [AppFormSheet]'s
/// app-wide limits, including when the keyboard is visible.
class AppBottomSheet {
  static Future<T?> show<T>({
    required BuildContext context,
    required WidgetBuilder builder,
    bool isScrollControlled = true,
    bool useSafeArea = true,
    Color? backgroundColor,
    Color? barrierColor,
    double? elevation,
    ShapeBorder? shape,
    Clip? clipBehavior,
    BoxConstraints? constraints,
    String? barrierLabel,
    bool isDismissible = true,
    bool enableDrag = true,
    bool showDragHandle = false,
    bool useRootNavigator = true,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      useRootNavigator: useRootNavigator,
      isScrollControlled: true,
      useSafeArea: useSafeArea,
      backgroundColor: backgroundColor,
      barrierColor: barrierColor,
      elevation: elevation,
      shape: shape,
      clipBehavior: clipBehavior,
      isDismissible: isDismissible,
      enableDrag: enableDrag,
      showDragHandle: showDragHandle,
      barrierLabel: barrierLabel,
      builder: (sheetContext) => _AppBottomSheetLayout(
        child: builder(sheetContext),
      ),
    );
  }
}


/// Applies the shared height and keyboard limits without changing the
/// individual sheet's existing surface, shape, or content layout.
class _AppBottomSheetLayout extends StatelessWidget {
  const _AppBottomSheetLayout({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final keyboardHeight = MediaQuery.viewInsetsOf(context).bottom;
    final availableHeight =
        (screenHeight - keyboardHeight).clamp(0.0, screenHeight).toDouble();
    final maxHeight = keyboardHeight > 0
        ? availableHeight * .80
        : screenHeight * .70;

    return AnimatedPadding(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: keyboardHeight),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: child,
        ),
      ),
    );
  }
}

/// Shared title row for every form sheet.
class AppFormSheetHeader extends StatelessWidget {
  const AppFormSheetHeader({
    super.key,
    required this.title,
    required this.onClose,
    this.leading,
    this.actions,
    this.height = 44,
    this.titleStyle,
    this.padding = const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 0, AppPagePadding.defaultHorizontal, 0),
    this.closeTooltip = 'Close',
    this.showDragHandle = false,
  });

  final String title;
  final VoidCallback? onClose;
  final Widget? leading;
  final List<Widget>? actions;
  final double height;
  final TextStyle? titleStyle;
  final EdgeInsetsGeometry padding;
  final String closeTooltip;
  final bool showDragHandle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: theme.dividerColor, width: 1),
        ),
      ),
      height: height,
      padding: padding,
      child: Stack(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 4)],
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              if (actions != null) ...actions!,
              IconButton(
                tooltip: closeTooltip,
                onPressed: onClose,
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(width: 30, height: 30),
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.close_rounded, size: 24),
              ),
            ],
          ),
          if (showDragHandle)
            Positioned(
              top: 6,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  width: 36,
                  height: 2,
                  decoration: BoxDecoration(
                    color: theme.dividerColor,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

