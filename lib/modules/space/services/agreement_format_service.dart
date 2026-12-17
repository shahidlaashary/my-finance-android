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
  static const _scannedPdfEffectKey = 'agreement_scanned_pdf_effect';
  static const scannedPdfEffectKeys = <String>[
    'scannedPdfEffectEnabled',
    'scannedPdfEffectApproved',
    'scannedPdfScanIntensity',
    'scannedPdfPaperAge',
    'scannedPdfPaperDamage',
    'scannedPdfGrain',
    'scannedPdfEdgeShadow',
  ];
  static const scannedPdfEffectDefaults = <String, Object?>{
    'scannedPdfEffectEnabled': false,
    'scannedPdfEffectApproved': false,
    'scannedPdfScanIntensity': 35.0,
    'scannedPdfPaperAge': 15.0,
    'scannedPdfPaperDamage': 5.0,
    'scannedPdfGrain': 20.0,
    'scannedPdfEdgeShadow': 15.0,
  };
  static const defaultDeclarationEnglish =
      'This agreement has been prepared with the consent of both parties. All terms and conditions have been accepted after being read and understood.';
  static const defaultDeclarationUrdu =
      'یہ معاہدہ دونوں فریقین کی رضامندی سے تیار کیا گیا ہے۔ تمام شرائط و ضوابط پڑھنے اور سمجھنے کے بعد قبول کیے گئے ہیں۔';
  static const defaultAccuracyDeclarationEnglish =
      'I hereby declare that the information provided for this E-Stamp is true and correct to the best of my knowledge. I understand that this instrument is subject to applicable laws and the terms governing its use.';
  static const defaultAccuracyDeclarationUrdu =
      'میں تصدیق کرتا/کرتی ہوں کہ اس ای اسٹامپ پر درج تمام معلومات میرے علم اور فراہم کردہ ریکارڈ کے مطابق درست ہیں۔ میں سمجھتا/سمجھتی ہوں کہ اس دستاویز کا استعمال متعلقہ قوانین اور اس پر لاگو شرائط کے تابع ہے۔';
  static const defaultTransactionDeclarationEnglish =
      'Note: This transaction is valid for use for seven days from the date of issuance. The E-Stamp can be verified through the website or by scanning the QR code.';
  static const defaultTransactionDeclarationUrdu =
      'نوٹ: یہ ٹرانزیکشن تاریخ اجرا سے سات دنوں تک کے لیے قابل استعمال ہے۔ ای اسٹامپ کی تصدیق بذریعہ ویب سائٹ، کیو آر کوڈ سے کی جا سکتی ہے۔';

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
      {'key': 'first_party_role', 'label': 'First Party Role', 'stage': 'Stage 2'},
      {'key': 'second_party_role', 'label': 'Second Party Role', 'stage': 'Stage 2'},
      {'key': 'first_party_sign', 'label': 'First Party Sign', 'stage': 'Stage 2'},
      {'key': 'second_party_sign', 'label': 'Second Party Sign', 'stage': 'Stage 2'},
      {'key': 'first_party_signed', 'label': 'First Party Signed', 'stage': 'Stage 2'},
      {'key': 'second_party_signed', 'label': 'Second Party Signed', 'stage': 'Stage 2'},
      {'key': 'witness_name', 'label': 'Witness', 'stage': 'Stage 2'},
    ],
    'E-Stamp': [
      {'key': 'id', 'label': 'ID', 'stage': 'Stage 1'},
      {'key': 'type', 'label': 'Type', 'stage': 'Stage 1'},
      {'key': 'amount', 'label': 'Amount', 'stage': 'Stage 1'},
      {'key': 'description', 'label': 'Description', 'stage': 'Stage 1'},
      {'key': 'applicant', 'label': 'Applicant', 'stage': 'Stage 1'},
      {'key': 'cnic', 'label': 'CNIC / ID Number', 'stage': 'Stage 1'},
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
      {'key': 'first_party_role', 'label': 'First Party Role', 'stage': 'Stage 2'},
      {'key': 'second_party_role', 'label': 'Second Party Role', 'stage': 'Stage 2'},
      {'key': 'first_party_sign', 'label': 'First Party Sign', 'stage': 'Stage 2'},
      {'key': 'second_party_sign', 'label': 'Second Party Sign', 'stage': 'Stage 2'},
      {'key': 'first_party_signed', 'label': 'First Party Signed', 'stage': 'Stage 2'},
      {'key': 'second_party_signed', 'label': 'Second Party Signed', 'stage': 'Stage 2'},
      {'key': 'witness_name', 'label': 'Witness', 'stage': 'Stage 2'},
    ],
  };

  Map<String, Object?> defaults(String format) {
    final catalog = fieldCatalog[format] ?? fieldCatalog['General']!;
    return {
      'format': format,
      'pageSize': 'Legal',
      'customPageWidthMm': 210.0,
      'customPageHeightMm': 297.0,
      'marginLeft': 57.6,
      'marginTop': 21.6,
      'marginRight': 57.6,
      'marginBottom': 18.0,
      'fontFamily': 'Helvetica',
      'bodyFontSize': 10.5,
      'headingFontSize': 17.0,
      'lineSpacing': 3.0,
      'barcodeEnabled': true,
      'qrCodeEnabled': true,
      'vendorStampPosition': 'belowQrCode',
      if (format == 'E-Stamp') ...{
        'visible': true,
        'vendorStampRequired': false,
      },
      'qrVerificationTextEnabled': true,
      'declarationEnabled': true,
      'pageNumbersEnabled': true,
      'pageNumberLabel': 'Page',
      'declarationLanguage': 'English',
      'declarationType': 'standard',
      'declarationUrduFont': 'urdu',
      'declarationTextEnglish': defaultDeclarationEnglish,
      'declarationTextUrdu': defaultDeclarationUrdu,
      'declarationAccuracyTextEnglish': defaultAccuracyDeclarationEnglish,
      'declarationAccuracyTextUrdu': defaultAccuracyDeclarationUrdu,
      'fields': catalog.map((field) => {
        ...field,
        'visible': true,
        'required': const ['party_one', 'applicant', 'agreement_date'].contains(field['key']),
      }).toList(),
    };
  }

  Future<Map<String, Object?>> getScannedPdfEffect() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_scannedPdfEffectKey);
    if (raw == null || raw.isEmpty) {
      return Map<String, Object?>.from(scannedPdfEffectDefaults);
    }
    try {
      return <String, Object?>{
        ...scannedPdfEffectDefaults,
        ...Map<String, dynamic>.from(jsonDecode(raw) as Map),
      };
    } catch (_) {
      return Map<String, Object?>.from(scannedPdfEffectDefaults);
    }
  }

  Future<void> saveScannedPdfEffect(Map<String, Object?> value) async {
    final merged = <String, Object?>{
      ...scannedPdfEffectDefaults,
      for (final key in scannedPdfEffectKeys)
        if (value.containsKey(key)) key: value[key],
    };
    for (final key in scannedPdfEffectKeys.where((key) =>
        key != 'scannedPdfEffectEnabled' &&
        key != 'scannedPdfEffectApproved')) {
      merged[key] = ((merged[key] as num?)?.toDouble() ??
              (scannedPdfEffectDefaults[key] as double))
          .clamp(0.0, 100.0)
          .toDouble();
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_scannedPdfEffectKey, jsonEncode(merged));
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
    final allowedSizes = ['Legal', 'A4', 'Letter', 'A3', 'A5', 'Custom Size'];
    if (!allowedSizes.contains(merged['pageSize'])) {
      throw const FormatException('Select a supported page size.');
    }
    if (merged['pageSize'] == 'Custom Size') {
      final width = (merged['customPageWidthMm'] as num?)?.toDouble() ?? 210;
      final height = (merged['customPageHeightMm'] as num?)?.toDouble() ?? 297;
      if (width < 50 || width > 1000 || height < 50 || height > 1500) {
        throw const FormatException('Custom page width must be 50–1000 mm and height 50–1500 mm.');
      }
      merged['customPageWidthMm'] = width;
      merged['customPageHeightMm'] = height;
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

  static const List<String> defaultDescriptions = [
    'Affidavit', 'Agreement', 'Declaration',
    'Lease / Rent Deed', 'Power of Attorney', 'Undertaking',
  ];
  static const _descriptionsKey = 'agreement_descriptions';
  static const _enableDescriptionOnFormKey = 'space_agreement_allow_description_add_on_form_v1';

  Future<List<String>> getDescriptions() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_descriptionsKey) ?? defaultDescriptions;
  }

  Future<void> addDescription(String description) async {
    final clean = description.trim();
    if (clean.isEmpty) throw const FormatException('Description is required.');
    final values = await getDescriptions();
    if (values.any((value) => value.toLowerCase() == clean.toLowerCase())) {
      throw const FormatException('This Description already exists.');
    }
    values.add(clean);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_descriptionsKey, values);
  }

  Future<void> updateDescription(String oldValue, String newValue) async {
    final clean = newValue.trim();
    if (clean.isEmpty) throw const FormatException('Description is required.');
    final values = await getDescriptions();
    if (values.any((value) =>
        value.toLowerCase() == clean.toLowerCase() &&
        value.toLowerCase() != oldValue.toLowerCase())) {
      throw const FormatException('This Description already exists.');
    }
    final index = values.indexWhere((value) => value == oldValue);
    if (index < 0) throw const FormatException('Description was not found.');
    values[index] = clean;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_descriptionsKey, values);
  }

  Future<void> deleteDescription(String description) async {
    final values = await getDescriptions();
    values.removeWhere((value) => value == description);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_descriptionsKey, values);
  }

  Future<bool> getEnableDescriptionOnForm() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_enableDescriptionOnFormKey) ?? true;
  }

  Future<void> setEnableDescriptionOnForm(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enableDescriptionOnFormKey, value);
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
      'cnic': '12345-1234567-1',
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
      'first_party_sign': '',
      'second_party_sign': '',
      'first_party_signed': '',
      'second_party_signed': '',
      'format_config': config,
    };
    return sample;
  }
}
