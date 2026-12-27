import 'package:flutter/widgets.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';

/// Shared spacing values for app-level layout surfaces.
abstract final class AppSpacing {
  /// Standard left and right inset, owned by [AppPagePadding].
  static const double pageHorizontal = AppPagePadding.defaultHorizontal;

  /// Standard horizontal page inset when no vertical spacing is needed.
  static const EdgeInsets pageHorizontalInsets =
      AppPagePadding.horizontalInsets;
}
