import 'package:flutter/foundation.dart';

/// Broadcasts successful Workspace data mutations to every interested page
/// and open form. Consumers reload their own relevant data from the database.
class WorkspaceDataNotifier {
  WorkspaceDataNotifier._();

  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static void notifyChanged() {
    revision.value++;
  }
}
