import 'package:flutter/material.dart';
import 'package:my_finance/core/preferences/general_preferences.dart';

import 'package:my_finance/core/localization/app_text.dart';
/// Date, number, wallet selection aur privacy jaisi general preferences ki screen.
class GeneralAppPreferencesScreen extends StatefulWidget {
  const GeneralAppPreferencesScreen({super.key});

  @override
  State<GeneralAppPreferencesScreen> createState() => _GeneralAppPreferencesScreenState();
}

class _GeneralAppPreferencesScreenState extends State<GeneralAppPreferencesScreen> {
  final _preferences = GeneralPreferences.instance;
  bool _loading = true;
  String _dateFormat = 'dd/MM/yyyy';
  String _weekStart = 'Monday';
  String _numberFormat = '1,234.56';
  String _defaultDate = 'Today';
  bool _rememberWallet = true;
  bool _deleteConfirmation = true;
  bool _hideBalances = false;
  bool _hapticFeedback = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Saved general preferences load karke controls ki initial values set karta hai.
  Future<void> _load() async {
    final values = await Future.wait<Object>([
      _preferences.dateFormat, _preferences.weekStart, _preferences.numberFormat,
      _preferences.defaultDate, _preferences.rememberWallet,
      _preferences.deleteConfirmation, _preferences.hideBalances,
      _preferences.hapticFeedback,
    ]);
    if (values[3] != 'Today') await _preferences.setDefaultDate('Today');
    if (!mounted) return;
    setState(() {
      _dateFormat = values[0] as String;
      _weekStart = values[1] as String;
      _numberFormat = values[2] as String;
      _defaultDate = 'Today';
      _rememberWallet = values[4] as bool;
      _deleteConfirmation = values[5] as bool;
      _hideBalances = values[6] as bool;
      _hapticFeedback = values[7] as bool;
      _loading = false;
    });
  }

  Future<void> _save(Future<void> Function() action) async {
    await action();
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(appText(context, "Preference saved", "Preference saved"))),
    );
  }

  Widget _choice(String title, String subtitle, IconData icon, String value,
      List<String> options, ValueChanged<String> onChanged) {
    return Card(
      elevation: 1,
      margin: const EdgeInsets.only(bottom: 7),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
      minTileHeight: 72,
      contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 1),
      leading: Icon(icon, color: Theme.of(context).colorScheme.primary, size: 23),
      title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: DropdownButton<String>(
        value: value,
        underline: const SizedBox.shrink(),
        items: options.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
        onChanged: (v) { if (v != null) { setState(() {}); onChanged(v); } },
      ),
    ));
  }

  Widget _toggle(String title, String subtitle, IconData icon, bool value,
      ValueChanged<bool> onChanged) => Card(
        elevation: 1,
        margin: const EdgeInsets.only(bottom: 7),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        clipBehavior: Clip.antiAlias,
        child: SwitchListTile(
          thumbIcon: MaterialStateProperty.resolveWith<Icon?>((states) =>
            states.contains(MaterialState.selected)
                ? const Icon(Icons.check, size: 14)
                : null),
          minTileHeight: 72,
          contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 1),
          secondary: Icon(icon, color: Theme.of(context).colorScheme.primary, size: 23),
          title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          subtitle: Text(subtitle, style: const TextStyle(fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
          value: value,
          onChanged: onChanged,
        ),
      );

  Widget _defaultDateTile() => Card(
    elevation: 1,
    margin: const EdgeInsets.only(bottom: 7),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    clipBehavior: Clip.antiAlias,
    child: ListTile(
    minTileHeight: 72,
    contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 1),
    leading: Icon(Icons.event, color: Theme.of(context).colorScheme.primary, size: 23),
    title: const Text('Default Transaction Date', maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
    subtitle: const Text('Set the date used for new transactions',
      maxLines: 1, overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 12)),
    trailing: DropdownButton<String>(
      value: _defaultDate,
      underline: const SizedBox.shrink(),
      items: const [DropdownMenuItem(value: 'Today', child: Text('Today'))],
      onChanged: (value) {
        if (value != null) {
          setState(() => _defaultDate = value);
          _save(() => _preferences.setDefaultDate(value));
        }
      },
    ),
  ));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          appText(context, 'General App Preferences', 'ایپ کی عمومی ترجیحات'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: _loading ? Center(child: CircularProgressIndicator()) : ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _choice('Date Format', 'Choose how dates appear', Icons.calendar_month, _dateFormat,
            const ['dd/MM/yyyy','MM/dd/yyyy','yyyy-MM-dd'], (v) { setState(() => _dateFormat=v); _save(() => _preferences.setDateFormat(v)); }),
          _choice('First Day of Week', 'Calendar week starts on', Icons.calendar_view_week, _weekStart,
            const ['Monday','Sunday'], (v) { setState(() => _weekStart=v); _save(() => _preferences.setWeekStart(v)); }),
          _choice('Number Format', 'Choose decimal and grouping style', Icons.numbers, _numberFormat,
            const ['1,234.56','1.234,56'], (v) { setState(() => _numberFormat=v); _save(() => _preferences.setNumberFormat(v)); }),
          _toggle('Remember Last Wallet', 'Preselect the wallet used last time', Icons.account_balance_wallet_outlined, _rememberWallet,
            (v) { setState(() => _rememberWallet=v); _save(() => _preferences.setRememberWallet(v)); }),
          _defaultDateTile(),
          _toggle('Delete Confirmation', 'Ask before deleting records', Icons.delete_outline, _deleteConfirmation,
            (v) { setState(() => _deleteConfirmation=v); _save(() => _preferences.setDeleteConfirmation(v)); }),
          _toggle('Hide Balances', 'Hide financial amounts in the app', Icons.visibility_off_outlined, _hideBalances,
            (v) { setState(() => _hideBalances=v); _save(() => _preferences.setHideBalances(v)); }),
          _toggle('Haptic Feedback', 'Vibration feedback for supported actions', Icons.vibration, _hapticFeedback,
            (v) { setState(() => _hapticFeedback=v); _save(() => _preferences.setHapticFeedback(v)); }),
          SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async { await _preferences.reset(); await _load(); },
            icon: const Icon(Icons.restart_alt), label: Text(appText(context, 'Reset Preferences', 'ترجیحات بحال کریں')),
          ),
          Padding(padding: EdgeInsets.only(top: 8), child: Text(appText(context, "Resetting preferences does not delete wallets, transactions, or other financial records.", "Resetting preferences does not delete wallets, transactions, or other financial records."),
            textAlign: TextAlign.center, style: TextStyle(fontSize: 12),
          )),
        ],
      ),
    );
  }
}
