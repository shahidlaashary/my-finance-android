import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/services/workspace_advanced_settings_service.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';

/// Controls existing Partner, Rights and Royalty workflows.
class WorkspaceModuleControlsScreen extends StatefulWidget {
  const WorkspaceModuleControlsScreen({super.key, required this.section});
  final String section;

  @override
  State<WorkspaceModuleControlsScreen> createState() =>
      _WorkspaceModuleControlsScreenState();
}

class _WorkspaceModuleControlsScreenState
    extends State<WorkspaceModuleControlsScreen> {
  final _settings = WorkspaceAdvancedSettingsService();
  bool _loading = true;
  bool _saving = false;
  bool _partnerDuplicateCheck = true;
  bool _partnerRequireEmail = false;
  bool _rightsExclusiveConflictCheck = true;
  double _rightsOwnershipCap = 100;
  double _royaltyDefaultCommission = 0;
  bool _royaltyAutoCommission = true;
  int _royaltyRoundingDecimals = 2;
  double _royaltyMinimumPayout = 0;
  bool _royaltyRequireReference = false;
  String _royaltyReportCurrency = 'All';
  String _royaltyReportPeriod = 'All time';
  final _royaltyMinimumController = TextEditingController(text: '0');

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final values = await Future.wait<Object>([
        _settings.partnerDuplicateCheck,
        _settings.partnerRequireEmail,
        _settings.rightsExclusiveConflictCheck,
        _settings.rightsOwnershipCap,
        _settings.royaltyDefaultCommissionPercent,
        _settings.royaltyAutoCommission,
        _settings.royaltyRoundingDecimals,
        _settings.royaltyMinimumPayout,
        _settings.royaltyRequirePaymentReference,
        _settings.royaltyReportCurrency,
        _settings.royaltyReportPeriod,
      ]);
      if (!mounted) return;
      setState(() {
        _partnerDuplicateCheck = values[0] as bool;
        _partnerRequireEmail = values[1] as bool;
        _rightsExclusiveConflictCheck = values[2] as bool;
        _rightsOwnershipCap = values[3] as double;
        _royaltyDefaultCommission = values[4] as double;
        _royaltyAutoCommission = values[5] as bool;
        _royaltyRoundingDecimals = values[6] as int;
        _royaltyMinimumPayout = values[7] as double;
        _royaltyMinimumController.text = _royaltyMinimumPayout.toStringAsFixed(2);
        _royaltyRequireReference = values[8] as bool;
        _royaltyReportCurrency = values[9] as String;
        _royaltyReportPeriod = values[10] as String;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not load controls: $error')),
      );
    }
  }

  @override
  void dispose() {
    _royaltyMinimumController.dispose();
    super.dispose();
  }

  Future<void> _save(Future<void> Function() action) async {
    setState(() => _saving = true);
    try {
      await action();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save setting: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _card({required String title, required String description, required Widget child}) =>
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 5),
              Text(description, style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              )),
              const SizedBox(height: 10),
              child,
            ],
          ),
        ),
      );

  Widget _switch({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) => SwitchListTile.adaptive(
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: Text(subtitle),
        value: value,
        onChanged: _saving ? null : onChanged,
      );

  @override
  Widget build(BuildContext context) {
    final section = widget.section;
    final title = switch (section) {
      'Partners' => 'Partners Controls',
      'Rights' => 'Rights Controls',
      'Royalties' => 'Royalties Controls',
      _ => 'Workspace Controls',
    };
    return Scaffold(
      appBar: SpaceAppBar(title: Text(title)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                if (section == 'Partners') ...[
                  _card(
                    title: 'Partner Validation',
                    description: 'Apply these checks when creating or editing companies, labels, publishers and distributors.',
                    child: Column(children: [
                      _switch(
                        title: 'Prevent duplicate names',
                        subtitle: 'Block a partner name already used by the same partner type.',
                        value: _partnerDuplicateCheck,
                        onChanged: (value) => setState(() => _partnerDuplicateCheck = value),
                      ),
                      _switch(
                        title: 'Require contact email',
                        subtitle: 'Require an email address for new and edited partner records.',
                        value: _partnerRequireEmail,
                        onChanged: (value) => setState(() => _partnerRequireEmail = value),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _saving ? null : () => _save(() async {
                            await _settings.setPartnerDuplicateCheck(_partnerDuplicateCheck);
                            await _settings.setPartnerRequireEmail(_partnerRequireEmail);
                          }),
                          child: const Text('Save Changes'),
                        ),
                      ),
                    ]),
                  ),
                ] else if (section == 'Rights') ...[
                  _card(
                    title: 'Ownership Limit',
                    description: 'Maximum share allowed for a single ownership entry. Existing records are not modified.',
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Maximum ownership: ${_rightsOwnershipCap.toStringAsFixed(0)}%'),
                      Slider(
                        value: _rightsOwnershipCap,
                        min: 50,
                        max: 100,
                        divisions: 10,
                        label: '${_rightsOwnershipCap.toStringAsFixed(0)}%',
                        onChanged: _saving ? null : (value) => setState(() => _rightsOwnershipCap = value),
                      ),
                      _switch(
                        title: 'Block exclusive licence conflicts',
                        subtitle: 'Prevent overlapping active exclusive licences for the same asset, usage and territory.',
                        value: _rightsExclusiveConflictCheck,
                        onChanged: (value) => setState(() => _rightsExclusiveConflictCheck = value),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _saving ? null : () => _save(() async {
                            await _settings.setRightsOwnershipCap(_rightsOwnershipCap);
                            await _settings.setRightsExclusiveConflictCheck(_rightsExclusiveConflictCheck);
                          }),
                          child: const Text('Save Changes'),
                        ),
                      ),
                    ]),
                  ),
                ] else if (section == 'Royalties') ...[
                  _card(
                    title: 'Calculation & Revenue Split',
                    description: 'Default commission, automatic calculation and rounding precision for new payouts.',
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      _switch(title: 'Auto-calculate commission', subtitle: 'Apply the default percentage to new paid royalty entries.', value: _royaltyAutoCommission, onChanged: (v) => setState(() => _royaltyAutoCommission = v)),
                      Text('Default commission: ${_royaltyDefaultCommission.toStringAsFixed(1)}%'),
                      Text('Recipient share: ${(100 - _royaltyDefaultCommission).toStringAsFixed(1)}%'),
                      Slider(value: _royaltyDefaultCommission, min: 0, max: 30, divisions: 60, label: '${_royaltyDefaultCommission.toStringAsFixed(1)}%', onChanged: _saving ? null : (v) => setState(() => _royaltyDefaultCommission = v)),
                      DropdownButtonFormField<int>(value: _royaltyRoundingDecimals, decoration: const InputDecoration(labelText: 'Rounding precision', border: OutlineInputBorder(), isDense: true), items: [0,1,2,3,4].map((v) => DropdownMenuItem(value: v, child: Text('$v decimal places'))).toList(), onChanged: _saving ? null : (v) { if (v != null) setState(() => _royaltyRoundingDecimals = v); }),
                    ]),
                  ),
                  const SizedBox(height: 10),
                  _card(
                    title: 'Payment Rules',
                    description: 'Minimum net payout and payment reference validation.',
                    child: Column(children: [
                      TextField(controller: _royaltyMinimumController, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Minimum net payout', helperText: '0 disables the threshold.', border: OutlineInputBorder(), isDense: true), onChanged: (v) { final n = double.tryParse(v.trim()); if (n != null && n.isFinite && n >= 0) _royaltyMinimumPayout = n; }),
                      _switch(title: 'Require payment reference', subtitle: 'A reference must be entered before saving a payout.', value: _royaltyRequireReference, onChanged: (v) => setState(() => _royaltyRequireReference = v)),
                    ]),
                  ),
                  const SizedBox(height: 10),
                  _card(
                    title: 'Reporting Defaults',
                    description: 'Initial currency filter and reporting period for royalty reports.',
                    child: Column(children: [
                      TextFormField(key: ValueKey(_royaltyReportCurrency), initialValue: _royaltyReportCurrency, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'Report currency', helperText: 'Use All or a three-letter currency code, e.g. PKR or USD.', border: OutlineInputBorder(), isDense: true), onChanged: (v) => _royaltyReportCurrency = v.trim().isEmpty ? 'All' : v.trim().toUpperCase()),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(value: _royaltyReportPeriod, decoration: const InputDecoration(labelText: 'Default reporting period', border: OutlineInputBorder(), isDense: true), items: const ['All time','30 days','90 days','12 months'].map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(), onChanged: _saving ? null : (v) { if (v != null) setState(() => _royaltyReportPeriod = v); }),
                    ]),
                  ),
                  Align(alignment: Alignment.centerRight, child: TextButton(
                    onPressed: _saving ? null : () => _save(() async {
                      final minimum = double.tryParse(_royaltyMinimumController.text.trim());
                      if (minimum == null || !minimum.isFinite || minimum < 0) throw ArgumentError('Enter a valid minimum payout.');
                      await _settings.setRoyaltyDefaultCommissionPercent(_royaltyDefaultCommission);
                      await _settings.setRoyaltyAutoCommission(_royaltyAutoCommission);
                      await _settings.setRoyaltyRoundingDecimals(_royaltyRoundingDecimals);
                      await _settings.setRoyaltyMinimumPayout(minimum);
                      await _settings.setRoyaltyRequirePaymentReference(_royaltyRequireReference);
                      await _settings.setRoyaltyReportCurrency(_royaltyReportCurrency);
                      await _settings.setRoyaltyReportPeriod(_royaltyReportPeriod);
                    }),
                    child: const Text('Save Changes'),
                  )),
                ],
                if (_saving) const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: LinearProgressIndicator(),
                ),
              ],
            ),
    );
  }
}
