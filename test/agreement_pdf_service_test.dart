import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:my_finance/modules/space/work/services/agreement_pdf_service.dart';
import 'package:my_finance/modules/space/work/services/agreement_mode_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));



  test('persists scanned PDF effect toggle and slider values', () async {
    final service = AgreementModeService.instance;
    await service.saveScannedPdfEffect({
      'scannedPdfEffectEnabled': true,
      'scannedPdfScanIntensity': 100.0,
      'scannedPdfPaperAge': 100.0,
      'scannedPdfPaperDamage': 100.0,
      'scannedPdfGrain': 100.0,
      'scannedPdfEdgeShadow': 100.0,
    });

    final saved = await service.getScannedPdfEffect();
    expect(saved['scannedPdfEffectEnabled'], isTrue);
    for (final key in AgreementModeService.scannedPdfEffectKeys.skip(1)) {
      expect(saved[key], 100.0);
    }
  });

  test('scanned E-Stamp sample includes the complete agreement stage', () async {
    final sample =
        await AgreementModeService.instance.sampleAgreement('E-Stamp');

    expect(sample['agreement_stage'], 2);
    expect(sample['agreement_clauses'], isNotEmpty);
  });

  test('uses the Agreement Form page size for PDF generation', () async {
    final page = await AgreementPdfService.instance.resolvePageFormat({
      'template_title_snapshot': 'General',
      'page_size': 'Letter',
    });
    expect(page.width, PdfPageFormat.letter.width);
    expect(page.height, PdfPageFormat.letter.height);
  });

  test('resolves every supported template placeholder from agreement data', () {
    final rendered = AgreementPdfService.instance.renderClauses({
      'template_body_snapshot': [
        '{{first_party}}',
        '{{second_party}}',
        '{{father_name}}',
        '{{address}}',
        '{{label_name}}',
        '{{territory}}',
        '{{term_years}}',
        '{{agreement_date}}',
        '{{first_party_role}}',
        '{{second_party_role}}',
        '{{witness_name}}',
        '{{first_party_signed}}',
        '{{second_party_signed}}',
        '{{track_details_table}}',
      ].join('|'),
      'party_one': 'First Person',
      'party_two': 'Second Person',
      's/o': 'Father Person',
      'address': 'DG Khan',
      'label_name': 'Example Label',
      'territory': 'Pakistan',
      'term_years': '5',
      'agreement_date': '2026-01-02',
      'first_party_role': 'Owner',
      'second_party_role': 'Licensee',
      'witness_name': 'Witness Person',
      'first_party_signed': '2026-01-03',
      'second_party_signed': '2026-01-04',
    });

    expect(rendered, contains('First Person'));
    expect(rendered, contains('Second Person'));
    expect(rendered, contains('Father Person'));
    expect(rendered, contains('DG Khan'));
    expect(rendered, contains('Example Label'));
    expect(rendered, contains('Pakistan'));
    expect(rendered, contains('5'));
    expect(rendered, contains('02 Jan 2026'));
    expect(rendered, contains('Owner'));
    expect(rendered, contains('Licensee'));
    expect(rendered, contains('Witness Person'));
    expect(rendered, contains('03 Jan 2026'));
    expect(rendered, contains('04 Jan 2026'));
    expect(rendered, contains('{{track_details_table}}'));
  });

  test('builds General PDF using applicant and S/O saved in agreement metadata', () async {
    final metadata = base64Encode(utf8.encode(jsonEncode({
      'applicant': 'General Applicant',
      's/o': 'General Father',
      'custom_field_values': {'registration_no': 'REG-100'},
    })));
    final bytes = await AgreementPdfService.instance.build({
      'title': 'General Metadata Test',
      'template_title_snapshot': 'General',
      'page_size': 'A4',
      'agreement_stage': 2,
      'category': 'Copyright Authorization',
      'agreement_clauses': 'I, {{first_party}}, son of {{father_name}}.',
      'party_one': '',
      'party_two': 'Second Person',
      'notes': '[[AGREEMENT_DATA:$metadata]]',
      'template_body_snapshot': 'I, {{first_party}}, son of {{father_name}}.',
      'agreement_date': '2026-12-12',
    });

    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(500));
  });

  test('builds E-Stamp PDF using applicant and S/O saved in stamp metadata', () async {
    final metadata = base64Encode(utf8.encode(jsonEncode({
      'id': 'PB-DGK-0123456789ABCDEF',
      'barcode_value': 'PB-DGK-1001',
      'type': 'Low Denomination',
      'amount': 'Rs 500/-',
      'description': 'Affidavit',
      'applicant': 'Stamp Applicant',
      's/o': 'Stamp Father',
      'agent': 'Self',
      'vendor': 'Test Vendor | PB-DGK-1001 | District Courts, Dera Ghazi Khan',
      'custom_field_values': {},
    })));
    final bytes = await AgreementPdfService.instance.build({
      'title': 'E-Stamp Metadata Test',
      'template_title_snapshot': 'E-Stamp',
      'page_size': 'Legal',
      'agreement_stage': 2,
      'category': 'Copyright Authorization',
      'reason': 'Copyright Authorization',
      'agreement_clauses': 'I, {{first_party}}, son of {{father_name}}.',
      'party_one': '',
      'party_two': 'Second Person',
      'notes': '[[ESTAMP_DATA:$metadata]]',
      'template_body_snapshot': 'I, {{first_party}}, son of {{father_name}}.',
      'agreement_date': '2026-12-12',
      'track_details': '[]',
    });

    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(500));
  });

  test('renders Urdu E-Stamp agreement heading and plain-text clauses with Urdu font', () async {
    final bytes = await AgreementPdfService.instance.build({
      'title': 'Urdu Agreement PDF Test',
      'template_title_snapshot': 'E-Stamp',
      'page_size': 'Legal',
      'agreement_stage': 2,
      'reason': 'حقوقِ اشاعت کا معاہدہ',
      'agreement_heading': 'حقوقِ اشاعت کا معاہدہ',
      'category': 'حقوقِ اشاعت',
      'agreement_clauses': '۱۔ حقوق اور اجازت\nیہ معاہدہ دونوں فریقین کی رضامندی سے تیار کیا گیا ہے۔ تمام شرائط و ضوابط قبول کیے گئے ہیں۔\n۲۔ ادائیگی\nفریقین ادائیگی کی شرائط پر متفق ہیں۔',
      'party_one': 'احمد',
      'party_two': 'محمد',
      's/o': 'علی',
      'notes': '',
      'track_details': '[]',
    });

    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(500));
  });

  test('builds a PDF from rich template field and track-table embeds', () async {
    final field = (String code, String label) => {
      'agreementTemplate': jsonEncode({
        'kind': 'field',
        'code': code,
        'label': label,
      }),
    };
    final body = '[[MY_FINANCE_QUILL_V1]]' + jsonEncode({
      'document': [
        {'insert': 'I, '},
        {'insert': field('{{first_party}}', 'First Party')},
        {'insert': ' residing at '},
        {'insert': field('{{father_name}}', 'Father Name')},
        {'insert': '.\n'},
        {'insert': field('{{track_details_table}}', 'Track Details Table')},
        {'insert': '\n'},
      ],
      'versions': [],
    });

    final bytes = await AgreementPdfService.instance.build({
      'title': 'PDF Compatibility Test',
      'template_body_snapshot': body,
      'agreement_clauses': 'I, {{first_party}}.',
      'party_one': 'First Person',
      's/o': 'Father Person',
      'track_details': jsonEncode([
        {
          'track_title': 'Track One',
          'artist': 'Artist One',
          'lyricist': 'Lyricist One',
          'composer': 'Composer One',
        },
      ]),
    });

    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(500));
  });
}
