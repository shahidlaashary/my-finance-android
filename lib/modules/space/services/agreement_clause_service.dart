import 'package:my_finance/modules/space/services/my_space_service.dart';

/// Manages reusable agreement clause templates stored in My Space.
class AgreementClauseService {
  AgreementClauseService._();
  static final instance = AgreementClauseService._();

  static const defaultTitle = 'Music Rights Agreement';

  Future<List<Map<String, Object?>>> getTemplates() async {
    final db = await MySpaceService.instance.database;
    final rows = await db.query('space_agreement_clause_templates', orderBy: 'is_default DESC, title COLLATE NOCASE');
    return rows;
  }

  Future<int> saveTemplate({
    int? id,
    required String title,
    required String body,
  }) async {
    final cleanTitle = title.trim();
    final cleanBody = body.trim();
    if (cleanTitle.isEmpty) throw const FormatException('Template title is required.');
    if (cleanBody.isEmpty) throw const FormatException('Template clauses are required.');
    final db = await MySpaceService.instance.database;
    final now = DateTime.now().toIso8601String();
    if (id == null) {
      return db.insert('space_agreement_clause_templates', {
        'title': cleanTitle,
        'body': cleanBody,
        'is_default': 0,
        'created_at': now,
        'updated_at': now,
      });
    }
    await db.update('space_agreement_clause_templates', {
      'title': cleanTitle,
      'body': cleanBody,
      'updated_at': now,
    }, where: 'id = ?', whereArgs: [id]);
    return id;
  }

  Future<int> duplicateTemplate(int id) async {
    final db = await MySpaceService.instance.database;
    final rows = await db.query('space_agreement_clause_templates', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) throw StateError('Template not found.');
    final source = rows.first;
    final title = '${source['title']} (Copy)';
    return db.insert('space_agreement_clause_templates', {
      'title': title,
      'body': source['body'],
      'is_default': 0,
      'created_at': DateTime.now().toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
    });
  }

  Future<void> deleteTemplate(int id) async {
    final db = await MySpaceService.instance.database;
    final rows = await db.query('space_agreement_clause_templates', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return;
    if ((rows.first['is_default'] as int? ?? 0) == 1) {
      throw StateError('The built-in template cannot be deleted.');
    }
    await db.delete('space_agreement_clause_templates', where: 'id = ?', whereArgs: [id]);
  }

  Future<Map<String, Object?>?> getTemplate(int id) async {
    final rows = await (await MySpaceService.instance.database).query(
      'space_agreement_clause_templates', where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  /// Returns the editable built-in clause body used for new Music Rights Agreements.
  Future<String> getDefaultTemplateBody() async {
    final rows = await (await MySpaceService.instance.database).query(
      'space_agreement_clause_templates',
      columns: ['body'],
      where: 'is_default = ?',
      whereArgs: [1],
      orderBy: 'id ASC',
      limit: 1,
    );
    final body = rows.isEmpty ? null : rows.first['body']?.toString();
    return body == null || body.trim().isEmpty ? builtInClauses : body;
  }

  static const builtInClauses = '''1. Rights Holder & Authorization
This is to certify that I, {{first_party}}, residing at ({{address}}), am the rightful owner and rights holder of the content listed in this agreement, and hereby authorize Label "{{label_name}}" as my exclusive Digital Content Partner to distribute, monetize and administer the content across national and international platforms worldwide, subject to the terms of this agreement.

2. Ownership Declaration
I confirm that I am the Artist, Lyricist, Composer and Copyright Owner of the content and (track)s listed in this agreement, and that the content is my original copyrighted material.

3. Exclusive Authorization
I confirm that no other service provider, party or person is authorized by me to distribute, sell, monetize, administer or claim rights to the content listed in this agreement for any platform during the term of this agreement, except as authorized in writing by me.

4. Authorized Tracks
I hereby authorize {{label_name}} to distribute, release and administer all rights granted under this agreement for the following tracks worldwide:

{{track_details_table}}

5. Rights Granted & Distribution
I hereby grant {{label_name}} the exclusive rights to distribute, monetize, administer and exploit the content listed in this agreement across Audio/Visual platforms, FM Radio, Cable Networks, Television Channel Broadcasting, Publishing, Physical and Digital Formats, Mobile Ring Back Tones (CRBTs) and any future formats or platforms worldwide during the term of this agreement.

No other service provider, party or person shall be authorized to distribute, sell, monetize, offer or claim any rights in the above content during the term of this exclusive authorization, except with my written consent.

6. Responsibility & Indemnification
I acknowledge and accept that I shall be solely responsible for any copyright infringement, rights violation, ownership dispute or legal claim arising from the content or the rights granted under this agreement, and for any legal or financial consequences resulting from such matters.

7. Agreement Term
This agreement is valid for {{term_years}} years from the Agreement Date ({{agreement_date}}).''';

  static const placeholders = [
    '{{first_party}}', '{{second_party}}', '{{address}}', '{{label_name}}',
    '{{territory}}', '{{term_years}}', '{{agreement_date}}',
  ];
}
