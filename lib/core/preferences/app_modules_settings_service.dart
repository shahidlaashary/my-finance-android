import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Describes one optional top-level module shown in App Modules settings.
class AppModuleDefinition {
  const AppModuleDefinition({required this.id, required this.title, required this.subtitle, required this.icon});
  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
}

/// Persists which top-level app modules are enabled by the user.
///
/// The module catalog is the source of available toggles; [revision] notifies
/// navigation/settings UI when a saved module selection changes.
class AppModulesSettingsService {
  AppModulesSettingsService._();
  static final AppModulesSettingsService instance = AppModulesSettingsService._();
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static const List<AppModuleDefinition> modules = [
    AppModuleDefinition(id: 'workspace', title: 'Workspace', subtitle: 'Manage agreements and documents in one place', icon: Icons.folder_special_outlined),
    AppModuleDefinition(id: 'properties_manager', title: 'Properties Manager', subtitle: 'Manage properties, tenants, contracts and documents', icon: Icons.home_work_outlined),
    AppModuleDefinition(id: 'staff_manager', title: 'Staff Manager', subtitle: 'Manage staff details and related records', icon: Icons.badge_outlined),
    AppModuleDefinition(id: 'stock_manager', title: 'Stock Manager', subtitle: 'Track inventory, purchases and stock levels', icon: Icons.inventory_2_outlined),
    AppModuleDefinition(id: 'vehicle_manager', title: 'Vehicle Manager', subtitle: 'Manage your vehicles and related expenses', icon: Icons.directions_car_filled_rounded),
    AppModuleDefinition(id: 'installment_manager', title: 'Installment Manager', subtitle: 'Track installment plans and payment schedules', icon: Icons.payments_rounded),
    AppModuleDefinition(id: 'committee', title: 'Committee', subtitle: 'Manage committee members and contribution records', icon: Icons.groups_2_outlined),
    AppModuleDefinition(id: 'my_partners', title: 'My Partners', subtitle: 'Manage partners details and shared records', icon: Icons.handshake_outlined),
    AppModuleDefinition(id: 'manage_parties', title: 'Manage Parties', subtitle: 'Manage your parties and contact records', icon: Icons.people_alt_outlined),
  ];

  // Fresh preference namespace: previous module selections are not reused.
  String _key(String id) => 'app_module_fresh_${id}_enabled';

  Future<Map<String, bool>> loadAll() async {
    final preferences = await SharedPreferences.getInstance();
    return {
      for (final module in modules)
        module.id: preferences.getBool(_key(module.id)) ?? true,
    };
  }

  Future<void> setEnabled(String id, bool enabled) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_key(id), enabled);
    revision.value++;
  }
}
