import 'package:flutter/foundation.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';

/// Workspace-specific access to the app-wide refresh signal.
/// This intentionally delegates to the existing global controller so
/// Catalog and Industry Partner changes also refresh every subscribed module.
class WorkspaceDataNotifier {
  WorkspaceDataNotifier._();

  static ValueNotifier<int> get revision => AppRefreshController.revision;

  static void notifyChanged() {
    AppRefreshController.notifyChanged();
  }
}
