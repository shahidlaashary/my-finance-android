import 'dart:convert';
import 'dart:typed_data';
import 'package:barcode/barcode.dart' as barcode;

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// Saved agreement snapshot aur selected page size se PDF banata hai.
/// User ka saved document template library ki baad wali tabdeeli se dobara render nahi hota.
class AgreementPdfService {
  AgreementPdfService._();
  static final instance = AgreementPdfService._();

  String _value(Map<String, Object?> data, String key, [String fallback = '']) {
    final value = data[key]?.toString().trim() ?? '';
    return value.isEmpty ? fallback : value;
  }

  PdfPageFormat _pageFormat(Map<String, Object?> data) {
    switch (_value(data, 'page_size', _value(data, 'template_title_snapshot', _value(data, 'title')) == 'E-Stamp Agreement' ? 'Legal' : 'A4')) {
      case 'Legal': return PdfPageFormat.legal;
      case 'Letter': return PdfPageFormat.letter;
      case 'A4':
      default: return PdfPageFormat.a4;
    }
  }

  String _formatEStampDate(String value) {
    final raw = value.trim();
    if (raw.isEmpty) return raw;

    DateTime? date;
    final dayFirst = RegExp(r'^(\d{1,2})[/-](\d{1,2})[/-](\d{4})').firstMatch(raw);
    if (dayFirst != null) {
      date = DateTime.tryParse(
        '${dayFirst.group(3)}-${dayFirst.group(2)!.padLeft(2, '0')}-${dayFirst.group(1)!.padLeft(2, '0')}',
      );
    } else {
      date = DateTime.tryParse(raw);
    }
    if (date == null) return raw;

    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${date.day.toString().padLeft(2, '0')} ${months[date.month - 1]} ${date.year}';
  }


  String _formatEStampIssueDate(String value) {
    final date = _formatEStampDate(value);
    if (date.isEmpty) return date;
    final time = RegExp(r'(\d{1,2}:\d{2}:\d{2}\s*(?:AM|PM))', caseSensitive: false)
        .firstMatch(value.trim());
    return time == null ? date : '$date ${time.group(1)}';
  }

  String renderClauses(Map<String, Object?> data) {
    var body = _value(data, 'template_body_snapshot',
        'Agreement terms have not been added.');
    final territory = _value(data, 'territory', 'Worldwide');
    final replacements = <String, String>{
      '{{first_party}}': _value(data, 'party_one', '[First Party]'),
      '{{second_party}}': _value(data, 'party_two', '[Second Party]'),
      '{{address}}': _value(data, 'address', '[Address]'),
      '{{label_name}}': _value(data, 'label_name', '[Label]'),
      '{{territory}}': territory,
      '{{term_years}}': _value(data, 'term_years', '10'),
      '{{agreement_date}}': _value(data, 'agreement_date', '[Agreement Date]'),
    };
    replacements.forEach((key, value) => body = body.replaceAll(key, value));
    // Older saved template snapshots may contain a literal "worldwide"
    // instead of the territory placeholder. Keep their wording consistent
    // with the selected territory without ever expanding region membership.
    if (territory.toLowerCase() != 'worldwide') {
      body = body.replaceAll(RegExp(r'\bworldwide\b', caseSensitive: false), 'in ' + territory);
    }
    return body;
  }

  Future<Uint8List> build(Map<String, Object?> data) async {
    if (_value(data, 'template_title_snapshot', _value(data, 'title')) == 'E-Stamp Agreement') return _buildEStamp(data);
    final document = pw.Document();
    final title = _value(data, 'title', _value(data, 'template_title_snapshot', 'Music Rights Agreement'));
    final clauses = renderClauses(data);
    final tracks = _value(data, 'track_details');
    final trackRows = tracks.split('\n').map((line) => line.trim())
        .where((line) => line.isNotEmpty).toList();
    final clauseParts = clauses.split('{{track_details_table}}');
    final trackTable = pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text('Track Details', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12)),
      pw.SizedBox(height: 6),
      pw.Table(
        border: pw.TableBorder.all(color: PdfColors.grey700, width: .6),
        columnWidths: {0: const pw.FlexColumnWidth(1), 1: const pw.FlexColumnWidth(4)},
        children: [
          pw.TableRow(decoration: const pw.BoxDecoration(color: PdfColors.grey200),
            children: ['Sr.', 'Track Details'].map((v) =>
              pw.Padding(padding: const pw.EdgeInsets.all(6),
                child: pw.Text(v, style: pw.TextStyle(fontWeight: pw.FontWeight.bold)))).toList()),
          ...trackRows.asMap().entries.map((entry) => pw.TableRow(children: [
            pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text('${entry.key + 1}')),
            pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text(entry.value)),
          ])),
        ],
      ),
      pw.SizedBox(height: 16),
    ]);

    document.addPage(pw.MultiPage(
      pageFormat: _pageFormat(data),
      // Agreement PDF page margins: 0.75 inch on all four sides (54 pt).
      margin: const pw.EdgeInsets.fromLTRB(54, 54, 54, 54),
      theme: pw.ThemeData.withFont(
        base: pw.Font.helvetica(),
        bold: pw.Font.helveticaBold(),
        italic: pw.Font.helveticaOblique(),
        boldItalic: pw.Font.helveticaBoldOblique(),
      ),
      build: (context) => [
        pw.Center(child: pw.Text(title,
          style: pw.TextStyle(fontSize: 19, fontWeight: pw.FontWeight.bold,
            decoration: pw.TextDecoration.underline))),
        pw.SizedBox(height: 20),
        pw.SizedBox(height: 12),
        pw.Text('Terms and Conditions', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12)),
        pw.SizedBox(height: 8),
        ...clauseParts.asMap().entries.expand((part) => <pw.Widget>[
          ...part.value.split(RegExp(r'(?=\d+\.\s)')).where((s) => s.trim().isNotEmpty).map((clause) {
            final text = clause.trim();
            final lineBreak = text.indexOf('\n');
            final heading = lineBreak > 0 ? text.substring(0, lineBreak).trim() : '';
            final body = lineBreak > 0 ? text.substring(lineBreak + 1).trim() : text;
            final hasHeading = RegExp(r'^\d+\.\s+.+$').hasMatch(heading);
            return pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 9),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  if (hasHeading)
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(bottom: 4),
                      child: pw.Text(heading,
                        style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
                    ),
                  pw.Text(hasHeading ? body : text, textAlign: pw.TextAlign.justify,
                    style: const pw.TextStyle(fontSize: 10.5, lineSpacing: 3)),
                ],
              ),
            );
          }),
          if (part.key < clauseParts.length - 1 && trackRows.isNotEmpty) trackTable,
        ]),
        pw.SizedBox(height: 28),
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('Name: ${_value(data, 'party_one')}'),
            pw.SizedBox(height: 8),
            if (_value(data, 'signature_data').isNotEmpty)
              pw.Image(pw.MemoryImage(base64Decode(_value(data, 'signature_data'))), width: 145, height: 48, fit: pw.BoxFit.contain),
            pw.SizedBox(height: 8),
            pw.Text('Designation: ${_value(data, 'designation', 'Artist / Producer / Owner')}'),
            pw.SizedBox(height: 8),
            pw.Container(width: 180, height: 1, color: PdfColors.black),
            pw.Text('Signature of First Party', style: const pw.TextStyle(fontSize: 9)),
            pw.SizedBox(height: 4),
            pw.Text('Date: ${_formatEStampDate(_value(data, 'first_party_signed_at'))}'),
          ])),
          pw.SizedBox(width: 24),
          pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('Name: ${_value(data, 'party_two')}'),
            pw.SizedBox(height: 8),
            if (_value(data, 'signature_data_two').isNotEmpty)
              pw.Image(pw.MemoryImage(base64Decode(_value(data, 'signature_data_two'))), width: 145, height: 48, fit: pw.BoxFit.contain),
            pw.SizedBox(height: 8),
            pw.Container(width: 180, height: 1, color: PdfColors.black),
            pw.Text('Signature of Second Party', style: const pw.TextStyle(fontSize: 9)),
            pw.SizedBox(height: 4),
            pw.Text('Date: ${_formatEStampDate(_value(data, 'second_party_signed_at'))}'),
          ])),
        ]),
        pw.SizedBox(height: 28),
        pw.Text('Witness: ${_value(data, 'witness_name', '____________________________')}'),

      ],
    ));
    return document.save();
  }

  List<pw.Widget> _buildEStampAgreementSection(Map<String, Object?> data) {
    final clauseData = Map<String, Object?>.from(data)
      ..['template_body_snapshot'] = _value(data, 'agreement_clauses',
          'Agreement clauses have not been added.');
    final heading = _value(data, 'agreement_heading',
        _value(data, 'category', 'Agreement'));
    final clauses = renderClauses(clauseData);
    final rawTrackDetails = _value(data, 'track_details');
    final List<Map<String, String>> trackRows = [];
    try {
      final decoded = jsonDecode(rawTrackDetails);
      if (decoded is List) {
        for (final item in decoded) {
          if (item is Map) {
            final row = <String, String>{
              'track_title': item['track_title']?.toString() ?? '',
              'artist': item['artist']?.toString() ?? '',
              'lyricist': item['lyricist']?.toString() ?? '',
              'composer': item['composer']?.toString() ?? '',
            };
            if (row.values.any((value) => value.trim().isNotEmpty)) trackRows.add(row);
          }
        }
      }
    } catch (_) {
      // Keep compatibility with existing E-Stamp records containing plain-text lines.
      for (final line in rawTrackDetails.split('\n').map((value) => value.trim()).where((value) => value.isNotEmpty)) {
        trackRows.add({'track_title': line, 'artist': '', 'lyricist': '', 'composer': ''});
      }
    }
    final clauseParts = clauses.split('{{track_details_table}}');

    final trackTable = <pw.Widget>[
      pw.Text('Track Details',
          style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12)),
      pw.SizedBox(height: 6),
      pw.Table(
        border: pw.TableBorder.all(color: PdfColors.grey700, width: .6),
        columnWidths: {
          0: const pw.FlexColumnWidth(.65),
          1: const pw.FlexColumnWidth(2.1),
          2: const pw.FlexColumnWidth(1.2),
          3: const pw.FlexColumnWidth(1.2),
          4: const pw.FlexColumnWidth(1.2),
        },
        children: [
          pw.TableRow(
            decoration: const pw.BoxDecoration(color: PdfColors.grey200),
            children: ['Sr. No.', 'Track Title', 'Artist', 'Lyricist', 'Composer'].map((value) =>
              pw.Padding(
                padding: const pw.EdgeInsets.all(4),
                child: pw.Text(value,
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5)),
              ),
            ).toList(),
          ),
          ...trackRows.asMap().entries.map((entry) => pw.TableRow(children: [
            pw.Padding(padding: const pw.EdgeInsets.all(4), child: pw.Text('${entry.key + 1}', style: const pw.TextStyle(fontSize: 8.5))),
            ...['track_title', 'artist', 'lyricist', 'composer'].map((key) =>
              pw.Padding(
                padding: const pw.EdgeInsets.all(4),
                child: pw.Text(entry.value[key] ?? '', style: const pw.TextStyle(fontSize: 8.5)),
              ),
            ),
          ])),
        ],
      ),
      pw.SizedBox(height: 16),
    ];

    final clauseWidgets = clauseParts.asMap().entries.expand((part) => <pw.Widget>[
      ...part.value
          .split(RegExp(r'(?=\d+\.\s)'))
          .where((value) => value.trim().isNotEmpty)
          .map((clause) => pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 9),
            child: pw.Text(
              clause.trim(),
              textAlign: pw.TextAlign.justify,
              style: const pw.TextStyle(fontSize: 10.5, lineSpacing: 3),
            ),
          )),
      if (part.key < clauseParts.length - 1 && trackRows.isNotEmpty)
        ...trackTable,
    ]);

    String partyDate(String raw) {
      final parsed = DateTime.tryParse(raw);
      if (parsed == null) return '';
      const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
      return '${parsed.day.toString().padLeft(2, '0')} ${months[parsed.month - 1]} ${parsed.year}';
    }

    pw.Widget partyLabel(String label, String value, {bool underlineValue = false}) =>
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 7),
          child: pw.RichText(text: pw.TextSpan(children: [
            pw.TextSpan(text: '$label: ', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
            pw.TextSpan(
              text: value,
              style: pw.TextStyle(
                decoration: underlineValue ? pw.TextDecoration.underline : pw.TextDecoration.none,
              ),
            ),
          ])),
        );

    pw.Widget partyBlock({
      required String name,
      required String role,
      required String signature,
      required String signedAt,
    }) {
      final date = partyDate(signedAt);
      return pw.Expanded(
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            partyLabel('Name', name, underlineValue: true),
            partyLabel('Role', role),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Text('Signature:', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(width: 4),
                pw.SizedBox(
                  width: 100,
                  child: pw.SizedBox(
                    height: 36,
                    child: pw.Stack(
                      children: [
                        pw.Positioned(
                          left: 0,
                          right: 0,
                          bottom: 6,
                          child: pw.Container(height: 1, color: PdfColors.black),
                        ),
                        if (signature.isNotEmpty)
                          pw.Positioned(
                            left: 0,
                            bottom: 7,
                            child: pw.Image(
                              pw.MemoryImage(base64Decode(signature)),
                              width: 145,
                              height: 34,
                              fit: pw.BoxFit.contain,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 0),
            partyLabel('Date', date),
          ],
        ),
      );
    }

    final witnessName = _value(data, 'witness_name').trim();

    return <pw.Widget>[
      pw.Center(
        child: pw.Text(
          heading,
          textAlign: pw.TextAlign.center,
          style: pw.TextStyle(fontSize: 17, fontWeight: pw.FontWeight.bold),
        ),
      ),
      pw.SizedBox(height: 14),
      pw.Text('Terms and Conditions',
          style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12)),
      pw.SizedBox(height: 8),
      ...clauseWidgets,
      pw.SizedBox(height: 18),
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        partyBlock(
          name: _value(data, 'stamp_applicant', _value(data, 'party_one')),
          role: _value(data, 'first_party_role', _value(data, 'designation', 'Owner / Rights Holder')),
          signature: _value(data, 'signature_data'),
          signedAt: _value(data, 'first_party_signed_at'),
        ),
        pw.SizedBox(width: 32),
        partyBlock(
          name: _value(data, 'party_two'),
          role: _value(data, 'second_party_role', _value(data, 'designation', 'Exclusive Rights Licensee')),
          signature: _value(data, 'signature_data_two'),
          signedAt: _value(data, 'second_party_signed_at'),
        ),
      ]),
      if (witnessName.isNotEmpty) ...[
        pw.SizedBox(height: 20),
        partyLabel('Witness', witnessName),
      ],
    ];
  }

  Future<Uint8List> _buildEStamp(Map<String, Object?> data) async {
    final document = pw.Document();
    final rawNotes = _value(data, 'notes');
    final match = RegExp(r'\[\[ESTAMP_DATA:([^\]]+)\]\]').firstMatch(rawNotes);
    Map<String, dynamic> meta = {};
    if (match != null) { try { meta = Map<String, dynamic>.from(jsonDecode(utf8.decode(base64Decode(match.group(1)!)))); } catch (_) {} }
    String v(String key, String fallback) => meta[key]?.toString() ?? fallback;
    final stampId = _value(data, 'stamp_id', v('id', 'PB-DGK-B428A25B637F5254'));
    final pageFormat = _pageFormat(data);
    const barcodeWidth = 170.0; // Ends at the PB-DGK-B4 point in the ID value below.
    final stampBarcode = barcode.Barcode.code128();

    // Keep the first three data rows at their existing font and padding.
    // QR dimensions follow the rendered height of barcode + ID + Type + Amount.
    // Values that wrap onto another line are included in the height calculation.
    const fieldFontSize = 8.5;
    const fieldLineHeight = fieldFontSize * 1.2;
    const fieldBottomPadding = 1.5;
    const barcodeHeight = 36.0;
    const barcodeFieldGap = 5.0;
    const labelWidth = 120.0;
    // Page width minus 0.70-inch left/right margins, QR gap, and QR itself.
    // The first three values normally fit on one line; this estimate also
    // accounts for longer database values so the QR remains aligned to the block.
    double qrSizeFor(List<List<String>> rows) {
      var height = barcodeHeight + barcodeFieldGap;
      final availableValueWidth = pageFormat.width - 50.4 - 50.4 - 12.0 - 76.0 - labelWidth;
      for (final row in rows.take(3)) {
        final valueLines = (row[1].length / (availableValueWidth / (fieldFontSize * 0.52))).ceil().clamp(1, 100);
        final labelLines = (row[0].length / (labelWidth / (fieldFontSize * 0.52))).ceil().clamp(1, 100);
        final lines = valueLines > labelLines ? valueLines : labelLines;
        height += lines * fieldLineHeight + fieldBottomPadding;
      }
      return height;
    }
    final fields = <List<String>>[
      ['ID', stampId], ['Type', _value(data, 'stamp_type', v('type', 'Low Denomination'))],
      ['Amount', _value(data, 'stamp_amount', v('amount', 'Rs 100/-'))],
      ['Description', _value(data, 'stamp_description', v('description', 'AFFIDAVIT-4'))],
      ['Applicant', _value(data, 'stamp_applicant', v('applicant', '[Applicant Name]'))],
      ['S/O', _value(data, 'stamp_father', v('father', '[Father Name]'))],
      ['Agent', _value(data, 'stamp_agent', v('agent', 'Self'))],
      ['Address', _value(data, 'address', '[Address]')],
      ['Issue Date', _formatEStampIssueDate(_value(data, 'stamp_issue_date', v('issue_date', '')))],
      ['Delisted On/Validity', _formatEStampIssueDate(_value(data, 'stamp_validity', v('validity', '')))],
      ['Amount in Words', _value(data, 'stamp_amount_words', v('amount_words', 'One Hundred Rupees Only'))],
      ['Reason', _value(data, 'stamp_reason', v('reason', _value(data, 'category')))],
      ['Vender Information', _value(data, 'stamp_vendor', v('vendor', '[Vendor Information]'))],
    ];
    final qrSize = qrSizeFor(fields);
    final stampQr = barcode.Barcode.qrCode();
    pw.Widget fieldRow(List<String> row, int index) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: fieldBottomPadding),
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.SizedBox(width: labelWidth, child: pw.Text('${row[0]} :',
          style: const pw.TextStyle(fontSize: fieldFontSize))),
        pw.Expanded(child: pw.Text(row[1],
          style: pw.TextStyle(fontSize: fieldFontSize,
            fontWeight: index <= 2 ? pw.FontWeight.bold : pw.FontWeight.normal))),
      ]),
    );

    document.addPage(pw.MultiPage(
      pageFormat: pageFormat,
      // E-Stamp PDF page margins for both stages: 0.70 inch left/right and 0.65 inch top/bottom.
      margin: const pw.EdgeInsets.fromLTRB(50.4, 46.8, 50.4, 46.8),
      build: (_) => [
        // Keep the complete E-Stamp header (including the agreement note and
        // agreement heading) together on page one. Let clauses paginate
        // independently after this fixed block.
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Container(
              width: double.infinity,
              alignment: pw.Alignment.center,
              child: pw.Text('E-STAMP',
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold,
                  decoration: pw.TextDecoration.underline))),
            pw.SizedBox(height: 6),
            pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Expanded(child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.BarcodeWidget(
                    barcode: stampBarcode,
                    data: stampId,
                    width: barcodeWidth,
                    height: barcodeHeight,
                    drawText: false,
                  ),
                  pw.SizedBox(height: barcodeFieldGap),
                  ...fields.take(3).toList().asMap().entries
                    .map((entry) => fieldRow(entry.value, entry.key)),
                ],
              )),
              pw.SizedBox(width: 12),
              pw.BarcodeWidget(
                barcode: stampQr,
                data: stampId,
                width: qrSize,
                height: qrSize,
              ),
            ]),
            pw.SizedBox(height: 8),
            ...fields.skip(3).toList().asMap().entries
              .map((entry) => fieldRow(entry.value, entry.key + 3)),
            pw.SizedBox(height: 8),
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.all(8),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.black, width: 1)),
              child: pw.Text(
                'This agreement has been prepared with the consent of both parties. All terms and conditions have been accepted after being read and understood.',
                textAlign: pw.TextAlign.justify,
                style: const pw.TextStyle(fontSize: 11, lineSpacing: 3),
              ),
            ),
          ],
        ),
        if ((data['agreement_stage'] as num?)?.toInt() == 2) ...[
          pw.SizedBox(height: 10),
          ..._buildEStampAgreementSection(data),
        ],
      ],
    ));
    return document.save();
  }

  Future<void> printAgreement(Map<String, Object?> data) async {
    final bytes = await build(data);
    await Printing.layoutPdf(
      onLayout: (_) async => bytes,
      name: '${_value(data, 'title', 'Music Rights Agreement')}.pdf',
      format: _pageFormat(data),
      dynamicLayout: false,
      usePrinterSettings: false,
    );
  }

  Future<void> shareAgreement(Map<String, Object?> data) async {
    final bytes = await build(data);
    final safeName = _value(data, 'title', 'Music Rights Agreement')
      .replaceAll(RegExp(r'[^a-zA-Z0-9 _-]'), '').trim().replaceAll(' ', '_');
    await Printing.sharePdf(bytes: bytes,
      filename: '${safeName.isEmpty ? 'Music_Rights_Agreement' : safeName}.pdf');
  }
}
).hasMatch(heading);
            return pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 9),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  if (hasHeading)
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(bottom: 4),
                      child: pw.Text(heading,
                        style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
                    ),
                  pw.Text(hasHeading ? body : text, textAlign: pw.TextAlign.justify,
                    style: const pw.TextStyle(fontSize: 10.5, lineSpacing: 3)),
                ],
              ),
            );
          }),
          if (part.key < clauseParts.length - 1 && trackRows.isNotEmpty) trackTable,
        ]),
        pw.SizedBox(height: 28),
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('Name: ${_value(data, 'party_one')}'),
            pw.SizedBox(height: 8),
            if (_value(data, 'signature_data').isNotEmpty)
              pw.Image(pw.MemoryImage(base64Decode(_value(data, 'signature_data'))), width: 145, height: 48, fit: pw.BoxFit.contain),
            pw.SizedBox(height: 8),
            pw.Text('Designation: ${_value(data, 'designation', 'Artist / Producer / Owner')}'),
            pw.SizedBox(height: 8),
            pw.Container(width: 180, height: 1, color: PdfColors.black),
            pw.Text('Signature of First Party', style: const pw.TextStyle(fontSize: 9)),
            pw.SizedBox(height: 4),
            pw.Text('Date: ${_formatEStampDate(_value(data, 'first_party_signed_at'))}'),
          ])),
          pw.SizedBox(width: 24),
          pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('Name: ${_value(data, 'party_two')}'),
            pw.SizedBox(height: 8),
            if (_value(data, 'signature_data_two').isNotEmpty)
              pw.Image(pw.MemoryImage(base64Decode(_value(data, 'signature_data_two'))), width: 145, height: 48, fit: pw.BoxFit.contain),
            pw.SizedBox(height: 8),
            pw.Container(width: 180, height: 1, color: PdfColors.black),
            pw.Text('Signature of Second Party', style: const pw.TextStyle(fontSize: 9)),
            pw.SizedBox(height: 4),
            pw.Text('Date: ${_formatEStampDate(_value(data, 'second_party_signed_at'))}'),
          ])),
        ]),
        pw.SizedBox(height: 28),
        pw.Text('Witness: ${_value(data, 'witness_name', '____________________________')}'),

      ],
    ));
    return document.save();
  }

  List<pw.Widget> _buildEStampAgreementSection(Map<String, Object?> data) {
    final clauseData = Map<String, Object?>.from(data)
      ..['template_body_snapshot'] = _value(data, 'agreement_clauses',
          'Agreement clauses have not been added.');
    final heading = _value(data, 'agreement_heading',
        _value(data, 'category', 'Agreement'));
    final clauses = renderClauses(clauseData);
    final rawTrackDetails = _value(data, 'track_details');
    final List<Map<String, String>> trackRows = [];
    try {
      final decoded = jsonDecode(rawTrackDetails);
      if (decoded is List) {
        for (final item in decoded) {
          if (item is Map) {
            final row = <String, String>{
              'track_title': item['track_title']?.toString() ?? '',
              'artist': item['artist']?.toString() ?? '',
              'lyricist': item['lyricist']?.toString() ?? '',
              'composer': item['composer']?.toString() ?? '',
            };
            if (row.values.any((value) => value.trim().isNotEmpty)) trackRows.add(row);
          }
        }
      }
    } catch (_) {
      // Keep compatibility with existing E-Stamp records containing plain-text lines.
      for (final line in rawTrackDetails.split('\n').map((value) => value.trim()).where((value) => value.isNotEmpty)) {
        trackRows.add({'track_title': line, 'artist': '', 'lyricist': '', 'composer': ''});
      }
    }
    final clauseParts = clauses.split('{{track_details_table}}');

    final trackTable = <pw.Widget>[
      pw.Text('Track Details',
          style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12)),
      pw.SizedBox(height: 6),
      pw.Table(
        border: pw.TableBorder.all(color: PdfColors.grey700, width: .6),
        columnWidths: {
          0: const pw.FlexColumnWidth(.65),
          1: const pw.FlexColumnWidth(2.1),
          2: const pw.FlexColumnWidth(1.2),
          3: const pw.FlexColumnWidth(1.2),
          4: const pw.FlexColumnWidth(1.2),
        },
        children: [
          pw.TableRow(
            decoration: const pw.BoxDecoration(color: PdfColors.grey200),
            children: ['Sr. No.', 'Track Title', 'Artist', 'Lyricist', 'Composer'].map((value) =>
              pw.Padding(
                padding: const pw.EdgeInsets.all(4),
                child: pw.Text(value,
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5)),
              ),
            ).toList(),
          ),
          ...trackRows.asMap().entries.map((entry) => pw.TableRow(children: [
            pw.Padding(padding: const pw.EdgeInsets.all(4), child: pw.Text('${entry.key + 1}', style: const pw.TextStyle(fontSize: 8.5))),
            ...['track_title', 'artist', 'lyricist', 'composer'].map((key) =>
              pw.Padding(
                padding: const pw.EdgeInsets.all(4),
                child: pw.Text(entry.value[key] ?? '', style: const pw.TextStyle(fontSize: 8.5)),
              ),
            ),
          ])),
        ],
      ),
      pw.SizedBox(height: 16),
    ];

    final clauseWidgets = clauseParts.asMap().entries.expand((part) => <pw.Widget>[
      ...part.value
          .split(RegExp(r'(?=\d+\.\s)'))
          .where((value) => value.trim().isNotEmpty)
          .map((clause) => pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 9),
            child: pw.Text(
              clause.trim(),
              textAlign: pw.TextAlign.justify,
              style: const pw.TextStyle(fontSize: 10.5, lineSpacing: 3),
            ),
          )),
      if (part.key < clauseParts.length - 1 && trackRows.isNotEmpty)
        ...trackTable,
    ]);

    String partyDate(String raw) {
      final parsed = DateTime.tryParse(raw);
      if (parsed == null) return '';
      const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
      return '${parsed.day.toString().padLeft(2, '0')} ${months[parsed.month - 1]} ${parsed.year}';
    }

    pw.Widget partyLabel(String label, String value, {bool underlineValue = false}) =>
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 7),
          child: pw.RichText(text: pw.TextSpan(children: [
            pw.TextSpan(text: '$label: ', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
            pw.TextSpan(
              text: value,
              style: pw.TextStyle(
                decoration: underlineValue ? pw.TextDecoration.underline : pw.TextDecoration.none,
              ),
            ),
          ])),
        );

    pw.Widget partyBlock({
      required String name,
      required String role,
      required String signature,
      required String signedAt,
    }) {
      final date = partyDate(signedAt);
      return pw.Expanded(
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            partyLabel('Name', name, underlineValue: true),
            partyLabel('Role', role),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Text('Signature:', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(width: 4),
                pw.SizedBox(
                  width: 100,
                  child: pw.SizedBox(
                    height: 36,
                    child: pw.Stack(
                      children: [
                        pw.Positioned(
                          left: 0,
                          right: 0,
                          bottom: 6,
                          child: pw.Container(height: 1, color: PdfColors.black),
                        ),
                        if (signature.isNotEmpty)
                          pw.Positioned(
                            left: 0,
                            bottom: 7,
                            child: pw.Image(
                              pw.MemoryImage(base64Decode(signature)),
                              width: 145,
                              height: 34,
                              fit: pw.BoxFit.contain,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 0),
            partyLabel('Date', date),
          ],
        ),
      );
    }

    final witnessName = _value(data, 'witness_name').trim();

    return <pw.Widget>[
      pw.Center(
        child: pw.Text(
          heading,
          textAlign: pw.TextAlign.center,
          style: pw.TextStyle(fontSize: 17, fontWeight: pw.FontWeight.bold),
        ),
      ),
      pw.SizedBox(height: 14),
      pw.Text('Terms and Conditions',
          style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12)),
      pw.SizedBox(height: 8),
      ...clauseWidgets,
      pw.SizedBox(height: 18),
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        partyBlock(
          name: _value(data, 'stamp_applicant', _value(data, 'party_one')),
          role: _value(data, 'first_party_role', _value(data, 'designation', 'Owner / Rights Holder')),
          signature: _value(data, 'signature_data'),
          signedAt: _value(data, 'first_party_signed_at'),
        ),
        pw.SizedBox(width: 32),
        partyBlock(
          name: _value(data, 'party_two'),
          role: _value(data, 'second_party_role', _value(data, 'designation', 'Exclusive Rights Licensee')),
          signature: _value(data, 'signature_data_two'),
          signedAt: _value(data, 'second_party_signed_at'),
        ),
      ]),
      if (witnessName.isNotEmpty) ...[
        pw.SizedBox(height: 20),
        partyLabel('Witness', witnessName),
      ],
    ];
  }

  Future<Uint8List> _buildEStamp(Map<String, Object?> data) async {
    final document = pw.Document();
    final rawNotes = _value(data, 'notes');
    final match = RegExp(r'\[\[ESTAMP_DATA:([^\]]+)\]\]').firstMatch(rawNotes);
    Map<String, dynamic> meta = {};
    if (match != null) { try { meta = Map<String, dynamic>.from(jsonDecode(utf8.decode(base64Decode(match.group(1)!)))); } catch (_) {} }
    String v(String key, String fallback) => meta[key]?.toString() ?? fallback;
    final stampId = _value(data, 'stamp_id', v('id', 'PB-DGK-B428A25B637F5254'));
    final pageFormat = _pageFormat(data);
    const barcodeWidth = 170.0; // Ends at the PB-DGK-B4 point in the ID value below.
    final stampBarcode = barcode.Barcode.code128();

    // Keep the first three data rows at their existing font and padding.
    // QR dimensions follow the rendered height of barcode + ID + Type + Amount.
    // Values that wrap onto another line are included in the height calculation.
    const fieldFontSize = 8.5;
    const fieldLineHeight = fieldFontSize * 1.2;
    const fieldBottomPadding = 1.5;
    const barcodeHeight = 36.0;
    const barcodeFieldGap = 5.0;
    const labelWidth = 120.0;
    // Page width minus 0.70-inch left/right margins, QR gap, and QR itself.
    // The first three values normally fit on one line; this estimate also
    // accounts for longer database values so the QR remains aligned to the block.
    double qrSizeFor(List<List<String>> rows) {
      var height = barcodeHeight + barcodeFieldGap;
      final availableValueWidth = pageFormat.width - 50.4 - 50.4 - 12.0 - 76.0 - labelWidth;
      for (final row in rows.take(3)) {
        final valueLines = (row[1].length / (availableValueWidth / (fieldFontSize * 0.52))).ceil().clamp(1, 100);
        final labelLines = (row[0].length / (labelWidth / (fieldFontSize * 0.52))).ceil().clamp(1, 100);
        final lines = valueLines > labelLines ? valueLines : labelLines;
        height += lines * fieldLineHeight + fieldBottomPadding;
      }
      return height;
    }
    final fields = <List<String>>[
      ['ID', stampId], ['Type', _value(data, 'stamp_type', v('type', 'Low Denomination'))],
      ['Amount', _value(data, 'stamp_amount', v('amount', 'Rs 100/-'))],
      ['Description', _value(data, 'stamp_description', v('description', 'AFFIDAVIT-4'))],
      ['Applicant', _value(data, 'stamp_applicant', v('applicant', '[Applicant Name]'))],
      ['S/O', _value(data, 'stamp_father', v('father', '[Father Name]'))],
      ['Agent', _value(data, 'stamp_agent', v('agent', 'Self'))],
      ['Address', _value(data, 'address', '[Address]')],
      ['Issue Date', _formatEStampIssueDate(_value(data, 'stamp_issue_date', v('issue_date', '')))],
      ['Delisted On/Validity', _formatEStampIssueDate(_value(data, 'stamp_validity', v('validity', '')))],
      ['Amount in Words', _value(data, 'stamp_amount_words', v('amount_words', 'One Hundred Rupees Only'))],
      ['Reason', _value(data, 'stamp_reason', v('reason', _value(data, 'category')))],
      ['Vender Information', _value(data, 'stamp_vendor', v('vendor', '[Vendor Information]'))],
    ];
    final qrSize = qrSizeFor(fields);
    final stampQr = barcode.Barcode.qrCode();
    pw.Widget fieldRow(List<String> row, int index) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: fieldBottomPadding),
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.SizedBox(width: labelWidth, child: pw.Text('${row[0]} :',
          style: const pw.TextStyle(fontSize: fieldFontSize))),
        pw.Expanded(child: pw.Text(row[1],
          style: pw.TextStyle(fontSize: fieldFontSize,
            fontWeight: index <= 2 ? pw.FontWeight.bold : pw.FontWeight.normal))),
      ]),
    );

    document.addPage(pw.MultiPage(
      pageFormat: pageFormat,
      // E-Stamp PDF page margins for both stages: 0.70 inch left/right and 0.65 inch top/bottom.
      margin: const pw.EdgeInsets.fromLTRB(50.4, 46.8, 50.4, 46.8),
      build: (_) => [
        // Keep the complete E-Stamp header (including the agreement note and
        // agreement heading) together on page one. Let clauses paginate
        // independently after this fixed block.
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Container(
              width: double.infinity,
              alignment: pw.Alignment.center,
              child: pw.Text('E-STAMP',
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold,
                  decoration: pw.TextDecoration.underline))),
            pw.SizedBox(height: 6),
            pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Expanded(child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.BarcodeWidget(
                    barcode: stampBarcode,
                    data: stampId,
                    width: barcodeWidth,
                    height: barcodeHeight,
                    drawText: false,
                  ),
                  pw.SizedBox(height: barcodeFieldGap),
                  ...fields.take(3).toList().asMap().entries
                    .map((entry) => fieldRow(entry.value, entry.key)),
                ],
              )),
              pw.SizedBox(width: 12),
              pw.BarcodeWidget(
                barcode: stampQr,
                data: stampId,
                width: qrSize,
                height: qrSize,
              ),
            ]),
            pw.SizedBox(height: 8),
            ...fields.skip(3).toList().asMap().entries
              .map((entry) => fieldRow(entry.value, entry.key + 3)),
            pw.SizedBox(height: 8),
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.all(8),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.black, width: 1)),
              child: pw.Text(
                'This agreement has been prepared with the consent of both parties. All terms and conditions have been accepted after being read and understood.',
                textAlign: pw.TextAlign.justify,
                style: const pw.TextStyle(fontSize: 11, lineSpacing: 3),
              ),
            ),
          ],
        ),
        if ((data['agreement_stage'] as num?)?.toInt() == 2) ...[
          pw.SizedBox(height: 10),
          ..._buildEStampAgreementSection(data),
        ],
      ],
    ));
    return document.save();
  }

  Future<void> printAgreement(Map<String, Object?> data) async {
    final bytes = await build(data);
    await Printing.layoutPdf(
      onLayout: (_) async => bytes,
      name: '${_value(data, 'title', 'Music Rights Agreement')}.pdf',
      format: _pageFormat(data),
      dynamicLayout: false,
      usePrinterSettings: false,
    );
  }

  Future<void> shareAgreement(Map<String, Object?> data) async {
    final bytes = await build(data);
    final safeName = _value(data, 'title', 'Music Rights Agreement')
      .replaceAll(RegExp(r'[^a-zA-Z0-9 _-]'), '').trim().replaceAll(' ', '_');
    await Printing.sharePdf(bytes: bytes,
      filename: '${safeName.isEmpty ? 'Music_Rights_Agreement' : safeName}.pdf');
  }
}
