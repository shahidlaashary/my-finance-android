import 'package:flutter/material.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';

/// Shared configuration for Flutter's native modal bottom sheets.
///
/// The native showModalBottomSheet route owns presentation, dragging,
/// dismissal, animation and keyboard-inset animation. This helper only applies
/// the app-wide sizing and optional shared surface/header styling.
abstract final class AppBottomSheet {
  static Future<T?> show<T>({
    required BuildContext context,
    required WidgetBuilder builder,
    double maxHeightFactor = .70,
    double keyboardHeightFactor = .80,
    double cornerRadius = 20,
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
      backgroundColor: useSharedSurface
          ? Colors.transparent
          : backgroundColor,
      barrierColor: barrierColor,
      elevation: elevation,
      shape: shape,
      clipBehavior: clipBehavior,
      constraints: constraints,
      barrierLabel: barrierLabel,
      isDismissible: isDismissible,
      enableDrag: enableDrag,
      showDragHandle: useSharedSurface ? false : showDragHandle,
      builder: (sheetContext) {
        final media = MediaQuery.of(sheetContext);
        final screenHeight = media.size.height;
        final keyboardHeight = media.viewInsets.bottom;
        final availableHeight =
            (screenHeight - keyboardHeight)
                .clamp(0.0, screenHeight)
                .toDouble();
        final maxHeight = keyboardHeight > 0
            ? availableHeight * .80
            : screenHeight * .70;

        Widget content = builder(sheetContext);
        if (!manageKeyboardInsets) {
          content = MediaQuery(
            data: media.copyWith(viewInsets: EdgeInsets.zero),
            child: content,
          );
        }
        content = ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: content,
        );

        if (useSharedSurface) {
          content = Container(
            decoration: BoxDecoration(
              color: backgroundColor == null ||
                      backgroundColor == Colors.transparent
                  ? Theme.of(sheetContext).colorScheme.surface
                  : backgroundColor,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(20),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: content,
          );
        }

        return SafeArea(top: false, child: content);
      },
    );
  }

  /// Standard app-wide sheet header.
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
            AppPagePadding.defaultHorizontal,
            0,
            8,
            0,
          ),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: theme.dividerColor, width: 1),
            ),
          ),
          child: Row(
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
                constraints:
                    const BoxConstraints.tightFor(width: 30, height: 30),
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.close_rounded, size: 24),
              ),
            ],
          ),
        );
      },
    );
  }
}
