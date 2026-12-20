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
  final _prefixController = TextEditingController();
  final _nextSerialController = TextEditingController();
  final _upcPrefixController = TextEditingController();
  final _upcNextSerialController = TextEditingController();
  final _iswcNextSerialController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _loading = true;
  bool _saving = false;
  bool _autoEnabled = true;
  String _mode = 'Custom';
  bool _upcAutoEnabled = true;
  String _upcMode = 'Custom';
  bool _iswcAutoEnabled = true;
  String _iswcMode = 'Custom Sequence';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final settings = await _service.releaseTrackIsrcSettings();
      final upcSettings = await _service.upcGenerationSettings();
      final iswcSettings = await _service.iswcGenerationSettings();
      if (!mounted) return;
      _prefixController.text = settings['prefix'].toString();
      _nextSerialController.text = settings['nextSerial'].toString();
      _autoEnabled = settings['autoEnabled'] as bool? ?? true;
      _mode = settings['mode']?.toString() ?? 'Custom';
      _upcPrefixController.text = upcSettings['prefix']?.toString() ?? '';
      _upcNextSerialController.text = upcSettings['nextSerial'].toString();
      _upcMode = upcSettings['mode']?.toString() ?? 'Custom';
      _upcAutoEnabled = upcSettings['autoEnabled'] as bool? ?? true;
      _iswcMode = iswcSettings['mode']?.toString() ?? 'Custom Sequence';
      _iswcAutoEnabled = iswcSettings['autoEnabled'] as bool? ?? true;
      _iswcNextSerialController.text = iswcSettings['nextSerial'].toString();
      setState(() => _loading = false);
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not load identifier settings: $error')),
      );
    }
  }

  Future<void> _save() async {
    final prefix = _prefixController.text.trim();
    final serial = int.tryParse(_nextSerialController.text.trim());
    if (!RegExp(r'^[A-Za-z]{2}[A-Za-z0-9]{3}$').hasMatch(prefix) ||
        serial == null || serial < 1 || serial > 99999) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a valid five-character ISRC prefix and a sequence from 1 to 99999.'),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await _service.saveReleaseTrackIsrcSettings(
        prefix: prefix,
        nextSerial: serial,
        mode: _mode,
        autoEnabled: _autoEnabled,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ISRC settings saved.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save ISRC settings: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveUpc() async {
    final serial = int.tryParse(_upcNextSerialController.text.trim());
    final prefix = _upcPrefixController.text.trim();
    if (!RegExp(r'^[0-9]{6}$').hasMatch(prefix) ||
        serial == null || serial < 1 || serial > 99999) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a six-digit UPC company prefix and a sequence from 1 to 99999.'),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await _service.saveUpcGenerationSettings(
        prefix: prefix,
        nextSerial: serial,
        mode: _upcMode,
        autoEnabled: _upcAutoEnabled,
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
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveIswc() async {
    final serial = int.tryParse(_iswcNextSerialController.text.trim());
    if (serial == null || serial < 1 || serial > 999999999) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a valid ISWC sequence from 1 to 999999999.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await _service.saveIswcGenerationSettings(mode: _iswcMode, autoEnabled: _iswcAutoEnabled, nextSerial: serial);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ISWC settings saved.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save ISWC settings: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _prefixController.dispose();
    _nextSerialController.dispose();
    _upcPrefixController.dispose();
    _upcNextSerialController.dispose();
    _iswcNextSerialController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const SpaceAppBar(title: Text('Identifiers')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('ISRC Generation',
                                style: Theme.of(context).textTheme.titleMedium),
                            const SizedBox(height: 14),
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Automatic ISRC generation'),
                              subtitle: const Text('Controls the Generate ISRC action for future tracks.'),
                              value: _autoEnabled,
                              onChanged: _saving ? null : (value) => setState(() => _autoEnabled = value),
                            ),
                            const SizedBox(height: 8),
                            DropdownButtonFormField<String>(
                              value: _mode,
                              decoration: const InputDecoration(labelText: 'Generation mode', border: OutlineInputBorder()),
                              items: const [
                                DropdownMenuItem(value: 'Custom', child: Text('Custom')),
                                DropdownMenuItem(value: 'Official', child: Text('Official')),
                              ],
                              onChanged: _saving ? null : (value) { if (value != null) setState(() => _mode = value); },
                            ),
                            const SizedBox(height: 10),
                            TextFormField(
                              controller: _prefixController,
                              textCapitalization: TextCapitalization.characters,
                              maxLength: 5,
                              decoration: InputDecoration(
                                labelText: 'ISRC Prefix',
                                helperText: _mode == 'Official'
                                    ? 'Enter your assigned ISRC country and registrant code (2 + 3 characters). Official allocation is not performed by this app.'
                                    : '2 letters + 3 letters or numbers',
                                border: OutlineInputBorder(),
                              ),
                              validator: (value) =>
                                  RegExp(r'^[A-Za-z]{2}[A-Za-z0-9]{3}$')
                                          .hasMatch(value?.trim() ?? '')
                                      ? null
                                      : 'Enter a valid 5-character ISRC prefix',
                            ),
                            const SizedBox(height: 8),
                            TextFormField(
                              controller: _nextSerialController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Next Serial Number',
                                helperText:
                                    'Five-digit sequence used for future ISRCs',
                                border: OutlineInputBorder(),
                              ),
                              validator: (value) {
                                final number = int.tryParse(value?.trim() ?? '');
                                if (number == null || number < 1 || number > 99999) {
                                  return 'Enter a number from 1 to 99999';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'These settings apply only to future ISRC generation. Existing ISRCs remain unchanged. Official mode requires an identifier prefix assigned to you by the relevant ISRC agency; this app manages your sequence but does not issue registrant codes.',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                                  ),
                            ),
                            const SizedBox(height: 16),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton(
                                onPressed: _saving ? null : _save,
                                child: _saving
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : const Text('Save Changes'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('UPC Generation', style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 10),
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Automatic UPC generation'),
                            subtitle: const Text('Controls the Generate UPC action for future releases.'),
                            value: _upcAutoEnabled,
                            onChanged: _saving ? null : (value) => setState(() => _upcAutoEnabled = value),
                          ),
                          DropdownButtonFormField<String>(
                            value: _upcMode,
                            decoration: const InputDecoration(labelText: 'Generation mode', border: OutlineInputBorder()),
                            items: const [
                              DropdownMenuItem(value: 'Custom', child: Text('Custom')),
                              DropdownMenuItem(value: 'Official', child: Text('Official')),
                            ],
                            onChanged: _saving ? null : (value) { if (value != null) setState(() => _upcMode = value); },
                          ),
                          const SizedBox(height: 10),
                          TextFormField(
                            controller: _upcPrefixController,
                            keyboardType: TextInputType.number,
                            maxLength: 6,
                            decoration: const InputDecoration(
                              labelText: 'UPC Company Prefix',
                              helperText: 'Enter your assigned six-digit GS1 company prefix.',
                              border: OutlineInputBorder(),
                            ),
                            validator: (value) => RegExp(r'^[0-9]{6}
}
).hasMatch(value?.trim() ?? '')
                                ? null : 'Enter exactly 6 digits',
                          ),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _upcNextSerialController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Next Item Sequence', border: OutlineInputBorder()),
                            validator: (value) {
                              final number = int.tryParse(value?.trim() ?? '');
                              return number != null && number >= 1 && number <= 99999
                                  ? null : 'Enter a number from 1 to 99999';
                            },
                          ),
                          const SizedBox(height: 8),
                          Text('The app generates a UPC-A check digit and reserves each sequence once. Official mode requires a company prefix assigned to you by GS1; this app does not issue GS1 prefixes. Existing UPCs are not changed.', style: Theme.of(context).textTheme.bodySmall),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: _saving ? null : _saveUpc,
                              child: const Text('Save UPC Settings'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('ISWC Generation', style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 10),
                          DropdownButtonFormField<String>(
                            value: _iswcMode,
                            decoration: const InputDecoration(labelText: 'Generation mode', border: OutlineInputBorder()),
                            items: const [
                              DropdownMenuItem(value: 'Custom Sequence', child: Text('Custom Sequence')),
                              DropdownMenuItem(value: 'Official (manual assignment)', child: Text('Official (manual assignment)')),
                            ],
                            onChanged: _saving ? null : (value) => setState(() {
                              if (value != null) {
                                _iswcMode = value;
                                if (value == 'Official (manual assignment)') _iswcAutoEnabled = false;
                              }
                            }),
                          ),
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Automatic ISWC reference generation'),
                            subtitle: const Text('Only available for Custom Sequence mode.'),
                            value: _iswcAutoEnabled,
                            onChanged: _saving || _iswcMode == 'Official (manual assignment)'
                                ? null : (value) => setState(() => _iswcAutoEnabled = value),
                          ),
                          TextFormField(
                            controller: _iswcNextSerialController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Next ISWC Sequence', helperText: 'Nine-digit internal reference sequence.', border: OutlineInputBorder()),
                            validator: (value) {
                              final number = int.tryParse(value?.trim() ?? '');
                              return number != null && number >= 1 && number <= 999999999
                                  ? null : 'Enter a number from 1 to 999999999';
                            },
                          ),
                          const SizedBox(height: 8),
                          Text('Custom Sequence creates a locally formatted reference, not an officially assigned ISWC. Official ISWC identifiers must be allocated by an authorized ISWC agency and entered manually. Existing identifiers remain unchanged.', style: Theme.of(context).textTheme.bodySmall),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: _saving ? null : _saveIswc,
                              child: const Text('Save ISWC Settings'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      );
}
).hasMatch(prefix) || serial == null || serial < 1 || serial > 99999) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a valid five-character ISRC prefix and a sequence from 1 to 99999.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await _service.saveReleaseTrackIsrcSettings(
        prefix: _prefixController.text,
        nextSerial: int.parse(_nextSerialController.text.trim()),
        mode: _mode,
        autoEnabled: _autoEnabled,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ISRC settings saved.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save ISRC settings: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveUpc() async {
    if (!_formKey.currentState!.validate()) return;
    final serial = int.tryParse(_upcNextSerialController.text.trim());
    if (serial == null || serial < 1 || serial > 99999) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a UPC sequence from 1 to 99999.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await _service.saveUpcGenerationSettings(
        prefix: _upcPrefixController.text,
        nextSerial: serial,
        mode: _upcMode,
        autoEnabled: _upcAutoEnabled,
      );
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('UPC settings saved.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save UPC settings: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveIswc() async {
    final serial = int.tryParse(_iswcNextSerialController.text.trim());
    if (serial == null || serial < 1 || serial > 999999999) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a valid ISWC sequence from 1 to 999999999.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await _service.saveIswcGenerationSettings(mode: _iswcMode, autoEnabled: _iswcAutoEnabled, nextSerial: serial);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ISWC settings saved.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save ISWC settings: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _prefixController.dispose();
    _nextSerialController.dispose();
    _upcPrefixController.dispose();
    _upcNextSerialController.dispose();
    _iswcNextSerialController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const SpaceAppBar(title: Text('Identifiers')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('ISRC Generation',
                                style: Theme.of(context).textTheme.titleMedium),
                            const SizedBox(height: 14),
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Automatic ISRC generation'),
                              subtitle: const Text('Controls the Generate ISRC action for future tracks.'),
                              value: _autoEnabled,
                              onChanged: _saving ? null : (value) => setState(() => _autoEnabled = value),
                            ),
                            const SizedBox(height: 8),
                            DropdownButtonFormField<String>(
                              value: _mode,
                              decoration: const InputDecoration(labelText: 'Generation mode', border: OutlineInputBorder()),
                              items: const [
                                DropdownMenuItem(value: 'Custom', child: Text('Custom')),
                                DropdownMenuItem(value: 'Official', child: Text('Official')),
                              ],
                              onChanged: _saving ? null : (value) { if (value != null) setState(() => _mode = value); },
                            ),
                            const SizedBox(height: 10),
                            TextFormField(
                              controller: _prefixController,
                              textCapitalization: TextCapitalization.characters,
                              maxLength: 5,
                              decoration: InputDecoration(
                                labelText: 'ISRC Prefix',
                                helperText: _mode == 'Official'
                                    ? 'Enter your assigned ISRC country and registrant code (2 + 3 characters). Official allocation is not performed by this app.'
                                    : '2 letters + 3 letters or numbers',
                                border: OutlineInputBorder(),
                              ),
                              validator: (value) =>
                                  RegExp(r'^[A-Za-z]{2}[A-Za-z0-9]{3}$')
                                          .hasMatch(value?.trim() ?? '')
                                      ? null
                                      : 'Enter a valid 5-character ISRC prefix',
                            ),
                            const SizedBox(height: 8),
                            TextFormField(
                              controller: _nextSerialController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Next Serial Number',
                                helperText:
                                    'Five-digit sequence used for future ISRCs',
                                border: OutlineInputBorder(),
                              ),
                              validator: (value) {
                                final number = int.tryParse(value?.trim() ?? '');
                                if (number == null || number < 1 || number > 99999) {
                                  return 'Enter a number from 1 to 99999';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'These settings apply only to future ISRC generation. Existing ISRCs remain unchanged. Official mode requires an identifier prefix assigned to you by the relevant ISRC agency; this app manages your sequence but does not issue registrant codes.',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                                  ),
                            ),
                            const SizedBox(height: 16),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton(
                                onPressed: _saving ? null : _save,
                                child: _saving
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : const Text('Save Changes'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('UPC Generation', style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 10),
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Automatic UPC generation'),
                            subtitle: const Text('Controls the Generate UPC action for future releases.'),
                            value: _upcAutoEnabled,
                            onChanged: _saving ? null : (value) => setState(() => _upcAutoEnabled = value),
                          ),
                          DropdownButtonFormField<String>(
                            value: _upcMode,
                            decoration: const InputDecoration(labelText: 'Generation mode', border: OutlineInputBorder()),
                            items: const [
                              DropdownMenuItem(value: 'Custom', child: Text('Custom')),
                              DropdownMenuItem(value: 'Official', child: Text('Official')),
                            ],
                            onChanged: _saving ? null : (value) { if (value != null) setState(() => _upcMode = value); },
                          ),
                          const SizedBox(height: 10),
                          TextFormField(
                            controller: _upcPrefixController,
                            keyboardType: TextInputType.number,
                            maxLength: 6,
                            decoration: const InputDecoration(
                              labelText: 'UPC Company Prefix',
                              helperText: 'Enter your assigned six-digit GS1 company prefix.',
                              border: OutlineInputBorder(),
                            ),
                            validator: (value) => RegExp(r'^[0-9]{6}
}
).hasMatch(value?.trim() ?? '')
                                ? null : 'Enter exactly 6 digits',
                          ),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _upcNextSerialController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Next Item Sequence', border: OutlineInputBorder()),
                            validator: (value) {
                              final number = int.tryParse(value?.trim() ?? '');
                              return number != null && number >= 1 && number <= 99999
                                  ? null : 'Enter a number from 1 to 99999';
                            },
                          ),
                          const SizedBox(height: 8),
                          Text('The app generates a UPC-A check digit and reserves each sequence once. Official mode requires a company prefix assigned to you by GS1; this app does not issue GS1 prefixes. Existing UPCs are not changed.', style: Theme.of(context).textTheme.bodySmall),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: _saving ? null : _saveUpc,
                              child: const Text('Save UPC Settings'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('ISWC Generation', style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 10),
                          DropdownButtonFormField<String>(
                            value: _iswcMode,
                            decoration: const InputDecoration(labelText: 'Generation mode', border: OutlineInputBorder()),
                            items: const [
                              DropdownMenuItem(value: 'Custom Sequence', child: Text('Custom Sequence')),
                              DropdownMenuItem(value: 'Official (manual assignment)', child: Text('Official (manual assignment)')),
                            ],
                            onChanged: _saving ? null : (value) => setState(() {
                              if (value != null) {
                                _iswcMode = value;
                                if (value == 'Official (manual assignment)') _iswcAutoEnabled = false;
                              }
                            }),
                          ),
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Automatic ISWC reference generation'),
                            subtitle: const Text('Only available for Custom Sequence mode.'),
                            value: _iswcAutoEnabled,
                            onChanged: _saving || _iswcMode == 'Official (manual assignment)'
                                ? null : (value) => setState(() => _iswcAutoEnabled = value),
                          ),
                          TextFormField(
                            controller: _iswcNextSerialController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Next ISWC Sequence', helperText: 'Nine-digit internal reference sequence.', border: OutlineInputBorder()),
                            validator: (value) {
                              final number = int.tryParse(value?.trim() ?? '');
                              return number != null && number >= 1 && number <= 999999999
                                  ? null : 'Enter a number from 1 to 999999999';
                            },
                          ),
                          const SizedBox(height: 8),
                          Text('Custom Sequence creates a locally formatted reference, not an officially assigned ISWC. Official ISWC identifiers must be allocated by an authorized ISWC agency and entered manually. Existing identifiers remain unchanged.', style: Theme.of(context).textTheme.bodySmall),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: _saving ? null : _saveIswc,
                              child: const Text('Save ISWC Settings'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      );
}
).hasMatch(_upcPrefixController.text.trim()) || serial == null || serial < 1 || serial > 99999) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a UPC sequence from 1 to 99999.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await _service.saveUpcGenerationSettings(
        prefix: _upcPrefixController.text,
        nextSerial: serial,
        mode: _upcMode,
        autoEnabled: _upcAutoEnabled,
      );
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('UPC settings saved.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save UPC settings: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveIswc() async {
    final serial = int.tryParse(_iswcNextSerialController.text.trim());
    if (serial == null || serial < 1 || serial > 999999999) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a valid ISWC sequence from 1 to 999999999.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await _service.saveIswcGenerationSettings(mode: _iswcMode, autoEnabled: _iswcAutoEnabled, nextSerial: serial);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ISWC settings saved.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save ISWC settings: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _prefixController.dispose();
    _nextSerialController.dispose();
    _upcPrefixController.dispose();
    _upcNextSerialController.dispose();
    _iswcNextSerialController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const SpaceAppBar(title: Text('Identifiers')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('ISRC Generation',
                                style: Theme.of(context).textTheme.titleMedium),
                            const SizedBox(height: 14),
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Automatic ISRC generation'),
                              subtitle: const Text('Controls the Generate ISRC action for future tracks.'),
                              value: _autoEnabled,
                              onChanged: _saving ? null : (value) => setState(() => _autoEnabled = value),
                            ),
                            const SizedBox(height: 8),
                            DropdownButtonFormField<String>(
                              value: _mode,
                              decoration: const InputDecoration(labelText: 'Generation mode', border: OutlineInputBorder()),
                              items: const [
                                DropdownMenuItem(value: 'Custom', child: Text('Custom')),
                                DropdownMenuItem(value: 'Official', child: Text('Official')),
                              ],
                              onChanged: _saving ? null : (value) { if (value != null) setState(() => _mode = value); },
                            ),
                            const SizedBox(height: 10),
                            TextFormField(
                              controller: _prefixController,
                              textCapitalization: TextCapitalization.characters,
                              maxLength: 5,
                              decoration: InputDecoration(
                                labelText: 'ISRC Prefix',
                                helperText: _mode == 'Official'
                                    ? 'Enter your assigned ISRC country and registrant code (2 + 3 characters). Official allocation is not performed by this app.'
                                    : '2 letters + 3 letters or numbers',
                                border: OutlineInputBorder(),
                              ),
                              validator: (value) =>
                                  RegExp(r'^[A-Za-z]{2}[A-Za-z0-9]{3}$')
                                          .hasMatch(value?.trim() ?? '')
                                      ? null
                                      : 'Enter a valid 5-character ISRC prefix',
                            ),
                            const SizedBox(height: 8),
                            TextFormField(
                              controller: _nextSerialController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Next Serial Number',
                                helperText:
                                    'Five-digit sequence used for future ISRCs',
                                border: OutlineInputBorder(),
                              ),
                              validator: (value) {
                                final number = int.tryParse(value?.trim() ?? '');
                                if (number == null || number < 1 || number > 99999) {
                                  return 'Enter a number from 1 to 99999';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'These settings apply only to future ISRC generation. Existing ISRCs remain unchanged. Official mode requires an identifier prefix assigned to you by the relevant ISRC agency; this app manages your sequence but does not issue registrant codes.',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                                  ),
                            ),
                            const SizedBox(height: 16),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton(
                                onPressed: _saving ? null : _save,
                                child: _saving
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : const Text('Save Changes'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('UPC Generation', style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 10),
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Automatic UPC generation'),
                            subtitle: const Text('Controls the Generate UPC action for future releases.'),
                            value: _upcAutoEnabled,
                            onChanged: _saving ? null : (value) => setState(() => _upcAutoEnabled = value),
                          ),
                          DropdownButtonFormField<String>(
                            value: _upcMode,
                            decoration: const InputDecoration(labelText: 'Generation mode', border: OutlineInputBorder()),
                            items: const [
                              DropdownMenuItem(value: 'Custom', child: Text('Custom')),
                              DropdownMenuItem(value: 'Official', child: Text('Official')),
                            ],
                            onChanged: _saving ? null : (value) { if (value != null) setState(() => _upcMode = value); },
                          ),
                          const SizedBox(height: 10),
                          TextFormField(
                            controller: _upcPrefixController,
                            keyboardType: TextInputType.number,
                            maxLength: 6,
                            decoration: const InputDecoration(
                              labelText: 'UPC Company Prefix',
                              helperText: 'Enter your assigned six-digit GS1 company prefix.',
                              border: OutlineInputBorder(),
                            ),
                            validator: (value) => RegExp(r'^[0-9]{6}
}
).hasMatch(value?.trim() ?? '')
                                ? null : 'Enter exactly 6 digits',
                          ),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _upcNextSerialController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Next Item Sequence', border: OutlineInputBorder()),
                            validator: (value) {
                              final number = int.tryParse(value?.trim() ?? '');
                              return number != null && number >= 1 && number <= 99999
                                  ? null : 'Enter a number from 1 to 99999';
                            },
                          ),
                          const SizedBox(height: 8),
                          Text('The app generates a UPC-A check digit and reserves each sequence once. Official mode requires a company prefix assigned to you by GS1; this app does not issue GS1 prefixes. Existing UPCs are not changed.', style: Theme.of(context).textTheme.bodySmall),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: _saving ? null : _saveUpc,
                              child: const Text('Save UPC Settings'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('ISWC Generation', style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 10),
                          DropdownButtonFormField<String>(
                            value: _iswcMode,
                            decoration: const InputDecoration(labelText: 'Generation mode', border: OutlineInputBorder()),
                            items: const [
                              DropdownMenuItem(value: 'Custom Sequence', child: Text('Custom Sequence')),
                              DropdownMenuItem(value: 'Official (manual assignment)', child: Text('Official (manual assignment)')),
                            ],
                            onChanged: _saving ? null : (value) => setState(() {
                              if (value != null) {
                                _iswcMode = value;
                                if (value == 'Official (manual assignment)') _iswcAutoEnabled = false;
                              }
                            }),
                          ),
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Automatic ISWC reference generation'),
                            subtitle: const Text('Only available for Custom Sequence mode.'),
                            value: _iswcAutoEnabled,
                            onChanged: _saving || _iswcMode == 'Official (manual assignment)'
                                ? null : (value) => setState(() => _iswcAutoEnabled = value),
                          ),
                          TextFormField(
                            controller: _iswcNextSerialController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Next ISWC Sequence', helperText: 'Nine-digit internal reference sequence.', border: OutlineInputBorder()),
                            validator: (value) {
                              final number = int.tryParse(value?.trim() ?? '');
                              return number != null && number >= 1 && number <= 999999999
                                  ? null : 'Enter a number from 1 to 999999999';
                            },
                          ),
                          const SizedBox(height: 8),
                          Text('Custom Sequence creates a locally formatted reference, not an officially assigned ISWC. Official ISWC identifiers must be allocated by an authorized ISWC agency and entered manually. Existing identifiers remain unchanged.', style: Theme.of(context).textTheme.bodySmall),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: _saving ? null : _saveIswc,
                              child: const Text('Save ISWC Settings'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      );
}
).hasMatch(prefix) || serial == null || serial < 1 || serial > 99999) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a valid five-character ISRC prefix and a sequence from 1 to 99999.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await _service.saveReleaseTrackIsrcSettings(
        prefix: _prefixController.text,
        nextSerial: int.parse(_nextSerialController.text.trim()),
        mode: _mode,
        autoEnabled: _autoEnabled,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ISRC settings saved.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save ISRC settings: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveUpc() async {
    if (!_formKey.currentState!.validate()) return;
    final serial = int.tryParse(_upcNextSerialController.text.trim());
    if (serial == null || serial < 1 || serial > 99999) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a UPC sequence from 1 to 99999.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await _service.saveUpcGenerationSettings(
        prefix: _upcPrefixController.text,
        nextSerial: serial,
        mode: _upcMode,
        autoEnabled: _upcAutoEnabled,
      );
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('UPC settings saved.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save UPC settings: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveIswc() async {
    final serial = int.tryParse(_iswcNextSerialController.text.trim());
    if (serial == null || serial < 1 || serial > 999999999) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a valid ISWC sequence from 1 to 999999999.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await _service.saveIswcGenerationSettings(mode: _iswcMode, autoEnabled: _iswcAutoEnabled, nextSerial: serial);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ISWC settings saved.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save ISWC settings: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _prefixController.dispose();
    _nextSerialController.dispose();
    _upcPrefixController.dispose();
    _upcNextSerialController.dispose();
    _iswcNextSerialController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const SpaceAppBar(title: Text('Identifiers')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('ISRC Generation',
                                style: Theme.of(context).textTheme.titleMedium),
                            const SizedBox(height: 14),
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Automatic ISRC generation'),
                              subtitle: const Text('Controls the Generate ISRC action for future tracks.'),
                              value: _autoEnabled,
                              onChanged: _saving ? null : (value) => setState(() => _autoEnabled = value),
                            ),
                            const SizedBox(height: 8),
                            DropdownButtonFormField<String>(
                              value: _mode,
                              decoration: const InputDecoration(labelText: 'Generation mode', border: OutlineInputBorder()),
                              items: const [
                                DropdownMenuItem(value: 'Custom', child: Text('Custom')),
                                DropdownMenuItem(value: 'Official', child: Text('Official')),
                              ],
                              onChanged: _saving ? null : (value) { if (value != null) setState(() => _mode = value); },
                            ),
                            const SizedBox(height: 10),
                            TextFormField(
                              controller: _prefixController,
                              textCapitalization: TextCapitalization.characters,
                              maxLength: 5,
                              decoration: InputDecoration(
                                labelText: 'ISRC Prefix',
                                helperText: _mode == 'Official'
                                    ? 'Enter your assigned ISRC country and registrant code (2 + 3 characters). Official allocation is not performed by this app.'
                                    : '2 letters + 3 letters or numbers',
                                border: OutlineInputBorder(),
                              ),
                              validator: (value) =>
                                  RegExp(r'^[A-Za-z]{2}[A-Za-z0-9]{3}$')
                                          .hasMatch(value?.trim() ?? '')
                                      ? null
                                      : 'Enter a valid 5-character ISRC prefix',
                            ),
                            const SizedBox(height: 8),
                            TextFormField(
                              controller: _nextSerialController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Next Serial Number',
                                helperText:
                                    'Five-digit sequence used for future ISRCs',
                                border: OutlineInputBorder(),
                              ),
                              validator: (value) {
                                final number = int.tryParse(value?.trim() ?? '');
                                if (number == null || number < 1 || number > 99999) {
                                  return 'Enter a number from 1 to 99999';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'These settings apply only to future ISRC generation. Existing ISRCs remain unchanged. Official mode requires an identifier prefix assigned to you by the relevant ISRC agency; this app manages your sequence but does not issue registrant codes.',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                                  ),
                            ),
                            const SizedBox(height: 16),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton(
                                onPressed: _saving ? null : _save,
                                child: _saving
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : const Text('Save Changes'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('UPC Generation', style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 10),
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Automatic UPC generation'),
                            subtitle: const Text('Controls the Generate UPC action for future releases.'),
                            value: _upcAutoEnabled,
                            onChanged: _saving ? null : (value) => setState(() => _upcAutoEnabled = value),
                          ),
                          DropdownButtonFormField<String>(
                            value: _upcMode,
                            decoration: const InputDecoration(labelText: 'Generation mode', border: OutlineInputBorder()),
                            items: const [
                              DropdownMenuItem(value: 'Custom', child: Text('Custom')),
                              DropdownMenuItem(value: 'Official', child: Text('Official')),
                            ],
                            onChanged: _saving ? null : (value) { if (value != null) setState(() => _upcMode = value); },
                          ),
                          const SizedBox(height: 10),
                          TextFormField(
                            controller: _upcPrefixController,
                            keyboardType: TextInputType.number,
                            maxLength: 6,
                            decoration: const InputDecoration(
                              labelText: 'UPC Company Prefix',
                              helperText: 'Enter your assigned six-digit GS1 company prefix.',
                              border: OutlineInputBorder(),
                            ),
                            validator: (value) => RegExp(r'^[0-9]{6}
}
).hasMatch(value?.trim() ?? '')
                                ? null : 'Enter exactly 6 digits',
                          ),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _upcNextSerialController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Next Item Sequence', border: OutlineInputBorder()),
                            validator: (value) {
                              final number = int.tryParse(value?.trim() ?? '');
                              return number != null && number >= 1 && number <= 99999
                                  ? null : 'Enter a number from 1 to 99999';
                            },
                          ),
                          const SizedBox(height: 8),
                          Text('The app generates a UPC-A check digit and reserves each sequence once. Official mode requires a company prefix assigned to you by GS1; this app does not issue GS1 prefixes. Existing UPCs are not changed.', style: Theme.of(context).textTheme.bodySmall),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: _saving ? null : _saveUpc,
                              child: const Text('Save UPC Settings'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('ISWC Generation', style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 10),
                          DropdownButtonFormField<String>(
                            value: _iswcMode,
                            decoration: const InputDecoration(labelText: 'Generation mode', border: OutlineInputBorder()),
                            items: const [
                              DropdownMenuItem(value: 'Custom Sequence', child: Text('Custom Sequence')),
                              DropdownMenuItem(value: 'Official (manual assignment)', child: Text('Official (manual assignment)')),
                            ],
                            onChanged: _saving ? null : (value) => setState(() {
                              if (value != null) {
                                _iswcMode = value;
                                if (value == 'Official (manual assignment)') _iswcAutoEnabled = false;
                              }
                            }),
                          ),
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Automatic ISWC reference generation'),
                            subtitle: const Text('Only available for Custom Sequence mode.'),
                            value: _iswcAutoEnabled,
                            onChanged: _saving || _iswcMode == 'Official (manual assignment)'
                                ? null : (value) => setState(() => _iswcAutoEnabled = value),
                          ),
                          TextFormField(
                            controller: _iswcNextSerialController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Next ISWC Sequence', helperText: 'Nine-digit internal reference sequence.', border: OutlineInputBorder()),
                            validator: (value) {
                              final number = int.tryParse(value?.trim() ?? '');
                              return number != null && number >= 1 && number <= 999999999
                                  ? null : 'Enter a number from 1 to 999999999';
                            },
                          ),
                          const SizedBox(height: 8),
                          Text('Custom Sequence creates a locally formatted reference, not an officially assigned ISWC. Official ISWC identifiers must be allocated by an authorized ISWC agency and entered manually. Existing identifiers remain unchanged.', style: Theme.of(context).textTheme.bodySmall),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: _saving ? null : _saveIswc,
                              child: const Text('Save ISWC Settings'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      );
}
