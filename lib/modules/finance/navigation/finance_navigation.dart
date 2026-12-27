import 'package:flutter/material.dart';

/// Returns the app-level navigator used by Workspace page navigation.
/// Finance detail pages therefore cover the tab scaffold and its bottom bar.
NavigatorState financeNavigator(BuildContext context) =>
    Navigator.of(context, rootNavigator: true);
