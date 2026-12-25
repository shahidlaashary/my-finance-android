import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:barcode/barcode.dart' as barcode;
import 'package:flutter/services.dart';
import 'package:pdf_multilingual/pdf_multilingual.dart' as ml;

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:image/image.dart' as img;
import 'package:pdfx/pdfx.dart' as pdfx;
import 'package:printing/printing.dart';
import 'package:my_finance/modules/space/work/services/agreement_mode_service.dart';
import 'package:my_finance/modules/space/work/services/agreement_template_document_service.dart';

/// Renders saved agreement content using the latest Agreement Mode presentation settings.
/// PDF generation is read-only and does not rewrite the saved agreement record.
/// Renders saved agreements into shareable and printable PDF documents.
/// It composes agreement content with page layout, verification marks and configured stamps.
class AgreementPdfService {
  AgreementPdfService._();
  static final instance = AgreementPdfService._();
  static Future<ml.MultilingualFont>? _urduFontLoading;

  Future<ml.MultilingualFont> _loadUrduFont({required String asset}) async {
    final fontData = await rootBundle.load(asset);
    return ml.MultilingualFont(fontData, language: 'ur');
  }

  Future<ml.MultilingualFont> _urduFont(Map<String, Object?> config) {
    final storedSelection = config['declarationUrduFont']?.toString();
    final selected = storedSelection == null || storedSelection == 'jameel_noori_nastaleeq'
        ? 'urdu'
        : storedSelection;
    const bundledFonts = <String, String>{
      'urdu': 'assets/fonts/languages/urdu/Urdu.ttf',
      'nafees_naskh': 'assets/fonts/shared/Nafees Regular.ttf',
      'kaneez': 'assets/fonts/shared/Kaneez.ttf',
    };
    final asset = bundledFonts[selected];
    if (asset == null) {
      throw StateError('Unsupported Urdu declaration font: $selected');
    }
    return _loadUrduFont(asset: asset);
  }

  bool _containsUrdu(String value) => RegExp(r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF]').hasMatch(value);

  Future<ml.MultilingualFont?> _templateUrduFont(Map<String, Object?> data) async {
    final searchable = data.entries.map((entry) => entry.value?.toString() ?? '').join(' ');
    if (!_containsUrdu(searchable)) return null;
    return _urduFont(_modeConfig(data));
  }

  String _value(Map<String, Object?> data, String key, [String fallback = '']) {
    final value = data[key]?.toString().trim() ?? '';
    return value.isEmpty ? fallback : value;
  }

  Map<String, Object?> _modeConfig(Map<String, Object?> data) {
    final raw = data['format_config'];
    return raw is Map ? Map<String, Object?>.from(raw) : <String, Object?>{};
  }

  pw.Widget? _vendorStampWidget(Map<String, Object?> data) {
    final notes = _value(data, 'notes');
    final match = RegExp(r'\[\[VENDOR_STAMP_DATA:([^\]]+)\]\]').firstMatch(notes);
    if (match == null) return null;
    try {
      final stamp = Map<String, dynamic>.from(
        jsonDecode(utf8.decode(base64Decode(match.group(1)!))),
      );
      if (stamp['enabled'] != true) return null;
      final opacity = ((stamp['opacity'] as num?)?.toDouble() ?? 1).clamp(.1, 1).toDouble();
      var rawColor = (stamp['ink_color']?.toString() ?? '#B3261E').replaceFirst('#', '');
      if (rawColor.length != 6) rawColor = 'B3261E';
      final rgb = int.parse(rawColor, radix: 16);
      final color = PdfColor(((rgb >> 16) & 255) / 255, ((rgb >> 8) & 255) / 255, (rgb & 255) / 255, opacity);
      final shape = stamp['shape']?.toString() ?? 'Round';
      final sizeScale = ((stamp['size_scale'] as num?)?.toDouble() ?? 1).clamp(.6, 1.6).toDouble();
      final rawText = stamp['text_value']?.toString() ?? stamp['name']?.toString() ?? 'STAMP';
      Map<String, dynamic> textDesign = {};
      try {
        final decoded = jsonDecode(rawText);
        if (decoded is Map) textDesign = Map<String, dynamic>.from(decoded);
      } catch (_) {}
      final centerText = textDesign['center']?.toString() ?? rawText;
      final textBlocks = (textDesign['textBlocks'] is List)
          ? (textDesign['textBlocks'] as List).whereType<Map>().toList()
          : <Map>[];
      final topArcText = textDesign['topArc']?.toString() ?? '';
      final bottomArcText = textDesign['bottomArc']?.toString() ?? '';
      pw.Widget styledTextContent({bool compact = false}) {
        if (textBlocks.isEmpty) {
          return pw.Text(centerText, textAlign: pw.TextAlign.center,
            style: pw.TextStyle(color: color, fontSize: compact ? 8 : 9,
              fontWeight: pw.FontWeight.bold));
        }
        return pw.Column(
          mainAxisSize: pw.MainAxisSize.min,
          mainAxisAlignment: pw.MainAxisAlignment.center,
          children: textBlocks.where((b) => (b['text']?.toString() ?? '').trim().isNotEmpty).map((b) {
            final alignment = b['align'] == 'Left' ? pw.TextAlign.left
                : b['align'] == 'Right' ? pw.TextAlign.right : pw.TextAlign.center;
            return pw.Text(
              b['text']?.toString() ?? '',
              textAlign: alignment,
              style: pw.TextStyle(
                color: color,
                fontSize: ((b['fontSize'] as num?)?.toDouble() ?? 10) * .75,
                font: _font(data,
                  family: const {
                    'Serif': 'Times',
                    'Elegant Serif': 'Times',
                    'Classic Serif': 'Times',
                    'Book Serif': 'Times',
                    'Slab Serif': 'Times',
                    'Typewriter': 'Courier',
                    'Technical Mono': 'Courier',
                    'Signature': 'Times',
                    'Bold Display': 'Arial',
                    'Narrow Sans': 'Arial',
                    'Rounded Sans': 'Arial',
                  }[b['fontFamily']?.toString()] ?? 'Arial',
                  bold: b['bold'] == true,
                  italic: b['italic'] == true || b['fontFamily']?.toString() == 'Elegant Serif'),
                fontWeight: b['bold'] == true ? pw.FontWeight.bold : pw.FontWeight.normal,
                fontStyle: b['italic'] == true || b['fontFamily']?.toString() == 'Elegant Serif'
                    ? pw.FontStyle.italic : pw.FontStyle.normal,
              ),
            );
          }).toList(),
        );
      }
      final imageData = stamp['image_data']?.toString() ?? '';
      final image = imageData.isEmpty ? null : pw.MemoryImage(base64Decode(imageData));
      final stampWidth = (shape == 'Round' ? 112 : 178) * sizeScale;
      // A round stamp must always occupy a true square, independent of layout.
      final stampHeight = shape == 'Round' ? stampWidth : 72 * sizeScale;

      List<pw.Widget> arcCharacters(String value, double start, double end) {
        final chars = value.runes.map(String.fromCharCode).toList();
        if (chars.isEmpty) return [];
        final step = (end - start) / (chars.length > 1 ? chars.length - 1 : 1);
        return List<pw.Widget>.generate(chars.length, (index) {
          final angle = start + step * index;
          final radius = stampWidth * .385;
          final x = stampWidth / 2 + radius * math.cos(angle);
          final y = stampHeight / 2 + radius * math.sin(angle);
          return pw.Positioned(
            left: x - 3.5,
            top: y - 4,
            child: pw.Transform.rotate(
              angle: angle + (start > end ? -math.pi / 2 : math.pi / 2),
              child: pw.Text(chars[index],
                style: pw.TextStyle(color: color, fontSize: 7, fontWeight: pw.FontWeight.bold)),
            ),
          );
        });
      }

      final circleChildren = <pw.Widget>[
        if (image != null)
          pw.Center(child: pw.Opacity(opacity: opacity,
            child: pw.Image(image, width: stampWidth * .42, height: stampHeight * .42,
              fit: pw.BoxFit.contain))),
        if (centerText.trim().isNotEmpty || textBlocks.isNotEmpty)
          pw.Center(child: pw.Padding(
            padding: const pw.EdgeInsets.all(27),
            child: styledTextContent(compact: true),
          )),
        ...arcCharacters(topArcText, math.pi * 1.12, math.pi * 1.88),
        ...arcCharacters(bottomArcText, math.pi * .88, math.pi * .12),
      ];
      final content = pw.Container(
        width: stampWidth,
        height: stampHeight,
        alignment: pw.Alignment.center,
        padding: const pw.EdgeInsets.all(7),
        decoration: pw.BoxDecoration(
          shape: shape == 'Round' ? pw.BoxShape.circle : pw.BoxShape.rectangle,
          border: pw.Border.all(color: color, width: 2.2),
          borderRadius: shape == 'Round' ? null : const pw.BorderRadius.all(pw.Radius.circular(7)),
        ),
        child: shape == 'Round'
            ? pw.Stack(children: circleChildren)
            : pw.Stack(children: [
                if (image != null)
                  pw.Center(child: pw.Opacity(opacity: opacity,
                    child: pw.Image(image, fit: pw.BoxFit.contain))),
                pw.Center(child: pw.Column(
                  mainAxisSize: pw.MainAxisSize.min,
                  children: [
                    if (topArcText.trim().isNotEmpty)
                      pw.Text(topArcText, textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(color: color, fontSize: 7, fontWeight: pw.FontWeight.bold)),
                    styledTextContent(),
                    if (bottomArcText.trim().isNotEmpty)
                      pw.Text(bottomArcText, textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(color: color, fontSize: 7, fontWeight: pw.FontWeight.bold)),
                  ],
                )),
              ]),
      );
      final rotation = ((stamp['rotation'] as num?)?.toDouble() ?? 0) * 3.141592653589793 / 180;
      return pw.Padding(
        padding: const pw.EdgeInsets.only(top: 18),
        child: pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Transform.rotate(angle: rotation, child: content),
        ),
      );
    } catch (_) {
      return null;
    }
  }

  bool _fieldVisible(Map<String, Object?> data, String key) {
    final fields = _modeConfig(data)['fields'];
    if (fields is! List) return true;
    for (final item in fields.whereType<Map>()) {
      if (item['key'] == key) return item['visible'] != false;
    }
    return true;
  }

  Map<String, String> _customFieldValues(Map<String, Object?> data) {
    final direct = data['custom_field_values'];
    if (direct is Map) {
      return direct.map((key, value) => MapEntry(key.toString(), value?.toString() ?? ''));
    }
    final notes = _value(data, 'notes');
    final match = RegExp(r'\[\[(?:ESTAMP|AGREEMENT)_DATA:([^\]]+)\]\]').firstMatch(notes);
    if (match != null) {
      try {
        final decoded = Map<String, dynamic>.from(
          jsonDecode(utf8.decode(base64Decode(match.group(1)!))),
        );
        final values = decoded['custom_field_values'];
        if (values is Map) {
          return values.map((key, value) => MapEntry(key.toString(), value?.toString() ?? ''));
        }
      } catch (_) {}
    }
    return {};
  }

  List<pw.Widget> _customFieldWidgetsForItem(
    Map<String, Object?> data, Map item,
  ) {
    if (item['visible'] == false) return [];
    final values = _customFieldValues(data);
    final key = item['key']?.toString() ?? '';
    final label = item['label']?.toString() ?? 'Custom Field';
    return [
      pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 7),
        child: pw.RichText(text: pw.TextSpan(children: [
          pw.TextSpan(text: '$label: ',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.TextSpan(text: values[key] ?? ''),
        ])),
      ),
    ];
  }

  List<pw.Widget> _customFieldWidgets(Map<String, Object?> data, String stage) {
    final configured = _modeConfig(data)['fields'];
    if (configured is! List) return [];
    return configured.whereType<Map>().where((field) =>
      field['custom'] == true &&
      field['stage'] == stage &&
      field['visible'] != false
    ).expand((field) => _customFieldWidgetsForItem(data, field)).toList();
  }

  String _fieldLabel(Map<String, Object?> data, String key, String fallback) {
    final fields = _modeConfig(data)['fields'];
    if (fields is List) {
      for (final item in fields.whereType<Map>()) {
        if (item['key'] == key && (item['label']?.toString().trim().isNotEmpty ?? false)) {
          return item['label'].toString();
        }
      }
    }
    return fallback;
  }

  String _partySectionLabel(Map<String, Object?> data, String key, String fallback) {
    final configured = _fieldLabel(data, key, fallback);
    const previousDefaults = {
      'party_one': 'First Party Name',
      'party_two': 'Second Party Name',
      'first_party_role': 'First Party Role',
      'second_party_role': 'Second Party Role',
      'first_party_sign': 'First Party Sign',
      'second_party_sign': 'Second Party Sign',
      'first_party_signed': 'First Party Signed',
      'second_party_signed': 'Second Party Signed',
    };
    return configured == previousDefaults[key] ? fallback : configured;
  }

  double _bodyFontSize(Map<String, Object?> data) =>
      (_modeConfig(data)['bodyFontSize'] as num?)?.toDouble() ?? 10.5;
  double _headingFontSize(Map<String, Object?> data) =>
      (_modeConfig(data)['headingFontSize'] as num?)?.toDouble() ?? 17.0;
  double _lineSpacing(Map<String, Object?> data) =>
      (_modeConfig(data)['lineSpacing'] as num?)?.toDouble() ?? 3.0;

  bool _isCompactTemplate(Map<String, Object?> data) {
    final reason = _value(data, 'reason', _value(data, 'category'));
    return reason.isNotEmpty && reason != 'Music Rights Agreement';
  }

  double _clauseFontSize(Map<String, Object?> data) =>
      _isCompactTemplate(data) ? _bodyFontSize(data).clamp(8.5, 9.5).toDouble() : _bodyFontSize(data);

  double _clauseLineSpacing(Map<String, Object?> data) =>
      _isCompactTemplate(data) ? _lineSpacing(data).clamp(0.5, 1.5).toDouble() : _lineSpacing(data);

  double _clauseBottomSpacing(Map<String, Object?> data) =>
      _isCompactTemplate(data) ? 4 : 9;

  pw.EdgeInsets _pageMargins(Map<String, Object?> data) {
    final config = _modeConfig(data);
    return pw.EdgeInsets.fromLTRB(
      (config['marginLeft'] as num?)?.toDouble() ?? 57.6,
      (config['marginTop'] as num?)?.toDouble() ?? 21.6,
      (config['marginRight'] as num?)?.toDouble() ?? 57.6,
      (config['marginBottom'] as num?)?.toDouble() ?? 18.0,
    );
  }

  pw.Font _font(
    Map<String, Object?> data, {
    bool bold = false,
    bool italic = false,
    String? family,
  }) {
    final configured = _modeConfig(data)['fontFamily']?.toString() ?? 'Arial';
    final rawSelected = (family?.trim().isNotEmpty == true ? family! : configured).trim();
    final selected = rawSelected.toLowerCase();
    switch (selected) {
      case 'times':
      case 'times roman':
      case 'times new roman':
      case 'serif':
        if (bold && italic) return pw.Font.timesBoldItalic();
        if (bold) return pw.Font.timesBold();
        if (italic) return pw.Font.timesItalic();
        return pw.Font.times();
      case 'courier':
      case 'courier new':
      case 'monospace':
        if (bold && italic) return pw.Font.courierBoldOblique();
        if (bold) return pw.Font.courierBold();
        if (italic) return pw.Font.courierOblique();
        return pw.Font.courier();
      case 'arial':
      case 'helvetica':
      case 'sans-serif':
      default:
        // Arial and sans-serif are metrically compatible with Helvetica.
        if (bold && italic) return pw.Font.helveticaBoldOblique();
        if (bold) return pw.Font.helveticaBold();
        if (italic) return pw.Font.helveticaOblique();
        return pw.Font.helvetica();
    }
  }

  PdfPageFormat _pageFormat(Map<String, Object?> data) {
    final configuredSize = _modeConfig(data)['pageSize']?.toString();
    switch (configuredSize ?? _value(data, 'page_size', _value(data, 'template_title_snapshot') == 'E-Stamp' ? 'Legal' : 'A4')) {
      case 'Legal': return PdfPageFormat.legal;
      case 'Letter': return PdfPageFormat.letter;
      case 'A3': return PdfPageFormat.a3;
      case 'A5': return PdfPageFormat.a5;
      case 'Custom Size': {
        final config = _modeConfig(data);
        final width = (config['customPageWidthMm'] as num?)?.toDouble() ?? 210;
        final height = (config['customPageHeightMm'] as num?)?.toDouble() ?? 297;
        return PdfPageFormat(width * PdfPageFormat.mm, height * PdfPageFormat.mm);
      }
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

  List<pw.Widget> _richTemplateWidgets(Map<String, Object?> data, { ml.MultilingualFont? multilingualFont }) {
    final raw = _value(data, 'template_body_snapshot');
    if (!AgreementTemplateDocumentService.isRichDocument(raw)) return [];
    List<dynamic> operations;
    try {
      final decoded = jsonDecode(raw.substring('[[MY_FINANCE_QUILL_V1]]'.length));
      if (decoded is List) {
        operations = decoded;
      } else if (decoded is Map && decoded['document'] is List) {
        operations = List<dynamic>.from(decoded['document'] as List);
      } else {
        return [];
      }
    } catch (_) {
      return [];
    }

    final territory = _value(data, 'territory', 'Worldwide');
    final replacements = <String, String>{
      '{{first_party}}': _fieldVisible(data, 'party_one') ? _value(data, 'party_one', '[First Party]') : '',
      '{{father_name}}': _fieldVisible(data, 's/o') ? _value(data, 's/o', '[S/O]') : '',
      '{{second_party}}': _fieldVisible(data, 'party_two') ? _value(data, 'party_two', '[Second Party]') : '',
      '{{address}}': _fieldVisible(data, 'address') ? _value(data, 'address', '[Address]') : '',
      '{{label_name}}': _fieldVisible(data, 'label_name') ? _value(data, 'label_name', '[Label]') : '',
      '{{territory}}': _fieldVisible(data, 'territory') ? territory : '',
      '{{term_years}}': _fieldVisible(data, 'term_years') ? _value(data, 'term_years', '10') : '',
      '{{agreement_date}}': _fieldVisible(data, 'agreement_date') ? _formatEStampDate(_value(data, 'agreement_date', '[Agreement Date]')) : '',
      '{{first_party_role}}': _fieldVisible(data, 'first_party_role') ? _value(data, 'first_party_role') : '',
      '{{second_party_role}}': _fieldVisible(data, 'second_party_role') ? _value(data, 'second_party_role') : '',
      '{{first_party_sign}}': '',
      '{{second_party_sign}}': '',
      '{{witness_name}}': _fieldVisible(data, 'witness_name') ? _value(data, 'witness_name') : '',
      '{{first_party_signed}}': _fieldVisible(data, 'first_party_signed') ? _formatEStampDate(_value(data, 'first_party_signed')) : '',
      '{{second_party_signed}}': _fieldVisible(data, 'second_party_signed') ? _formatEStampDate(_value(data, 'second_party_signed')) : '',
    };

    final widgets = <pw.Widget>[];
    // Keep inline run attributes separate from block attributes. Quill stores
    // heading and line-height attributes on the terminating newline, not
    // necessarily on the preceding text operation.
    final spans = <MapEntry<String, Map<String, dynamic>>>[];
    final paragraphBlockAttributes = <String, dynamic>{};
    var paragraphAlignment = pw.TextAlign.left;
    var paragraphDirection = pw.TextDirection.ltr;
    var orderedListIndex = 0;
    final baseSize = _clauseFontSize(data);
    final lineSpacing = _clauseLineSpacing(data);

    pw.Widget templateCellText(String value, {double? fontSize, bool bold = false, pw.TextAlign? textAlign}) {
      final style = pw.TextStyle(font: multilingualFont, fontSize: fontSize,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal);
      if (multilingualFont == null) return pw.Text(value, textAlign: textAlign, style: style);
      return ml.MlText(value, textAlign: textAlign, style: style);
    }

    PdfColor? pdfColor(dynamic value) {
      if (value == null) return null;
      try {
        var hex = value.toString().replaceAll('#', '').trim();
        if (hex.length == 6) hex = 'FF' + hex;
        if (hex.length != 8) return null;
        return PdfColor.fromInt(int.parse(hex, radix: 16));
      } catch (_) {
        return null;
      }
    }

    pw.TextStyle runStyle(Map? attributes) {
      final attrs = attributes ?? const {};
      final sizeValue = attrs['size']?.toString();
      final headerLevel = int.tryParse(attrs['header']?.toString() ?? '');
      final size = switch (sizeValue) {
        'small' => baseSize - 1,
        'large' => baseSize + 2,
        'huge' => baseSize + 5,
        _ => double.tryParse(sizeValue ?? '') ??
            switch (headerLevel) {
              1 => baseSize + 6,
              2 => baseSize + 4,
              3 => baseSize + 2,
              _ => baseSize,
            },
      };
      final highlight = pdfColor(attrs['background']);
      final lineHeightMultiplier =
          double.tryParse(attrs['lineHeight']?.toString() ?? '') ?? 1.0;
      return pw.TextStyle(
        font: multilingualFont ?? _font(
          data,
          bold: attrs['bold'] == true || headerLevel != null,
          italic: attrs['italic'] == true,
          family: attrs['font']?.toString(),
        ),
        fontSize: size.clamp(6, 48).toDouble(),
        fontWeight: attrs['bold'] == true || headerLevel != null
            ? pw.FontWeight.bold
            : pw.FontWeight.normal,
        fontStyle: attrs['italic'] == true ? pw.FontStyle.italic : pw.FontStyle.normal,
        decoration: attrs['underline'] == true
            ? pw.TextDecoration.underline
            : attrs['strike'] == true ? pw.TextDecoration.lineThrough : pw.TextDecoration.none,
        color: pdfColor(attrs['color']),
        background: highlight == null ? null : pw.BoxDecoration(color: highlight),
        lineSpacing: (lineSpacing * lineHeightMultiplier).clamp(0, 24).toDouble(),
      );
    }

    void flushParagraph() {
      if (spans.isEmpty) {
        widgets.add(pw.SizedBox(height: lineSpacing + 2));
        paragraphBlockAttributes.clear();
        paragraphAlignment = pw.TextAlign.left;
        paragraphDirection = pw.TextDirection.ltr;
        return;
      }
      final paragraphSpans = spans.map((entry) {
        final attributes = <String, dynamic>{...entry.value, ...paragraphBlockAttributes};
        final style = runStyle(attributes);
        return multilingualFont == null
            ? pw.TextSpan(text: entry.key, style: style)
            : ml.MlTextSpan(text: entry.key, style: style, language: 'ur');
      }).toList();
      final paragraphText = spans.map((entry) => entry.key).join();
      final isRtlParagraph = paragraphDirection == pw.TextDirection.rtl || _containsUrdu(paragraphText);
      final effectiveDirection = isRtlParagraph ? pw.TextDirection.rtl : paragraphDirection;
      final effectiveAlignment = isRtlParagraph && paragraphAlignment == pw.TextAlign.left
          ? pw.TextAlign.right : paragraphAlignment;
      widgets.add(pw.Padding(
        padding: pw.EdgeInsets.only(bottom: _clauseBottomSpacing(data)),
        child: multilingualFont == null
            ? pw.Directionality(textDirection: effectiveDirection,
                child: pw.RichText(textAlign: effectiveAlignment, text: pw.TextSpan(children: paragraphSpans)))
            : ml.MlRichText(textAlign: effectiveAlignment, textDirection: effectiveDirection,
                text: pw.TextSpan(children: paragraphSpans)),
      ));
      spans.clear();
      paragraphBlockAttributes.clear();
      paragraphAlignment = pw.TextAlign.left;
      paragraphDirection = pw.TextDirection.ltr;
    }

    void addText(String value, Map? attributes) {
      final runAttributes = attributes == null
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(attributes);
      final pieces = value.split('\n');
      for (var i = 0; i < pieces.length; i++) {
        if (pieces[i].isNotEmpty) {
          spans.add(MapEntry(pieces[i], runAttributes));
        }
        if (i < pieces.length - 1) {
          for (final key in const ['header', 'lineHeight']) {
            if (runAttributes.containsKey(key)) {
              paragraphBlockAttributes[key] = runAttributes[key];
            }
          }
          paragraphDirection = runAttributes['direction']?.toString() == 'rtl'
              ? pw.TextDirection.rtl
              : pw.TextDirection.ltr;
          final align = runAttributes['align']?.toString();
          paragraphAlignment = switch (align) {
            'center' => pw.TextAlign.center,
            'right' => pw.TextAlign.right,
            'justify' => pw.TextAlign.justify,
            _ => paragraphDirection == pw.TextDirection.rtl
                ? pw.TextAlign.right
                : pw.TextAlign.left,
          };
          final listType = runAttributes['list']?.toString();
          if (listType == 'bullet') {
            spans.insert(0, MapEntry('• ', <String, dynamic>{}));
            orderedListIndex = 0;
          } else if (listType == 'ordered') {
            orderedListIndex++;
            spans.insert(0, MapEntry(
              orderedListIndex.toString() + '. ',
              <String, dynamic>{},
            ));
          } else {
            orderedListIndex = 0;
          }
          flushParagraph();
        }
      }
    }

    for (final operation in operations.whereType<Map>()) {
      final insert = operation['insert'];
      final attributes = operation['attributes'] is Map
          ? Map<String, dynamic>.from(operation['attributes'] as Map)
          : <String, dynamic>{};
      if (insert is String) {
        addText(insert, attributes);
        continue;
      }
      if (insert is! Map || insert['agreementTemplate'] == null) continue;
      flushParagraph();
      try {
        final payload = jsonDecode(insert['agreementTemplate'].toString());
        if (payload is! Map) continue;
        if (payload['kind'] == 'field') {
          final code = payload['code']?.toString() ?? '';
          if (code == '{{track_details_table}}') {
            final rows = <List<String>>[];
            try {
              final rawTracks = jsonDecode(_value(data, 'track_details'));
              if (rawTracks is List) {
                for (final item in rawTracks.whereType<Map>()) {
                  rows.add([
                    item['track_title']?.toString() ?? '',
                    item['artist']?.toString() ?? '',
                    item['lyricist']?.toString() ?? '',
                    item['composer']?.toString() ?? '',
                  ]);
                }
              }
            } catch (_) {
              rows.addAll(_value(data, 'track_details').split('\n')
                  .where((line) => line.trim().isNotEmpty)
                  .map((line) => [line, '', '', '']));
            }
            if (rows.isNotEmpty && _fieldVisible(data, 'track_details')) {
              widgets.add(pw.Table(
                border: pw.TableBorder.all(color: PdfColors.grey700, width: .6),
                children: [
                  pw.TableRow(
                    decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                    children: ['Track Title', 'Artist', 'Lyricist', 'Composer']
                        .map((value) => pw.Padding(
                          padding: const pw.EdgeInsets.all(4),
                          child: templateCellText(value, bold: true, fontSize: baseSize - 1),
                        )).toList(),
                  ),
                  ...rows.map((row) => pw.TableRow(children: row.map((cell) =>
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(4),
                      child: templateCellText(cell, fontSize: baseSize - 1),
                    )).toList())),
                ],
              ));
            }
          } else {
            addText(replacements[code] ?? code, const {});
          }
        } else if (payload['kind'] == 'conditional') {
          final field = payload['field']?.toString() ?? '';
          if (_fieldVisible(data, field) && _value(data, field).trim().isNotEmpty) {
            var content = payload['content']?.toString() ?? '';
            replacements.forEach((key, replacement) {
              content = content.replaceAll(key, replacement);
            });
            addText(content, const {});
          }
        } else if (payload['kind'] == 'table') {
          final rows = (payload['rows'] as List? ?? const [])
              .map((row) => (row as List).map((cell) {
                var value = cell.toString();
                replacements.forEach((key, replacement) {
                  value = value.replaceAll(key, replacement);
                });
                return value;
              }).toList())
              .toList();
          if (rows.isNotEmpty) {
            final columnCount = rows.map((row) => row.length).reduce((a, b) => a > b ? a : b);
            final columnWidth = (payload['columnWidth'] as num?)?.toDouble() ?? 120;
            final rowHeight = (payload['rowHeight'] as num?)?.toDouble() ?? 38;
            final margins = _pageMargins(data);
            final availableWidth = _pageFormat(data).width - margins.left - margins.right;
            final fittedColumnWidth = columnWidth < availableWidth / columnCount
                ? columnWidth
                : availableWidth / columnCount;
            final tableBorderColor = switch (payload['borderColor']?.toString()) {
              'black' => PdfColors.black,
              'blue' => PdfColors.blue,
              'red' => PdfColors.red,
              _ => PdfColors.grey700,
            };
            final tableHeaderColor = switch (payload['headerColor']?.toString()) {
              'blue' => PdfColors.blue100,
              'primary' => PdfColors.blue50,
              'grey' => PdfColors.grey200,
              _ => PdfColors.grey200,
            };
            final tableAlignment = switch (payload['alignment']?.toString()) {
              'center' => pw.TextAlign.center,
              'right' => pw.TextAlign.right,
              _ => pw.TextAlign.left,
            };
            widgets.add(pw.Table(
              border: pw.TableBorder.all(color: tableBorderColor, width:
                (payload['borderWidth'] as num?)?.toDouble() ?? .7),
              columnWidths: {
                for (var column = 0; column < columnCount; column++)
                  column: pw.FixedColumnWidth(fittedColumnWidth),
              },
              children: rows.asMap().entries.map((entry) => pw.TableRow(
                decoration: entry.key == 0
                    ? pw.BoxDecoration(color: tableHeaderColor)
                    : null,
                children: List.generate(columnCount, (index) {
                  final value = index < entry.value.length ? entry.value[index] : '';
                  return pw.Container(
                    constraints: pw.BoxConstraints(minHeight: rowHeight),
                    padding: pw.EdgeInsets.all((payload['cellPadding'] as num?)?.toDouble() ?? 5),
                    alignment: switch (tableAlignment) {
                      pw.TextAlign.center => pw.Alignment.center,
                      pw.TextAlign.right => pw.Alignment.centerRight,
                      _ => pw.Alignment.centerLeft,
                    },
                    child: templateCellText(value, textAlign: tableAlignment,
                      fontSize: baseSize - 1, bold: entry.key == 0),
                  );
                }),
              )).toList(),
            ));
            widgets.add(pw.SizedBox(height: 8));
          }
        }
      } catch (_) {
        // Invalid custom elements are omitted from PDF output; source remains saved.
      }
    }
    flushParagraph();
    return widgets;
  }

  String renderClauses(Map<String, Object?> data) {
    var body = _value(data, 'template_body_snapshot',
        _value(data, 'agreement_clauses', 'Agreement terms have not been added.'));
    // Rich template snapshots are decoded to semantic text before resolving
    // agreement fields. This keeps PDF generation compatible with both the
    // new Quill Delta format and legacy plain-text snapshots.
    body = AgreementTemplateDocumentService.toPlainText(body);
    final territory = _value(data, 'territory', 'Worldwide');
    final replacements = <String, String>{
      '{{first_party}}': _fieldVisible(data, 'party_one') ? _value(data, 'party_one', '[First Party]') : '',
      '{{father_name}}': _fieldVisible(data, 's/o') ? _value(data, 's/o', '[S/O]') : '',
      '{{second_party}}': _fieldVisible(data, 'party_two') ? _value(data, 'party_two', '[Second Party]') : '',
      '{{address}}': _fieldVisible(data, 'address') ? _value(data, 'address', '[Address]') : '',
      '{{label_name}}': _fieldVisible(data, 'label_name') ? _value(data, 'label_name', '[Label]') : '',
      '{{territory}}': _fieldVisible(data, 'territory') ? territory : '',
      '{{term_years}}': _fieldVisible(data, 'term_years') ? _value(data, 'term_years', '10') : '',
      '{{agreement_date}}': _fieldVisible(data, 'agreement_date') ? _formatEStampDate(_value(data, 'agreement_date', '[Agreement Date]')) : '',
      '{{first_party_role}}': _fieldVisible(data, 'first_party_role') ? _value(data, 'first_party_role') : '',
      '{{second_party_role}}': _fieldVisible(data, 'second_party_role') ? _value(data, 'second_party_role') : '',
      '{{first_party_sign}}': '',
      '{{second_party_sign}}': '',
      '{{witness_name}}': _fieldVisible(data, 'witness_name') ? _value(data, 'witness_name') : '',
      '{{first_party_signed}}': _fieldVisible(data, 'first_party_signed') ? _formatEStampDate(_value(data, 'first_party_signed')) : '',
      '{{second_party_signed}}': _fieldVisible(data, 'second_party_signed') ? _formatEStampDate(_value(data, 'second_party_signed')) : '',
    };
    replacements.forEach((key, value) => body = body.replaceAll(key, value));
    // Older saved template snapshots may contain a literal "worldwide"
    // instead of the territory placeholder. Keep their wording consistent
    // with the selected territory without ever expanding region membership.
    if (_fieldVisible(data, 'territory') && territory.toLowerCase() != 'worldwide') {
      body = body.replaceAll(RegExp(r'\bworldwide\b', caseSensitive: false), 'in ' + territory);
    }
    return body;
  }

  pw.Widget _agreementTemplateText(
    String value, {
    required ml.MultilingualFont? multilingualFont,
    double fontSize = 10.5,
    double lineSpacing = 3,
    pw.TextAlign textAlign = pw.TextAlign.left,
    bool bold = false,
  }) {
    final isUrdu = multilingualFont != null && _containsUrdu(value);
    final style = pw.TextStyle(
      font: isUrdu ? multilingualFont : null,
      fontSize: fontSize,
      lineSpacing: lineSpacing,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    );
    if (!isUrdu) {
      return pw.Text(value, textAlign: textAlign, style: style);
    }
    return pw.Directionality(
      textDirection: pw.TextDirection.rtl,
      child: ml.MlText(value, textAlign: textAlign, style: style),
    );
  }

  pw.Widget _clauseOneBody(
    String body,
    String applicantName, {
    double fontSize = 10.5,
    double lineSpacing = 3,
    ml.MultilingualFont? multilingualFont,
  }) {
    final name = applicantName.trim();
    final nameIndex = name.isEmpty ? -1 : body.indexOf(name);
    final isUrdu = multilingualFont != null && _containsUrdu(body);
    if (isUrdu) {
      final baseStyle = pw.TextStyle(
        font: multilingualFont,
        fontSize: fontSize,
        lineSpacing: lineSpacing,
      );
      if (nameIndex < 0) {
        return ml.MlRichText(
          textAlign: pw.TextAlign.justify,
          textDirection: pw.TextDirection.rtl,
          text: ml.MlTextSpan(text: body, style: baseStyle, language: 'ur'),
        );
      }
      return ml.MlRichText(
        textAlign: pw.TextAlign.justify,
        textDirection: pw.TextDirection.rtl,
        text: pw.TextSpan(children: [
          ml.MlTextSpan(
            text: body.substring(0, nameIndex),
            style: baseStyle,
            language: 'ur',
          ),
          ml.MlTextSpan(
            text: name,
            style: baseStyle.copyWith(fontWeight: pw.FontWeight.bold),
            language: 'ur',
          ),
          ml.MlTextSpan(
            text: body.substring(nameIndex + name.length),
            style: baseStyle,
            language: 'ur',
          ),
        ]),
      );
    }
    if (nameIndex < 0) {
      return pw.Text(body, textAlign: pw.TextAlign.justify,
          style: pw.TextStyle(fontSize: fontSize, lineSpacing: lineSpacing));
    }
    return pw.RichText(
      textAlign: pw.TextAlign.justify,
      text: pw.TextSpan(
        style: pw.TextStyle(fontSize: fontSize, lineSpacing: lineSpacing),
        children: [
          pw.TextSpan(text: body.substring(0, nameIndex)),
          pw.TextSpan(text: name,
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.TextSpan(text: body.substring(nameIndex + name.length)),
        ],
      ),
    );
  }

  Future<Map<String, Object?>> _resolveFormat(Map<String, Object?> data) async {
    final format = _value(data, 'template_title_snapshot');
    if (format != 'General' && format != 'E-Stamp') return Map<String, Object?>.from(data);
    final config = await AgreementModeService.instance.getMode(format);
    if (format == 'E-Stamp') {
      // The Description card's On/Off setting controls both PDF Preview and
      // the final PDF. Read the same persisted preference used by the form.
      config['descriptionDropdownEnabled'] =
          await AgreementModeService.instance.getEnableDescriptionOnForm();
    }
    // The Agreement Form stores the final page size on each agreement. Use
    // that saved choice for PDF output while retaining the format settings
    // as the default presented when a new agreement is created.
    final selectedPageSize = data['page_size']?.toString();
    if (const ['Legal', 'A4', 'Letter', 'A3', 'A5', 'Custom Size'].contains(selectedPageSize)) {
      config['pageSize'] = selectedPageSize;
    }
    return <String, Object?>{...data, 'format_config': config};
  }

  Future<PdfPageFormat> resolvePageFormat(Map<String, Object?> data) async {
    final resolved = await _resolveFormat(data);
    return _pageFormat(resolved);
  }

  Future<Uint8List> build(
    Map<String, Object?> data, {
    PdfPageFormat? pageFormat,
  }) async {
    data = await _resolveFormat(data);
    // PdfPreview supplies its own default page format on every rebuild. For
    // a saved Agreement Form record, its explicit page_size must take
    // precedence; format-settings previews without a saved choice may still
    // use the page format selected by PdfPreview.
    final hasSavedPageSize = data['page_size'] != null &&
        data['page_size'].toString().trim().isNotEmpty;
    final savedPageFormat = _pageFormat(data);
    final selectedPageFormat = hasSavedPageSize
        ? ((pageFormat?.width ?? savedPageFormat.width) >
                (pageFormat?.height ?? savedPageFormat.height)
            ? savedPageFormat.landscape
            : savedPageFormat.portrait)
        : pageFormat ?? savedPageFormat;
    final format = _value(data, 'template_title_snapshot');
    if (format == 'E-Stamp') {
      return _buildEStamp(data, pageFormat: selectedPageFormat);
    }
    if (format == 'General') {
      return _buildGeneral(data, pageFormat: selectedPageFormat);
    }
    final document = pw.Document();
    final title = _value(data, 'title', _value(data, 'template_title_snapshot', 'Music Rights Agreement'));
    final clauses = _fieldVisible(data, 'agreement_clauses') ? renderClauses(data) : '';
    final richClauseWidgets = _fieldVisible(data, 'agreement_clauses')
        ? _richTemplateWidgets(data)
        : <pw.Widget>[];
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
      pageFormat: selectedPageFormat,
      margin: _pageMargins(data),
      footer: (context) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          (_modeConfig(data)['pageNumberLabel']?.toString().trim().isNotEmpty == true
              ? _modeConfig(data)['pageNumberLabel'].toString().trim()
              : 'Page') + ' ' + context.pageNumber.toString() + ' of ' + context.pagesCount.toString(),
          style: pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
        ),
      ),
      theme: pw.ThemeData.withFont(
        base: _font(data),
        bold: _font(data, bold: true),
        italic: _font(data, italic: true),
        boldItalic: _font(data, bold: true, italic: true),
      ),
      build: (context) => [
        pw.Center(child: pw.Text(title,
          style: pw.TextStyle(fontSize: _headingFontSize(data) + 2, fontWeight: pw.FontWeight.bold,
            decoration: pw.TextDecoration.underline))),
        pw.SizedBox(height: 20),
        pw.SizedBox(height: 12),
        if (richClauseWidgets.isNotEmpty) ...richClauseWidgets else
        ...clauseParts.asMap().entries.expand((part) => <pw.Widget>[
          ...part.value.split(RegExp(r'(?=\d+\.\s)')).where((s) => s.trim().isNotEmpty).map((clause) {
            final text = clause.trim();
            final lineBreak = text.indexOf('\n');
            final heading = lineBreak > 0 ? text.substring(0, lineBreak).trim() : '';
            final body = lineBreak > 0 ? text.substring(lineBreak + 1).trim() : text;
            final hasHeading = RegExp(r'^\d+\.\s+.+$').hasMatch(heading);
            return pw.Padding(
              padding: pw.EdgeInsets.only(bottom: _clauseBottomSpacing(data)),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  if (hasHeading)
                    pw.Padding(
                      padding: pw.EdgeInsets.only(bottom: _isCompactTemplate(data) ? 2 : 4),
                      child: pw.Text(heading,
                        style: pw.TextStyle(fontSize: _clauseFontSize(data) + .5, fontWeight: pw.FontWeight.bold)),
                    ),
                  if (hasHeading && heading == '1. Rights Holder & Authorization')
                    _clauseOneBody(body, _value(data, 'party_one', '[First Party]'), fontSize: _clauseFontSize(data), lineSpacing: _clauseLineSpacing(data))
                  else
                    pw.Text(hasHeading ? body : text, textAlign: pw.TextAlign.justify,
                      style: pw.TextStyle(fontSize: _clauseFontSize(data), lineSpacing: _clauseLineSpacing(data))),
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
            pw.Text('Role: ${_value(data, 'first_party_role', 'Owner / Rights Holder')}'),
            pw.SizedBox(height: 8),
            if (_value(data, 'first_party_sign').isNotEmpty)
              pw.Image(pw.MemoryImage(base64Decode(_value(data, 'first_party_sign'))), width: 145, height: 40, fit: pw.BoxFit.contain),
            pw.Container(width: 180, height: 1, color: PdfColors.black),
            pw.Text('Signature of First Party', style: const pw.TextStyle(fontSize: 9)),
            pw.SizedBox(height: 8),
            pw.Text('Date: ${_formatEStampDate(_value(data, 'first_party_signed'))}'),
          ])),
          pw.SizedBox(width: 24),
          pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('Name: ${_value(data, 'party_two')}'),
            pw.SizedBox(height: 8),
            if (_value(data, 'second_party_sign').isNotEmpty)
              pw.Image(pw.MemoryImage(base64Decode(_value(data, 'second_party_sign'))), width: 145, height: 40, fit: pw.BoxFit.contain),
                        pw.SizedBox(height: 0),
            pw.Container(width: 180, height: 1, color: PdfColors.black),
            pw.Text('Signature of Second Party', style: const pw.TextStyle(fontSize: 9)),
            pw.SizedBox(height: 8),
            pw.Text('Date: ${_formatEStampDate(_value(data, 'second_party_signed'))}'),
          ])),
        ]),
        pw.SizedBox(height: 28),
        pw.Text('Witness: ${_value(data, 'witness_name', '____________________________')}'),

      ],
    ));
    return document.save();
  }

  Future<Uint8List> _buildGeneral(
    Map<String, Object?> data, {
    required PdfPageFormat pageFormat,
  }) async {
    final document = pw.Document();
    final generalData = Map<String, Object?>.from(data);
    final rawNotes = _value(data, 'notes');
    final metadataMatch = RegExp(r'\[\[AGREEMENT_DATA:([^\]]+)\]\]').firstMatch(rawNotes);
    if (metadataMatch != null) {
      try {
        final metadata = Map<String, dynamic>.from(
          jsonDecode(utf8.decode(base64Decode(metadataMatch.group(1)!))),
        );
        generalData['applicant'] = _value(
          generalData, 'applicant', metadata['applicant']?.toString() ?? '');
        generalData['s/o'] = _value(
          generalData, 's/o', metadata['s/o']?.toString() ?? '');
        generalData['custom_field_values'] ??= metadata['custom_field_values'];
      } catch (_) {
        // Optional applicant metadata must not prevent PDF generation.
      }
    }
    generalData['agreement_heading'] = _value(
      generalData, 'agreement_heading', _value(generalData, 'category', 'Agreement'));
    final templateUrduFont = await _templateUrduFont(generalData);

    document.addPage(pw.MultiPage(
      pageFormat: pageFormat,
      margin: _pageMargins(data),
      footer: (context) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          (_modeConfig(data)['pageNumberLabel']?.toString().trim().isNotEmpty == true
              ? _modeConfig(data)['pageNumberLabel'].toString().trim()
              : 'Page') + ' ' + context.pageNumber.toString() + ' of ' + context.pagesCount.toString(),
          style: pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
        ),
      ),
      theme: pw.ThemeData.withFont(
        base: _font(data),
        bold: _font(data, bold: true),
        italic: _font(data, italic: true),
        boldItalic: _font(data, bold: true, italic: true),
      ),
      build: (_) => [
        ..._buildEStampAgreementSection(generalData, multilingualFont: templateUrduFont),
      ],
    ));
    return document.save();
  }

  List<pw.Widget> _buildEStampAgreementSection(Map<String, Object?> data, { ml.MultilingualFont? multilingualFont }) {
    final clauseData = Map<String, Object?>.from(data)
      ..['template_body_snapshot'] = _value(data, 'agreement_clauses',
          'Agreement clauses have not been added.');
    final heading = _value(data, 'agreement_heading',
        _value(data, 'category', 'Agreement'));
    final clauses = _fieldVisible(data, 'agreement_clauses') ? renderClauses(clauseData) : '';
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
      pw.SizedBox(height: 13),
    ];

    final richClauseWidgets = _fieldVisible(data, 'agreement_clauses')
        ? _richTemplateWidgets(data, multilingualFont: multilingualFont)
        : <pw.Widget>[];
    final clauseWidgets = !_fieldVisible(data, 'agreement_clauses')
        ? <pw.Widget>[]
        : richClauseWidgets.isNotEmpty
            ? richClauseWidgets
            : clauseParts.asMap().entries.expand((part) => <pw.Widget>[
      ...part.value
          .split(RegExp(r'(?=\d+\.\s)'))
          .where((value) => value.trim().isNotEmpty)
          .map((clause) {
            final text = clause.trim();
            final lineBreak = text.indexOf('\n');
            final clauseHeading = lineBreak > 0 ? text.substring(0, lineBreak).trim() : '';
            final clauseBody = lineBreak > 0 ? text.substring(lineBreak + 1).trim() : text;
            final hasHeading = RegExp(r'^\d+\.\s+.+$').hasMatch(clauseHeading);
            return pw.Padding(
              padding: pw.EdgeInsets.only(bottom: _clauseBottomSpacing(data)),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  if (hasHeading)
                    pw.Padding(
                      padding: pw.EdgeInsets.only(bottom: _isCompactTemplate(data) ? 2 : 4),
                      child: _agreementTemplateText(
                        clauseHeading,
                        multilingualFont: multilingualFont,
                        textAlign: _containsUrdu(clauseHeading)
                            ? pw.TextAlign.right
                            : pw.TextAlign.left,
                        fontSize: _isCompactTemplate(data) ? 10 : 11,
                        bold: true,
                      ),
                    ),
                  if (hasHeading && clauseHeading == '1. Rights Holder & Authorization')
                    _clauseOneBody(
                      clauseBody,
                      _value(clauseData, 'party_one', '[First Party]'),
                      fontSize: _clauseFontSize(data),
                      lineSpacing: _clauseLineSpacing(data),
                      multilingualFont: multilingualFont,
                    )
                  else
                    _agreementTemplateText(
                      hasHeading ? clauseBody : text,
                      multilingualFont: multilingualFont,
                      fontSize: _clauseFontSize(data),
                      lineSpacing: _clauseLineSpacing(data),
                      textAlign: pw.TextAlign.justify,
                    ),
                ],
              ),
            );
          }),
      if (part.key < clauseParts.length - 1 && trackRows.isNotEmpty && _fieldVisible(data, 'track_details'))
        ...trackTable,
    ]).toList();

    String partyDate(String raw) {
      final parsed = DateTime.tryParse(raw);
      if (parsed == null) return '';
      const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
      return '${parsed.day.toString().padLeft(2, '0')} ${months[parsed.month - 1]} ${parsed.year}';
    }

    pw.Widget partyLabel(String label, String value, {bool underlineValue = false, double bottomPadding = 7}) =>
        pw.Padding(
          padding: pw.EdgeInsets.only(bottom: bottomPadding),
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
      required bool showName,
      required bool showRole,
      required bool showSignature,
      required bool showDate,
      required String nameLabelKey,
      required String roleLabelKey,
      required String signatureLabelKey,
      required String dateLabelKey,
    }) {
      final date = partyDate(signedAt);
      return pw.Expanded(
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            if (showName) partyLabel(_partySectionLabel(data, nameLabelKey, 'Name'), name, underlineValue: true),
            if (showRole) partyLabel(_partySectionLabel(data, roleLabelKey, 'Role'), role, bottomPadding: 4),
            if (showSignature) pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(_partySectionLabel(data, signatureLabelKey, 'Signature') + ':', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(width: 4),
                pw.SizedBox(
                  width: 100,
                  child: pw.SizedBox(
                    height: 28,
                    child: pw.Stack(
                      children: [
                        pw.Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: pw.Container(height: 1, color: PdfColors.black),
                        ),
                        if (signature.isNotEmpty)
                          pw.Positioned(
                            left: 0,
                            bottom: 1,
                            child: pw.Image(
                              pw.MemoryImage(base64Decode(signature)),
                              width: 145,
                              height: 26,
                              fit: pw.BoxFit.contain,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (showDate) ...[
              pw.SizedBox(height: 7),
              partyLabel(_partySectionLabel(data, dateLabelKey, 'Date'), date),
            ],
          ],
        ),
      );
    }

    final witnessName = _value(data, 'witness_name').trim();
    final showFirstParty = _fieldVisible(data, 'party_one') ||
        _fieldVisible(data, 'first_party_role') ||
        _fieldVisible(data, 'first_party_sign') ||
        _fieldVisible(data, 'first_party_signed');
    final showSecondParty = _fieldVisible(data, 'party_two') ||
        _fieldVisible(data, 'second_party_role') ||
        _fieldVisible(data, 'second_party_sign') ||
        _fieldVisible(data, 'second_party_signed');
    final partyChildren = <pw.Widget>[
      if (showFirstParty) partyBlock(
        name: _value(data, 'party_one'),
        role: _value(data, 'first_party_role', 'Owner / Rights Holder'),
        signature: _value(data, 'first_party_sign'),
        signedAt: _value(data, 'first_party_signed'),
        showName: _fieldVisible(data, 'party_one'),
        showRole: _fieldVisible(data, 'first_party_role'),
        showSignature: _fieldVisible(data, 'first_party_sign'),
        showDate: _fieldVisible(data, 'first_party_signed'),
        nameLabelKey: 'party_one', roleLabelKey: 'first_party_role',
        signatureLabelKey: 'first_party_sign', dateLabelKey: 'first_party_signed',
      ),
      if (showFirstParty && showSecondParty) pw.SizedBox(width: 55),
      if (showSecondParty) partyBlock(
        name: _value(data, 'party_two'),
        role: _value(data, 'second_party_role', 'Exclusive Rights Licensee'),
        signature: _value(data, 'second_party_sign'),
        signedAt: _value(data, 'second_party_signed'),
        showName: _fieldVisible(data, 'party_two'),
        showRole: _fieldVisible(data, 'second_party_role'),
        showSignature: _fieldVisible(data, 'second_party_sign'),
        showDate: _fieldVisible(data, 'second_party_signed'),
        nameLabelKey: 'party_two', roleLabelKey: 'second_party_role',
        signatureLabelKey: 'second_party_sign', dateLabelKey: 'second_party_signed',
      ),
    ];
    final partyRow = pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: partyChildren,
    );
    final showWitness = witnessName.isNotEmpty && _fieldVisible(data, 'witness_name');
    final sections = <pw.Widget>[];
    if (_value(data, 'template_title_snapshot') == 'General') {
      sections.addAll(_customFieldWidgets(data, 'Stage 1'));
    }
    var clausesAdded = false;
    var partiesAdded = false;
    var witnessAdded = false;

    void addClauses() {
      if (clausesAdded) return;
      clausesAdded = true;
      sections.addAll(clauseWidgets);
    }
    void addParties() {
      if (partiesAdded) return;
      partiesAdded = true;
      if (partyChildren.isNotEmpty) {
        sections..add(pw.SizedBox(height: _isCompactTemplate(data) ? 10 : 18))..add(partyRow);
      }
    }
    void addWitness() {
      if (witnessAdded) return;
      witnessAdded = true;
      if (showWitness) {
        sections
          ..add(pw.SizedBox(height: _isCompactTemplate(data) ? 10 : 20))
          ..add(partyLabel(_fieldLabel(data, 'witness_name', 'Witness'), witnessName));
      }
    }

    final configuredFields = _modeConfig(data)['fields'];
    if (configuredFields is List) {
      for (final item in configuredFields.whereType<Map>()) {
        if (item['stage'] != 'Stage 2' || item['visible'] == false) continue;
        final key = item['key']?.toString() ?? '';
        if (item['custom'] == true) {
          sections.addAll(_customFieldWidgetsForItem(data, item));
        } else if (key == 'agreement_clauses') {
          addClauses();
        } else if (const {
          'party_one', 'party_two', 'first_party_role', 'second_party_role',
          'first_party_sign', 'second_party_sign',
          'first_party_signed', 'second_party_signed',
        }.contains(key)) {
          addParties();
        } else if (key == 'witness_name') {
          addWitness();
        }
      }
    }
    addClauses();
    addParties();
    addWitness();

    final headingFieldKey = _value(data, 'template_title_snapshot') == 'E-Stamp' ? 'reason' : 'category';
    return <pw.Widget>[
      if (_fieldVisible(data, headingFieldKey)) pw.Center(
        child: _agreementTemplateText(
          heading,
          multilingualFont: multilingualFont,
          textAlign: pw.TextAlign.center,
          fontSize: _headingFontSize(data),
          bold: true,
        ),
      ),
      pw.SizedBox(height: 6),
      ...sections,
    ];
  }

  bool _cnicVisible(Map<String, Object?> data) {
    final fields = _modeConfig(data)['fields'];
    if (fields is! List) return true;
    final cnicField = fields.whereType<Map>().where((item) => item['key']?.toString() == 'cnic');
    return cnicField.isEmpty || cnicField.first['visible'] != false;
  }

  String _applicantWithCnic(String applicant, String cnic) {
    final id = cnic.replaceAll(RegExp(r'\D'), '');
    if (id.length != 13) return applicant;
    return '$applicant [${id.substring(0, 5)}-${id.substring(5, 12)}-${id.substring(12)}]';
  }

  Future<Uint8List> _buildEStamp(
    Map<String, Object?> data, {
    required PdfPageFormat pageFormat,
  }) async {
    final document = pw.Document();
    final rawNotes = _value(data, 'notes');
    final match = RegExp(r'\[\[ESTAMP_DATA:([^\]]+)\]\]').firstMatch(rawNotes);
    Map<String, dynamic> meta = {};
    if (match != null) { try { meta = Map<String, dynamic>.from(jsonDecode(utf8.decode(base64Decode(match.group(1)!)))); } catch (_) {} }
    // Applicant and S/O are retained in the E-Stamp metadata envelope rather
    // than dedicated agreement columns. Hydrate them before rendering rich
    // template embeds so {{first_party}} and {{father_name}} resolve identically
    // in preview and in the saved PDF.
    data['applicant'] = _value(data, 'applicant', meta['applicant']?.toString() ?? '');
    data['cnic'] = _value(data, 'cnic', meta['cnic']?.toString() ?? ''); // Dedicated column first; legacy metadata is fallback only.
    data['s/o'] = _value(data, 's/o', meta['s/o']?.toString() ?? '');
    data['custom_field_values'] ??= meta['custom_field_values'];
    // E-Stamp Reason and other configured fields can contain Urdu in either
    // agreement stage, so resolve the configured Urdu font for both preview
    // and exported PDF rendering.
    final templateUrduFont = await _templateUrduFont(data);
    String v(String key, String fallback) => meta[key]?.toString() ?? fallback;
    final displayConfig = _modeConfig(data);
    final barcodeEnabled = displayConfig['barcodeEnabled'] != false;
    final qrCodeEnabled = displayConfig['qrCodeEnabled'] != false;
    final declarationEnabled = displayConfig['declarationEnabled'] != false;
    final pageNumbersEnabled = displayConfig['pageNumbersEnabled'] != false;
    final declarationLanguage =
        displayConfig['declarationLanguage']?.toString() == 'Urdu'
            ? 'Urdu'
            : 'English';
    final declarationType = displayConfig['declarationType']?.toString();
    final accuracyDeclaration = declarationType == 'accuracy';
    final transactionDeclaration = declarationType == 'transaction';
    final declarationEnglish = accuracyDeclaration
        ? (displayConfig['declarationAccuracyTextEnglish']?.toString().trim() ??
            AgreementModeService.defaultAccuracyDeclarationEnglish)
        : transactionDeclaration
            ? (displayConfig['declarationTransactionTextEnglish']?.toString().trim() ??
                AgreementModeService.defaultTransactionDeclarationEnglish)
            : (displayConfig['declarationTextEnglish']?.toString().trim() ??
                AgreementModeService.defaultDeclarationEnglish);
    final declarationUrdu = accuracyDeclaration
        ? (displayConfig['declarationAccuracyTextUrdu']?.toString().trim() ??
            AgreementModeService.defaultAccuracyDeclarationUrdu)
        : transactionDeclaration
            ? (displayConfig['declarationTransactionTextUrdu']?.toString().trim() ??
                AgreementModeService.defaultTransactionDeclarationUrdu)
            : (displayConfig['declarationTextUrdu']?.toString().trim() ??
                AgreementModeService.defaultDeclarationUrdu);
    final declarationContent = <pw.Widget>[];
    if (declarationEnabled) {
      if (declarationLanguage == 'English' &&
          declarationEnglish.isNotEmpty) {
        declarationContent.add(pw.Text(
          declarationEnglish,
          textAlign: pw.TextAlign.justify,
          style: const pw.TextStyle(fontSize: 11, lineSpacing: 3),
        ));
      }
      if (declarationLanguage == 'Urdu' &&
          declarationUrdu.isNotEmpty) {
        final urduFont = await _urduFont(displayConfig);
        declarationContent.add(pw.Directionality(
          textDirection: pw.TextDirection.rtl,
          child: ml.MlText(
            declarationUrdu,
            textAlign: pw.TextAlign.justify,
            style: pw.TextStyle(
              font: urduFont,
              fontSize: 11,
              lineSpacing: 3,
            ),
          ),
        ));
      }
    }
    final declarationWidget = pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.black, width: 1),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: declarationContent,
      ),
    );
    final stampId = v('id', data['id']?.toString() ?? 'PB-DGK-B428A25B637F5254');
    final vendorInfo = v('vendor', _value(data, 'vendor'));
    final metaBarcodeValue = meta['barcode_value']?.toString().trim() ?? '';
    final dataBarcodeValue = _value(data, 'barcode_value');
    final stampBarcodeValue =
        metaBarcodeValue.isNotEmpty ? metaBarcodeValue : dataBarcodeValue;
    final savedAgent = _value(data, 'agent', v('agent', 'Self'));
    final signatoryValue = savedAgent == 'Authorized Representative'
        ? 'Signatory'
        : savedAgent;
    const barcodeWidth = 160.0; // Keep the existing barcode dimensions.
    final stampBarcode = barcode.Barcode.code128();

    // Keep the first three data rows at their existing font and padding.
    // QR dimensions follow the rendered height of barcode + ID + Type + Amount.
    // Values that wrap onto another line are included in the height calculation.
    final fieldFontSize = _bodyFontSize(data) - 2.0;
    final fieldLineHeight = fieldFontSize * 1.2;
    const fieldBottomPadding = 1.5;
    const barcodeHeight = 22.0;
    const barcodeFieldGap = 6.0;
    const labelWidth = 110.0;
    // Page width minus 0.70-inch left/right margins, QR gap, and QR itself.
    // The first three values normally fit on one line; this estimate also
    // accounts for longer database values so the QR remains aligned to the block.
    double qrSizeFor(List<List<String>> rows) {
      var height = barcodeEnabled ? barcodeHeight + barcodeFieldGap : 0.0;
      final availableValueWidth = pageFormat.width - 61.2 - 61.2 - 12.0 - 76.0 - labelWidth;
      for (final row in rows.take(3)) {
        final valueLines = (row[1].length / (availableValueWidth / (fieldFontSize * 0.52))).ceil().clamp(1, 100);
        final labelLines = (row[0].length / (labelWidth / (fieldFontSize * 0.52))).ceil().clamp(1, 100);
        final lines = valueLines > labelLines ? valueLines : labelLines;
        height += lines * fieldLineHeight + fieldBottomPadding;
      }
      return height;
    }
    final fieldsByKey = <String, List<String>>{
      'id': ['ID', stampId],
      'type': ['Type', _value(data, 'type', v('type', 'Low Denomination'))],
      'amount': ['Amount', _value(data, 'amount', v('amount', 'Rs 100/-'))],
      'description': ['Description', _value(data, 'description', v('description', 'AFFIDAVIT-4'))],
      'applicant': ['Applicant', _applicantWithCnic(_value(data, 'applicant', v('applicant', '[Applicant Name]')), _cnicVisible(data) ? _value(data, 'cnic', v('cnic', '')) : '')],
      's/o': ['S/O', _value(data, 's/o', v('s/o', '[S/O]'))],
      'agent': ['Agent', signatoryValue],
      'address': ['Address', _value(data, 'address', '[Address]')],
      'issue_date': ['Issue Date', _formatEStampIssueDate(_value(data, 'issue_date', v('issue_date', '')))],
      'validity': ['Delisted On/Validity', _formatEStampIssueDate(_value(data, 'validity', v('validity', '')))],
      'amount_words': ['Amount in Words', _value(data, 'amount_words', v('amount_words', 'One Hundred Rupees Only'))],
      'reason': ['Reason', _value(data, 'reason', v('reason', _value(data, 'category')))],
      'vendor': ['Vender Information', _value(data, 'vendor', v('vendor', '[Vendor Information]'))],
    };
    data['custom_field_values'] = _customFieldValues(data);
    final configuredFields = _modeConfig(data)['fields'];
    final fields = <List<String>>[];
    if (configuredFields is List) {
      for (final item in configuredFields.whereType<Map>()) {
        final key = item['key']?.toString() ?? '';
        final source = fieldsByKey[key];
        if (item['stage'] == 'Stage 1' && item['visible'] != false) {
          if (key == 'description' &&
              _modeConfig(data)['descriptionDropdownEnabled'] == false) {
            continue;
          }
          if (item['custom'] == true) {
            final key = item['key']?.toString() ?? '';
            fields.add([
              item['label']?.toString() ?? 'Custom Field',
              _customFieldValues(data)[key] ?? '',
            ]);
          } else if (source != null) {
            fields.add([item['label']?.toString() ?? source[0], source[1]]);
          }
        }
      }
    }
    if (configuredFields is! List) fields.addAll(fieldsByKey.values);
    final qrSize = qrSizeFor(fields);
    final pageSizeKey = displayConfig['pageSize']?.toString() ?? 'A4';
    final qrOffsets = Map<String, dynamic>.from(
        displayConfig['qrHorizontalOffsetByPageSize'] as Map? ?? const {});
    final requestedQrOffset =
        (qrOffsets[pageSizeKey] as num?)?.toDouble() ?? 0.0;
    final maxQrOffset =
        (pageFormat.width / 2 - 61.2 - qrSize)
            .clamp(0.0, double.infinity)
            .toDouble();
    final qrHorizontalOffset = qrCodeEnabled
        ? requestedQrOffset.clamp(0.0, maxQrOffset).toDouble()
        : 0.0;
    final stampQr = barcode.Barcode.qrCode();
    final qrVerificationTextEnabled =
        displayConfig['qrVerificationTextEnabled'] != false;
    final qrVerificationText =
        displayConfig['qrVerificationText']?.toString() ??
            'Scan for online verification';
    final vendorStamp = _vendorStampWidget(data);
    final vendorStampHorizontalOffset =
        (displayConfig['vendorStampHorizontalOffset'] as num?)?.toDouble() ?? 0.0;
    final vendorStampVerticalOffset =
        (displayConfig['vendorStampVerticalOffset'] as num?)?.toDouble() ?? 0.0;
    pw.Widget fieldRow(List<String> row, int index) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: fieldBottomPadding),
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.SizedBox(width: labelWidth, child: pw.Text('${row[0]} :',
          style: pw.TextStyle(fontSize: fieldFontSize))),
        pw.Expanded(
          child: _agreementTemplateText(
            row[1],
            multilingualFont: templateUrduFont,
            // Keep every E-Stamp value in the same left-side field position
            // as its English counterpart. Urdu shaping/font remains enabled.
            textAlign: pw.TextAlign.left,
            fontSize: fieldFontSize,
            bold: index <= 2,
          ),
        ),
      ]),
    );

    document.addPage(pw.MultiPage(
      pageFormat: pageFormat,
      theme: pw.ThemeData.withFont(
        base: _font(data), bold: _font(data, bold: true),
        italic: _font(data, italic: true),
        boldItalic: _font(data, bold: true, italic: true),
      ),
      // E-Stamp PDF page margins for both stages: 0.85 inch left/right, 0.30 inch top, and 0.25 inch bottom.
      margin: _pageMargins(data),
      footer: pageNumbersEnabled ? (context) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          (displayConfig['pageNumberLabel']?.toString().trim().isNotEmpty == true
              ? displayConfig['pageNumberLabel'].toString().trim()
              : 'Page') + ' ' + context.pageNumber.toString() + ' of ' + context.pagesCount.toString(),
          style: pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
        ),
      ) : null,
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
                style: pw.TextStyle(fontSize: _headingFontSize(data) + 3, fontWeight: pw.FontWeight.bold,
                  decoration: pw.TextDecoration.underline))),
            pw.SizedBox(height: 12),
            pw.Stack(
              children: [
                pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.Expanded(child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  if (barcodeEnabled && stampBarcodeValue.isNotEmpty) ...[
                    pw.BarcodeWidget(
                      barcode: stampBarcode,
                      data: stampBarcodeValue,
                      width: barcodeWidth,
                      height: barcodeHeight,
                      drawText: false,
                    ),
                    pw.SizedBox(height: barcodeFieldGap),
                  ],
                  ...fields.take(3).toList().asMap().entries
                    .map((entry) => fieldRow(entry.value, entry.key)),
                ],
              )),
              if (qrCodeEnabled || vendorStamp != null) ...[
                pw.SizedBox(width: 12),
                pw.SizedBox(
                  width: qrSize + 50 + qrHorizontalOffset,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.center,
                    children: [
                      if (qrCodeEnabled)
                        pw.SizedBox(
                          width: qrSize,
                          height: qrSize,
                          child: pw.BarcodeWidget(
                            barcode: stampQr,
                            data: stampId,
                            width: qrSize,
                            height: qrSize,
                          ),
                        )
                      else
                        pw.SizedBox(height: qrSize),
                    ],
                  ),
                ),
              ],
                ]),
                if (vendorStamp != null)
                  pw.Positioned(
                    right: 0,
                    top: qrSize + (qrCodeEnabled && qrVerificationTextEnabled
                        ? fieldFontSize + 25
                        : 22) + vendorStampVerticalOffset,
                    child: pw.SizedBox(
                      width: qrSize + 50 + qrHorizontalOffset,
                      child: pw.Align(
                        alignment: pw.Alignment.center,
                        child: pw.Transform.translate(
                          offset: PdfPoint(vendorStampHorizontalOffset, 0),
                          child: vendorStamp,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (qrCodeEnabled && qrVerificationTextEnabled)
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(child: pw.SizedBox()),
                  pw.SizedBox(width: 12),
                  pw.SizedBox(
                    width: qrSize + 50 + qrHorizontalOffset,
                    child: pw.Align(
                      alignment: pw.Alignment.topCenter,
                      child: pw.Padding(
                        padding: const pw.EdgeInsets.only(top: 3),
                        child: pw.Text(
                          qrVerificationText,
                          textAlign: pw.TextAlign.center,
                          style: pw.TextStyle(fontSize: fieldFontSize),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            if (!(qrCodeEnabled && qrVerificationTextEnabled))
              pw.SizedBox(height: 8),
            ...fields.skip(3).toList().asMap().entries
              .map((entry) => fieldRow(entry.value, entry.key + 3)),
            if (declarationEnabled) ...[
              pw.SizedBox(height: 8),
              declarationWidget,
            ],
          ],
        ),
        if ((data['agreement_stage'] as num?)?.toInt() == 2) ...[
          pw.SizedBox(height: 10),
          ..._buildEStampAgreementSection(data, multilingualFont: templateUrduFont),
        ],
      ],
    ));
    return document.save();
  }

  /// Creates a rasterized, naturally scanned copy for external sharing only.
  /// The normal build() path remains vector-based and unchanged for in-app use.
  Future<Uint8List> buildScanned(
    Map<String, Object?> data, {
    PdfPageFormat? pageFormat,
    Map<String, Object?>? scanConfig,
    double renderScale = 2.0,
  }) async {
    final resolved = await _resolveFormat(data);
    final originalBytes = await build(data, pageFormat: pageFormat);
    return _applyScannedEffect(
      originalBytes,
      scanConfig ?? _modeConfig(resolved),
      pageFormat: pageFormat ?? _pageFormat(resolved),
      renderScale: renderScale,
    );
  }

  Future<Uint8List> _applyScannedEffect(
    Uint8List sourceBytes,
    Map<String, Object?> config, {
    required PdfPageFormat pageFormat,
    double renderScale = 2.0,
  }) async {
    final sourceDocument = await pdfx.PdfDocument.openData(sourceBytes);
    final scannedDocument = pw.Document();
    try {
      for (var pageNumber = 1;
          pageNumber <= sourceDocument.pagesCount;
          pageNumber++) {
        final page = await sourceDocument.getPage(pageNumber);
        try {
          // Render onto an opaque white sheet. PNG rendering can preserve
          // transparent page backgrounds; scan ageing/grain must operate on
          // actual paper pixels rather than transparent pixels.
          final raster = await page.render(
            width: (page.width * renderScale).clamp(1.0, 10000.0),
            height: (page.height * renderScale).clamp(1.0, 10000.0),
            format: pdfx.PdfPageImageFormat.jpeg,
            backgroundColor: '#ffffff',
          );
          if (raster == null) {
            throw StateError('Unable to render agreement page for scanning.');
          }
          final decoded = img.decodeImage(raster.bytes);
          if (decoded == null) {
            throw StateError('Unable to process scanned agreement page.');
          }

          // Slider percentages remain unchanged (0-100 in 5% steps).
          // Scan Intensity changes the paper's scanned appearance without
          // crushing antialiased text edges or turning thin glyph strokes white.
          double effectStrength(String key, double fallback) {
            return (((config[key] as num?)?.toDouble() ?? fallback)
                    .clamp(0.0, 100.0) / 100.0)
                .toDouble();
          }

          double scanIntensityStrength(String key, double fallback) {
            return (((config[key] as num?)?.toDouble() ?? fallback)
                    .clamp(0.0, 100.0) / 100.0)
                .toDouble();
          }

          final intensity =
              scanIntensityStrength('scannedPdfScanIntensity', 35);
          final age = effectStrength('scannedPdfPaperAge', 15);
          final damage = effectStrength('scannedPdfPaperDamage', 5);
          final grain = effectStrength('scannedPdfGrain', 20);
          final edgeShadow = effectStrength('scannedPdfEdgeShadow', 15);

          // Hash the complete agreement PDF so each agreement gets its own
          // stable damage pattern; pages within it get separate variations.
          final documentSeed = sourceBytes.fold<int>(
            17,
            (hash, byte) => (hash * 31 + byte) & 0x7fffffff,
          );
          final random = math.Random(documentSeed + pageNumber * 7919 + 17);
          final width = decoded.width;
          final height = decoded.height;
          // Use low-frequency paper variation as well as fine grain.
          // Tiny single-pixel noise disappears when the PDF is fitted to screen,
          // so larger texture cells keep the preview and shared PDF visibly scanned.
          const textureCellSize = 12;
          final textureColumns = (width / textureCellSize).ceil();
          final textureRows = (height / textureCellSize).ceil();
          final paperTexture = List<double>.generate(
            textureColumns * textureRows,
            (_) => random.nextDouble() * 2 - 1,
          );

          int channel(num value) => value.round().clamp(0, 255).toInt();
          void blendPixel(int x, int y, int targetR, int targetG,
              int targetB, double opacity) {
            if (opacity <= 0) return;
            final pixel = decoded.getPixel(x, y);
            decoded.setPixelRgb(
              x,
              y,
              channel(pixel.r * (1 - opacity) + targetR * opacity),
              channel(pixel.g * (1 - opacity) + targetG * opacity),
              channel(pixel.b * (1 - opacity) + targetB * opacity),
            );
          }

          for (var y = 0; y < height; y++) {
            for (var x = 0; x < width; x++) {
              final pixel = decoded.getPixel(x, y);
              var red = pixel.r.toDouble();
              var green = pixel.g.toDouble();
              var blue = pixel.b.toDouble();

              // Preserve ink and antialiased character edges. The old strong
              // global contrast pushed light grey glyph pixels to pure white,
              // making thin letters look broken or partially missing.
              final sourceLuminance = red * .299 + green * .587 + blue * .114;
              final isPaper = sourceLuminance > 200;
              final horizontalPosition = x / math.max(1, width - 1);
              final verticalPosition = y / math.max(1, height - 1);
              if (isPaper && intensity > 0) {
                final gray = sourceLuminance;
                final desaturation = intensity * 0.22;
                red = red * (1 - desaturation) + gray * desaturation;
                green = green * (1 - desaturation) + gray * desaturation;
                blue = blue * (1 - desaturation) + gray * desaturation;

                // Gentle scanner illumination variation only on clean paper.
                // No contrast boost: printed text and fine strokes stay intact.
                final exposureFalloff =
                    .025 * horizontalPosition +
                    .012 * (1 - verticalPosition);
                final scannerBanding =
                    .008 * (1 + math.sin(verticalPosition * math.pi * 4)) / 2;
                final exposure =
                    1 - (exposureFalloff + scannerBanding) * intensity;
                red *= exposure;
                green *= exposure;
                blue *= exposure;
              }

              final luminance = red * .299 + green * .587 + blue * .114;
              // Age the whole paper tone, including slightly grey/off-white
              // areas, rather than limiting the effect to near-white pixels.
              if (luminance > 100) {
                final paperWeight = ((luminance - 100) / 155)
                    .clamp(0.0, 1.0)
                    .toDouble();
                final ageOpacity = age * 0.14 * paperWeight;
                red = red * (1 - ageOpacity) + 226 * ageOpacity;
                green = green * (1 - ageOpacity) + 211 * ageOpacity;
                blue = blue * (1 - ageOpacity) + 181 * ageOpacity;
              }

              // Corner-led shadow: strongest at all four page corners,
              // fading smoothly toward zero at the page center. Using the
              // nearest corner avoids a rectangular inner border.
              final cornerX = math.min(x, width - 1 - x).toDouble();
              final cornerY = math.min(y, height - 1 - y).toDouble();
              final cornerDistance =
                  math.sqrt(cornerX * cornerX + cornerY * cornerY);
              final centerDistance = math.sqrt(
                (width / 2) * (width / 2) +
                    (height / 2) * (height / 2),
              );
              final cornerFactor = centerDistance <= 0
                  ? 0.0
                  : (1 - cornerDistance / centerDistance)
                      .clamp(0.0, 1.0)
                      .toDouble();
              final shadowOpacity = edgeShadow * cornerFactor * 0.14;
              red *= 1 - shadowOpacity;
              green *= 1 - shadowOpacity;
              blue *= 1 - shadowOpacity;

              // Texture is deliberately visible at low slider values while
              // remaining restricted to paper, not dark text or signatures.
              final paperPixel = luminance > 100;
              final textureIndex =
                  (y ~/ textureCellSize) * textureColumns +
                  (x ~/ textureCellSize);
              final coarseGrain = paperPixel
                  ? paperTexture[textureIndex] * grain * 5.0
                  : 0.0;
              final fineGrain = paperPixel
                  ? (random.nextDouble() * 2 - 1) * grain * 3.0
                  : 0.0;
              final noise = coarseGrain + fineGrain;
              decoded.setPixelRgb(
                x,
                y,
                channel(red + noise),
                channel(green + noise),
                channel(blue + noise),
              );
            }
          }

          // Natural paper wear: a small number of larger, irregular,
          // feathered moisture/age marks rather than many small dot-like spots.
          // Their placement and shape vary per agreement and per page.
          final stainCount = damage <= 0
              ? 0
              : math.max(1, (width * height / 240000 * damage).round());
          for (var i = 0; i < stainCount; i++) {
            final centerX = random.nextInt(width);
            final centerY = random.nextInt(height);
            final radiusX = 18 + random.nextInt(43);
            final radiusY = 14 + random.nextInt(34);
            final rotation = random.nextDouble() * math.pi;
            final phase = random.nextDouble() * math.pi * 2;
            final stainOpacity = (.012 + damage * .025) *
                (.65 + random.nextDouble() * .35);
            final stainTone = random.nextInt(3);
            final stainColor = switch (stainTone) {
              0 => (170, 145, 112),
              1 => (188, 165, 132),
              _ => (155, 145, 125),
            };
            for (var dy = -radiusY - 2; dy <= radiusY + 2; dy++) {
              for (var dx = -radiusX - 2; dx <= radiusX + 2; dx++) {
                final x = centerX + dx;
                final y = centerY + dy;
                if (x < 0 || x >= width || y < 0 || y >= height) continue;
                final rotatedX =
                    (dx * math.cos(rotation) + dy * math.sin(rotation)) /
                        radiusX;
                final rotatedY =
                    (-dx * math.sin(rotation) + dy * math.cos(rotation)) /
                        radiusY;
                final angle = math.atan2(rotatedY, rotatedX);
                final contour = 1 +
                    .14 * math.sin(angle * 3 + phase) +
                    .09 * math.cos(angle * 5 - phase) +
                    .05 * math.sin(angle * 7 + phase * .7);
                final distance = math.sqrt(
                    rotatedX * rotatedX + rotatedY * rotatedY);
                final feather = ((contour - distance) / .58)
                    .clamp(0.0, 1.0)
                    .toDouble();
                if (feather <= 0) continue;
                final pixel = decoded.getPixel(x, y);
                final luminance =
                    pixel.r * .299 + pixel.g * .587 + pixel.b * .114;
                if (luminance > 150) {
                  blendPixel(
                    x,
                    y,
                    stainColor.$1,
                    stainColor.$2,
                    stainColor.$3,
                    stainOpacity * feather,
                  );
                }
              }
            }
          }

          final pageImage = Uint8List.fromList(img.encodePng(decoded));
          // Give the raster an explicit full-page box. Without explicit
          // dimensions, the PDF image widget can retain its pixel intrinsic
          // size and be laid out/clipped instead of covering the PDF page.
          scannedDocument.addPage(pw.Page(
            pageFormat: pageFormat,
            margin: pw.EdgeInsets.zero,
            build: (_) => pw.SizedBox(
              width: pageFormat.width,
              height: pageFormat.height,
              child: pw.Image(
                pw.MemoryImage(pageImage),
                width: pageFormat.width,
                height: pageFormat.height,
                fit: pw.BoxFit.fill,
              ),
            ),
          ));
        } finally {
          await page.close();
        }
      }
      return scannedDocument.save();
    } finally {
      await sourceDocument.close();
    }
  }

  Future<void> shareAgreement(Map<String, Object?> data) async {
    final scanConfig =
        await AgreementModeService.instance.getScannedPdfEffect();
    final useScannedCopy =
        scanConfig['scannedPdfEffectEnabled'] == true;
    final bytes = useScannedCopy
        ? await buildScanned(data, scanConfig: scanConfig)
        : await build(data);
    final safeName = _value(data, 'title', 'Music Rights Agreement')
      .replaceAll(RegExp(r'[^a-zA-Z0-9 _-]'), '').trim().replaceAll(' ', '_');
    await Printing.sharePdf(bytes: bytes,
      filename: '${safeName.isEmpty ? 'Music_Rights_Agreement' : safeName}.pdf');
  }
}