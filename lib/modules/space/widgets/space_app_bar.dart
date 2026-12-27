import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';

/// Shared AppBar used throughout Workspace.
///
/// Spacing is resolved here for every Workspace route:
/// - 16 px when there is no leading/back control.
/// - 6 px when an explicit or automatically implied back control is present.
///
/// Screens continue to own their titles, leading widgets, actions and callbacks.
class SpaceAppBar extends StatelessWidget implements PreferredSizeWidget {
  const SpaceAppBar({
    super.key,
    this.leading,
    this.automaticallyImplyLeading,
    this.title,
    this.actions,
    this.flexibleSpace,
    this.bottom,
    this.elevation,
    this.scrolledUnderElevation,
    this.shadowColor,
    this.surfaceTintColor,
    this.shape,
    this.backgroundColor,
    this.foregroundColor,
    this.iconTheme,
    this.actionsIconTheme,
    this.primary,
    this.centerTitle,
    this.excludeHeaderSemantics,
    this.titleSpacing,
    this.toolbarOpacity,
    this.bottomOpacity,
    this.toolbarHeight,
    this.leadingWidth,
    this.systemOverlayStyle,
    this.toolbarTextStyle,
    this.titleTextStyle,
    this.forceMaterialTransparency,
    this.clipBehavior,
  });

  final Widget? leading;
  final bool? automaticallyImplyLeading;
  final Widget? title;
  final List<Widget>? actions;
  final Widget? flexibleSpace;
  final PreferredSizeWidget? bottom;
  final double? elevation;
  final double? scrolledUnderElevation;
  final Color? shadowColor;
  final Color? surfaceTintColor;
  final ShapeBorder? shape;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final IconThemeData? iconTheme;
  final IconThemeData? actionsIconTheme;
  final bool? primary;
  final bool? centerTitle;
  final bool? excludeHeaderSemantics;
  final double? titleSpacing;
  final double? toolbarOpacity;
  final double? bottomOpacity;
  final double? toolbarHeight;
  final double? leadingWidth;
  final SystemUiOverlayStyle? systemOverlayStyle;
  final TextStyle? toolbarTextStyle;
  final TextStyle? titleTextStyle;
  final bool? forceMaterialTransparency;
  final Clip? clipBehavior;

  @override
  Size get preferredSize => Size.fromHeight(
        (toolbarHeight ?? kToolbarHeight) +
            (bottom?.preferredSize.height ?? 0),
      );

  @override
  Widget build(BuildContext context) {
    final impliesLeading = automaticallyImplyLeading ?? true;
    final hasBackControl = leading != null ||
        (impliesLeading && (ModalRoute.of(context)?.canPop ?? false));

    return AppBar(
      leading: leading,
      automaticallyImplyLeading: automaticallyImplyLeading ?? true,
      title: title,
      actions: actions,
      flexibleSpace: flexibleSpace,
      bottom: bottom,
      elevation: elevation,
      scrolledUnderElevation: scrolledUnderElevation,
      shadowColor: shadowColor,
      surfaceTintColor: surfaceTintColor,
      shape: shape,
      backgroundColor: backgroundColor,
      foregroundColor: foregroundColor,
      iconTheme: iconTheme,
      actionsIconTheme: actionsIconTheme,
      primary: primary ?? true,
      centerTitle: centerTitle,
      excludeHeaderSemantics: excludeHeaderSemantics ?? false,
      titleSpacing: titleSpacing ?? (hasBackControl ? 6 : AppPagePadding.defaultHorizontal),
      toolbarOpacity: toolbarOpacity ?? 1.0,
      bottomOpacity: bottomOpacity ?? 1.0,
      toolbarHeight: toolbarHeight,
      leadingWidth: leadingWidth,
      systemOverlayStyle: systemOverlayStyle,
      toolbarTextStyle: toolbarTextStyle,
      titleTextStyle: titleTextStyle,
      forceMaterialTransparency: forceMaterialTransparency ?? false,
      clipBehavior: clipBehavior ?? Clip.none,
    );
  }
}
