import 'dart:convert';

import 'package:flutter_quill/flutter_quill.dart';

/// Persistence and compatibility helpers for agreement-template documents.
///
/// New documents are stored as Quill Delta JSON inside the existing TEXT
/// column. Legacy plain-text templates remain readable without a DB migration.
class AgreementTemplateDocumentService {
  AgreementTemplateDocumentService._();

  static const String _prefix = '[[MY_FINANCE_QUILL_V1]]';

  static bool isRichDocument(String value) => value.startsWith(_prefix);

  static Document decode(String value) {
    if (isRichDocument(value)) {
      try {
        final decoded = jsonDecode(value.substring(_prefix.length));
        if (decoded is List) return Document.fromJson(decoded);
      } catch (_) {
        // A damaged/newer document should not prevent opening the template.
      }
    }
    final legacy = value.endsWith('\n') ? value : '$value\n';
    return Document.fromJson(<dynamic>[<String, dynamic>{'insert': legacy}]);
  }

  static String encode(Document document) =>
      '$_prefix${jsonEncode(document.toDelta().toJson())}';

  /// Converts rich documents to the legacy clause text expected by agreement
  /// generation and the existing PDF layout. Inline formatting is retained in
  /// the saved template; the legacy agreement renderer receives semantic text.
  static String toPlainText(String value) {
    if (!isRichDocument(value)) return value;
    try {
      final decoded = jsonDecode(value.substring(_prefix.length));
      if (decoded is! List) return value;
      final output = StringBuffer();
      for (final operation in decoded.whereType<Map>()) {
        final insert = operation['insert'];
        if (insert is String) {
          output.write(insert);
        } else if (insert is Map && insert['agreementTemplate'] != null) {
          try {
            final data = jsonDecode(insert['agreementTemplate'].toString());
            if (data is Map && data['kind'] == 'field') {
              output.write(data['code'] ?? '');
            } else if (data is Map && data['kind'] == 'table') {
              final rows = (data['rows'] as List? ?? const []);
              for (final row in rows) {
                if (row is List) output.writeln(row.join(' | '));
              }
            }
          } catch (_) {}
        }
      }
      return output.toString().trimRight();
    } catch (_) {
      return value;
    }
  }
}

/// One serializable embed type is used for protected fields and editable tables.
class AgreementTemplateEmbed extends CustomBlockEmbed {
  const AgreementTemplateEmbed(String value)
      : super('agreementTemplate', value);

  Map<String, dynamic> get payload =>
      Map<String, dynamic>.from(jsonDecode(data) as Map);

  static AgreementTemplateEmbed field(String code, String label) =>
      AgreementTemplateEmbed(jsonEncode(<String, dynamic>{
        'kind': 'field',
        'code': code,
        'label': label,
      }));

  static AgreementTemplateEmbed table(
    List<List<String>> rows, {
    double columnWidth = 120,
    double rowHeight = 38,
    double cellPadding = 7,
    double borderWidth = 1,
    String alignment = 'left',
  }) => AgreementTemplateEmbed(jsonEncode(<String, dynamic>{
    'kind': 'table',
    'rows': rows,
    'columnWidth': columnWidth,
    'rowHeight': rowHeight,
    'cellPadding': cellPadding,
    'borderWidth': borderWidth,
    'alignment': alignment,
  }));
}
