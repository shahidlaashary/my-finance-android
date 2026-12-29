import 'package:sqflite/sqflite.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import 'package:my_finance/modules/space/work/services/agreement_template_document_service.dart';

/// Manages reusable agreement template content for each Agreement Reason.
class AgreementTemplateService {
  AgreementTemplateService._();
  static final instance = AgreementTemplateService._();

  static const defaultTitle = 'Music Rights Agreement';
  static const urduMusicRightsTitle = 'موسیقی کے حقوق کا معاہدہ';
  static const reasons = [
    'Copyright Authorization',
    'Music Distribution Agreement',
    'Music Rights Agreement',
    'Music Licensing Agreement',
    'No Objection Certificate',
    'Partnership Deed',
    'Rent Agreement',
    'Sale Deed',
  ];


  /// Concise built-in templates for every standard reason except Music Rights,
  /// which retains its existing seven-clause agreement.
  static const Map<String, String> defaultTemplates = {
    'Copyright Authorization': '''1. Ownership & Authority
I, {{first_party}}, confirm that I own or am authorized to grant the rights covered by this agreement.

2. Authorization
I authorize {{second_party}} to use and administer the specified copyrighted work for the purposes agreed by both parties.

3. Scope
This authorization applies within {{territory}} for the agreed purpose and duration.

4. No Conflicting Rights
I confirm that this authorization does not knowingly violate any rights granted to another party.

5. Responsibility & Term
Each party shall comply with this agreement. It remains effective for {{term_years}} years from {{agreement_date}}, unless ended earlier by mutual written agreement.''',
    'Music Distribution Agreement': '''1. Appointment
I, {{first_party}}, appoint {{second_party}} as the distributor of the music content covered by this agreement.

2. Distribution Rights
I authorize the distributor to deliver, release, promote and administer the approved content on agreed digital platforms within {{territory}}.

3. Ownership
All underlying ownership remains with the rights holder. No ownership is transferred except for the limited rights expressly granted here.

4. Royalties & Records
The distributor shall account for and pay royalties in accordance with the parties’ agreed commercial terms and provide relevant statements.

5. Term & Compliance
This agreement remains effective for {{term_years}} years from {{agreement_date}}. Both parties shall comply with applicable platform rules and this agreement.''',
    'Music Licensing Agreement': '''1. Ownership
The rights holder, {{first_party}}, confirms authority to license the work identified by the parties.

2. License Grant
The rights holder grants {{second_party}} permission to use the approved work only for the purpose agreed in writing.

3. Territory & Term
The license applies in {{territory}} for {{term_years}} years from {{agreement_date}}, unless ended earlier in writing.

4. Fees & Reporting
Any license fee, royalty and reporting arrangement shall be as mutually agreed and recorded by the parties.

5. Restrictions
No ownership is transferred, and the licensee shall not exceed the approved use or sublicense the work without written consent.''',
    'No Objection Certificate': '''1. Declaration
I, {{first_party}}, confirm that I am entitled to issue this certificate concerning the matter stated below.

2. No Objection
I have no objection to {{second_party}} carrying out the activity authorized by this certificate.

3. Limited Scope
This no-objection is limited to the stated purpose and does not transfer ownership or any other legal rights.

4. Confirmation
I confirm that the information provided is true to the best of my knowledge and sign this certificate voluntarily on {{agreement_date}}.''',
    'Partnership Deed': '''1. Partnership
The parties, {{first_party}} and {{second_party}}, agree to carry on the business jointly under the terms of this deed.

2. Contributions & Duties
Each partner shall provide the agreed contribution and perform the responsibilities mutually assigned.

3. Profit & Loss
Profits and losses shall be shared in the proportions agreed and recorded by the partners.

4. Management & Records
The partners shall make material decisions jointly and maintain accurate business and financial records.

5. Term & Disputes
This partnership begins on {{agreement_date}}. Any dispute shall first be addressed through mutual discussion and, if unresolved, handled under applicable law.''',
    'Rent Agreement': '''1. Premises
The landlord, {{first_party}}, lets the described premises to {{second_party}} for the agreed residential or commercial use.

2. Term & Rent
The tenancy begins on {{agreement_date}} for {{term_years}} years. Rent, deposit and payment dates shall be as mutually agreed.

3. Tenant Duties
The tenant shall pay rent on time, keep the premises in reasonable condition and not make material alterations without written consent.

4. Landlord Duties
The landlord shall provide peaceful possession and attend to structural repairs for which the landlord is responsible.

5. End of Tenancy
On expiry or lawful termination, the tenant shall vacate and return the premises, subject to settlement of outstanding dues.''',
    'Sale Deed': '''1. Parties & Property
The seller, {{first_party}}, agrees to sell and the buyer, {{second_party}}, agrees to purchase the property identified and described by the parties.

2. Sale Consideration
The seller acknowledges receipt, or the agreed payment schedule, of the sale consideration mutually settled by the parties.

3. Transfer of Title
The seller agrees to execute the required transfer documents and deliver possession in accordance with applicable law.

4. Seller Declaration
The seller declares that, to the best of their knowledge, the property is not subject to undisclosed claims or encumbrances.

5. Execution
Both parties confirm that they have read, understood and voluntarily accepted this deed on {{agreement_date}}.''',
  };


  // These additions are seeded independently; existing templates are never
  // replaced or edited by the built-in music catalogue.
  static const musicTemplateDefinitions = <Map<String, String>>[
    {'category':'Artist & Recording','categoryUrdu':'فنکار اور ریکارڈنگ','title':'Artist Recording Agreement','urduTitle':'فنکار ریکارڈنگ معاہدہ','purpose':'The Artist authorizes the agreed recording services and limited use of the identified performances and masters.' ,'purposeUrdu':'فنکار متعین پرفارمنس اور ماسٹرز کی ریکارڈنگ اور محدود استعمال کی اجازت طے شدہ شرائط کے مطابق دیتا/دیتی ہے۔'},
    {'category':'Artist & Recording','categoryUrdu':'فنکار اور ریکارڈنگ','title':'Singer Agreement','urduTitle':'گلوکار معاہدہ','purpose':'The Singer will perform and record the vocals for the compositions and sessions listed by the parties.','purposeUrdu':'گلوکار/گلوکارہ فریقین کی جانب سے درج کمپوزیشنز اور سیشنز کے لیے آواز ریکارڈ کروائے گا/گی۔'},
    {'category':'Artist & Recording','categoryUrdu':'فنکار اور ریکارڈنگ','title':'Featured Artist Agreement','urduTitle':'مہمان فنکار معاہدہ','purpose':'The Featured Artist contributes the specified performance to the Lead Artist recording for the agreed fee, royalty and credit.','purposeUrdu':'مہمان فنکار متفقہ فیس، رائلٹی اور کریڈٹ کے عوض مرکزی فنکار کی ریکارڈنگ میں متعین پرفارمنس فراہم کرے گا/گی۔'},
    {'category':'Music Production','categoryUrdu':'موسیقی کی تیاری','title':'Music Producer Agreement','urduTitle':'میوزک پروڈیوسر معاہدہ','purpose':'The Producer will arrange, produce and deliver the agreed recordings and production materials.','purposeUrdu':'پروڈیوسر متفقہ ریکارڈنگز اور پروڈکشن مواد تیار کرکے فراہم کرے گا/گی۔'},
    {'category':'Music Production','categoryUrdu':'موسیقی کی تیاری','title':'Beat Licensing Agreement','urduTitle':'بیٹ لائسنس معاہدہ','purpose':'The Licensor grants a defined exclusive or non-exclusive licence to use the selected beat within the agreed limits.','purposeUrdu':'لائسنس دینے والا منتخب بیٹ کے استعمال کا متعین خصوصی یا غیر خصوصی لائسنس طے شدہ حدود کے اندر دیتا ہے۔'},
    {'category':'Music Production','categoryUrdu':'موسیقی کی تیاری','title':'Studio Recording Agreement','urduTitle':'اسٹوڈیو ریکارڈنگ معاہدہ','purpose':'The Studio provides the booked facilities, equipment and recording services for the agreed sessions.','purposeUrdu':'اسٹوڈیو بک کیے گئے سیشنز کے لیے طے شدہ سہولیات، آلات اور ریکارڈنگ خدمات فراہم کرے گا۔'},
    {'category':'Copyright & Rights','categoryUrdu':'کاپی رائٹ اور حقوق','title':'Master Recording Ownership Agreement','urduTitle':'ماسٹر ریکارڈنگ ملکیت معاہدہ','purpose':'The parties document ownership shares, control and administration rights for each identified master recording.','purposeUrdu':'فریقین ہر متعین ماسٹر ریکارڈنگ کے ملکیتی حصص، کنٹرول اور انتظامی حقوق درج کرتے ہیں۔'},
    {'category':'Copyright & Rights','categoryUrdu':'کاپی رائٹ اور حقوق','title':'Music Copyright Assignment Agreement','urduTitle':'موسیقی کاپی رائٹ منتقلی معاہدہ','purpose':'The Assignor transfers only the specifically identified copyright interests to the Assignee for the stated consideration.','purposeUrdu':'حقوق منتقل کرنے والا فریق متعین معاوضے کے عوض صرف واضح طور پر درج کاپی رائٹ حقوق دوسرے فریق کو منتقل کرتا ہے۔'},
    {'category':'Copyright & Rights','categoryUrdu':'کاپی رائٹ اور حقوق','title':'Music Publishing Agreement','urduTitle':'میوزک پبلشنگ معاہدہ','purpose':'The Writer appoints the Publisher to administer the listed compositions and collect the agreed publishing income.','purposeUrdu':'نغمہ نگار پبلشر کو درج شدہ کمپوزیشنز کے انتظام اور متفقہ پبلشنگ آمدنی وصول کرنے کا اختیار دیتا/دیتی ہے۔'},
    {'category':'Copyright & Rights','categoryUrdu':'کاپی رائٹ اور حقوق','title':'Music Rights Licensing Agreement','urduTitle':'موسیقی حقوق لائسنس معاہدہ','purpose':'The Rights Holder grants a limited licence to use the identified composition, master or other music rights for the approved purpose.','purposeUrdu':'حقوق کا مالک شناخت شدہ کمپوزیشن، ماسٹر یا دیگر موسیقی حقوق کو منظور شدہ مقصد کے لیے محدود لائسنس دیتا ہے۔'},
    {'category':'Distribution & Label','categoryUrdu':'ڈسٹری بیوشن اور لیبل','title':'Digital Music Distribution Agreement','urduTitle':'ڈیجیٹل میوزک ڈسٹری بیوشن معاہدہ','purpose':'The Rights Holder appoints the Distributor to deliver and administer approved releases on agreed platforms and territories.','purposeUrdu':'حقوق کا مالک ڈسٹری بیوٹر کو متفقہ پلیٹ فارمز اور علاقوں میں منظور شدہ ریلیزز پہنچانے اور ان کا انتظام کرنے کا اختیار دیتا ہے۔'},
    {'category':'Distribution & Label','categoryUrdu':'ڈسٹری بیوشن اور لیبل','title':'Record Label Agreement','urduTitle':'ریکارڈ لیبل معاہدہ','purpose':'The Artist and Label set out their recording, release, marketing, master-rights and royalty relationship.','purposeUrdu':'فنکار اور لیبل ریکارڈنگ، ریلیز، مارکیٹنگ، ماسٹر حقوق اور رائلٹی سے متعلق شرائط طے کرتے ہیں۔'},
    {'category':'Distribution & Label','categoryUrdu':'ڈسٹری بیوشن اور لیبل','title':'Revenue Sharing Agreement','urduTitle':'آمدنی کی تقسیم کا معاہدہ','purpose':'The parties define the revenue sources, deductions, percentage shares, statements and payment schedule for the music activity.','purposeUrdu':'فریقین موسیقی سرگرمی سے متعلق آمدنی کے ذرائع، کٹوتیاں، فیصدی حصص، گوشوارے اور ادائیگی کا شیڈول طے کرتے ہیں۔'},
    {'category':'Collaboration','categoryUrdu':'مشترکہ تخلیق','title':'Collaboration Agreement','urduTitle':'مشترکہ تخلیقی معاہدہ','purpose':'The collaborators record their contributions, responsibilities, approvals, ownership shares and exploitation terms for the project.','purposeUrdu':'شریک افراد منصوبے میں اپنی شراکت، ذمہ داریاں، منظوریوں، ملکیتی حصص اور تجارتی استعمال کی شرائط درج کرتے ہیں۔'},
    {'category':'Collaboration','categoryUrdu':'مشترکہ تخلیق','title':'Songwriting Split Sheet','urduTitle':'گیت نگاری حصص شیٹ','purpose':'Each songwriter confirms their agreed percentage share in the identified composition; all shares must total 100 percent.','purposeUrdu':'ہر نغمہ نگار شناخت شدہ کمپوزیشن میں اپنے متفقہ فیصدی حصے کی تصدیق کرتا/کرتی ہے؛ تمام حصص کا مجموعہ 100 فیصد ہوگا۔'},
    {'category':'Music Business','categoryUrdu':'موسیقی کاروبار','title':'Artist Management Agreement','urduTitle':'فنکار مینجمنٹ معاہدہ','purpose':'The Artist appoints the Manager to provide career-management services within the agreed authority and commission terms.','purposeUrdu':'فنکار مینیجر کو متفقہ اختیار اور کمیشن کی شرائط کے تحت پیشہ ورانہ انتظامی خدمات کے لیے مقرر کرتا/کرتی ہے۔'},
    {'category':'Music Business','categoryUrdu':'موسیقی کاروبار','title':'Music Promotion Agreement','urduTitle':'میوزک پروموشن معاہدہ','purpose':'The Promoter delivers the agreed campaign and reporting; no streams, followers or commercial results are guaranteed.','purposeUrdu':'پروموٹر متفقہ تشہیری مہم اور رپورٹنگ فراہم کرے گا؛ اسٹریمز، فالوورز یا مالی نتائج کی ضمانت نہیں ہوگی۔'},
    {'category':'Music Business','categoryUrdu':'موسیقی کاروبار','title':'Music Video Production Agreement','urduTitle':'میوزک ویڈیو پروڈکشن معاہدہ','purpose':'The Producer plans, films, edits and delivers the music video described in the approved creative brief.','purposeUrdu':'پروڈیوسر منظور شدہ تخلیقی بریف کے مطابق میوزک ویڈیو کی منصوبہ بندی، شوٹنگ، ایڈیٹنگ اور حوالگی کرے گا۔'},
  ];

  static String _musicTemplateBody(Map<String, String> item, String language) {
    final urdu = language == 'Urdu';
    final title = item[urdu ? 'urduTitle' : 'title']!;
    final purpose = item[urdu ? 'purposeUrdu' : 'purpose']!;
    if (urdu) {
      return '''1. فریقین اور مقصد
فریق اول: {{first_party}}
فریق دوم: {{second_party}}
معاہدے کا مقصد: $purpose

2. کام اور ذمہ داریاں
فریقین درج ذیل معاملات اور ذمہ داریوں پر متفق ہیں: معاوضہ، خدمات، فراہم کردہ مواد، منظوریوں، کریڈٹ اور ڈیلیوری کی تفصیل تحریری طور پر درج کی جائے گی۔ ہر فریق مطلوبہ معلومات اور اجازتیں بروقت فراہم کرے گا۔

3. معاوضہ اور حسابات
فیس، ایڈوانس، رائلٹی، آمدنی کی تقسیم، قابلِ اجازت اخراجات اور ادائیگی کی تاریخیں فریقین واضح طور پر درج کریں گے۔ متعلقہ فریق درست حسابات اور گوشوارے فراہم کرے گا۔

4. حقوق، اجازتیں اور ضمانتیں
ہر فریق صرف وہی حقوق دے گا جن کا وہ مالک ہو یا دینے کا مجاز ہو۔ واضح طور پر منتقل نہ کیے گئے تمام حقوق اصل مالک کے پاس رہیں گے۔ کوئی خصوصی حق صرف اسی صورت میں ہوگا جب اسے اس معاہدے میں واضح طور پر درج کیا گیا ہو۔ فریقین تیسرے فریق کے حقوق اور ضروری اجازتوں کا احترام کریں گے۔

5. مدت اور علاقہ
یہ معاہدہ {{agreement_date}} سے {{term_years}} سال تک {{territory}} میں مؤثر ہوگا، الا یہ کہ فریقین تحریری طور پر مختلف مدت یا علاقہ طے کریں۔

6. رازداری، خلاف ورزی اور خاتمہ
فریقین غیر عوامی کاروباری معلومات خفیہ رکھیں گے۔ مادی خلاف ورزی پر متاثرہ فریق تحریری نوٹس دے کر اصلاح کا مناسب موقع دے گا۔ عدم اصلاح کی صورت میں قابلِ اطلاق قانون کے مطابق معاہدہ ختم کیا جا سکتا ہے۔

7. تنازعات اور مکمل معاہدہ
فریقین پہلے باہمی گفت و شنید سے تنازع حل کرنے کی کوشش کریں گے۔ قابلِ اطلاق قانون اور مجاز فورم: {{territory}} / فریقین کی تحریری تعیین۔ تبدیلی صرف فریقین کے دستخط شدہ تحریری معاہدے سے ہوگی۔

فریق اول کے دستخط: {{first_party_sign}}
فریق دوم کے دستخط: {{second_party_sign}}
گواہ: {{witness_name}}''';
    }
    return '''1. Parties & Purpose
First Party: {{first_party}}
Second Party: {{second_party}}
Agreement: $title
Purpose: $purpose

2. Scope, Services & Responsibilities
The parties shall record the agreed services, deliverables, approvals, credits, responsibilities and delivery requirements in writing. Each party shall provide the information and permissions reasonably required for performance.

3. Fees, Royalties & Accounting
All fees, advances, royalties, revenue shares, permitted deductions and payment dates shall be expressly recorded by the parties. The accounting party shall maintain accurate records and provide statements at the agreed intervals.

4. Rights, Permissions & Warranties
Each party grants only rights it owns or is authorized to grant. All rights not expressly assigned or licensed remain with their original owner. No grant is exclusive unless this agreement expressly says so. Each party shall respect third-party rights and obtain required permissions.

5. Term & Territory
This agreement takes effect on {{agreement_date}} and continues for {{term_years}} years in {{territory}}, unless the parties expressly agree otherwise in writing.

6. Confidentiality, Breach & Termination
Each party shall protect non-public business information. For a material breach, the affected party shall give written notice and a reasonable opportunity to remedy it. If not remedied, this agreement may be terminated subject to applicable law.

7. Disputes & Entire Agreement
The parties shall first attempt to resolve disputes through good-faith discussion. Applicable law and competent forum: {{territory}} / as separately agreed in writing. Changes must be in writing and signed by both parties.

First Party Signature: {{first_party_sign}}
Second Party Signature: {{second_party_sign}}
Witness: {{witness_name}}''';
  }

  static List<String> musicCategoryOrder({String language = 'English'}) {
    final categories = <String>[];
    for (final item in musicTemplateDefinitions) {
      final category = item[language == 'Urdu' ? 'categoryUrdu' : 'category']!;
      if (!categories.contains(category)) categories.add(category);
    }
    return categories;
  }

  static String? musicCategoryForTitle(String title) {
    for (final item in musicTemplateDefinitions) {
      if (item['title'] == title) return item['category'];
      if (item['urduTitle'] == title) return item['categoryUrdu'];
    }
    return null;
  }

  Future<List<Map<String, Object?>>> getReasonTemplates({String language = 'English'}) async {
    final db = await MySpaceService.instance.database;
    final now = DateTime.now().toIso8601String();
    final excludedRows = await db.query('agreement_template_exclusions', columns: ['title']);
    final excludedTitles = excludedRows.map((row) => row['title'].toString().toLowerCase()).toSet();
    if (language == 'English' || language == 'Urdu') {
      for (final item in musicTemplateDefinitions) {
        final title = item[language == 'Urdu' ? 'urduTitle' : 'title']!;
        if (excludedTitles.contains(title.toLowerCase())) continue;
        final existing = await db.query(
          'agreement_templates', columns: ['id'],
          where: 'title = ? COLLATE NOCASE AND language = ?',
          whereArgs: [title, language], limit: 1,
        );
        if (existing.isEmpty) {
          await db.insert('agreement_templates', {
            'title': title, 'body': _musicTemplateBody(item, language),
            'language': language, 'is_default': 1,
            'created_at': now, 'updated_at': now,
          });
        }
      }
    }
    final excluded = excludedTitles;
    if (language == 'English') for (final title in reasons) {
      if (excluded.contains(title.toLowerCase())) continue;
      final existing = await db.query('agreement_templates',
        columns: ['id', 'body'], where: 'title = ? COLLATE NOCASE AND language = ?', whereArgs: [title, 'English'], limit: 1);
      final defaultBody = defaultTemplates[title] ??
          (title == defaultTitle ? builtInClauses : '');
      if (existing.isEmpty) {
        await db.insert('agreement_templates', {
          'title': title, 'body': defaultBody, 'language': 'English', 'is_default': 1,
          'created_at': now, 'updated_at': now,
        });
      } else if (defaultBody.isNotEmpty &&
          (existing.first['body']?.toString().trim().isEmpty ?? true)) {
        await db.update('agreement_templates', {
          'body': defaultBody, 'updated_at': now,
        }, where: 'id = ?', whereArgs: [existing.first['id']]);
      }
    }
    if (language == 'Urdu') {
      final existingUrdu = await db.query(
        'agreement_templates',
        columns: ['id'],
        where: 'title = ? COLLATE NOCASE AND language = ?',
        whereArgs: [urduMusicRightsTitle, 'Urdu'],
        limit: 1,
      );
      if (existingUrdu.isEmpty) {
        final previousUrduTitle = await db.query(
          'agreement_templates',
          columns: ['id'],
          where: 'title = ? COLLATE NOCASE AND language = ?',
          whereArgs: [defaultTitle, 'Urdu'],
          limit: 1,
        );
        if (previousUrduTitle.isNotEmpty) {
          await db.update('agreement_templates', {
            'title': urduMusicRightsTitle,
            'updated_at': now,
          }, where: 'id = ?', whereArgs: [previousUrduTitle.first['id']]);
        } else {
          await db.insert('agreement_templates', {
            'title': urduMusicRightsTitle,
            'body': builtInClausesUrdu,
            'language': 'Urdu',
            'is_default': 1,
            'created_at': now,
            'updated_at': now,
          });
        }
      }
    }
    final rows = List<Map<String, Object?>>.from(
      await db.query('agreement_templates', where: 'language = ?', whereArgs: [language]),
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

  Future<List<String>> getReasonTitles({String language = 'English'}) async {
    final rows = await getReasonTemplates(language: language);
    return rows.map((row) => row['title'].toString()).toList();
  }

  Future<Map<String, Object?>?> getTemplateRecordForReason(String reason, {String language = 'English'}) async {
    // Ensure built-in English reason rows exist before resolving their database IDs.
    await getReasonTemplates(language: language);
    final rows = await (await MySpaceService.instance.database).query(
      'agreement_templates',
      columns: ['id', 'title', 'body', 'language'],
      where: 'title = ? COLLATE NOCASE AND language = ?',
      whereArgs: [reason, language],
      limit: 1,
    );
    return rows.isEmpty ? null : Map<String, Object?>.from(rows.first);
  }

  Future<String> getTemplateForReason(String reason, {String language = 'English'}) async {
    final rows = await (await MySpaceService.instance.database).query(
      'agreement_templates', columns: ['body'],
      where: 'title = ? COLLATE NOCASE AND language = ?', whereArgs: [reason, language], limit: 1);
    if (rows.isEmpty) {
      if (reason == defaultTitle || reason == urduMusicRightsTitle) {
        if (language == 'English') return builtInClauses;
        if (language == 'Urdu') return builtInClausesUrdu;
      }
      return language == 'English' ? (defaultTemplates[reason] ?? '') : '';
    }
    final body = rows.first['body']?.toString() ?? '';
    if (body.trim().isNotEmpty) return AgreementTemplateDocumentService.toPlainText(body);
    if (language == 'English' && reason == defaultTitle) return builtInClauses;
    return language == 'English' ? (defaultTemplates[reason] ?? '') : '';
  }

  Future<String> getRichTemplateForReason(String reason, {String language = 'English'}) async {
    final rows = await (await MySpaceService.instance.database).query(
      'agreement_templates',
      columns: ['body'],
      where: 'title = ? COLLATE NOCASE AND language = ?',
      whereArgs: [reason, language],
      limit: 1,
    );
    if (rows.isEmpty) {
      if (reason == defaultTitle || reason == urduMusicRightsTitle) {
        if (language == 'English') return builtInClauses;
        if (language == 'Urdu') return builtInClausesUrdu;
      }
      return language == 'English' ? (defaultTemplates[reason] ?? '') : '';
    }
    final body = rows.first['body']?.toString() ?? '';
    if (body.trim().isNotEmpty) return body;
    if (language == 'English' && reason == defaultTitle) return builtInClauses;
    return language == 'English' ? (defaultTemplates[reason] ?? '') : '';
  }

  Future<int> saveTemplate({int? id, required String title, required String body, String language = 'English'}) async {
    final cleanTitle = title.trim();
    final cleanBody = body.trim();
    if (cleanTitle.isEmpty) throw const FormatException('Template / Reason title is required.');
    if (cleanTitle.toLowerCase() == 'other') {
      throw const FormatException('Other is not an available Agreement Reason.');
    }
    if (cleanBody.isEmpty) throw const FormatException('Template content is required.');
    final db = await MySpaceService.instance.database;
    final duplicateWhere = id == null
        ? 'title = ? COLLATE NOCASE AND language = ?'
        : 'title = ? COLLATE NOCASE AND language = ? AND id != ?';
    final duplicateArgs = id == null ? [cleanTitle, language] : [cleanTitle, language, id];
    final duplicate = await db.query('agreement_templates',
      columns: ['id'], where: duplicateWhere, whereArgs: duplicateArgs, limit: 1);
    if (duplicate.isNotEmpty) {
      throw const FormatException('A template for this Agreement Reason already exists.');
    }
    final now = DateTime.now().toIso8601String();
    if (id == null) {
      if (language == 'English' || musicCategoryForTitle(cleanTitle) != null) {
        await db.delete('agreement_template_exclusions', where: 'title = ? COLLATE NOCASE', whereArgs: [cleanTitle]);
      }
      return db.insert('agreement_templates', {
        'title': cleanTitle, 'body': cleanBody, 'language': language, 'is_default': 0,
        'created_at': now, 'updated_at': now,
      });
    }
    final existingRows = await db.query('agreement_templates', columns: ['title', 'is_default', 'language'], where: 'id = ?', whereArgs: [id], limit: 1);
    if (existingRows.isNotEmpty &&
        ((existingRows.first['language']?.toString() == 'English' &&
            ((existingRows.first['is_default'] as int? ?? 0) == 1 ||
                reasons.contains(existingRows.first['title'].toString()))) ||
            musicCategoryForTitle(existingRows.first['title'].toString()) != null)) {
      final oldTitle = existingRows.first['title'].toString();
      if (oldTitle.toLowerCase() != cleanTitle.toLowerCase()) {
        await db.insert('agreement_template_exclusions', {'title': oldTitle}, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    }
    if (language == 'English' || musicCategoryForTitle(cleanTitle) != null) {
      await db.delete('agreement_template_exclusions', where: 'title = ? COLLATE NOCASE', whereArgs: [cleanTitle]);
    }
    await db.update('agreement_templates', {
      'title': cleanTitle, 'body': cleanBody, 'language': language, 'updated_at': now,
    }, where: 'id = ?', whereArgs: [id]);
    return id;
  }

  Future<void> deleteTemplate(int id) async {
    final db = await MySpaceService.instance.database;
    final rows = await db.query('agreement_templates', columns: ['title', 'is_default', 'language'], where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return;
    await db.transaction((txn) async {
      final deletedTitle = rows.first['title'].toString();
      final deletedLanguage = rows.first['language']?.toString() ?? 'English';
      final isBuiltInMusicTemplate = musicCategoryForTitle(deletedTitle) != null;
      if ((deletedLanguage == 'English' && ((rows.first['is_default'] as int? ?? 0) == 1 || reasons.contains(deletedTitle))) ||
          isBuiltInMusicTemplate) {
        await txn.insert('agreement_template_exclusions', {'title': deletedTitle}, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      await txn.delete('agreement_templates', where: 'id = ?', whereArgs: [id]);
    });
  }

  static const builtInClausesUrdu = '''1. حقوق کی ملکیت اور اجازت
میں، {{first_party}}، اس بات کی تصدیق کرتا/کرتی ہوں کہ اس معاہدے میں درج مواد کا قانونی مالک اور حقوق کا حامل ہوں۔ میں لیبل "{{label_name}}" کو اپنا خصوصی ڈیجیٹل مواد کا شراکت دار مقرر کرتے ہوئے اس معاہدے کی شرائط کے مطابق مذکورہ مواد کو دنیا بھر میں قومی اور بین الاقوامی پلیٹ فارمز پر تقسیم کرنے، اس سے آمدنی حاصل کرنے اور اس کے حقوق کا انتظام کرنے کی اجازت دیتا/دیتی ہوں۔ میرا پتہ: {{address}}۔

2. ملکیت کا اقرار
میں تصدیق کرتا/کرتی ہوں کہ میں اس معاہدے میں درج مواد اور ٹریکس کا فنکار، نغمہ نگار، موسیقار اور کاپی رائٹ کا مالک ہوں، اور یہ مواد میری اپنی تخلیق اور کاپی رائٹ کے تحت محفوظ ہے۔

3. خصوصی اجازت
میں تصدیق کرتا/کرتی ہوں کہ اس معاہدے کی مدت کے دوران کسی دوسرے سروس فراہم کنندہ، فریق یا شخص کو میری جانب سے اس معاہدے میں درج مواد کو کسی بھی پلیٹ فارم پر تقسیم کرنے، فروخت کرنے، اس سے آمدنی حاصل کرنے، اس کا انتظام کرنے یا اس پر حقوق کا دعویٰ کرنے کی اجازت نہیں ہوگی، سوائے اس اجازت کے جو میں تحریری طور پر دوں۔

4. مجاز ٹریکس
میں "{{label_name}}" کو دنیا بھر میں درج ذیل ٹریکس کے لیے اس معاہدے کے تحت دیے گئے تمام حقوق استعمال کرنے، مواد جاری کرنے، تقسیم کرنے اور اس کا انتظام کرنے کی اجازت دیتا/دیتی ہوں:

{{track_details_table}}

5. دیے گئے حقوق اور تقسیم
میں "{{label_name}}" کو اس معاہدے کی مدت کے دوران دنیا بھر میں اس معاہدے میں درج مواد کو آڈیو/ویژول پلیٹ فارمز، ایف ایم ریڈیو، کیبل نیٹ ورکس، ٹیلی ویژن چینلز، پبلشنگ، فزیکل اور ڈیجیٹل فارمیٹس، موبائل رنگ بیک ٹونز (CRBTs) اور مستقبل میں متعارف ہونے والے تمام فارمیٹس یا پلیٹ فارمز پر تقسیم کرنے، اس سے آمدنی حاصل کرنے، اس کا انتظام کرنے اور اسے استعمال کرنے کے خصوصی حقوق دیتا/دیتی ہوں۔

اس خصوصی اجازت کی مدت کے دوران کوئی دوسرا سروس فراہم کنندہ، فریق یا شخص مذکورہ مواد کو تقسیم، فروخت، پیش کرنے، اس سے آمدنی حاصل کرنے یا اس پر کسی حق کا دعویٰ کرنے کا مجاز نہیں ہوگا، الا یہ کہ میں تحریری رضامندی دوں۔

6. ذمہ داری اور قانونی تحفظ
میں تسلیم کرتا/کرتی ہوں کہ اس مواد یا اس معاہدے کے تحت دیے گئے حقوق سے پیدا ہونے والی کسی بھی کاپی رائٹ خلاف ورزی، حقوق کی خلاف ورزی، ملکیت کے تنازع یا قانونی دعوے، نیز اس کے نتیجے میں ہونے والے قانونی یا مالی نتائج کی مکمل ذمہ داری میری ہوگی۔

7. معاہدے کی مدت
یہ معاہدہ تاریخِ معاہدہ ({{agreement_date}}) سے {{term_years}} سال تک مؤثر رہے گا۔''';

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
    '{{first_party_role}}', '{{second_party_role}}', '{{witness_name}}',
    '{{first_party_sign}}', '{{second_party_sign}}', '{{first_party_signed}}', '{{second_party_signed}}',
  ];
}
