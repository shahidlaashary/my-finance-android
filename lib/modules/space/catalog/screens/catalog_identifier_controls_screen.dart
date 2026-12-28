import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/space/catalog/services/catalog_service.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';

/// Configures the official identifier profiles used when assigning Catalog release codes.
class CatalogIdentifierControlsScreen extends StatefulWidget {
  const CatalogIdentifierControlsScreen({super.key});

  @override
  State<CatalogIdentifierControlsScreen> createState() =>
      _CatalogIdentifierControlsScreenState();
}

class _CatalogIdentifierControlsScreenState
    extends State<CatalogIdentifierControlsScreen> {
  final _service = CatalogService();
  List<Map<String, Object?>> _upcProfiles = [];
  List<Map<String, Object?>> _isrcProfiles = [];
  bool _loading = true;
  bool _savingUpc = false;
  bool _savingIsrc = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final values = await Future.wait([
        _service.identifierProfiles('upc'),
        _service.identifierProfiles('isrc'),
      ]);
      if (!mounted) return;
      setState(() {
        _upcProfiles = values[0];
        _isrcProfiles = values[1];
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${appText(context, 'Could not load identifier profiles', 'Could not load identifier profiles')}: $error')),
      );
    }
  }

  Map<String, Object?> _newProfile(String kind) => {
        'id': '${kind}_${DateTime.now().microsecondsSinceEpoch}',
        'prefix': '',
        'nextSerial': '1',
        'enabled': false,
      };

  void _addProfile(String kind) {
    final profiles = kind == 'upc' ? _upcProfiles : _isrcProfiles;
    if (profiles.length >= 10) return;
    setState(() {
      if (kind == 'upc') {
        _upcProfiles = [..._upcProfiles, _newProfile(kind)];
      } else {
        _isrcProfiles = [..._isrcProfiles, _newProfile(kind)];
      }
    });
  }

  void _updateProfile(String kind, int index, String key, Object? value) {
    setState(() {
      final profiles = kind == 'upc' ? _upcProfiles : _isrcProfiles;
      if (key == 'enabled' && value == true) {
        for (final profile in profiles) {
          profile['enabled'] = false;
        }
      }
      profiles[index][key] = value;
    });
  }

  Future<void> _save(String kind) async {
    final isUpc = kind == 'upc';
    setState(() {
      if (isUpc) {
        _savingUpc = true;
      } else {
        _savingIsrc = true;
      }
    });
    try {
      await _service.saveIdentifierProfiles(
        kind,
        isUpc ? _upcProfiles : _isrcProfiles,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(isUpc
              ? 'UPC profiles saved.'
              : 'ISRC profiles saved.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${appText(context, 'Could not save', 'Could not save')} $kind profiles: $error')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          if (isUpc) {
            _savingUpc = false;
          } else {
            _savingIsrc = false;
          }
        });
      }
    }
  }

  Widget _profileList(String kind) {
    final isUpc = kind == 'upc';
    final profiles = isUpc ? _upcProfiles : _isrcProfiles;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          children: [
            for (var i = 0; i < profiles.length; i++) ...[
              if (i > 0) const Divider(height: 16),
              Row(
                children: [
                  if (i == 0)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: profiles.length >= 10
                          ? 'Maximum 10 profiles'
                          : isUpc
                              ? appText(context, 'Add UPC Profile', 'Add UPC Profile')
                              : appText(context, 'Add ISRC Profile', 'Add ISRC Profile'),
                      onPressed: profiles.length >= 10
                          ? null
                          : () => _addProfile(kind),
                      icon: const Icon(Icons.add),
                    ),
                  Expanded(
                    child: SizedBox(
                      height: 36,
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              profiles[i]['enabled'] == true
                                  ? 'Active'
                                  : 'Enable profile',
                            ),
                          ),
                          Switch.adaptive(
                            value: profiles[i]['enabled'] == true,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            onChanged: (value) =>
                                _updateProfile(kind, i, 'enabled', value),
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: appText(context, 'Remove profile', 'Remove profile'),
                    onPressed: () => setState(() => profiles.removeAt(i)),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: TextFormField(
                        key: ValueKey('${profiles[i]['id']}_prefix'),
                        initialValue: profiles[i]['prefix']?.toString() ?? '',
                        textCapitalization: isUpc
                            ? TextCapitalization.none
                            : TextCapitalization.characters,
                        keyboardType: isUpc ? TextInputType.number : TextInputType.text,
                        maxLength: isUpc ? 10 : 5,
                        onChanged: (value) =>
                            _updateProfile(kind, i, 'prefix', value),
                        decoration: InputDecoration(
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          constraints: const BoxConstraints.tightFor(height: 48),
                          labelText: isUpc
                              ? 'GS1 Company Prefix'
                              : 'ISRC Registrant Prefix',
                          border: const OutlineInputBorder(),
                          counterText: '',
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: TextFormField(
                        key: ValueKey('${profiles[i]['id']}_sequence'),
                        initialValue: profiles[i]['nextSerial']?.toString() ?? '1',
                        keyboardType: TextInputType.number,
                        onChanged: (value) =>
                            _updateProfile(kind, i, 'nextSerial', value),
                        decoration: InputDecoration(
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          constraints: const BoxConstraints.tightFor(height: 48),
                          labelText: isUpc ? appText(context, 'Next UPC Sequence', 'Next UPC Sequence') : appText(context, 'Next ISRC Sequence', 'Next ISRC Sequence'),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (profiles.isEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: isUpc ? appText(context, 'Add UPC Profile', 'Add UPC Profile') : appText(context, 'Add ISRC Profile', 'Add ISRC Profile'),
                  onPressed: () => _addProfile(kind),
                  icon: const Icon(Icons.add),
                ),
              ),
            const SizedBox(height: 4),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: (isUpc ? _savingUpc : _savingIsrc)
                    ? null
                    : () => _save(kind),
                child: (isUpc ? _savingUpc : _savingIsrc)
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(isUpc ? appText(context, 'Save UPC Profiles', 'Save UPC Profiles') : appText(context, 'Save ISRC Profiles', 'Save ISRC Profiles')),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: SpaceAppBar(title: Text(appText(context, 'Identifiers', 'Identifiers'))),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 12, AppPagePadding.defaultHorizontal, 24),
                children: [
                  _profileList('upc'),
                  const SizedBox(height: 12),
                  _profileList('isrc'),
                ],
              ),
      );
}
