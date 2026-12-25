import 'package:flutter/material.dart';

/// Contract for Workspace sections hosted inside the shared tab navigator.
/// Sections expose their initial route and shared AppBar/action configuration.
abstract interface class SpaceSectionHost {
  String get initialPage;
  bool get showAppBar;
  String? get initialAction;
  Map<String, Object?>? get initialSearchResult;
  ValueChanged<String>? get onPageChanged;
}
