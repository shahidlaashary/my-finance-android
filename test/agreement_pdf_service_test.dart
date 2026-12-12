import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:my_finance/modules/space/services/agreement_pdf_service.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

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
        '{{first_party_signed_at}}',
        '{{second_party_signed_at}}',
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
      'first_party_signed_at': '2026-01-03',
      'second_party_signed_at': '2026-01-04',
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
