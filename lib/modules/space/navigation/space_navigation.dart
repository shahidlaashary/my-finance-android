import 'package:flutter/material.dart';

/// Opens a Workspace detail page on the root navigator.
/// This keeps detail routes above the tab navigator and its bottom navigation.
void pushSpacePage(BuildContext context, Widget screen) {
  if (!context.mounted) return;
  Navigator.of(context, rootNavigator: true).push<void>(
    MaterialPageRoute<void>(builder: (_) => screen),
  );
}
