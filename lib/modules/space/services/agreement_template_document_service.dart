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

  static Map<String, dynamic>? _envelope(String value) {
    if (!isRichDocument(value)) return null;
    try {
      final decoded = jsonDecode(value.substring(_prefix.length));
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return null;
  }

  static List<dynamic>? _documentJson(String value) {
    if (!isRichDocument(value)) return null;
    try {
      final decoded = jsonDecode(value.substring(_prefix.length));
      if (decoded is List) return decoded;
      if (decoded is Map && decoded['document'] is List) {
        return List<dynamic>.from(decoded['document'] as List);
      }
    } catch (_) {}
    return null;
  }

  static Document decode(String value) {
    final delta = _documentJson(value);
    if (delta != null) {
      try {
        return Document.fromJson(delta);
      } catch (_) {}
    }
    final legacy = value.endsWith('\n') ? value : '$value\n';
    const labels = <String, String>{
      '{{first_party}}': 'First Party',
      '{{second_party}}': 'Second Party',
      '{{father_name}}': 'Father Name',
      '{{address}}': 'Address',
      '{{label_name}}': 'Label Name',
      '{{territory}}': 'Territory',
      '{{term_years}}': 'Agreement Term',
      '{{agreement_date}}': 'Agreement Date',
      '{{track_details_table}}': 'Track Details Table',
      '{{first_party_role}}': 'First Party Role',
      '{{second_party_role}}': 'Second Party Role',
      '{{witness_name}}': 'Witness Name',
      '{{first_party_sign}}': 'First Party Sign',
      '{{second_party_sign}}': 'Second Party Sign',
      '{{first_party_signed}}': 'First Party Signature Date',
      '{{second_party_signed}}': 'Second Party Signature Date',
    };
    final operations = <dynamic>[];
    final tokenPattern = RegExp(r'\{\{[^{}]+\}\}');
    var cursor = 0;
    for (final match in tokenPattern.allMatches(legacy)) {
      if (match.start > cursor) {
        operations.add(<String, dynamic>{'insert': legacy.substring(cursor, match.start)});
      }
      final code = match.group(0)!;
      final label = labels[code];
      if (label == null) {
        operations.add(<String, dynamic>{'insert': code});
      } else {
        operations.add(<String, dynamic>{
          'insert': BlockEmbed.custom(AgreementTemplateEmbed.field(code, label)).toJson(),
        });
      }
      cursor = match.end;
    }
    if (cursor < legacy.length) {
      operations.add(<String, dynamic>{'insert': legacy.substring(cursor)});
    }
    return Document.fromJson(operations);
  }

  /// Retains up to 20 previous document versions in the same TEXT value.
  /// No schema or database migration is required.
  static String encode(Document document, {String previousBody = ''}) {
    final current = document.toDelta().toJson();
    final versions = <Map<String, dynamic>>[];
    final previous = _envelope(previousBody);
    final oldVersions = previous?['versions'];
    if (oldVersions is List) {
      for (final item in oldVersions.whereType<Map>()) {
        versions.add(Map<String, dynamic>.from(item));
      }
    }
    // Preserve the first pre-editor revision when a legacy plain-text
    // template is edited and saved as a rich Quill document.
    final previousDelta = _documentJson(previousBody) ??
        (previousBody.trim().isEmpty
            ? null
            : decode(previousBody).toDelta().toJson());
    if (previousDelta != null &&
        jsonEncode(previousDelta) != jsonEncode(current)) {
      versions.add(<String, dynamic>{
        'savedAt': DateTime.now().toIso8601String(),
        'document': previousDelta,
      });
    }
    if (versions.length > 20) {
      versions.removeRange(0, versions.length - 20);
    }
    return _prefix + jsonEncode(<String, dynamic>{
      'document': current,
      'versions': versions,
    });
  }

  static List<Map<String, dynamic>> versionHistory(String value) {
    final raw = _envelope(value)?['versions'];
    if (raw is! List) return [];
    return raw.whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList()
        .reversed
        .toList();
  }

  /// Converts rich documents to the semantic text expected by agreement forms.
  /// Protected fields are emitted as their original internal token.
  static String toPlainText(String value) {
    final delta = _documentJson(value);
    if (delta == null) return value;
    return toPlainTextFromDelta(delta);
  }

  /// Converts a Quill Delta to semantic text, preserving custom field tokens.
  /// Used by history comparison as well as legacy agreement-form integration.
  static String toPlainTextFromDelta(List<dynamic> delta) {
    try {
      final output = StringBuffer();
      for (final operation in delta.whereType<Map>()) {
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
            } else if (data is Map && data['kind'] == 'conditional') {
              output.write(data['content']?.toString() ?? '');
            }
          } catch (_) {}
        }
      }
      return output.toString().trimRight();
    } catch (_) {
      return '';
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

  static AgreementTemplateEmbed conditional({
    required String field,
    required String label,
    required String content,
  }) => AgreementTemplateEmbed(jsonEncode(<String, dynamic>{
    'kind': 'conditional',
    'field': field,
    'label': label,
    'content': content,
  }));

  static AgreementTemplateEmbed table(
    List<List<String>> rows, {
    double columnWidth = 120,
    double rowHeight = 38,
    double cellPadding = 7,
    double borderWidth = 1,
    String alignment = 'left',
    String borderColor = 'outline',
    String headerColor = 'surface',
  }) => AgreementTemplateEmbed(jsonEncode(<String, dynamic>{
    'kind': 'table',
    'rows': rows,
    'columnWidth': columnWidth,
    'rowHeight': rowHeight,
    'cellPadding': cellPadding,
    'borderWidth': borderWidth,
    'alignment': alignment,
    'borderColor': borderColor,
    'headerColor': headerColor,
  }));
}
