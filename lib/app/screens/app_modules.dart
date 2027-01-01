import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/app/screens/modules_settings.dart';
import 'package:my_finance/app/screens/app_settings_screen.dart';
import 'package:my_finance/core/preferences/app_modules_settings_service.dart';
import 'package:my_finance/modules/space/screens/my_space_screen.dart';
import 'package:my_finance/modules/vehicles/screens/vehicles_screen.dart';
import 'package:my_finance/modules/finance/screens/exchange_rates_screen.dart';
import 'package:my_finance/modules/stock/screens/stock_manager_screen.dart';
import 'package:my_finance/modules/staff/screens/staff_screen.dart';
import 'package:my_finance/modules/installments/screens/installments_screen.dart';
import 'package:my_finance/modules/committee/screens/committee_screen.dart';
import 'package:my_finance/modules/partners/screens/my_partners_screen.dart';
import 'package:my_finance/modules/properties/screens/properties_screen.dart';

/// Displays enabled top-level modules and routes each module ID to its root screen.
/// Exchange Rates remains available independently of module toggles.
class AppModules extends StatelessWidget {
  const AppModules({super.key});

  static const List<AppModuleDefinition> _alwaysAvailable = [
    AppModuleDefinition(id: 'exchange_rates', title: 'Exchange Rates', subtitle: 'View currency exchange rates', icon: Icons.currency_exchange_rounded),
  ];

  Widget _screenFor(String id) {
    switch (id) {
      case 'exchange_rates': return const ExchangeRatesScreen();
      case 'settings': return const AppSettingsScreen();
      case 'workspace': return const MySpaceScreen();
      case 'properties': return const PropertiesScreen();
      case 'staff': return const StaffScreen();
      case 'stock': return const StockManagerScreen();
      case 'vehicles': return const VehiclesScreen();
      case 'installments': return const InstallmentsScreen();
      case 'committee': return const CommitteeScreen();
      case 'my_partners': return const MyPartnersScreen();
      default: return const SizedBox.shrink();
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = AppModulesSettingsService.instance;
    return Scaffold(
      appBar: AppBar(
        title: Text(appText(context, 'App Modules', 'ایپ ماڈیولز'), style: const TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            tooltip: appText(context, 'Manage Modules', 'ماڈیولز منظم کریں'),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ModulesSettings())),
            icon: const Icon(Icons.tune_rounded),
          ),
        ],
      ),
      body: ValueListenableBuilder<int>(
        valueListenable: settings.revision,
        builder: (context, _, __) => FutureBuilder<Map<String, bool>>(
          future: settings.loadAll(),
          builder: (context, snapshot) {
            final values = snapshot.data ?? const <String, bool>{'workspace': true};
            final enabled = [
              _alwaysAvailable.first,
              ...AppModulesSettingsService.modules.where((m) => values[m.id] == true),
            ]..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
            final cards = [
              ...enabled,
              AppModuleDefinition(id: 'settings', title: 'Settings', subtitle: 'Manage app settings and preferences', icon: Icons.settings_outlined),
            ];
            return ListView.builder(
              padding: EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 16, AppPagePadding.defaultHorizontal, 16),
              itemCount: cards.length,
              itemBuilder: (context, index) {
                final module = cards[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: Card(
                    margin: EdgeInsets.zero,
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _screenFor(module.id))),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                        child: Row(
                          children: [
                            Container(
                              width: 42, height: 42,
                              decoration: BoxDecoration(color: Theme.of(context).colorScheme.primaryContainer, borderRadius: BorderRadius.circular(12)),
                              child: Icon(module.icon, color: Theme.of(context).colorScheme.primary),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(appText(context, module.title, module.title), maxLines: 1, overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                                  const SizedBox(height: 2),
                                  Text(appText(context, module.subtitle, module.subtitle), maxLines: 1, overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
