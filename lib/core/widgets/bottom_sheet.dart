import 'package:flutter/material.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';

/// The single app-wide bottom-sheet entry point, layout and header system.
class BottomSheet extends StatelessWidget {
  const BottomSheet._({
    required this.child,
    required this.useSharedSurface,
    required this.manageKeyboardInsets,
    this.backgroundColor,
    this.cornerRadius = 20,
  });

  final Widget child;
  final bool useSharedSurface;
  final bool manageKeyboardInsets;
  final Color? backgroundColor;
  final double cornerRadius;

  /// Opens any app bottom sheet (forms, selectors, pickers, menus and details).
  /// All sheets share the same height, keyboard and safe-area behavior.
  static Future<T?> show<T>({
    required BuildContext context,
    required WidgetBuilder builder,
    double maxHeightFactor = .70,
    double keyboardHeightFactor = .80,
    double cornerRadius = 24,
    Color? backgroundColor,
    Color? barrierColor,
    double? elevation,
    ShapeBorder? shape,
    Clip? clipBehavior,
    BoxConstraints? constraints,
    String? barrierLabel,
    bool manageKeyboardInsets = true,
    bool useSharedSurface = false,
    bool isScrollControlled = true,
    bool useSafeArea = true,
    bool showDragHandle = false,
    bool isDismissible = true,
    bool enableDrag = true,
    bool useRootNavigator = true,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      useRootNavigator: useRootNavigator,
      isScrollControlled: true,
      useSafeArea: useSafeArea,
      backgroundColor: useSharedSurface ? Colors.transparent : backgroundColor,
      barrierColor: barrierColor,
      elevation: elevation,
      shape: shape,
      clipBehavior: clipBehavior,
      constraints: constraints,
      barrierLabel: barrierLabel,
      isDismissible: isDismissible,
      enableDrag: enableDrag,
      showDragHandle: showDragHandle,
      builder: (sheetContext) => BottomSheet._(
        child: builder(sheetContext),
        useSharedSurface: useSharedSurface,
        manageKeyboardInsets: manageKeyboardInsets,
        backgroundColor: backgroundColor == Colors.transparent ? null : backgroundColor,
        cornerRadius: 20,
      ),
    );
  }

  /// Builds the standard sheet title row from the shared BottomSheet system.
  /// Legacy sizing/style arguments are accepted but the app-wide values win.
  static Widget header({
    Key? key,
    required String title,
    required VoidCallback? onClose,
    Widget? leading,
    List<Widget>? actions,
    double height = 44,
    TextStyle? titleStyle,
    EdgeInsetsGeometry? padding,
    String closeTooltip = 'Close',
    bool showDragHandle = false,
  }) {
    return Builder(
      builder: (context) {
        final theme = Theme.of(context);
        return Container(
          key: key,
          height: 44,
          padding: const EdgeInsets.fromLTRB(
            AppPagePadding.defaultHorizontal, 0,
            AppPagePadding.defaultHorizontal, 0,
          ),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: theme.dividerColor, width: 1),
            ),
          ),
          child: Stack(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (leading != null) ...[leading, const SizedBox(width: 4)],
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  if (actions != null) ...actions,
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
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final keyboardHeight = MediaQuery.viewInsetsOf(context).bottom;
    final availableHeight =
        (screenHeight - keyboardHeight).clamp(0.0, screenHeight).toDouble();
    final maxHeight = keyboardHeight > 0
        ? availableHeight * .80
        : screenHeight * .70;

    final sheetChild = manageKeyboardInsets
        ? child
        : MediaQuery(
            data: MediaQuery.of(context).copyWith(viewInsets: EdgeInsets.zero),
            child: child,
          );

    Widget content = ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: useSharedSurface
          ? Container(
              decoration: BoxDecoration(
                color: backgroundColor ?? Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(cornerRadius),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: sheetChild,
            )
          : sheetChild,
    );

    return AnimatedPadding(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: keyboardHeight),
      child: SafeArea(top: false, child: content),
    );
  }
}
