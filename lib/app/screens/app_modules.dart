import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/app/screens/app_settings_screen.dart';
import 'package:my_finance/core/preferences/app_modules_settings_service.dart';
import 'package:my_finance/modules/space/screens/my_space_screen.dart';
import 'package:my_finance/modules/vehicles/screens/vehicles_screen.dart';
import 'package:my_finance/modules/finance/screens/exchange_rates_screen.dart';
import 'package:my_finance/features/recycle_bin/screens/recycle_bin_screen.dart';
import 'package:my_finance/modules/stock/screens/stock_manager_screen.dart';
import 'package:my_finance/modules/staff/screens/staff_screen.dart';
import 'package:my_finance/modules/installments/screens/installments_screen.dart';
import 'package:my_finance/modules/committee/screens/committee_screen.dart';
import 'package:my_finance/modules/partners/screens/my_partners_screen.dart';
import 'package:my_finance/modules/parties/screens/manage_parties_screen.dart';
import 'package:my_finance/modules/properties/screens/properties_screen.dart';

/// Displays enabled top-level modules and routes each module ID to its root screen.
/// Exchange Rates and Recycle Bin remain available independently of module toggles.
class AppModules extends StatelessWidget {
  const AppModules({super.key});

  static const List<AppModuleDefinition> _alwaysAvailable = [
    AppModuleDefinition(id: 'exchange_rates', title: 'Exchange Rates', subtitle: 'View and manage currency exchange rates', icon: Icons.currency_exchange_rounded),
    AppModuleDefinition(id: 'recycle_bin', title: 'Recycle Bin', subtitle: 'Restore deleted records or permanently remove them', icon: Icons.delete_outline_rounded),
  ];

  Widget _screenFor(String id) {
    switch (id) {
      case 'exchange_rates': return const ExchangeRatesScreen();
      case 'recycle_bin': return const RecycleBinScreen();
      case 'workspace': return const MySpaceScreen();
      case 'properties_manager': return const PropertiesScreen();
      case 'staff_manager': return const StaffScreen();
      case 'stock_manager': return const StockManagerScreen();
      case 'vehicle_manager': return const VehiclesScreen();
      case 'installment_manager': return const InstallmentsScreen();
      case 'committee': return const CommitteeScreen();
      case 'my_partners': return const MyPartnersScreen();
      case 'manage_parties': return ManageParties(hideBalances: false, onLoanTap: (_) {});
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
            tooltip: appText(context, 'Settings', 'ترتیبات'),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AppSettingsScreen())),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: ValueListenableBuilder<int>(
        valueListenable: settings.revision,
        builder: (context, _, __) => FutureBuilder<Map<String, bool>>(
          future: settings.loadAll(),
          builder: (context, snapshot) {
            if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
            final enabled = [
              _alwaysAvailable.first,
              ...AppModulesSettingsService.modules.where((m) => snapshot.data![m.id] == true),
              _alwaysAvailable.last,
            ];
            return ListView.builder(
              padding: EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 16, AppPagePadding.defaultHorizontal, 16),
              itemCount: enabled.length,
              itemBuilder: (context, index) {
                final module = enabled[index];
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
