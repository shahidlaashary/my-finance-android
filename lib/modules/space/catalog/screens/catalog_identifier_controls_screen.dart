import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/catalog/services/catalog_service.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';

class CatalogIdentifierControlsScreen extends StatefulWidget {
  const CatalogIdentifierControlsScreen({super.key});

  @override
  State<CatalogIdentifierControlsScreen> createState() =>
      _CatalogIdentifierControlsScreenState();
}

class _CatalogIdentifierControlsScreenState
    extends State<CatalogIdentifierControlsScreen> {
  final _service = CatalogService();
  final _isrcPrefix = TextEditingController();
  final _isrcNext = TextEditingController(text: '1');
  final _upcPrefix = TextEditingController();
  final _upcNext = TextEditingController(text: '1');

  bool _loading = true;
  bool _savingIsrc = false;
  bool _savingUpc = false;
  bool _isrcOfficialEnabled = false;
  bool _upcOfficialEnabled = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final isrc = await _service.releaseTrackIsrcSettings();
      final upc = await _service.upcGenerationSettings();
      if (!mounted) return;
      _isrcPrefix.text = isrc['prefix']?.toString() ?? '';
      _isrcNext.text = isrc['nextSerial']?.toString() ?? '1';
      _isrcOfficialEnabled = isrc['officialEnabled'] as bool? ?? false;
      _upcPrefix.text = upc['prefix']?.toString() ?? '';
      _upcNext.text = upc['nextSerial']?.toString() ?? '1';
      _upcOfficialEnabled = upc['officialEnabled'] as bool? ?? false;
      setState(() => _loading = false);
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not load identifier settings: $error')),
      );
    }
  }

  Future<void> _saveIsrc() async {
    final prefix = _isrcPrefix.text.trim().toUpperCase();
    final serial = int.tryParse(_isrcNext.text.trim());
    if (_isrcOfficialEnabled &&
        (!RegExp(r'^[A-Z]{2}[A-Z0-9]{3}$').hasMatch(prefix) ||
            serial == null || serial < 1 || serial > 99999)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter your assigned five-character ISRC registrant prefix and a sequence from 1 to 99999.')),
      );
      return;
    }
    setState(() => _savingIsrc = true);
    try {
      await _service.saveReleaseTrackIsrcSettings(
        prefix: prefix,
        nextSerial: serial ?? 1,
        officialEnabled: _isrcOfficialEnabled,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Official ISRC settings saved.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save ISRC settings: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _savingIsrc = false);
    }
  }

  Future<void> _saveUpc() async {
    final prefix = _upcPrefix.text.trim();
    final serial = int.tryParse(_upcNext.text.trim());
    if (_upcOfficialEnabled &&
        (!RegExp(r'^[0-9]{6,10})) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter your assigned 6–10 digit GS1 company prefix and a valid item sequence for that prefix length.')),
      );
      return;
    }
    setState(() => _savingUpc = true);
    try {
      await _service.saveUpcGenerationSettings(
        prefix: prefix,
        nextSerial: serial ?? 1,
        officialEnabled: _upcOfficialEnabled,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Official UPC settings saved.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save UPC settings: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _savingUpc = false);
    }
  }

  @override
  void dispose() {
    _isrcPrefix.dispose();
    _isrcNext.dispose();
    _upcPrefix.dispose();
    _upcNext.dispose();
    super.dispose();
  }

  Widget _sectionCard({
    required String title,
    required List<Widget> children,
  }) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const SpaceAppBar(title: Text('Identifiers')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: [
                  _sectionCard(
                    title: 'Official ISRC',
                    children: [
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Enable Official ISRC'),
                        subtitle: const Text('Automatically assigns ISRCs to tracks when a valid official prefix and sequence are configured.'),
                        value: _isrcOfficialEnabled,
                        onChanged: _savingIsrc
                            ? null
                            : (value) => setState(() => _isrcOfficialEnabled = value),
                      ),
                      TextField(
                        controller: _isrcPrefix,
                        enabled: _isrcOfficialEnabled,
                        textCapitalization: TextCapitalization.characters,
                        maxLength: 5,
                        decoration: const InputDecoration(
                          labelText: 'Assigned ISRC Registrant Prefix',
                          helperText: 'Use only the prefix officially assigned to your organization.',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      TextField(
                        controller: _isrcNext,
                        enabled: _isrcOfficialEnabled,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Next ISRC Sequence',
                          helperText: 'Five-digit designation sequence for future tracks.',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text('When disabled or not configured, ISRC remains optional and can be entered manually on the Release form. The app does not issue official registrant prefixes.'),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _savingIsrc ? null : _saveIsrc,
                          child: _savingIsrc
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Text('Save Official ISRC Settings'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _sectionCard(
                    title: 'Official UPC',
                    children: [
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Enable Official UPC'),
                        subtitle: const Text('Automatically assigns a UPC-A to new releases when a valid GS1 prefix and sequence are configured.'),
                        value: _upcOfficialEnabled,
                        onChanged: _savingUpc
                            ? null
                            : (value) => setState(() => _upcOfficialEnabled = value),
                      ),
                      TextField(
                        controller: _upcPrefix,
                        enabled: _upcOfficialEnabled,
                        keyboardType: TextInputType.number,
                        maxLength: 10,
                        decoration: const InputDecoration(
                          labelText: 'Assigned GS1 Company Prefix',
                          helperText: 'Use the 6–10 digit company prefix officially assigned by GS1. The remaining UPC-A digits are reserved for the item reference and check digit.',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      TextField(
                        controller: _upcNext,
                        enabled: _upcOfficialEnabled,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Next UPC Item Sequence',
                          helperText: 'Five-digit item reference; the UPC-A check digit is calculated automatically.',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text('When disabled or not configured, UPC remains optional and can be entered manually on the Release form. The app does not issue GS1 company prefixes.'),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _savingUpc ? null : _saveUpc,
                          child: _savingUpc
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Text('Save Official UPC Settings'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
      );
}
).hasMatch(prefix) ||
            serial == null || serial < 1 ||
            serial > (int.parse('1' + List.filled(11 - prefix.length, '0').join()) - 1))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter your assigned six-digit GS1 company prefix and a sequence from 1 to 99999.')),
      );
      return;
    }
    setState(() => _savingUpc = true);
    try {
      await _service.saveUpcGenerationSettings(
        prefix: prefix,
        nextSerial: serial ?? 1,
        officialEnabled: _upcOfficialEnabled,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Official UPC settings saved.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save UPC settings: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _savingUpc = false);
    }
  }

  @override
  void dispose() {
    _isrcPrefix.dispose();
    _isrcNext.dispose();
    _upcPrefix.dispose();
    _upcNext.dispose();
    super.dispose();
  }

  Widget _sectionCard({
    required String title,
    required List<Widget> children,
  }) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const SpaceAppBar(title: Text('Identifiers')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: [
                  _sectionCard(
                    title: 'Official ISRC',
                    children: [
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Enable Official ISRC'),
                        subtitle: const Text('Automatically assigns ISRCs to tracks when a valid official prefix and sequence are configured.'),
                        value: _isrcOfficialEnabled,
                        onChanged: _savingIsrc
                            ? null
                            : (value) => setState(() => _isrcOfficialEnabled = value),
                      ),
                      TextField(
                        controller: _isrcPrefix,
                        enabled: _isrcOfficialEnabled,
                        textCapitalization: TextCapitalization.characters,
                        maxLength: 5,
                        decoration: const InputDecoration(
                          labelText: 'Assigned ISRC Registrant Prefix',
                          helperText: 'Use only the prefix officially assigned to your organization.',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      TextField(
                        controller: _isrcNext,
                        enabled: _isrcOfficialEnabled,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Next ISRC Sequence',
                          helperText: 'Five-digit designation sequence for future tracks.',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text('When disabled or not configured, ISRC remains optional and can be entered manually on the Release form. The app does not issue official registrant prefixes.'),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _savingIsrc ? null : _saveIsrc,
                          child: _savingIsrc
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Text('Save Official ISRC Settings'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _sectionCard(
                    title: 'Official UPC',
                    children: [
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Enable Official UPC'),
                        subtitle: const Text('Automatically assigns a UPC-A to new releases when a valid GS1 prefix and sequence are configured.'),
                        value: _upcOfficialEnabled,
                        onChanged: _savingUpc
                            ? null
                            : (value) => setState(() => _upcOfficialEnabled = value),
                      ),
                      TextField(
                        controller: _upcPrefix,
                        enabled: _upcOfficialEnabled,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        decoration: const InputDecoration(
                          labelText: 'Assigned GS1 Company Prefix',
                          helperText: 'Use the company prefix officially assigned by GS1.',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      TextField(
                        controller: _upcNext,
                        enabled: _upcOfficialEnabled,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Next UPC Item Sequence',
                          helperText: 'Five-digit item reference; the UPC-A check digit is calculated automatically.',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text('When disabled or not configured, UPC remains optional and can be entered manually on the Release form. The app does not issue GS1 company prefixes.'),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _savingUpc ? null : _saveUpc,
                          child: _savingUpc
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Text('Save Official UPC Settings'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
      );
}
