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
      ]);
      if (!mounted) return;
      setState(() {
        _partnerDuplicateCheck = values[0] as bool;
        _partnerRequireEmail = values[1] as bool;
        _rightsExclusiveConflictCheck = values[2] as bool;
        _rightsOwnershipCap = values[3] as double;
        _royaltyDefaultCommission = values[4] as double;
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
                    title: 'Default Payment Commission',
                    description: 'Automatically prefill the commission amount on new paid royalty entries. You can still edit it before saving.',
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Default commission: ${_royaltyDefaultCommission.toStringAsFixed(1)}%'),
                      Slider(
                        value: _royaltyDefaultCommission,
                        min: 0,
                        max: 30,
                        divisions: 60,
                        label: '${_royaltyDefaultCommission.toStringAsFixed(1)}%',
                        onChanged: _saving ? null : (value) => setState(() => _royaltyDefaultCommission = value),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _saving ? null : () => _save(
                            () => _settings.setRoyaltyDefaultCommissionPercent(_royaltyDefaultCommission),
                          ),
                          child: const Text('Save Changes'),
                        ),
                      ),
                    ]),
                  ),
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
