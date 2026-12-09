import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/catalog/services/rights_management_service.dart';
import 'package:my_finance/modules/space/catalog/widgets/rights_forms.dart';

class CatalogueRightsForm extends StatefulWidget {
  const CatalogueRightsForm({super.key, this.initialKind = 'Holder'});
  final String initialKind;
  @override
  State<CatalogueRightsForm> createState() => _CatalogueRightsFormState();
}

class _CatalogueRightsFormState extends State<CatalogueRightsForm> {
  final _service = RightsManagementService();
  static const _kinds = ['Holder', 'Ownership', 'License', 'Claim'];
  late String _kind;
  List<Map<String, Object?>> _holders = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _kind = _kinds.contains(widget.initialKind) ? widget.initialKind : 'Holder';
    _loadHolders();
  }

  Future<void> _loadHolders() async {
    try {
      final rows = await _service.holders();
      if (!mounted) return;
      setState(() { _holders = rows; _loading = false; });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not load rights holders: $error')),
      );
    }
  }

  Future<void> _save(Map<String, Object?> data) async {
    final notesText = (data['notes'] as String? ?? '').trim();
    final notes = notesText.isEmpty ? null : notesText;
    final start = (data['startDate'] as String? ?? '').trim();
    final end = (data['endDate'] as String? ?? '').trim();
    if (_kind == 'Holder') {
      await _service.createHolder(
        name: data['name'] as String,
        type: data['holderType'] as String,
        contact: (data['contact'] as String? ?? '').trim().isEmpty ? null : data['contact'] as String,
        notes: notes,
      );
      await _loadHolders();
    } else if (_kind == 'Ownership') {
      final holderId = data['holderId'] as String?;
      if (holderId == null) throw ArgumentError('Select a rights holder.');
      final share = double.tryParse(data['share'] as String);
      if (share == null) throw ArgumentError('Enter a valid ownership percentage.');
      await _service.createOwnership(
        holderId: holderId,
        assetType: data['assetType'] as String,
        assetId: data['assetId'] as String,
        share: share,
        territory: data['territory'] as String,
        startDate: start.isEmpty ? null : start,
        endDate: end.isEmpty ? null : end,
        notes: notes,
      );
    } else if (_kind == 'License') {
      await _service.createLicense(
        assetType: data['assetType'] as String,
        assetId: data['assetId'] as String,
        licensor: data['licensor'] as String,
        licensee: data['licensee'] as String,
        usage: data['usage'] as String,
        territory: data['territory'] as String,
        startDate: start.isEmpty ? null : start,
        endDate: end.isEmpty ? null : end,
        exclusive: data['exclusive'] as bool,
        notes: notes,
        status: data['licenseStatus'] as String,
      );
    } else {
      await _service.createClaim(
        claimType: data['claimType'] as String,
        assetType: data['assetType'] as String,
        assetId: data['assetId'] as String,
        claimantName: data['claimant'] as String,
        respondentName: (data['respondent'] as String).trim().isEmpty
            ? null : data['respondent'] as String,
        title: data['title'] as String,
        description: data['description'] as String,
        priority: data['priority'] as String,
      );
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$_kind record saved successfully.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              style: ButtonStyle(
                visualDensity: VisualDensity.compact,
                padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                ),
                textStyle: const WidgetStatePropertyAll(
                  TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
              segments: const [
                ButtonSegment(
                  value: 'Holder',
                  label: FittedBox(fit: BoxFit.scaleDown, child: Text('Holder', maxLines: 1, softWrap: false)),
                ),
                ButtonSegment(
                  value: 'Ownership',
                  label: FittedBox(fit: BoxFit.scaleDown, child: Text('Ownership', maxLines: 1, softWrap: false)),
                ),
                ButtonSegment(
                  value: 'License',
                  label: FittedBox(fit: BoxFit.scaleDown, child: Text('License', maxLines: 1, softWrap: false)),
                ),
                ButtonSegment(
                  value: 'Claim',
                  label: FittedBox(fit: BoxFit.scaleDown, child: Text('Claim', maxLines: 1, softWrap: false)),
                ),
              ],
              selected: {_kind},
              onSelectionChanged: (value) {
                setState(() => _kind = value.first);
              },
            ),
          ),
        ),
        Expanded(
          child: KeyedSubtree(
            key: ValueKey(_kind),
            child: RightsForms(
              kind: _kind,
              holders: _holders,
              onSave: _save,
            ),
          ),
        ),
      ],
    );
  }
}
