import 'package:flutter/widgets.dart';

/// Shared spacing values for app-level layout surfaces.
abstract final class AppSpacing {
  /// Standard left and right inset for pages, app bars and bottom navigation.
  static const double pageHorizontal = 12;

  /// Standard horizontal page inset when no vertical spacing is needed.
  static const EdgeInsets pageHorizontalInsets =
      EdgeInsets.symmetric(horizontal: pageHorizontal);
}
