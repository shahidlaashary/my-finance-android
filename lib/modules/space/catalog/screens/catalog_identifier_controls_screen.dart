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
  final _isrcNext = TextEditingController();
  final _upcPrefix = TextEditingController();
  final _upcNext = TextEditingController();
  final _iswcNext = TextEditingController();

  bool _loading = true;
  bool _savingIsrc = false;
  bool _savingUpc = false;
  bool _savingIswc = false;
  bool _isrcAuto = true;
  bool _upcAuto = true;
  bool _iswcAuto = true;
  String _isrcMode = 'Custom';
  String _upcMode = 'Custom';
  String _iswcMode = 'Custom Sequence';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final isrc = await _service.releaseTrackIsrcSettings();
      final upc = await _service.upcGenerationSettings();
      final iswc = await _service.iswcGenerationSettings();
      if (!mounted) return;
      _isrcPrefix.text = isrc['prefix'].toString();
      _isrcNext.text = isrc['nextSerial'].toString();
      _isrcMode = isrc['mode']?.toString() ?? 'Custom';
      _isrcAuto = isrc['autoEnabled'] as bool? ?? true;
      _upcPrefix.text = upc['prefix']?.toString() ?? '';
      _upcNext.text = upc['nextSerial'].toString();
      _upcMode = upc['mode']?.toString() ?? 'Custom';
      _upcAuto = upc['autoEnabled'] as bool? ?? true;
      _iswcNext.text = iswc['nextSerial'].toString();
      _iswcMode = iswc['mode']?.toString() ?? 'Custom Sequence';
      _iswcAuto = iswc['autoEnabled'] as bool? ?? true;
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
    final prefix = _isrcPrefix.text.trim();
    final serial = int.tryParse(_isrcNext.text.trim());
    if (!RegExp(r'^[A-Za-z]{2}[A-Za-z0-9]{3}$').hasMatch(prefix) ||
        serial == null || serial < 1 || serial > 99999) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid five-character ISRC prefix and sequence from 1 to 99999.')),
      );
      return;
    }
    setState(() => _savingIsrc = true);
    try {
      await _service.saveReleaseTrackIsrcSettings(
        prefix: prefix,
        nextSerial: serial,
        mode: _isrcMode,
        autoEnabled: _isrcAuto,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('ISRC settings saved.')),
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
    if (!RegExp(r'^[0-9]{6}$').hasMatch(prefix) ||
        serial == null || serial < 1 || serial > 99999) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a six-digit UPC company prefix and sequence from 1 to 99999.')),
      );
      return;
    }
    setState(() => _savingUpc = true);
    try {
      await _service.saveUpcGenerationSettings(
        prefix: prefix,
        nextSerial: serial,
        mode: _upcMode,
        autoEnabled: _upcAuto,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('UPC settings saved.')),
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

  Future<void> _saveIswc() async {
    final serial = int.tryParse(_iswcNext.text.trim());
    if (serial == null || serial < 1 || serial > 999999999) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter an ISWC sequence from 1 to 999999999.')),
      );
      return;
    }
    setState(() => _savingIswc = true);
    try {
      await _service.saveIswcGenerationSettings(
        mode: _iswcMode,
        autoEnabled: _iswcAuto,
        nextSerial: serial,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('ISWC settings saved.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save ISWC settings: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _savingIswc = false);
    }
  }

  @override
  void dispose() {
    _isrcPrefix.dispose();
    _isrcNext.dispose();
    _upcPrefix.dispose();
    _upcNext.dispose();
    _iswcNext.dispose();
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

  Widget _modeDropdown({
    required String value,
    required List<String> values,
    required ValueChanged<String?>? onChanged,
  }) {
    return DropdownButtonFormField<String>(
      value: value,
      decoration: const InputDecoration(
        labelText: 'Generation mode',
        border: OutlineInputBorder(),
      ),
      items: values
          .map((item) => DropdownMenuItem(value: item, child: Text(item)))
          .toList(),
      onChanged: onChanged,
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
                    title: 'ISRC Generation',
                    children: [
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Automatic ISRC generation'),
                        subtitle: const Text('Controls the Generate ISRC action for future tracks.'),
                        value: _isrcAuto,
                        onChanged: _savingIsrc ? null : (value) => setState(() => _isrcAuto = value),
                      ),
                      _modeDropdown(
                        value: _isrcMode,
                        values: const ['Custom', 'Official'],
                        onChanged: _savingIsrc ? null : (value) {
                          if (value != null) setState(() => _isrcMode = value);
                        },
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _isrcPrefix,
                        textCapitalization: TextCapitalization.characters,
                        maxLength: 5,
                        decoration: InputDecoration(
                          labelText: 'ISRC Prefix',
                          helperText: _isrcMode == 'Official'
                              ? 'Enter your assigned country and registrant code (2 + 3 characters). This app does not issue registrant codes.'
                              : '2 letters + 3 letters or numbers',
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      TextField(
                        controller: _isrcNext,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Next ISRC Sequence',
                          helperText: 'Five-digit sequence used for future ISRCs.',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Only future ISRCs use these settings. Existing ISRCs remain unchanged. Official mode requires a registrant prefix assigned by the relevant ISRC agency.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _savingIsrc ? null : _saveIsrc,
                          child: _savingIsrc
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Text('Save ISRC Settings'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _sectionCard(
                    title: 'UPC Generation',
                    children: [
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Automatic UPC generation'),
                        subtitle: const Text('Controls the Generate UPC action for future releases.'),
                        value: _upcAuto,
                        onChanged: _savingUpc ? null : (value) => setState(() => _upcAuto = value),
                      ),
                      _modeDropdown(
                        value: _upcMode,
                        values: const ['Custom', 'Official'],
                        onChanged: _savingUpc ? null : (value) {
                          if (value != null) setState(() => _upcMode = value);
                        },
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _upcPrefix,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        decoration: const InputDecoration(
                          labelText: 'UPC Company Prefix',
                          helperText: 'Enter your assigned six-digit GS1 company prefix.',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      TextField(
                        controller: _upcNext,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Next Item Sequence',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'The app generates a UPC-A check digit and reserves each sequence once. Official mode requires a company prefix assigned by GS1; this app does not issue GS1 prefixes. Existing UPCs are not changed.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _savingUpc ? null : _saveUpc,
                          child: _savingUpc
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Text('Save UPC Settings'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _sectionCard(
                    title: 'ISWC Generation',
                    children: [
                      _modeDropdown(
                        value: _iswcMode,
                        values: const ['Custom Sequence', 'Official (manual assignment)'],
                        onChanged: _savingIswc ? null : (value) {
                          if (value != null) {
                            setState(() {
                              _iswcMode = value;
                              if (value == 'Official (manual assignment)') _iswcAuto = false;
                            });
                          }
                        },
                      ),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Automatic ISWC reference generation'),
                        subtitle: const Text('Only available for Custom Sequence mode.'),
                        value: _iswcAuto,
                        onChanged: _savingIswc || _iswcMode == 'Official (manual assignment)'
                            ? null : (value) => setState(() => _iswcAuto = value),
                      ),
                      TextField(
                        controller: _iswcNext,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Next ISWC Sequence',
                          helperText: 'Nine-digit internal reference sequence.',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Custom Sequence creates a locally formatted reference, not an officially assigned ISWC. Official ISWC identifiers must be allocated by an authorized ISWC agency and entered manually. Existing identifiers remain unchanged.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _savingIswc ? null : _saveIswc,
                          child: _savingIswc
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Text('Save ISWC Settings'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
      );
}
