import 'package:my_finance/modules/space/services/my_space_service.dart';

/// Manages the clause text assigned to each agreement Reason in My Space.
class AgreementClauseService {
  AgreementClauseService._();
  static final instance = AgreementClauseService._();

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

  Future<List<Map<String, Object?>>> getReasonClauses() async {
    final rows = await (await MySpaceService.instance.database).query(
      'space_agreement_clause_templates', orderBy: 'title COLLATE NOCASE');
    final byReason = {for (final row in rows) row['title'].toString(): row};
    return reasons.map<Map<String, Object?>>((reason) => byReason[reason] ?? <String, Object?>{
      'title': reason, 'body': '', 'is_default': 0,
    }).toList();
  }

  Future<String> getClausesForReason(String reason) async {
    final rows = await (await MySpaceService.instance.database).query(
      'space_agreement_clause_templates', columns: ['body'],
      where: 'title = ?', whereArgs: [reason], limit: 1);
    if (rows.isEmpty) return '';
    final body = rows.first['body']?.toString() ?? '';
    return body.trim().isEmpty && reason == defaultTitle ? builtInClauses : body;
  }

  Future<void> saveReasonClauses({required String reason, required String body}) async {
    if (!reasons.contains(reason)) throw const FormatException('Unknown agreement reason.');
    final cleanBody = body.trim();
    if (cleanBody.isEmpty) throw const FormatException('Agreement clauses are required.');
    final db = await MySpaceService.instance.database;
    final now = DateTime.now().toIso8601String();
    final rows = await db.query('space_agreement_clause_templates',
      columns: ['id'], where: 'title = ?', whereArgs: [reason], limit: 1);
    if (rows.isEmpty) {
      await db.insert('space_agreement_clause_templates', {
        'title': reason, 'body': cleanBody,
        'is_default': reason == defaultTitle ? 1 : 0,
        'created_at': now, 'updated_at': now,
      });
    } else {
      await db.update('space_agreement_clause_templates', {
        'body': cleanBody, 'updated_at': now,
      }, where: 'id = ?', whereArgs: [rows.first['id']]);
    }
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
