import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/core/preferences/app_modules_settings_service.dart';

/// Lets the user enable or disable supported top-level app modules.
/// Module availability is persisted by AppModulesSettingsService.
class AppModulesSettingsScreen extends StatefulWidget {
  const AppModulesSettingsScreen({super.key});
  @override
  State<AppModulesSettingsScreen> createState() => _AppModulesSettingsScreenState();
}

class _AppModulesSettingsScreenState extends State<AppModulesSettingsScreen> {
  final AppModulesSettingsService _settings = AppModulesSettingsService.instance;
  late Future<Map<String, bool>> _modulesFuture;

  @override
  void initState() {
    super.initState();
    _modulesFuture = _settings.loadAll();
  }

  Future<void> _setModule(String id, bool enabled) async {
    await _settings.setEnabled(id, enabled);
    if (!mounted) return;
    setState(() => _modulesFuture = _settings.loadAll());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(appText(context, 'App Modules', 'ایپ ماڈیولز'), style: const TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: FutureBuilder<Map<String, bool>>(
        future: _modulesFuture,
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final values = snapshot.data!;
          final modules = [...AppModulesSettingsService.modules]
            ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
          return ListView.builder(
            padding: EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 16, AppPagePadding.defaultHorizontal, 16),
            itemCount: modules.length,
            itemBuilder: (context, index) {
              final module = modules[index];
              final enabled = values[module.id] ?? false;
              return Card(
                margin: const EdgeInsets.only(bottom: 9),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      Container(
                        width: 42, height: 42, alignment: Alignment.center,
                        decoration: BoxDecoration(color: Theme.of(context).colorScheme.primaryContainer, borderRadius: BorderRadius.circular(12)),
                        child: Icon(module.icon, color: Theme.of(context).colorScheme.primary),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Text(appText(context, module.title, module.title),
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700))),
                      Switch(value: enabled, onChanged: (value) => _setModule(module.id, value)),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
