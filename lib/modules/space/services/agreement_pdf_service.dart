import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/painting.dart';
import 'package:barcode/barcode.dart' as barcode;

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:my_finance/modules/space/services/agreement_template_service.dart';

/// Saved template snapshot se print ke liye Legal-size agreement PDF banata hai.
/// User ka saved document template library ki baad wali tabdeeli se dobara render nahi hota.
class AgreementPdfService {
  AgreementPdfService._();
  static final instance = AgreementPdfService._();

  String _value(Map<String, Object?> data, String key, [String fallback = '']) {
    final value = data[key]?.toString().trim() ?? '';
    return value.isEmpty ? fallback : value;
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

  Future<({Uint8List bytes, double height})> _renderUrduNote() async {
    const width = 452.0; // Legal page content width minus the note box padding.
    final painter = TextPainter(
      text: const TextSpan(children: [
        TextSpan(
          text: 'یہ معاہدہ فریقین کی باہمی رضامندی سے تیار کیا گیا ہے۔',
          style: TextStyle(fontFamily: 'JameelNooriNastaleeq', fontSize: 11, height: 1.2),
        ),
        TextSpan(
          text: '\nتمام شرائط و ضوابط پڑھ کر سمجھنے کے بعد قبول کی گئی ہیں۔',
          style: TextStyle(fontFamily: 'JameelNooriNastaleeq', fontSize: 11, height: 1.2),
        ),
      ]),
      textDirection: ui.TextDirection.rtl,
      textAlign: ui.TextAlign.right,
    );
    painter.layout(maxWidth: width);
    final height = painter.height.ceilToDouble();
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder, ui.Rect.fromLTWH(0, 0, width, height));
    painter.paint(canvas, ui.Offset.zero);
    final picture = recorder.endRecording();
    final image = await picture.toImage(width.ceil(), height.ceil());
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    if (byteData == null) {
      throw StateError('Unable to render the Urdu agreement note.');
    }
    return (bytes: byteData.buffer.asUint8List(), height: height);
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
      '{{signing_date}}': _value(data, 'signing_date', '[Signing Date]'),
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
    if (_value(data, 'category') == 'E-Stamp') return _buildEStamp(data);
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

    pw.Widget field(String label, String value) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 7),
      child: pw.RichText(text: pw.TextSpan(children: [
        pw.TextSpan(text: '$label: ', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
        pw.TextSpan(text: value.isEmpty ? '—' : value),
      ])),
    );

    document.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.legal,
      margin: const pw.EdgeInsets.fromLTRB(48, 48, 48, 48),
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
        field('Signing Date', _value(data, 'signing_date')),
        field('First Party / Artist', _value(data, 'party_one')),
        field('Second Party / Label', _value(data, 'party_two')),
        field('Label Name', _value(data, 'label_name')),
        field('Address', _value(data, 'address')),
        field('Territory', _value(data, 'territory', 'Worldwide')),
        field('Term', '${_value(data, 'term_years', '10')} years'),
        if (_value(data, 'termination_date').isNotEmpty) field('Termination Date', _value(data, 'termination_date')),
        if (_value(data, 'termination_reason').isNotEmpty) field('Termination Reason', _value(data, 'termination_reason')),
        pw.SizedBox(height: 12),
        pw.Text('Terms and Conditions', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12)),
        pw.SizedBox(height: 8),
        ...clauseParts.asMap().entries.expand((part) => <pw.Widget>[
          ...part.value.split(RegExp(r'(?=\d+\.\s)')).where((s) => s.trim().isNotEmpty).map((clause) =>
            pw.Padding(padding: const pw.EdgeInsets.only(bottom: 9),
              child: pw.Text(clause.trim(), textAlign: pw.TextAlign.justify,
                style: const pw.TextStyle(fontSize: 10.5, lineSpacing: 3)))),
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
            pw.SizedBox(height: 28),
            pw.Container(width: 180, height: 1, color: PdfColors.black),
            pw.Text('Signature of First Party', style: const pw.TextStyle(fontSize: 9)),
          ])),
          pw.SizedBox(width: 24),
          pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('Name: ${_value(data, 'party_two')}'),
            pw.SizedBox(height: 8),
            if (_value(data, 'signature_data_two').isNotEmpty)
              pw.Image(pw.MemoryImage(base64Decode(_value(data, 'signature_data_two'))), width: 145, height: 48, fit: pw.BoxFit.contain),
            pw.SizedBox(height: 8),
            pw.Text('Date: ${_value(data, 'signing_date')}'),
            pw.SizedBox(height: 28),
            pw.Container(width: 180, height: 1, color: PdfColors.black),
            pw.Text('Signature of Second Party', style: const pw.TextStyle(fontSize: 9)),
          ])),
        ]),
        pw.SizedBox(height: 28),
        pw.Text('Witness: ${_value(data, 'witness_name', '____________________________')}'),

      ],
    ));
    return document.save();
  }

  Future<Uint8List> _buildEStamp(Map<String, Object?> data) async {
    final document = pw.Document();
    final urduNote = await _renderUrduNote();
    final rawNotes = _value(data, 'notes');
    final match = RegExp(r'\[\[ESTAMP_DATA:([^\]]+)\]\]').firstMatch(rawNotes);
    Map<String, dynamic> meta = {};
    if (match != null) { try { meta = Map<String, dynamic>.from(jsonDecode(utf8.decode(base64Decode(match.group(1)!)))); } catch (_) {} }
    String v(String key, String fallback) => meta[key]?.toString() ?? fallback;
    final stampId = _value(data, 'stamp_id', v('id', 'PB-DGK-B428A25B637F5254'));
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
    // Legal page width (612pt) minus 1-inch margins, QR gap, and QR itself.
    // The first three values normally fit on one line; this estimate also
    // accounts for longer database values so the QR remains aligned to the block.
    double qrSizeFor(List<List<String>> rows) {
      var height = barcodeHeight + barcodeFieldGap;
      final availableValueWidth = 612.0 - 144.0 - 12.0 - 76.0 - labelWidth;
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
      ['Issue Date', _formatEStampDate(_value(data, 'stamp_issue_date', v('issue_date', '')))],
      ['Delisted On/Validity', _formatEStampDate(_value(data, 'stamp_validity', v('validity', '')))],
      ['Amount in Words', _value(data, 'stamp_amount_words', v('amount_words', 'One Hundred Rupees Only'))],
      ['Reason', _value(data, 'stamp_reason', v('reason', 'AFFIDAVIT-4'))],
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
    // Use the exact built-in Music Rights clauses below the E-Stamp note.
    // E-Stamp form values populate the relevant placeholders for preview;
    // fields not collected by this form retain clear sample defaults.
    final clauseData = <String, Object?>{
      ...data,
      'template_body_snapshot': AgreementTemplateService.builtInClauses,
      'party_one': _value(data, 'stamp_applicant', '[First Party]'),
      'address': _value(data, 'address', '[Address]'),
      'label_name': _value(data, 'label_name', 'PTV Digital'),
      'territory': _value(data, 'territory', 'Worldwide'),
      'term_years': _value(data, 'term_years', '10'),
      'signing_date': _value(data, 'stamp_issue_date', '[Signing Date]'),
    };
    final clauses = renderClauses(clauseData);
    final clauseItems = clauses
        .split(RegExp(r'(?=\d+\.\s)'))
        .where((clause) => clause.trim().isNotEmpty)
        .map((clause) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 9),
          child: pw.Text(clause.trim(), textAlign: pw.TextAlign.justify,
            style: const pw.TextStyle(fontSize: 10.5, lineSpacing: 3)),
        ))
        .toList();

    document.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.legal,
      // One-inch outer margins on every side. The E-Stamp block remains first.
      margin: const pw.EdgeInsets.all(72),
      build: (_) => [
        // Keep the E-Stamp block as individual MultiPage children so the
        // PDF paginator can lay out the following clauses without treating
        // the complete stamp section as one unbreakable Column.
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
            // Keep the existing gap after Amount and all E-Stamp field sizing.
            pw.SizedBox(height: 8),
            ...fields.skip(3).toList().asMap().entries
              .map((entry) => fieldRow(entry.value, entry.key + 3)),
            pw.SizedBox(height: 8),
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.all(8),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.black, width: 1)),
              child: pw.Image(
                pw.MemoryImage(urduNote.bytes),
                width: 452,
                height: urduNote.height,
              ),
            ),
        pw.SizedBox(height: 8),
        pw.Container(
          width: double.infinity,
          alignment: pw.Alignment.center,
          child: pw.Text('EXCLUSIVE MUSIC RIGHTS AGREEMENT',
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
        ),
        pw.SizedBox(height: 14),
        pw.Text('Terms and Conditions',
          style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12)),
        pw.SizedBox(height: 8),
        ...clauseItems,
      ],
    ));
    return document.save();
  }

  Future<void> printAgreement(Map<String, Object?> data) async {
    final bytes = await build(data);
    await Printing.layoutPdf(onLayout: (_) async => bytes,
      name: '${_value(data, 'title', 'Music Rights Agreement')}.pdf');
  }

  Future<void> shareAgreement(Map<String, Object?> data) async {
    final bytes = await build(data);
    final safeName = _value(data, 'title', 'Music Rights Agreement')
      .replaceAll(RegExp(r'[^a-zA-Z0-9 _-]'), '').trim().replaceAll(' ', '_');
    await Printing.sharePdf(bytes: bytes,
      filename: '${safeName.isEmpty ? 'Music_Rights_Agreement' : safeName}.pdf');
  }
}
