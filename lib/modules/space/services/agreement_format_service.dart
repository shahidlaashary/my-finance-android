import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Stores the two reusable document-format definitions independently of
/// individual agreements. Changing a definition changes presentation only;
/// agreement records and their captured signatures are never rewritten.
class AgreementFormatService {
  AgreementFormatService._();
  static final AgreementFormatService instance = AgreementFormatService._();

  static const formats = ['General', 'E-Stamp'];
  static const _storagePrefix = 'space_agreement_format_v1_';

  static const Map<String, List<Map<String, String>>> fieldCatalog = {
    'General': [
      {'key': 'party_one', 'label': 'First Party', 'stage': 'Stage 1'},
      {'key': 's/o', 'label': 'S/O', 'stage': 'Stage 1'},
      {'key': 'address', 'label': 'Address', 'stage': 'Stage 1'},
      {'key': 'category', 'label': 'Reason', 'stage': 'Stage 1'},
      {'key': 'agreement_clauses', 'label': 'Agreement Clauses', 'stage': 'Stage 2'},
      {'key': 'party_two', 'label': 'Second Party', 'stage': 'Stage 2'},
      {'key': 'label_name', 'label': 'Label Name', 'stage': 'Stage 2'},
      {'key': 'territory', 'label': 'Territory', 'stage': 'Stage 2'},
      {'key': 'term_years', 'label': 'Agreement Term', 'stage': 'Stage 2'},
      {'key': 'agreement_date', 'label': 'Agreement Date', 'stage': 'Stage 2'},
      {'key': 'track_details', 'label': 'Track Details', 'stage': 'Stage 2'},
      {'key': 'first_party_role', 'label': 'Role', 'stage': 'Stage 2'},
      {'key': 'second_party_role', 'label': 'Role', 'stage': 'Stage 2'},
      {'key': 'signature_data', 'label': 'Signature', 'stage': 'Stage 2'},
      {'key': 'signature_data_two', 'label': 'Signature', 'stage': 'Stage 2'},
      {'key': 'first_party_signed_at', 'label': 'Date', 'stage': 'Stage 2'},
      {'key': 'second_party_signed_at', 'label': 'Date', 'stage': 'Stage 2'},
      {'key': 'witness_name', 'label': 'Witness', 'stage': 'Stage 2'},
    ],
    'E-Stamp': [
      {'key': 'id', 'label': 'ID', 'stage': 'Stage 1'},
      {'key': 'type', 'label': 'Type', 'stage': 'Stage 1'},
      {'key': 'amount', 'label': 'Amount', 'stage': 'Stage 1'},
      {'key': 'description', 'label': 'Description', 'stage': 'Stage 1'},
      {'key': 'applicant', 'label': 'Applicant', 'stage': 'Stage 1'},
      {'key': 's/o', 'label': 'S/O', 'stage': 'Stage 1'},
      {'key': 'agent', 'label': 'Agent', 'stage': 'Stage 1'},
      {'key': 'address', 'label': 'Address', 'stage': 'Stage 1'},
      {'key': 'issue_date', 'label': 'Issue Date', 'stage': 'Stage 1'},
      {'key': 'validity', 'label': 'Delisted On / Validity', 'stage': 'Stage 1'},
      {'key': 'amount_words', 'label': 'Amount in Words', 'stage': 'Stage 1'},
      {'key': 'reason', 'label': 'Reason', 'stage': 'Stage 1'},
      {'key': 'vendor', 'label': 'Vendor Information', 'stage': 'Stage 1'},
      {'key': 'agreement_clauses', 'label': 'Agreement Clauses', 'stage': 'Stage 2'},
      {'key': 'party_one', 'label': 'First Party', 'stage': 'Stage 2'},
      {'key': 'party_two', 'label': 'Second Party', 'stage': 'Stage 2'},
      {'key': 'label_name', 'label': 'Label Name', 'stage': 'Stage 2'},
      {'key': 'territory', 'label': 'Territory', 'stage': 'Stage 2'},
      {'key': 'term_years', 'label': 'Agreement Term', 'stage': 'Stage 2'},
      {'key': 'agreement_date', 'label': 'Agreement Date', 'stage': 'Stage 2'},
      {'key': 'track_details', 'label': 'Track Details', 'stage': 'Stage 2'},
      {'key': 'first_party_role', 'label': 'Role', 'stage': 'Stage 2'},
      {'key': 'second_party_role', 'label': 'Role', 'stage': 'Stage 2'},
      {'key': 'signature_data', 'label': 'Signature', 'stage': 'Stage 2'},
      {'key': 'signature_data_two', 'label': 'Signature', 'stage': 'Stage 2'},
      {'key': 'first_party_signed_at', 'label': 'Date', 'stage': 'Stage 2'},
      {'key': 'second_party_signed_at', 'label': 'Date', 'stage': 'Stage 2'},
      {'key': 'witness_name', 'label': 'Witness', 'stage': 'Stage 2'},
    ],
  };

  Map<String, Object?> defaults(String format) {
    final catalog = fieldCatalog[format] ?? fieldCatalog['General']!;
    return {
      'format': format,
      'pageSize': format == 'E-Stamp' ? 'Legal' : 'A4',
      'marginLeft': 57.6,
      'marginTop': 21.6,
      'marginRight': 57.6,
      'marginBottom': 18.0,
      'fontFamily': 'Helvetica',
      'bodyFontSize': 10.5,
      'headingFontSize': 17.0,
      'lineSpacing': 3.0,
      'fields': catalog.map((field) => {
        ...field,
        'visible': true,
        'required': const ['party_one', 'applicant', 'agreement_date'].contains(field['key']),
      }).toList(),
    };
  }

  Future<Map<String, Object?>> getFormat(String format) async {
    if (!formats.contains(format)) throw ArgumentError.value(format, 'format');
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_storagePrefix$format');
    final base = defaults(format);
    if (raw == null || raw.isEmpty) return base;
    try {
      final decoded = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final result = <String, Object?>{...base, ...decoded};
      final defaultFields = (base['fields'] as List).cast<Map<String, Object?>>();
      final savedFields = (decoded['fields'] as List?)
          ?.whereType<Map>()
          .map((item) => Map<String, Object?>.from(item))
          .toList() ?? [];
      final defaultsByKey = {
        for (final field in defaultFields) field['key'].toString(): field,
      };
      final mergedFields = <Map<String, Object?>>[];
      // Keep the user's saved field order; append newly introduced defaults.
      for (final saved in savedFields) {
        final key = saved['key']?.toString() ?? '';
        final defaultField = defaultsByKey.remove(key);
        if (defaultField != null) {
          final merged = <String, Object?>{...defaultField, ...saved};
          mergedFields.add(merged);
        } else if (saved['custom'] == true) {
          mergedFields.add(saved);
        }
      }
      for (final field in defaultFields) {
        final key = field['key']?.toString() ?? '';
        if (defaultsByKey.containsKey(key)) mergedFields.add(field);
      }
      result['fields'] = mergedFields;
      return result;
    } catch (_) {
      return base;
    }
  }

  Future<void> saveFormat(String format, Map<String, Object?> value) async {
    if (!formats.contains(format)) throw ArgumentError.value(format, 'format');
    final merged = <String, Object?>{...defaults(format), ...value, 'format': format};
    final allowedSizes = ['Legal', 'A4', 'Letter'];
    if (!allowedSizes.contains(merged['pageSize'])) {
      throw const FormatException('Select a supported page size.');
    }
    for (final key in ['marginLeft', 'marginTop', 'marginRight', 'marginBottom']) {
      final margin = (merged[key] as num?)?.toDouble() ?? 0;
      if (margin < 0 || margin > 144) {
        throw const FormatException('Margins must be between 0 and 144 points.');
      }
      merged[key] = margin;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('$_storagePrefix$format', jsonEncode(merged));
  }

  static const List<String> defaultEStampDescriptions = [
    'Affidavit', 'Agreement', 'Declaration',
    'Lease / Rent Deed', 'Power of Attorney', 'Undertaking',
  ];
  static const _eStampDescriptionsKey = 'space_e_stamp_descriptions_v1';
  static const _eStampFormAddKey = 'space_e_stamp_allow_form_add_v1';

  Future<List<String>> getEStampDescriptions() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_eStampDescriptionsKey);
    final source = raw ?? defaultEStampDescriptions;
    // One-time cleanup of the retired built-in value from existing installs.
    final values = source
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty && value.toLowerCase() != 'other')
        .toSet()
        .toList();
    if (raw == null || values.length != raw.length ||
        values.asMap().entries.any((entry) => entry.value != raw[entry.key])) {
      await prefs.setStringList(_eStampDescriptionsKey, values);
    }
    return values;
  }

  Future<void> addEStampDescription(String description) async {
    final clean = description.trim();
    if (clean.isEmpty) throw const FormatException('Description is required.');
    if (clean.toLowerCase() == 'other') {
      throw const FormatException('Other is not an available E-Stamp Description.');
    }
    final values = await getEStampDescriptions();
    if (values.any((value) => value.toLowerCase() == clean.toLowerCase())) {
      throw const FormatException('This E-Stamp Description already exists.');
    }
    values.add(clean);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_eStampDescriptionsKey, values);
  }

  Future<void> updateEStampDescription(String oldValue, String newValue) async {
    final clean = newValue.trim();
    if (clean.isEmpty) throw const FormatException('Description is required.');
    if (clean.toLowerCase() == 'other') {
      throw const FormatException('Other is not an available E-Stamp Description.');
    }
    final values = await getEStampDescriptions();
    if (values.any((value) =>
        value.toLowerCase() == clean.toLowerCase() &&
        value.toLowerCase() != oldValue.toLowerCase())) {
      throw const FormatException('This E-Stamp Description already exists.');
    }
    final index = values.indexWhere((value) => value == oldValue);
    if (index < 0) throw const FormatException('Description was not found.');
    values[index] = clean;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_eStampDescriptionsKey, values);
  }

  Future<void> deleteEStampDescription(String description) async {
    final values = await getEStampDescriptions();
    values.removeWhere((value) => value == description);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_eStampDescriptionsKey, values);
  }

  Future<bool> getAllowEStampDescriptionAddOnAgreementForm() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_eStampFormAddKey) ?? true;
  }

  Future<void> setAllowEStampDescriptionAddOnAgreementForm(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_eStampFormAddKey, value);
  }

  Future<Map<String, Object?>> sampleAgreement(String format) async {
    final config = await getFormat(format);
    final sample = <String, Object?>{
      'title': 'Sample Agreement',
      'template_title_snapshot': format,
      'agreement_heading': 'MUSIC RIGHTS AGREEMENT',
      'category': 'Music Rights Agreement',
      'reason': 'Music Rights Agreement',
      'id': 'PB-DGK-1234567890ABCDEF',
      'type': 'Low Denomination',
      'amount': 'Rs 500/-',
      'description': 'Agreement',
      'applicant': 'Sample Rights Holder',
      's/o': 'Sample Father',
      'agent': 'Self',
      'issue_date': '08/12/2026',
      'validity': '15/12/2026',
      'amount_words': 'Five Hundred Rupees Only',
      'vendor': 'Sample Vendor | PB-DGK-1001 | District Courts, Dera Ghazi Khan',
      'party_one': 'Sample Rights Holder',
      'party_two': 'PTV Digital',
      'status': 'Draft',
      'agreement_date': '2026-12-08',
      'page_size': config['pageSize'],
      // The built-in E-Stamp format preview represents Stage 1 only.
      // Real agreements retain their own agreement_stage value and Stage 2 content.
      'agreement_stage': format == 'E-Stamp' ? 1 : 2,
      'agreement_clauses': '1. Rights Holder & Authorization\nI, {{first_party}}, residing at {{address}}, authorize {{label_name}} as my exclusive digital content partner.\n\n2. Ownership Declaration\nThe rights holder confirms ownership of the listed content.',
      'template_body_snapshot': '1. Rights Holder & Authorization\nI, {{first_party}}, residing at {{address}}, authorize {{label_name}} as my exclusive digital content partner.\n\n2. Ownership Declaration\nThe rights holder confirms ownership of the listed content.',
      'address': 'Dera Ghazi Khan, Pakistan',
      'label_name': 'PTV Digital',
      'territory': 'Worldwide',
      'term_years': '10',
      'track_details': '[{"track_title":"Sample Track","artist":"Sample Artist","lyricist":"Sample Lyricist","composer":"Sample Composer"}]',
      'first_party_role': 'Owner / Rights Holder',
      'second_party_role': 'Exclusive Rights Licensee',
      'witness_name': 'Sample Witness',
      'notes': '',
      'signature_data': '',
      'signature_data_two': '',
      'first_party_signed_at': '',
      'second_party_signed_at': '',
      'format_config': config,
    };
    return sample;
  }
}
