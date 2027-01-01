import 'package:sqflite/sqflite.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import 'package:my_finance/modules/space/work/services/agreement_template_document_service.dart';

/// Manages reusable agreement template content for each Agreement Reason.
class AgreementTemplateService {
  AgreementTemplateService._();
  static final instance = AgreementTemplateService._();
  static final Map<String, Future<List<Map<String, Object?>>>> _reasonTemplatesCache = {};

  void clearReasonTemplatesCache() => _reasonTemplatesCache.clear();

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

  static String _musicSpecificTerms(String title, bool urdu) {
    const terms = <String, List<String>>{
      'Artist Recording Agreement': [
        'Recording commitment: list tracks, versions, session dates, delivery formats, approved budget and included revisions. Artist approval is required for material creative changes.\nMaster and performance rights: identify the master owner, exclusive/non-exclusive licence, permitted exploitation, term, territory and any re-recording restriction. No ownership transfers unless expressly stated.\nCredits and release: define billing, metadata, release approval, unused recordings and takedown procedure.',
        'ریکارڈنگ کی ذمہ داری: گانوں، ورژنز، سیشن تاریخوں، ڈیلیوری فارمیٹ، بجٹ اور شامل نظرثانیوں کی تفصیل دیں۔ تخلیقی تبدیلی کے لیے فنکار کی منظوری ضروری ہوگی۔\nماسٹر اور پرفارمنس حقوق: ماسٹر کا مالک، خصوصی یا غیر خصوصی لائسنس، مجاز استعمال، مدت، علاقہ اور دوبارہ ریکارڈنگ کی پابندی واضح کریں۔ واضح شرط کے بغیر ملکیت منتقل نہیں ہوگی۔\nکریڈٹ اور ریلیز: کریڈٹ، میٹا ڈیٹا، ریلیز منظوری، غیر استعمال شدہ ریکارڈنگ اور ٹیک ڈاؤن کا طریقہ درج کریں۔'
      ],
      'Singer Agreement': [
        'Performance: identify compositions, lyrics version, vocal parts, session dates, retakes and final files. Fee: state session fee, overtime/retake charges, payment milestones and any royalty/neighbouring-rights share. Consent: define recording, editing, reproduction, distribution, promotion, credit, term and territory; address synthetic voice/AI training separately.',
        'پرفارمنس: کمپوزیشنز، بولوں کے ورژن، آواز کے حصے، سیشن تاریخیں، دوبارہ ریکارڈنگ اور حتمی فائلیں درج کریں۔ فیس: سیشن فیس، اضافی وقت، دوبارہ ریکارڈنگ، ادائیگی اور رائلٹی/متعلقہ حقوق کا حصہ واضح کریں۔ رضامندی: ریکارڈنگ، ایڈیٹنگ، نقل، تقسیم، تشہیر، کریڈٹ، مدت اور علاقہ طے کریں؛ مصنوعی آواز یا AI تربیت کی اجازت الگ واضح کریں۔'
      ],
      'Featured Artist Agreement': [
        'Contribution and billing: identify the featured performance, approved edits, artist name, billing order, artwork and metadata. Compensation: specify feature fee, master royalty percentage, calculation base, deductions, statements and payment dates, including whether fee is recoupable. Clearances: each party clears material it supplies; define approved uses and release term.',
        'شراکت اور کریڈٹ: مہمان پرفارمنس، منظور شدہ ایڈٹس، فنکار کا نام، کریڈٹ ترتیب، آرٹ ورک اور میٹا ڈیٹا درج کریں۔ معاوضہ: فیچر فیس، ماسٹر رائلٹی فیصد، حساب کی بنیاد، کٹوتیاں، گوشوارے اور ادائیگی کی تاریخیں لکھیں؛ فیس قابلِ واپسی ہے یا نہیں واضح کریں۔ اجازتیں: ہر فریق اپنے فراہم کردہ مواد کی اجازت حاصل کرے؛ استعمال اور ریلیز کی مدت طے کریں۔'
      ],
      'Music Producer Agreement': [
        'Services: list composition, arrangement, sound design, recording, editing, mixing, mastering, stems, project files, revisions and deadlines. Compensation: set flat fee/advance, producer points, royalty base, recoupment and statements. Rights: identify beat/sample/master ownership, producer credit, permitted use and written sample clearances.',
        'خدمات: کمپوزیشن، ارینجمنٹ، ساؤنڈ ڈیزائن، ریکارڈنگ، ایڈیٹنگ، مکسنگ، ماسٹرنگ، اسٹیمز، پروجیکٹ فائلز، نظرثانی اور آخری تاریخیں درج کریں۔ معاوضہ: فیس، ایڈوانس، پروڈیوسر پوائنٹس، رائلٹی کی بنیاد، ریکوپمنٹ اور گوشوارے طے کریں۔ حقوق: بیٹ، سیمپل اور ماسٹر کی ملکیت، کریڈٹ، استعمال اور سیمپل کی تحریری اجازت واضح کریں۔'
      ],
      'Beat Licensing Agreement': [
        'Licence type: select non-exclusive lease, exclusive licence or assignment; identify beat/version and whether prior licences survive. Usage limits: specify streams, video views, performances, monetization, platforms, territory, term, edits and sublicensing. Restrictions: prohibit resale/redistribution of the beat file and unauthorized Content ID registration; state stems, credit, upgrade fees and expiry/takedown rules.',
        'لائسنس کی قسم: غیر خصوصی لیز، خصوصی لائسنس یا حقوق کی منتقلی میں سے ایک منتخب کریں؛ بیٹ/ورژن اور سابقہ لائسنس کی حیثیت درج کریں۔ استعمال کی حد: اسٹریمز، ویڈیو ویوز، پرفارمنس، مونیٹائزیشن، پلیٹ فارمز، علاقہ، مدت، ایڈٹس اور سب لائسنس واضح کریں۔ پابندیاں: بیٹ فائل کی دوبارہ فروخت/تقسیم اور غیر مجاز Content ID رجسٹریشن ممنوع کریں؛ اسٹیمز، کریڈٹ، اپ گریڈ فیس اور اختتام درج کریں۔'
      ],
      'Studio Recording Agreement': [
        'Booking: specify rooms, engineer, equipment, session hours, dates and included services. Fees: state deposit, hourly/day rate, overtime, rescheduling, cancellation, damage and payment terms. Materials: define recording/project-file delivery, backup, retention and collection deadlines; studio services alone do not transfer music ownership.',
        'بکنگ: رومز، انجینئر، آلات، سیشن اوقات، تاریخیں اور شامل خدمات درج کریں۔ فیس: ایڈوانس، فی گھنٹہ/دن شرح، اضافی وقت، تاریخ کی تبدیلی، منسوخی، نقصان اور ادائیگی طے کریں۔ مواد: ریکارڈنگ/پروجیکٹ فائلز کی حوالگی، بیک اپ، محفوظ رکھنے اور وصولی کی مدت لکھیں؛ اسٹوڈیو سروس سے موسیقی کی ملکیت منتقل نہیں ہوگی۔'
      ],
      'Master Recording Ownership Agreement': [
        'Master schedule: list each master, version, ISRC and each owner’s percentage; shares must total 100%. Separate master ownership from composition/publishing. Control: define release, licensing, edits, sync, takedown, distribution and Content ID approval authority. Income: define receipts, costs, recoupment, statements, audit, payments and transfer/sale of an owner share.',
        'ماسٹر فہرست: ہر ماسٹر، ورژن، ISRC اور ہر مالک کا فیصد درج کریں؛ حصص 100 فیصد ہوں۔ ماسٹر ملکیت کو کمپوزیشن/پبلشنگ سے الگ رکھیں۔ کنٹرول: ریلیز، لائسنس، ایڈٹ، سنک، ٹیک ڈاؤن، ڈسٹری بیوشن اور Content ID منظوری کا اختیار طے کریں۔ آمدنی: وصولی، اخراجات، ریکوپمنٹ، گوشوارے، آڈٹ، ادائیگی اور حصے کی منتقلی/فروخت درج کریں۔'
      ],
      'Music Copyright Assignment Agreement': [
        'Assigned work: identify each composition, lyrics, recording and exact rights assigned; state full/limited, exclusive/non-exclusive, territory and legal term. Consideration: record price, payment condition and effective date. Warranties: disclose co-writers, prior licences, publishers, samples and encumbrances; define accrued royalties and further-assurance documents.',
        'منتقل شدہ کام: ہر کمپوزیشن، بول، ریکارڈنگ اور منتقل ہونے والے حقوق کی شناخت کریں؛ مکمل/محدود، خصوصی/غیر خصوصی، علاقہ اور قانونی مدت لکھیں۔ معاوضہ: قیمت، ادائیگی کی شرط اور مؤثر تاریخ درج کریں۔ ضمانتیں: شریک مصنفین، سابقہ لائسنس، پبلشرز، سیمپلز اور پابندیاں ظاہر کریں؛ پہلے سے حاصل رائلٹی اور اضافی دستاویزات کا طریقہ طے کریں۔'
      ],
      'Music Publishing Agreement': [
        'Works and appointment: attach compositions, writers, shares and work identifiers. State administration-only, co-publishing or assignment; territory and term. Administration: define registration, collection, licensing, sync approval, sub-publishing and adaptations. Income: specify writer/publisher shares, fees, deductions, statements, audit, direct collections and reversion after expiry.',
        'کام اور تقرری: کمپوزیشنز، مصنفین، حصص اور ورک شناخت کی فہرست منسلک کریں۔ صرف ایڈمنسٹریشن، کو پبلشنگ یا منتقلی میں سے نوعیت، علاقہ اور مدت واضح کریں۔ انتظام: رجسٹریشن، وصولی، لائسنس، سنک منظوری، سب پبلشنگ اور ترمیمات طے کریں۔ آمدنی: رائٹر/پبلشر حصے، فیس، کٹوتیاں، گوشوارے، آڈٹ، براہِ راست وصولی اور مدت ختم ہونے پر حقوق واپسی درج کریں۔'
      ],
      'Music Rights Licensing Agreement': [
        'Licensed rights: identify composition, lyrics, master, performance, artwork/video and permitted sync, reproduction, distribution or public-performance uses. Limits: specify exclusive status, purpose, media, platforms, territory, term, number of uses, edits and sublicensing. Fees/enforcement: set fee/royalty, reporting, audit, credit, takedown and infringement notice; licensee receives no ownership.',
        'لائسنس یافتہ حقوق: کمپوزیشن، بول، ماسٹر، پرفارمنس، آرٹ ورک/ویڈیو اور سنک، نقل، تقسیم یا عوامی پرفارمنس کے مجاز استعمال درج کریں۔ حدود: خصوصی حیثیت، مقصد، میڈیا، پلیٹ فارمز، علاقہ، مدت، استعمال کی تعداد، ایڈٹس اور سب لائسنس واضح کریں۔ فیس/نفاذ: فیس یا رائلٹی، رپورٹنگ، آڈٹ، کریڈٹ، ٹیک ڈاؤن اور خلاف ورزی کی اطلاع طے کریں؛ لائسنس لینے والے کو ملکیت نہیں ملے گی۔'
      ],
      'Digital Music Distribution Agreement': [
        'Delivery: define platforms, territories, release dates, audio formats, metadata, artwork, ISRC/UPC responsibility and correction/rejection process. Monetization/Content ID: expressly state audio/video monetization, YouTube Content ID administration, user-upload claims, channel whitelisting and claim release; exclude non-exclusive or undocumented rights and duplicate references. Accounting/exit: set commission, deductions, reserves, statements, payout threshold, audit, takedown, catalog transfer and final accounting.',
        'ڈیلیوری: پلیٹ فارمز، علاقے، ریلیز تاریخیں، آڈیو فارمیٹس، میٹا ڈیٹا، آرٹ ورک، ISRC/UPC کی ذمہ داری اور درستگی/مسترد کرنے کا عمل طے کریں۔ مونیٹائزیشن/Content ID: آڈیو/ویڈیو مونیٹائزیشن، YouTube Content ID انتظام، صارف اپ لوڈ کلیمز، چینل وائٹ لسٹنگ اور کلیم ریلیز واضح کریں؛ غیر خصوصی یا غیر دستاویزی حقوق اور متضاد ریفرنسز خارج ہوں گے۔ حساب/اختتام: کمیشن، کٹوتیاں، ریزرو، گوشوارے، ادائیگی حد، آڈٹ، ٹیک ڈاؤن، کیٹلاگ منتقلی اور آخری حساب درج کریں۔'
      ],
      'Record Label Agreement': [
        'Recording commitment: specify album/single options, delivery standards, deadlines, budget, advances and recoupable costs; define label release commitment. Masters: state ownership or exclusive licence, term, territory, exploitation, re-recording limits and reversion; composition rights remain separate unless stated. Royalties: define rate/base, deductions, reserves, recoupment waterfall, cross-collateralization, statements, audit, marketing approvals and termination.',
        'ریکارڈنگ ذمہ داری: البم/سنگل آپشنز، ڈیلیوری معیار، آخری تاریخ، بجٹ، ایڈوانس اور قابلِ واپسی اخراجات درج کریں؛ لیبل کی ریلیز ذمہ داری واضح کریں۔ ماسٹرز: ملکیت یا خصوصی لائسنس، مدت، علاقہ، تجارتی استعمال، دوبارہ ریکارڈنگ پابندی اور حقوق واپسی لکھیں؛ کمپوزیشن حقوق الگ رہیں گے۔ رائلٹی: شرح/بنیاد، کٹوتیاں، ریزرو، ریکوپمنٹ، کراس کولیٹرلائزیشن، گوشوارے، آڈٹ، مارکیٹنگ منظوری اور اختتام طے کریں۔'
      ],
      'Revenue Sharing Agreement': [
        'Revenue pool: identify releases, platforms and income streams included/excluded. Calculation: define gross receipts, taxes, platform/distributor fees, refunds, approved expenses and recoupment order. Shares: list every participant and percentage; total must equal 100% of the defined pool. Reporting: set statement periods, currency, payment threshold/date, audit, dispute window and correction of underpayments.',
        'آمدنی کا دائرہ: شامل/خارج ریلیزز، پلیٹ فارمز اور آمدنی کی اقسام درج کریں۔ حساب: مجموعی وصولی، ٹیکس، پلیٹ فارم/ڈسٹری بیوٹر فیس، ریفنڈ، منظور شدہ اخراجات اور ریکوپمنٹ کی ترتیب واضح کریں۔ حصص: ہر شریک اور فیصد درج کریں؛ مجموعہ 100 فیصد ہو۔ رپورٹنگ: گوشواروں کی مدت، کرنسی، ادائیگی حد/تاریخ، آڈٹ، اعتراض کی مدت اور کم ادائیگی کی درستگی طے کریں۔'
      ],
      'Collaboration Agreement': [
        'Contributions: list each collaborator’s role, lyrics, composition, beat, performance, production and delivery obligations. Ownership/decisions: record separate composition and master shares, writer splits, credits, sample clearances and approval process for licensing, edits, release and takedown. Costs/exit: define budget contributions, expense approval, revenue, recoupment, statements, withdrawal, replacement and unfinished material.',
        'شراکت: ہر شریک کا کردار، بول، کمپوزیشن، بیٹ، پرفارمنس، پروڈکشن اور ڈیلیوری ذمہ داری درج کریں۔ ملکیت/فیصلے: کمپوزیشن اور ماسٹر کے الگ حصص، رائٹر اسپلٹس، کریڈٹ، سیمپل اجازت اور لائسنس، ایڈٹ، ریلیز اور ٹیک ڈاؤن کی منظوری طے کریں۔ اخراجات/اختتام: بجٹ، اخراجات منظوری، آمدنی، ریکوپمنٹ، گوشوارے، علیحدگی، متبادل شریک اور نامکمل مواد کا طریقہ لکھیں۔'
      ],
      'Songwriting Split Sheet': [
        'Composition: identify song title/version, writers and work identifier. This sheet covers composition only, not the sound recording. Writer table: list legal/professional name, publisher, PRO/CMO, IPI/CAE and exact share for every writer; writer shares must total exactly 100%. Publisher shares must be listed separately. All writers confirm samples/interpolations disclosure; changes require written approval of all affected writers.',
        'کمپوزیشن: گانے کا نام/ورژن، مصنفین اور ورک شناخت درج کریں۔ یہ شیٹ صرف کمپوزیشن کے لیے ہے، ساؤنڈ ریکارڈنگ کے لیے نہیں۔ رائٹر جدول: ہر مصنف کا قانونی/پیشہ ورانہ نام، پبلشر، PRO/CMO، IPI/CAE اور درست حصہ درج کریں؛ رائٹر حصص کا مجموعہ لازماً 100 فیصد ہو۔ پبلشر حصص الگ درج ہوں۔ تمام مصنفین سیمپلز/انٹرپولیشن ظاہر کریں؛ تبدیلی کے لیے متاثرہ تمام مصنفین کی تحریری منظوری ضروری ہے۔'
      ],
      'Artist Management Agreement': [
        'Appointment: define services, territory, exclusivity, term and decisions requiring Artist approval. Manager cannot bind Artist without written authority. Commission: state percentage and precise income base; list exclusions (pre-existing deals, taxes, touring/recording costs, third-party commissions) and any post-term sunset. Accounting/conflicts: require statements, expense approval, disclosure of conflicts/no hidden commissions and return of accounts/property on termination.',
        'تقرری: خدمات، علاقہ، خصوصی حیثیت، مدت اور فنکار کی منظوری والے فیصلے طے کریں۔ تحریری اختیار کے بغیر مینیجر فنکار کو پابند نہیں کر سکتا۔ کمیشن: فیصد اور آمدنی کی بنیاد درج کریں؛ پہلے سے موجود معاہدے، ٹیکس، ٹور/ریکارڈنگ اخراجات، تیسرے فریق کمیشن اور بعد از اختتام کمیشن کے استثنا واضح کریں۔ حساب/مفادات: گوشوارے، اخراجات منظوری، مفادات کا انکشاف، خفیہ کمیشن کی ممانعت اور اختتام پر اکاؤنٹس/جائیداد کی واپسی طے کریں۔'
      ],
      'Music Promotion Agreement': [
        'Campaign: identify release, audience, territories, platforms, dates, deliverables, posting schedule, ad spend and reporting metrics. Compliance: prohibit fake streams, followers, views, comments and deceptive playlist placement; require platform-compliant methods. No guarantee: no fixed streams, followers, virality, playlist placement or revenue is promised. Define fee/refunds, proof of work, reports, account access and removal of access after campaign.',
        'مہم: ریلیز، سامعین، علاقے، پلیٹ فارمز، تاریخیں، ڈیلیوری، پوسٹنگ شیڈول، اشتہاری بجٹ اور رپورٹنگ میٹرکس درج کریں۔ پابندی: جعلی اسٹریمز، فالوورز، ویوز، کمنٹس اور دھوکہ دہ پلے لسٹ پلیسمنٹ ممنوع؛ پلیٹ فارم کے مطابق طریقے لازم ہوں گے۔ عدم ضمانت: اسٹریمز، فالوورز، وائرل ہونے، پلے لسٹ یا آمدنی کی ضمانت نہیں۔ فیس/ریفنڈ، کام کا ثبوت، رپورٹ، اکاؤنٹ رسائی اور مہم کے بعد رسائی ختم کرنے کا طریقہ لکھیں۔'
      ],
      'Music Video Production Agreement': [
        'Creative brief: attach treatment, script, storyboard, locations, cast, crew, shooting days and approved budget. Deliverables: define formats, aspect ratios, edits, captions, thumbnails, raw footage/project files, deadlines, revisions and acceptance period. Rights/releases: state ownership/licence of finished video, footage, performances, artwork and music synchronization; producer obtains cast/crew/location and third-party clearances. Set credits, portfolio use, reshoots and cancellation.',
        'تخلیقی بریف: ٹریٹمنٹ، اسکرپٹ، اسٹوری بورڈ، مقامات، کاسٹ، عملہ، شوٹنگ دن اور بجٹ منسلک کریں۔ ڈیلیوری: فارمیٹس، پہلو تناسب، ایڈٹس، کیپشنز، تھمب نیلز، خام فوٹیج/پروجیکٹ فائلز، آخری تاریخ، نظرثانی اور منظوری کی مدت طے کریں۔ حقوق/اجازتیں: تیار ویڈیو، فوٹیج، پرفارمنس، آرٹ ورک اور موسیقی سنک کی ملکیت/لائسنس لکھیں؛ پروڈیوسر کاسٹ، عملے، مقام اور تیسرے فریق کی اجازت لے گا۔ کریڈٹ، پورٹ فولیو استعمال، دوبارہ شوٹنگ اور منسوخی طے کریں۔'
      ],
    };
    final pair = terms[title];
    return pair == null ? '' : pair[urdu ? 1 : 0];
  }

  static String _musicTemplateBody(Map<String, String> item, String language) {
    final urdu = language == 'Urdu';
    final title = item[urdu ? 'urduTitle' : 'title']!;
    final purpose = item[urdu ? 'purposeUrdu' : 'purpose']!;
    final clauses = _musicSpecificTerms(item['title']!, urdu);
    if (urdu) {
      return '''1. فریقین اور مقصد
فریق اول: {{first_party}}
فریق دوم: {{second_party}}
معاہدہ: $title
مقصد: $purpose

2. معاہدے کی مخصوص شرائط
$clauses

3. خدمات، ذمہ داریاں اور منظوری
فریقین خدمات، ڈیلیوری، ذمہ داریوں، منظوری کے مجاز افراد، کریڈٹ اور شیڈول درج کریں گے۔ اضافی کام یا بنیادی تبدیلی تحریری منظوری کے بغیر لازم نہیں ہوگی۔

4. معاوضہ، رائلٹی اور حسابات
فیس، ایڈوانس، رائلٹی، آمدنی کی تقسیم، قابلِ اجازت کٹوتیاں، ریکوپمنٹ، گوشواروں کی مدت اور ادائیگی کی تاریخیں واضح درج کریں۔ حساب رکھنے والا فریق درست ریکارڈ اور ثبوت فراہم کرے گا۔

5. حقوق، اجازتیں اور ضمانتیں
ہر فریق صرف وہ حقوق دے گا جن کا وہ مالک ہو یا دینے کا مجاز ہو۔ واضح طور پر منتقل یا لائسنس نہ کیے گئے حقوق اصل مالک کے پاس رہیں گے۔ خصوصی حیثیت صرف واضح تحریری شرط سے ہوگی۔ سیمپلز، پرفارمنس، آرٹ ورک اور تیسرے فریق مواد کی ضروری اجازتیں حاصل کرنا فراہم کنندہ کی ذمہ داری ہوگی۔

6. مدت، علاقہ اور اختتام
یہ معاہدہ {{agreement_date}} سے {{term_years}} سال تک {{territory}} میں مؤثر ہوگا۔ مادی خلاف ورزی پر تحریری نوٹس اور اصلاح کا مناسب موقع دیا جائے گا۔ اختتام پر واجب الادا رقم، جاری لائسنس، مواد کی واپسی/ٹیک ڈاؤن اور آخری حساب درج ہوگا۔

7. رازداری، تنازعات اور مکمل معاہدہ
فریقین غیر عوامی کاروباری معلومات خفیہ رکھیں گے۔ تنازع پہلے باہمی گفت و شنید سے حل کرنے کی کوشش ہوگی۔ قابلِ اطلاق قانون اور مجاز فورم درج کریں؛ تبدیلی صرف دستخط شدہ تحریری معاہدے سے ہوگی۔

فریق اول کے دستخط: {{first_party_sign}}
فریق دوم کے دستخط: {{second_party_sign}}
گواہ: {{witness_name}}''';
    }
    return '''1. Parties & Purpose
First Party: {{first_party}}
Second Party: {{second_party}}
Agreement: $title
Purpose: $purpose

2. Agreement-Specific Clauses
$clauses

3. Services, Responsibilities & Approvals
Specify services, deliverables, responsibilities, authorized approvers, credits and timelines. Additional work or material changes require written approval.

4. Fees, Royalties & Accounting
Record fees, advances, royalties, revenue shares, permitted deductions, recoupment, statement periods and payment dates. The accounting party shall keep accurate records and supporting evidence.

5. Rights, Permissions & Warranties
Each party grants only rights it owns or is authorized to grant. Rights not expressly assigned or licensed remain with their original owner. Exclusivity applies only when expressly stated in writing. The party supplying samples, performances, artwork or third-party material is responsible for obtaining required clearances.

6. Term, Territory & Termination
This agreement takes effect on {{agreement_date}} for {{term_years}} years in {{territory}}. A material breach requires written notice and a reasonable opportunity to remedy. Specify outstanding payments, surviving licences, return/takedown of materials and final accounting on termination.

7. Confidentiality, Disputes & Entire Agreement
Each party shall protect non-public business information. Disputes shall first be addressed through good-faith discussion. Specify governing law and competent forum. Amendments must be in writing and signed by both parties.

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

  Future<List<Map<String, Object?>>> getReasonTemplates({String language = 'English'}) {
    return _reasonTemplatesCache.putIfAbsent(language, () => _loadReasonTemplates(language));
  }

  Future<List<Map<String, Object?>>> _loadReasonTemplates(String language) async {
    final db = await MySpaceService.instance.database;
    final now = DateTime.now().toIso8601String();
    final excludedRows = await db.query('agreement_template_exclusions', columns: ['title']);
    final excludedTitles = excludedRows.map((row) => row['title'].toString().toLowerCase()).toSet();
    if (language == 'English' || language == 'Urdu') {
      for (final item in musicTemplateDefinitions) {
        final title = item[language == 'Urdu' ? 'urduTitle' : 'title']!;
        if (excludedTitles.contains(title.toLowerCase())) continue;
        final existing = await db.query(
          'agreement_templates', columns: ['id', 'is_default'],
          where: 'title = ? COLLATE NOCASE AND language = ?',
          whereArgs: [title, language], limit: 1,
        );
        if (existing.isEmpty) {
          await db.insert('agreement_templates', {
            'title': title, 'body': _musicTemplateBody(item, language),
            'language': language, 'is_default': 1,
            'created_at': now, 'updated_at': now,
          });
        } else if ((existing.first['is_default'] as int? ?? 0) == 1) {
          await db.update('agreement_templates', {
            'body': _musicTemplateBody(item, language),
            'updated_at': now,
          }, where: 'id = ?', whereArgs: [existing.first['id']]);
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
    clearReasonTemplatesCache();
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
      'title': cleanTitle, 'body': cleanBody, 'language': language, 'is_default': 0, 'updated_at': now,
    }, where: 'id = ?', whereArgs: [id]);
    return id;
  }

  Future<void> deleteTemplate(int id) async {
    clearReasonTemplatesCache();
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
