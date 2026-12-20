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
  final _formKey = GlobalKey<FormState>();
  bool _loading = true;
  bool _saving = false;
  bool _autoEnabled = true;
  String _mode = 'Custom';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final settings = await _service.releaseTrackIsrcSettings();
      if (!mounted) return;
      _prefixController.text = settings['prefix'].toString();
      _nextSerialController.text = settings['nextSerial'].toString();
      _autoEnabled = settings['autoEnabled'] as bool? ?? true;
      _mode = settings['mode']?.toString() ?? 'Custom';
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
    if (!_formKey.currentState!.validate()) return;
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

  @override
  void dispose() {
    _prefixController.dispose();
    _nextSerialController.dispose();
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
                              decoration: const InputDecoration(
                                labelText: 'ISRC Prefix',
                                helperText: _mode == 'Official'\n                                    ? 'Enter your assigned ISRC country and registrant code (2 + 3 characters). Official allocation is not performed by this app.'\n                                    : '2 letters + 3 letters or numbers',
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
                ],
              ),
      );
}
