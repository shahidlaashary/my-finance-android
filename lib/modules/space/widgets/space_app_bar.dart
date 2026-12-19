import 'package:flutter/material.dart';

/// The shared AppBar component used throughout My Space.
///
/// Each screen keeps ownership of its title, leading control, actions and
/// callbacks. This component centralizes the AppBar type without changing
/// route handling, Navigator stacks, or PageView swipe behaviour.
class SpaceAppBar extends AppBar {
  const SpaceAppBar({
    super.key,
    super.leading,
    super.automaticallyImplyLeading,
    super.title,
    super.actions,
    super.flexibleSpace,
    super.bottom,
    super.elevation,
    super.scrolledUnderElevation,
    super.shadowColor,
    super.surfaceTintColor,
    super.shape,
    super.backgroundColor,
    super.foregroundColor,
    super.iconTheme,
    super.actionsIconTheme,
    super.primary,
    super.centerTitle,
    super.excludeHeaderSemantics,
    super.titleSpacing,
    super.toolbarOpacity,
    super.bottomOpacity,
    super.toolbarHeight,
    super.leadingWidth,
    super.systemOverlayStyle,
    super.toolbarTextStyle,
    super.titleTextStyle,
    super.forceMaterialTransparency,
    super.clipBehavior,
  });
}
