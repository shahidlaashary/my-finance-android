import 'package:flutter/material.dart';

/// One shared shell for modal form sheets across app modules.
class AppFormSheet extends StatelessWidget {
  const AppFormSheet({
    super.key,
    required this.child,
    this.maxHeightFactor = .80,
    this.keyboardHeightFactor = .95,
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
    double maxHeightFactor = .80,
    double keyboardHeightFactor = .95,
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
      isScrollControlled: isScrollControlled,
      useSafeArea: useSafeArea,
      showDragHandle: showDragHandle,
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
    final maxHeight = manageKeyboardInsets && keyboardHeight > 0
        ? (screenHeight - keyboardHeight).clamp(220.0, screenHeight).toDouble() *
            keyboardHeightFactor
        : screenHeight * maxHeightFactor;

    return AnimatedPadding(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: manageKeyboardInsets ? keyboardHeight : 0),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Container(
            decoration: BoxDecoration(
              color: backgroundColor ?? Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(cornerRadius),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: child,
          ),
        ),
      ),
    );
  }
}
