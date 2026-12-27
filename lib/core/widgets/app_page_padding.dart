import 'package:flutter/material.dart';

/// Shared outer horizontal spacing for page content.
class AppPagePadding extends StatelessWidget {
  const AppPagePadding({
    super.key,
    required this.child,
    this.horizontal = defaultHorizontal,
    this.vertical = 0,
  });

  static const double defaultHorizontal = 12;
  static const EdgeInsets horizontalInsets =
      EdgeInsets.symmetric(horizontal: defaultHorizontal);

  final Widget child;
  final double horizontal;
  final double vertical;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.symmetric(
          horizontal: horizontal,
          vertical: vertical,
        ),
        child: child,
      );

  /// Use for scrollable widgets that accept an EdgeInsets padding value.
  static EdgeInsets insets({double top = 0, double bottom = 0}) =>
      EdgeInsets.fromLTRB(defaultHorizontal, top, defaultHorizontal, bottom);
}
