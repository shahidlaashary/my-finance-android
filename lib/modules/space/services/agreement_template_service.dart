import 'package:sqflite/sqflite.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';

/// Manages editable agreement templates. A template title is also its Reason.
class AgreementTemplateService {
  AgreementTemplateService._();
  static final instance = AgreementTemplateService._();

  static const defaultTitle = 'Music Rights Agreement';
  static const reasons = [
    'Copyright Authorization',
    'Music Distribution Agreement',
    'Music Rights Agreement',
    'Music Licensing Agreement',
    'No Objections Certificate (NOC)',
    'Partnership Deed',
    'Rent Agreement',
    'Sale Deed',
    'Other',
  ];

  Future<List<Map<String, Object?>>> getReasonTemplates() async {
    final db = await MySpaceService.instance.database;
    final now = DateTime.now().toIso8601String();
    final excludedRows = await db.query('agreement_template_exclusions', columns: ['title']);
    final excluded = excludedRows.map((row) => row['title'].toString().toLowerCase()).toSet();
    for (final title in reasons) {
      if (excluded.contains(title.toLowerCase())) continue;
      final existing = await db.query('agreement_templates',
        columns: ['id'], where: 'title = ? COLLATE NOCASE', whereArgs: [title], limit: 1);
      if (existing.isEmpty) {
        await db.insert('agreement_templates', {
          'title': title, 'body': '', 'is_default': 1,
          'created_at': now, 'updated_at': now,
        });
      }
    }
    final rows = List<Map<String, Object?>>.from(
      await db.query('agreement_templates'),
    );
    rows.sort((a, b) {
      final titleA = a['title'].toString();
      final titleB = b['title'].toString();
      final indexA = reasons.indexOf(titleA);
      final indexB = reasons.indexOf(titleB);
      if (indexA >= 0 && indexB >= 0) return indexA.compareTo(indexB);
      if (indexA >= 0) return -1;
      if (indexB >= 0) return 1;
      return titleA.toLowerCase().compareTo(titleB.toLowerCase());
    });
    return rows;
  }

  Future<List<String>> getReasonTitles() async {
    final rows = await getReasonTemplates();
    return rows.map((row) => row['title'].toString()).toList();
  }

  Future<String> getTemplateForReason(String reason) async {
    final rows = await (await MySpaceService.instance.database).query(
      'agreement_templates', columns: ['body'],
      where: 'title = ? COLLATE NOCASE', whereArgs: [reason], limit: 1);
    if (rows.isEmpty) return '';
    final body = rows.first['body']?.toString() ?? '';
    return body.trim().isEmpty && reason == defaultTitle ? builtInClauses : body;
  }

  Future<void> saveReasonTemplate({required String reason, required String body}) async {
    final rows = await (await MySpaceService.instance.database).query(
      'agreement_templates', columns: ['id'],
      where: 'title = ? COLLATE NOCASE', whereArgs: [reason], limit: 1);
    if (rows.isEmpty) {
      await saveTemplate(title: reason, body: body);
    } else {
      await saveTemplate(id: rows.first['id'] as int, title: reason, body: body);
    }
  }

  Future<int> saveTemplate({int? id, required String title, required String body}) async {
    final cleanTitle = title.trim();
    final cleanBody = body.trim();
    if (cleanTitle.isEmpty) throw const FormatException('Template title is required.');
    if (cleanBody.isEmpty) throw const FormatException('Template content is required.');
    final db = await MySpaceService.instance.database;
    final duplicateWhere = id == null
        ? 'title = ? COLLATE NOCASE'
        : 'title = ? COLLATE NOCASE AND id != ?';
    final duplicateArgs = id == null ? [cleanTitle] : [cleanTitle, id];
    final duplicate = await db.query('agreement_templates',
      columns: ['id'], where: duplicateWhere, whereArgs: duplicateArgs, limit: 1);
    if (duplicate.isNotEmpty) {
      throw const FormatException('A template with this title already exists.');
    }
    final now = DateTime.now().toIso8601String();
    if (id == null) {
      await db.delete('agreement_template_exclusions', where: 'title = ? COLLATE NOCASE', whereArgs: [cleanTitle]);
      return db.insert('agreement_templates', {
        'title': cleanTitle, 'body': cleanBody, 'is_default': 0,
        'created_at': now, 'updated_at': now,
      });
    }
    final existingRows = await db.query('agreement_templates', columns: ['title', 'is_default'], where: 'id = ?', whereArgs: [id], limit: 1);
    if (existingRows.isNotEmpty && ((existingRows.first['is_default'] as int? ?? 0) == 1 || reasons.contains(existingRows.first['title'].toString()))) {
      final oldTitle = existingRows.first['title'].toString();
      if (oldTitle.toLowerCase() != cleanTitle.toLowerCase()) {
        await db.insert('agreement_template_exclusions', {'title': oldTitle}, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    }
    await db.delete('agreement_template_exclusions', where: 'title = ? COLLATE NOCASE', whereArgs: [cleanTitle]);
    await db.update('agreement_templates', {
      'title': cleanTitle, 'body': cleanBody, 'updated_at': now,
    }, where: 'id = ?', whereArgs: [id]);
    return id;
  }

  Future<void> deleteTemplate(int id) async {
    final db = await MySpaceService.instance.database;
    final rows = await db.query('agreement_templates', columns: ['title', 'is_default'], where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return;
    await db.transaction((txn) async {
      if ((rows.first['is_default'] as int? ?? 0) == 1 || reasons.contains(rows.first['title'].toString())) {
        await txn.insert('agreement_template_exclusions', {'title': rows.first['title'].toString()}, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      await txn.delete('agreement_templates', where: 'id = ?', whereArgs: [id]);
    });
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
    '{{first_party}}', '{{second_party}}', '{{father_name}}', '{{address}}', '{{label_name}}',
    '{{territory}}', '{{term_years}}', '{{agreement_date}}', '{{track_details_table}}',
  ];
}
