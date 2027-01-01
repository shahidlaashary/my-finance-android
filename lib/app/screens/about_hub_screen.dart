import 'dart:io';
import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/storage/storage_manager.dart';

/// App version, developer aur application information dikhane ki screen.
class AboutHubScreen extends StatelessWidget {
  const AboutHubScreen({super.key});
  @override Widget build(BuildContext context){
    final sections=[
      _AboutEntry('App Details','Version, developer and application information',Icons.info_outline,()=>_open(context,const _AppDetailsPage())),
      _AboutEntry("What's New",'Latest changes and release notes',Icons.new_releases_outlined,()=>_open(context,const _WhatsNewPage())),
      _AboutEntry('Features & How It Works','Explore app features and how each one works',Icons.auto_awesome_mosaic_outlined,()=>_open(context,const _FeaturesGuidePage())),
      _AboutEntry('Privacy Policy','How your information is stored and handled',Icons.privacy_tip_outlined,()=>_open(context,const _PrivacyPage())),
      _AboutEntry('Terms of Use','Important terms for using My Finance',Icons.gavel_outlined,()=>_open(context,const _TermsPage())),
      _AboutEntry('Storage Information','Local database and attachment storage details',Icons.storage_outlined,()=>_open(context,const _StoragePage())),
    ];
    return Scaffold(appBar:AppBar(title:Text(appText(context, "About My Finance", "About My Finance"),style:const TextStyle(fontWeight:FontWeight.bold))),body:ListView(padding:EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal,16,AppPagePadding.defaultHorizontal,16),children:[
      Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primary,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.account_balance_wallet_rounded,
                color: Theme.of(context).colorScheme.onPrimary, size: 25),
            ),
            const SizedBox(height: 6),
            Text(appText(context, "MY FINANCE", "MY FINANCE"),
              style: TextStyle(color: Theme.of(context).colorScheme.onPrimary,
                fontSize: 17, fontWeight: FontWeight.w900, letterSpacing: 2.1)),
            const SizedBox(height: 3),
            Text(appText(context, "Smart • Simple • Secure", "Smart • Simple • Secure"),
              style: TextStyle(color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: 0.82),
                fontSize: 11)),
            const SizedBox(height: 4),
            Text('© ${DateTime.now().year} My Finance. ${appText(context, 'All rights reserved.', 'All rights reserved.')}',
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: 0.78),
                fontSize: 10)),
            const SizedBox(height: 3),
            Text(appText(context, 'Made in Pakistan by Shahid Laashary', 'Made in Pakistan by Shahid Laashary'),
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: 0.88),
                fontSize: 10, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
      ...sections.map((s) => Card(
        margin: const EdgeInsets.only(bottom: 9),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: s.action,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 13,
            ),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    s.icon,
                    color: Theme.of(context).colorScheme.primary,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        appText(context, s.title, s.title),
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        appText(context, s.subtitle, s.subtitle),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.chevron_right_rounded,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      )),
    ]));
  }
  static void _open(BuildContext context,Widget page)=>Navigator.push(context,MaterialPageRoute(builder:(_)=>page));
}
class _AboutEntry{final String title,subtitle;final IconData icon;final VoidCallback action;const _AboutEntry(this.title,this.subtitle,this.icon,this.action);}
class _InfoPage extends StatelessWidget{
  final String title;final IconData icon;final List<Widget> children;
  const _InfoPage({required this.title,required this.icon,required this.children});
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(appText(context, title, title))),body:ListView(padding:EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal,18,AppPagePadding.defaultHorizontal,18),children:[Icon(icon,size:38,color:Theme.of(context).colorScheme.primary),const SizedBox(height:14),...children]));
}
class _AppDetailsPage extends StatelessWidget{
  const _AppDetailsPage();
  @override Widget build(BuildContext context)=>const _InfoPage(title:'App Details',icon:Icons.account_balance_wallet_rounded,children:[
    _SectionTitle('My Finance'),_BodyText('My Finance is a personal finance management app designed to help organize wallets, income, expenses, budgets, savings goals, loans, assets, recurring transactions, documents and other financial records.'),
    _SectionTitle('Application Information'),_InfoLine('App name','My Finance'),_InfoLine('Version','1.0.0'),_InfoLine('Developer','Shahid Laashary'),_InfoLine('Platform','Flutter • Android'),_InfoLine('Data storage','Local SQLite database'),
    _SectionTitle('Our Approach'),_BodyText('The app is designed to keep your finance records organized on your device. You remain responsible for reviewing your entries and keeping backup copies of important information.'),
  ]);
}
class _WhatsNewPage extends StatelessWidget {
  const _WhatsNewPage();

  @override
  Widget build(BuildContext context) => const _InfoPage(
    title: "What's New",
    icon: Icons.apps_outlined,
    children: [
      _SectionTitle('My Finance • Version 1.0.0'),
      _BodyText('This page is an overview of the features and modules currently included in the app. It describes the app as it exists today; it is not a release-improvements or future-features list.'),

      _SectionTitle('My Finance — Personal Finance'),
      _BulletList([
        'Home Dashboard: estimated net worth, assets, receivables, payables, income, expenses, savings, budget alerts, goal progress and recent transactions.',
        'Wallets: multiple wallets and currencies, base-currency totals, separate foreign-currency balances, wallet management and balance adjustment.',
        'Transactions: record Income, Expense and Transfer with categories, dates, descriptions, notes and attachments; review, filter, edit and delete transaction records.',
        'Loans: Loan Given and Loan Taken, linked parties, Receive Repayment, Make Repayment, Increase and separately tracked Interest.',
        'Assets: record and manage valuable assets, valuations, purchases, sales and related payment activity.',
        'Budgets and Savings Goals: set spending limits, track budget usage, create savings targets, add savings and record withdrawals.',
        'Stats and Reports: period-based financial summaries, charts, category and wallet breakdowns, PDF reports and wallet statements.',
        'Categories and Recurring Transactions: organize income/expense categories and schedule repeating income, expenses or transfers.',
        'Parties: maintain people and organizations, link them to loans and review party balances and loan activity.',
        'Finance tools: global search, reminders, notifications, manual WhatsApp message sharing for supported loan actions, and record attachments.',
      ]),

      _SectionTitle('Workspace — Work & Creative Tools'),
      _BulletList([
        'AI Music: create music projects using prompts, lyrics, instrumental mode, genres, languages, moods, voice profiles and supported instruments; review saved projects and use available recording and music-editing tools.',
        'Catalog: manage artists and creators, releases, tracks, compositions, credits, royalties, stores/platforms, UPC and ISRC profiles, and distribution setup.',
        'Rights: manage rights holders, ownership shares, licenses, claims, territories and Rights Reports.',
        'C-ID (Content ID): manage media libraries and use Audio Match, Composition Match, Visual Match, Media Comparison, fingerprint/reference libraries and Content ID management tools.',
        'Docs: maintain a document register with categories, identifying details, attachments, issue/expiry dates and reminders.',
        'Work & Agreements: create General and E-Stamp agreements, link releases, manage agreement content and page sizes, use templates and modes, and maintain E-Stamp vendors and city details.',
        'Industry Partners: maintain companies, labels, publishers and distributors for use across relevant Workspace records.',
        'Workspace Operations Center: access Catalog, Royalties, Rights, Industry Partners, Import & Export, and Work setup tools.',
        'Workspace Import & Export: export and import supported Catalog, Industry Partner and Rights records using JSON files.',
      ]),

      _SectionTitle('Optional Finance Modules'),
      _BulletList([
        'Committee: organize contribution plans, members, schedules and payments.',
        'Installments: manage installment plans, advances, payment schedules and outstanding amounts.',
        'My Partners: maintain partner profiles, opening balances, shared financial activity and profit-share details.',
        'Properties: keep property, owner/tenant, contract, rent and maintenance records.',
        'Staff: maintain staff profiles and supported attendance and salary records.',
        'Stock: manage inventory items, purchases, quantities and stock levels.',
        'Vehicles: maintain vehicle details, fuel records and related expenses.',
        'Parties is available as a Finance record-management area. Optional modules can be enabled or disabled from App Modules.',
      ]),

      _SectionTitle('Settings, Security & Data'),
      _BulletList([
        'Profile: update the displayed profile name and photo and control the verified badge.',
        'App Modules: choose which supported optional modules are shown in the app.',
        'Personalization: configure appearance, accent color, language, date and number formats, base currency, fonts and other app preferences.',
        'Exchange Rates: review and refresh currency rates and use the currency converter.',
        'Bank & QR Setup: maintain payment account details and QR codes.',
        'App Lock & Security: configure PIN protection, supported biometric access and automatic lock behavior.',
        'Notifications & Reminders: manage scheduled reminders and their notifications.',
        'Backup & Restore: create and restore full app backup files; optional automatic local backups retain the seven newest backup files on the device.',
        'Storage Information: review measured Finance and AI Music databases, Workspace files, Finance attachments, Content ID managed media and automatic local backup storage.',
        'Recycle Bin: review supported deleted records and restore or permanently remove them where available.',
      ]),

      _BodyText('The exact sections visible in navigation depend on the enabled App Modules and the tools available on the device. This overview describes the current app feature set; release notes will be added after the final app version is ready.'),
    ],
  );
}
class _FeaturesGuidePage extends StatelessWidget {
  const _FeaturesGuidePage();

  static const List<_GuideSection> _sections = [
    _GuideSection(
      '1. Home Dashboard',
      'The Home screen gives you a live overview based on the records saved in the app. Financial Snapshot shows your estimated net worth, assets, money receivable and money payable. The dashboard also summarizes this month’s income, expenses and net savings, highlights budget alerts, shows savings-goal progress and lists recent transactions. Tap a summary or View All action to open the related records. Foreign-currency wallet totals are shown separately and can be viewed in the selected base currency where exchange rates are available.',
      Icons.dashboard_outlined,
    ),
    _GuideSection(
      '2. Wallets & Multiple Currencies',
      'Create separate wallets for cash, bank accounts or other places where you keep money. Give each wallet a name, choose its currency and enter its opening balance. You can maintain wallets in different currencies at the same time. The Wallets overview separates the total in your base currency from other currency balances. A wallet can be excluded from the combined total when needed. Manage Wallets lets you edit, hide, archive or delete wallets; hidden and archived wallets are kept out of the active wallet list.',
      Icons.account_balance_wallet_outlined,
    ),
    _GuideSection(
      '3. Income, Expenses & Transfers',
      'Use the Add button to record Income, Expense or Transfer. Select the relevant wallet, enter the amount, category and date, and add a description, notes or supporting attachment when needed. Income increases the selected wallet balance; an expense decreases it. A transfer moves money between two wallets and records both sides of the movement, so it is not treated as income or an expense. Transaction history can be filtered and opened to view, edit or delete an entry. Deleting an entry reverses its effect on the wallet balance.',
      Icons.swap_horiz_rounded,
    ),
    _GuideSection(
      '4. Transaction History & Balance Adjustment',
      'The Transactions screen keeps your financial entries in one list. Use the available type and wallet filters to narrow the list, open an item for full details, or edit and delete it. If a wallet balance needs to be corrected, use Adjust Balance and enter the new balance or a positive/negative adjustment with a description and date. The app records the correction as an adjustment transaction so the change remains visible in your history.',
      Icons.receipt_long_outlined,
    ),
    _GuideSection(
      '5. Loans, Parties & Repayments',
      'Record money you lend as Loan Given and money you borrow as Loan Taken. Link a loan to a party, keep its amount, dates, due date, description and notes, and follow its remaining balance and repayment progress. For money you lent, record Receive Repayment; for money you borrowed, record Make Repayment. Loan activity also supports Increase and Interest entries. Increase changes the loan principal, while Interest is tracked separately as accrued interest rather than being treated as a wallet cash movement. Wallet impact can be selected for supported loan actions. Open a party to review its loan ledger and related payment history.',
      Icons.handshake_outlined,
    ),
    _GuideSection(
      '6. Assets',
      'Add assets such as property, vehicles or other valuable items and record their purchase information, value, date and payment details. Open an asset to review its details and related entries. You can update its valuation over time, record a sale, and track credit purchases or credit-sale recoveries with their payment progress. Asset totals contribute to the asset overview and the estimated net-worth picture. Sold assets can be shown separately from active assets.',
      Icons.real_estate_agent_outlined,
    ),
    _GuideSection(
      '7. Budgets',
      'Create a budget, choose its limit, currency and period, and monitor spending against that limit. As expense transactions are recorded, the budget usage and remaining amount update. The Home dashboard can show alerts when an active budget is approaching its limit. Open Budgets to review progress and manage your budget records.',
      Icons.pie_chart_outline_rounded,
    ),
    _GuideSection(
      '8. Savings Goals',
      'Create a goal with a target amount and track how much you have saved toward it. Add Savings when you contribute money and use Withdraw when you take money back out. The goal screen shows the saved amount, target and completion percentage so you can follow progress. Active goal progress is also summarized on Home.',
      Icons.flag_outlined,
    ),
    _GuideSection(
      '9. Statistics & Reports',
      'Stats presents visual summaries of income, expenses and financial activity for the selected period. Choose a preset period or a custom date range to change the figures and charts. Reports & Analytics provides a broader financial summary, current wallet balances, monthly income and expense trends, category-wise expenses, wallet-wise summaries and transaction history. Filter reports by currency and period, then export a PDF financial report or share a wallet statement.',
      Icons.bar_chart_rounded,
    ),
    _GuideSection(
      '10. Categories',
      'Manage the categories used to classify income and expenses. Keeping categories organized makes transaction lists, spending breakdowns and reports easier to understand. Choose the appropriate category when entering a transaction and update your category list as your needs change.',
      Icons.category_outlined,
    ),
    _GuideSection(
      '11. Recurring Transactions',
      'Create a schedule for a repeating Income, Expense or Transfer. Set its title, wallet or source and destination wallets where relevant, optional category, amount, frequency and start date; an optional end date can limit the schedule. Supported repeat intervals include daily, weekly, monthly and yearly. Review scheduled dates, edit a schedule, pause it temporarily, resume it or delete it. A schedule is a planning record; check the transaction list for entries actually recorded.',
      Icons.event_repeat_outlined,
    ),
    _GuideSection(
      '12. Exchange Rates',
      'Use Exchange Rates to view and refresh available currency rates and convert an amount between currencies. The converter calculates the result using the displayed rate. You can also add or edit a manual currency pair when you need a rate of your own, and remove manual pairs that are no longer required. Rate availability and freshness depend on the rate source and your connection.',
      Icons.currency_exchange_rounded,
    ),
    _GuideSection(
      '13. Search',
      'Global Search helps you find saved records without opening each section separately. Search by a record name or relevant details, then open a matching result to view its information. Search results can include supported transactions, wallets, loans, parties, budgets, goals and assets.',
      Icons.search_rounded,
    ),
    _GuideSection(
      '14. Reminders & Notifications',
      'Create a reminder by entering a title, optional notes and reminder type, then choose its date and time. Use reminders for bills, loan follow-ups or savings goals. Review your scheduled reminders in Notifications & Reminders and remove reminders that are no longer needed.',
      Icons.notifications_none_rounded,
    ),
    _GuideSection(
      '15. Attachments & Record Details',
      'Where an attachment option is available, add a photo using the camera or gallery, or attach a PDF. Attachments help keep receipts and supporting documents alongside the relevant wallet, transaction, party or other record. Descriptions and notes provide additional context for future reference.',
      Icons.attach_file_rounded,
    ),
    _GuideSection(
      '16. Backup & Restore',
      'Create a full backup ZIP containing the app databases and managed files, then save it to a location you choose. Restore lets you select an existing backup ZIP and restore its data. The app also offers an automatic local backup option that keeps the seven newest backups on the device; a due backup is attempted when the app starts. Keep a separate copy of important backups in a safe location, because a backup stored only on the same device may be lost with that device.',
      Icons.backup_outlined,
    ),
    _GuideSection(
      '17. App Lock & Security',
      'Protect access to the app with a 4–8 digit PIN. When supported by your device, enable face or fingerprint unlock, with the PIN available as a backup. You can change your PIN and choose an automatic lock delay, including immediately, 30 seconds, one minute or five minutes. The PIN is stored as a salted hash in secure device storage.',
      Icons.lock_outline_rounded,
    ),
    _GuideSection(
      '18. Settings & App Modules',
      'Use Settings to manage the app’s available preferences and personalization options. App Modules controls which supported modules appear in the app, allowing you to keep the navigation focused on the sections you use. Some optional modules and tools may be hidden until enabled.',
      Icons.settings_outlined,
    ),
    _GuideSection(
      '19. Local Data & Storage',
      'Financial records are stored locally in the app’s SQLite database, while attached photos and documents are stored in the app’s local files area. Storage Information shows the measured database and attachment sizes and their storage paths. The current documented setup is device-local; do not assume that records automatically synchronize to a cloud account. Create backups before changing devices or removing app data.',
      Icons.storage_outlined,
    ),
    _GuideSection(
      '20. WhatsApp Sharing',
      'For supported loan-related actions, you can prepare and share a WhatsApp message using the available manual message and template options. Review the message and send it yourself from WhatsApp. My Finance does not automatically send WhatsApp messages in the background.',
      Icons.share_outlined,
    ),
    _GuideSection(
      '21. Workspace Overview',
      'Workspace is a separate work library with its own sections for AI Music, Catalog, C-ID (Content ID), Rights, Docs and Work. Use the bottom navigation to move between these areas. Each section keeps its own records and tools while sharing the Workspace search and data refresh system. Which tabs appear depends on the current Workspace navigation configuration.',
      Icons.workspaces_outlined,
    ),
    _GuideSection(
      '22. AI Music',
      'AI Music is the music creation workspace. Start a project by entering a title, describing the sound or idea in the prompt, adding your own lyrics or using the available AI lyrics mode, and selecting genre, language, mood and other generation settings. You can choose instrumental mode, duration, voice preferences and supported traditional instruments. Generate a track, review the result and save it as a project. Saved projects can be reopened and previewed. The section also includes voice profiles, recording tools and a music workspace/DAW for supported editing tasks. Required AI model assets may need to be downloaded and use device storage; generation time and available duration depend on device capability and model readiness.',
      Icons.music_note_rounded,
    ),
    _GuideSection(
      '23. Catalog',
      'Catalog organizes music-industry metadata. Maintain artists and creators, releases, compositions, tracks, royalty records, and stores or platforms. Link tracks to their releases and compositions and maintain the relevant creator and credit information. Industry partner records such as companies, labels, distributors and publishers can be linked to catalog records. The Catalog overview highlights record totals and metadata checks, including missing release UPC, artwork, track ISRC and track links. Use Catalog Reports for summaries, and the available import/export tools to bring supported records into or out of Catalog. Review imported data before relying on it.',
      Icons.library_music_outlined,
    ),
    _GuideSection(
      '24. Rights',
      'Rights is the Workspace area for recording and reviewing ownership and usage information. Its sections cover rights holders, ownership records, licenses, territories and claims. Use these records to document who controls a right, the relevant share or ownership details, where a right applies, and the license or claim associated with it. Rights Reports brings the saved rights information into report views. Keep supporting agreements and evidence in the related Workspace records where appropriate.',
      Icons.copyright_outlined,
    ),
    _GuideSection(
      '25. C-ID (Content ID)',
      'Content ID provides media libraries and matching tools. Import audio, video or image files into the managed Media Library, then use Audio Match to generate audio fingerprints and search for matching audio in the library. Composition Match checks recordings for potential composition matches. Visual Match generates video fingerprints and scans the imported video library. Media Comparison compares two supported audio, video or image files; comparison history is saved separately. Reference Library lets you browse and manage generated fingerprints, while Content ID Manager provides processing, comparison and report management. Fingerprint matches are technical indicators and should be reviewed; they are not, by themselves, legal proof of ownership or infringement.',
      Icons.fingerprint_rounded,
    ),
    _GuideSection(
      '26. Docs',
      'Docs is the Workspace document register. Add a document, select a category such as Personal, Vehicle, Education, Property, Financial, Bills & Receipts, Business, Book or Other, and enter the relevant identifying details. Attach photos or files, record issue and expiry information where applicable, and set reminders for documents that need renewal or follow-up. Filter the list by category and status, open a record to review its metadata and attachments, and update it when details change.',
      Icons.folder_outlined,
    ),
    _GuideSection(
      '27. Work & Agreements',
      'Work contains the agreement register. Create either a General agreement or an E-Stamp agreement, complete the applicant and party information, and add the agreement description, reason, date, status and any linked release when relevant. E-Stamp workflows include vendor and stamp details, supported QR/barcode scanning and stamp-related information. General agreements support document page-size choices and editable agreement content. You can open saved agreements, filter them by status and format, edit their details, attach supporting files, and generate or view a PDF. Agreement templates and the template editor help reuse document layouts. Check the generated document carefully before signing or submitting it.',
      Icons.description_outlined,
    ),
    _GuideSection(
      '28. Properties',
      'Properties manages property records and related people and activity. Use it to keep property details together with owner and tenant information, contracts, rent records and maintenance entries. Review the property-related financial activity and available reports, and use the supported reminders to keep track of scheduled rent or follow-up dates. Keep contract and supporting document copies attached to the relevant records when the option is available.',
      Icons.apartment_rounded,
    ),
    _GuideSection(
      '29. Staff',
      'Staff keeps employee or staff-member details and their related records in one place. Use the staff section to maintain staff profiles, attendance information and salary-related records. Review each staff member’s saved information and update attendance or payment records as required.',
      Icons.groups_outlined,
    ),
    _GuideSection(
      '30. Stock',
      'Stock is the inventory area. Add stock items, record purchases and quantity changes, and monitor current stock levels. Use the available low-stock indicators to identify items that may need replenishment. Keep item names and quantities accurate so the inventory view reflects the records entered.',
      Icons.inventory_2_outlined,
    ),
    _GuideSection(
      '31. Vehicles',
      'Vehicles stores details about your vehicles and their related running costs. Add a vehicle and maintain its identifying information, then record fuel entries and other vehicle expenses supported by the screen. Open a vehicle to review its saved details and expense history.',
      Icons.directions_car_outlined,
    ),
    _GuideSection(
      '32. Installments',
      'Installments tracks items or products given/sold on installments and items or products taken/bought on installments. Create a plan with the item, customer or seller, total price, advance payment, installment amount, frequency and relevant dates. Review paid and pending installment entries, update payments as they are received or made, and follow the remaining amount against the plan.',
      Icons.payments_outlined,
    ),
    _GuideSection(
      '33. Committee',
      'Committee helps organize contribution plans and member payments. Create a committee with its name, contribution amount, frequency, member list, start date and first due date. Review the members and their contribution schedule, and record payments as installments become due. Use the saved entries to track which contributions are complete and which remain pending.',
      Icons.groups_2_outlined,
    ),
    _GuideSection(
      '34. My Partners',
      'My Partners maintains business or personal partner records. Add a partner with contact details, notes, opening balance and, for business partners, a profit-share percentage. Open a partner record to review its shared financial information and related activity. Keep partner balances and profit-share details up to date so the saved records remain useful for review.',
      Icons.people_alt_outlined,
    ),
    _GuideSection(
      '35. Workspace Import & Export',
      'Open Operations Center in Workspace and choose Import & Export. Expand Export Options, select one or more categories, then export the selected Catalog data as a JSON file and choose where to save it. To import, choose the JSON file from your device and review the completion message and number of new records added. Existing records are kept by the current import workflow. Available groups include Catalog creators, releases, tracks, compositions, territories, stores/platforms and distribution setup; Industry Partners companies, labels, publishers and distributors; and Rights Management holders, ownerships, licenses, claims and royalties. Select only the categories you need and keep an original backup before importing or sharing data.',
      Icons.currency_exchange_rounded,
    ),
    _GuideSection(
      '36. Profile & Personalization',
      'Open the Profile option from Settings to change the displayed profile name, update or remove the profile photo, and choose whether the verified badge is shown. Other Settings options control app preferences and personalization. App Modules lets you enable or disable optional areas such as Workspace, Properties, Staff, Stock, Vehicles, Installments, Committee and My Partners. Exchange Rates remains available separately.',
      Icons.person_outline_rounded,
    ),
    _GuideSection(
      '37. Search Across Workspace',
      'Workspace Search helps locate supported Workspace records without manually opening every tab. Search for a document, agreement or Catalog/industry-partner record, then open the matching result in its relevant section. The available result types depend on the record category and search support implemented for that area.',
      Icons.manage_search_rounded,
    ),
    _GuideSection(
      '38. Parties & Contacts',
      'Open Manage Parties from the Finance area to keep people and organizations used in your financial records. Use the add action to create a party, enter its contact and profile details, and save it. Use search to find a saved party, open its profile to review the linked loan summary and outstanding balances, and use the tabs to switch between active and archived parties. Archive a party when you want to keep its record without showing it in the active list. Link the correct party when creating a Loan Given or Loan Taken entry so repayments and the party ledger remain connected. Party balances are shown by currency; do not add different currencies together as if they were one amount.',
      Icons.contact_page_outlined,
    ),
    _GuideSection(
      '39. Workspace Operations Center',
      'From any Workspace tab, use the Operations Center action in the app bar to open the central tools page. Choose Industry Partners to manage companies, labels, publishers and distributors; Catalog to manage music metadata; Royalties for royalty records and payments; Rights for ownership and licensing records; Import & Export to move supported Workspace records through JSON files; or Work for agreement setup tools. Inside Work, Agreement Modes lets you preview or edit the document layout for General and E-Stamp formats, Agreement Templates lets you create and maintain reusable agreement text, and Manage Vendors maintains E-Stamp vendor and city details. Return to the relevant Workspace tab to continue editing its records.',
      Icons.dashboard_customize_outlined,
    ),
    _GuideSection(
      '40. Industry Partners',
      'Open Operations Center, then Industry Partners. Choose Companies to add and maintain your own companies; Distributors to record external distribution partners; Labels to manage labels and link them with your companies; or Publishers to maintain publishing companies. Open a category, use its add action to enter the partner details, save the record, and reopen it when you need to edit or remove it. Use these shared partner records when linking relevant Catalog releases, royalty records or distribution workflows so the same organization is not entered repeatedly.',
      Icons.business_center_outlined,
    ),
    _GuideSection(
      '41. Catalog Identifiers & Distribution Setup',
      'Catalog includes identifier and distribution setup tools in addition to the Artists, Releases, Tracks, Compositions, Royalties and Stores / Platforms records. In identifier controls, create UPC or ISRC profiles, enter the prefix and next serial, enable the profile you want to use, and save the relevant profile list. Up to ten profiles of each identifier type can be maintained, with one active profile at a time. In Distribution Management, review connected store or distributor providers, add or edit an integration, choose its provider and authentication method, enter the required account or endpoint details, and enable or disable the connection. Review release routing, delivery overview and delivery attempts to check the status of supported distribution workflows. Only configure credentials for providers you are authorized to use.',
      Icons.qr_code_2_outlined,
    ),
    _GuideSection(
      '42. Rights Records & Reports',
      'Open Rights and work through its five record areas. Add Rights Holders to identify the person or organization connected to a right. Add Ownerships to document the right, linked holder and ownership share. Use Licenses to record permission and licensing terms, Claims to document a claim against the relevant right or asset, and Territories to define the geographic scope used by rights records. Open a saved record to review or update it. Use Rights Reports to review the saved rights information in report form. Keep ownership shares, dates, territory and supporting agreement details consistent with your signed documents; the app register is a record-keeping tool, not a legal determination.',
      Icons.gavel_outlined,
    ),
    _GuideSection(
      '43. Agreement Templates, Modes & Vendors',
      'In Workspace Operations Center, open Work. Agreement Templates is where you create or edit reusable templates; open a template to edit its document content, format the text and save it for later use when preparing an agreement. Agreement Modes shows General and E-Stamp layouts: tap a format to preview it and use its options menu to edit its layout and document settings. Manage Vendors is used to add or edit E-Stamp vendors with province and city details, activate or deactivate a vendor, and maintain the city information used in stamp serial generation. Keep vendor codes and location details accurate before generating an E-Stamp agreement.',
      Icons.description_outlined,
    ),
    _GuideSection(
      '44. Settings & Personalization',
      'Open Settings to manage your profile name and photo, and choose whether the verified badge is displayed. App Settings contains general preferences such as date format, week-start day, number format, default transaction date, remembering the last-used wallet, delete confirmation, hiding balances and haptic feedback. Appearance controls the theme mode and accent color. Base Currency selects the currency used for consolidated totals; review the available exchange rates after changing it. Languages changes the app language. Font Manager lets you manage fonts for app languages, the agreement template editor and signatures, including importing supported TTF or OTF font files. Bank & QR Setup maintains payment account details and QR codes. Notifications & Reminders manages scheduled reminders, while App Lock & Security configures PIN and supported biometric access.',
      Icons.tune_rounded,
    ),
    _GuideSection(
      '45. Recycle Bin',
      'Recycle Bin keeps supported deleted records in a temporary archive so you can review them before they are permanently removed. Open a deleted item to inspect its original details and deletion information. Use Restore to return a supported record to its relevant app section, or choose Delete permanently when you are sure it is no longer needed. Items are automatically permanently deleted after the 30-day retention period. Some record types may have different restore support; the app will report when a restore is unavailable.',
      Icons.delete_outline_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(appText(context, 'Features & How It Works', 'Features & How It Works')),
    ),
    body: ListView(
      padding: EdgeInsets.fromLTRB(
        AppPagePadding.defaultHorizontal, 16,
        AppPagePadding.defaultHorizontal, 20,
      ),
      children: [
        const _BodyText(
          'Explore the app guide below. Tap any section to expand its explanation and learn how to use the feature. Available options may depend on the modules enabled in App Modules.',
        ),
        const SizedBox(height: 8),
        ..._sections.map((section) => Card(
          margin: const EdgeInsets.only(bottom: 9),
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            leading: Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                section.icon,
                color: Theme.of(context).colorScheme.primary,
                size: 21,
              ),
            ),
            title: Text(
              appText(context, section.title, section.title),
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            tilePadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 3),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _BodyText(section.description),
            ],
          ),
        )),
        const SizedBox(height: 8),
        const _SectionTitle('Helpful Note'),
        const _BodyText(
          'My Finance is a record-keeping and organization tool, not a bank or financial adviser. Review important entries, compare them with your actual statements and keep regular backups of your data.',
        ),
      ],
    ),
  );
}

class _GuideSection {
  final String title;
  final String description;
  final IconData icon;

  const _GuideSection(this.title, this.description, this.icon);
}

class _PrivacyPage extends StatelessWidget{
  const _PrivacyPage();
  @override Widget build(BuildContext context)=>const _InfoPage(title:'Privacy Policy',icon:Icons.privacy_tip_outlined,children:[
    _SectionTitle('1. Information you enter'),_BodyText('My Finance may store financial information you choose to enter, such as wallet names, balances, transactions, budgets, loans, goals, stock records and notes. Attachments you add are also stored as files on your device.'),
    _SectionTitle('2. Local storage'),_BodyText('The current app uses a local SQLite database for financial records and local application storage for attachments. The project documentation describes cloud synchronization and remote backup as planned features, not currently available services.'),
    _SectionTitle('3. Network services'),_BodyText('Some optional features, such as online exchange-rate retrieval, may connect to external services when you use them. Those services have their own privacy practices.'),
    _SectionTitle('4. Sharing and disclosure'),_BodyText('The app does not provide an in-app account or cloud-sync service in its current documented configuration. If you export or share a backup, report or attachment, that action is controlled by you and the destination service may process the shared file.'),
    _SectionTitle('5. Security and backups'),_BodyText('Device security settings help protect locally stored information. Keep your device updated and create secure backups of important records. Anyone with access to an unlocked device or an exported backup may be able to view its contents.'),
    _SectionTitle('6. Your choices'),_BodyText('You control the information you enter and can use the app’s available record-management and backup tools. Removing the app or its data may remove locally stored information.'),
    _SectionTitle('7. Policy updates'),_BodyText('This policy may be updated when app features or data practices change. Check this section after installing a new version.'),
    _BodyText('Last updated: November 2026.'),
  ]);
}
class _TermsPage extends StatelessWidget{
  const _TermsPage();
  @override Widget build(BuildContext context)=>const _InfoPage(title:'Terms of Use',icon:Icons.gavel_outlined,children:[
    _SectionTitle('1. Acceptable use'),_BodyText('You may use My Finance to organize personal or business financial records. You are responsible for ensuring that your use complies with applicable laws.'),
    _SectionTitle('2. Accuracy of records'),_BodyText('You are responsible for the accuracy and completeness of information entered into the app. Calculations, forecasts, reminders and summaries are provided as organizational tools and may not reflect bank or lender statements.'),
    _SectionTitle('3. No financial or tax advice'),_BodyText('My Finance is not a bank, lender, investment adviser, accountant or tax professional. Information and estimates in the app are not financial, legal, tax or investment advice. Consult a qualified professional for decisions requiring such advice.'),
    _SectionTitle('4. Data and backups'),_BodyText('You are responsible for protecting your device and maintaining backups of important records. The developer is not responsible for loss caused by device failure, accidental deletion, unauthorized access or an incorrectly restored backup, to the extent permitted by law.'),
    _SectionTitle('5. Third-party services'),_BodyText('Optional integrations or external services may be governed by their own terms. Their availability and accuracy are not controlled by the app.'),
    _SectionTitle('6. Changes and availability'),_BodyText('Features may be changed, improved or removed as the app develops. The app is provided on an as-available basis, subject to applicable law.'),
    _SectionTitle('7. Contact'),_BodyText('For app-related questions, use the developer contact channel through which you obtained My Finance.'),
    _BodyText('Last updated: November 2026.'),
  ]);
}
class _StoragePage extends StatefulWidget {
  const _StoragePage();

  @override
  State<_StoragePage> createState() => _StoragePageState();
}

class _StoragePageState extends State<_StoragePage> {
  bool _refreshing = false;
  bool _hasLoaded = false;
  String? _error;
  Map<String, _StorageUsage> _usage = const {};
  String _databaseRoot = 'Loading location…';
  String _documentsRoot = 'Loading location…';
  String _supportRoot = 'Loading location…';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<_StorageUsage> _measureFiles(List<File> files) async {
    var bytes = 0;
    var count = 0;
    for (final file in files) {
      if (!await file.exists()) continue;
      try {
        bytes += await file.length();
        count++;
      } catch (_) {}
    }
    return _StorageUsage(bytes: bytes, files: count);
  }

  Future<_StorageUsage> _measureDatabase(File database) {
    return _measureFiles([
      database,
      File('${database.path}-wal'),
      File('${database.path}-shm'),
      File('${database.path}-journal'),
    ]);
  }

  Future<_StorageUsage> _measureDirectory(Directory directory) async {
    if (!await directory.exists()) {
      return const _StorageUsage(bytes: 0, files: 0);
    }

    var bytes = 0;
    var count = 0;
    await for (final entity in directory.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      try {
        bytes += await entity.length();
        count++;
      } catch (_) {}
    }
    return _StorageUsage(bytes: bytes, files: count);
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _refreshing = true;
        _error = null;
      });
    }

    try {
      final databaseDirectory = Directory(await getDatabasesPath());
      final documentsDirectory = await getApplicationDocumentsDirectory();
      final supportDirectory = await getApplicationSupportDirectory();

      final financeDatabase = File(p.join(databaseDirectory.path, 'finance.db'));
      final aiMusicDatabase = File(p.join(databaseDirectory.path, 'ai_music.db'));
      final workspaceDirectory = Directory(
        p.join(documentsDirectory.path, 'workspace'),
      );
      final financeAttachments = Directory(
        p.join(documentsDirectory.path, 'my_finance_attachments'),
      );
      final contentIdMedia = await StorageManager().rootDirectory;
      final automaticBackups = Directory(
        p.join(supportDirectory.path, 'automatic_backups'),
      );

      if (mounted) {
        setState(() {
          _databaseRoot = databaseDirectory.path;
          _documentsRoot = documentsDirectory.path;
          _supportRoot = supportDirectory.path;
        });
      }

      final results = await Future.wait<_StorageUsage>([
        _measureDatabase(financeDatabase),
        _measureDatabase(aiMusicDatabase),
        _measureDirectory(workspaceDirectory),
        _measureDirectory(financeAttachments),
        _measureDirectory(contentIdMedia),
        _measureDirectory(automaticBackups),
      ]);

      if (!mounted) return;
      setState(() {
        _usage = {
          'finance': results[0],
          'ai_music': results[1],
          'workspace': results[2],
          'attachments': results[3],
          'content_id': results[4],
          'backups': results[5],
        };
        _hasLoaded = true;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString();
          _hasLoaded = true;
        });
      }
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  int get _totalBytes =>
      _usage.values.fold<int>(0, (total, item) => total + item.bytes);

  int get _totalFiles =>
      _usage.values.fold<int>(0, (total, item) => total + item.files);

  String _size(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / 1024 / 1024).toStringAsFixed(2)} MB';
    }
    return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
  }

  String _value(String key) =>
      _hasLoaded ? _size(_usage[key]?.bytes ?? 0) : 'Calculating…';

  String _files(String key) =>
      _hasLoaded ? '${_usage[key]?.files ?? 0}' : '—';

  Widget _storageCard(
    BuildContext context, {
    required String title,
    required String description,
    required String keyName,
    required String path,
  }) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 9),
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            )),
            const SizedBox(height: 3),
            Text(description, style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            )),
            const SizedBox(height: 9),
            _InfoLine('Storage used', _value(keyName)),
            _InfoLine('Files', _files(keyName)),
            const SizedBox(height: 5),
            Text('Location', style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            )),
            const SizedBox(height: 3),
            SelectableText(
              path,
              style: theme.textTheme.bodySmall?.copyWith(height: 1.35),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(appText(context, 'Storage Information', 'Storage Information')),
        actions: [
          IconButton(
            tooltip: appText(context, 'Refresh storage information', 'Refresh storage information'),
            onPressed: _refreshing ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          AppPagePadding.defaultHorizontal, 16,
          AppPagePadding.defaultHorizontal, 20,
        ),
        children: [
          const _BodyText(
            'View the space used by My Finance databases, Workspace files, attachments, Content ID media and automatic local backups. Values are measured from the app’s current storage folders.',
          ),
          const SizedBox(height: 5),
          Card(
            margin: const EdgeInsets.only(bottom: 14),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _SectionTitle('Storage Summary'),
                  _InfoLine('Total measured data', _hasLoaded ? _size(_totalBytes) : 'Calculating…'),
                  _InfoLine('Total files', _hasLoaded ? '$_totalFiles' : '—'),
                  if (_refreshing)
                    Padding(
                      padding: const EdgeInsets.only(top: 7),
                      child: Text(
                        'Updating storage information…',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (_error != null) ...[
            const _SectionTitle('Storage read issue'),
            _BodyText('Some storage information could not be read: $_error'),
          ],
          const _SectionTitle('Finance Database'),
          _storageCard(
            context,
            title: 'Finance',
            description: 'Main financial records, wallets, transactions, budgets, loans and related data.',
            keyName: 'finance',
            path: p.join(_databaseRoot, 'finance.db'),
          ),
          _storageCard(
            context,
            title: 'AI Music Database',
            description: 'AI Music settings, saved projects and related music data.',
            keyName: 'ai_music',
            path: p.join(_databaseRoot, 'ai_music.db'),
          ),
          const _SectionTitle('Workspace & Files'),
          _storageCard(
            context,
            title: 'Workspace Data',
            description: 'Workspace database and files stored in the Workspace directory.',
            keyName: 'workspace',
            path: p.join(_documentsRoot, 'workspace'),
          ),
          _storageCard(
            context,
            title: 'Finance Attachments',
            description: 'Photos and documents attached to supported Finance records.',
            keyName: 'attachments',
            path: p.join(_documentsRoot, 'my_finance_attachments'),
          ),
          _storageCard(
            context,
            title: 'Content ID Managed Media',
            description: 'Managed audio, video, images, thumbnails, fingerprints and evidence files.',
            keyName: 'content_id',
            path: p.join(_supportRoot, 'studio'),
          ),
          const _SectionTitle('Backups'),
          _storageCard(
            context,
            title: 'Automatic Local Backups',
            description: 'On-device automatic backup ZIP files. The app retains the seven newest automatic backups.',
            keyName: 'backups',
            path: p.join(_supportRoot, 'automatic_backups'),
          ),
          const SizedBox(height: 5),
          const _BodyText(
            'The total includes the storage folders listed above. It does not include the installed app size, operating-system data, temporary files, cache or backups exported to another location. Manual backups saved outside the app are not included.',
          ),
        ],
      ),
    );
  }
}

class _StorageUsage {
  final int bytes;
  final int files;

  const _StorageUsage({required this.bytes, required this.files});
}

class _PathCard extends StatelessWidget{final String path;const _PathCard({required this.path});@override Widget build(BuildContext context)=>Card(child:Padding(padding:const EdgeInsets.all(12),child:SelectableText(path == 'Not available' ? appText(context, 'Not available', 'Not available') : path,style:Theme.of(context).textTheme.bodySmall)));}
class _SectionTitle extends StatelessWidget{final String text;const _SectionTitle(this.text);@override Widget build(BuildContext context)=>Padding(padding:const EdgeInsets.only(top:14,bottom:7),child:Text(appText(context, text, text),style:Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight:FontWeight.w800)));}
class _BodyText extends StatelessWidget{final String text;const _BodyText(this.text);@override Widget build(BuildContext context)=>Padding(padding:const EdgeInsets.only(bottom:8),child:Text(appText(context, text, text),style:Theme.of(context).textTheme.bodyMedium?.copyWith(height:1.5)));}
class _InfoLine extends StatelessWidget{final String label,value;const _InfoLine(this.label,this.value);@override Widget build(BuildContext context)=>Padding(padding:const EdgeInsets.symmetric(vertical:5),child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[Expanded(child:Text(appText(context, label, label),style:const TextStyle(fontWeight:FontWeight.w600))),const SizedBox(width:12),Expanded(child:Text(value,textAlign:TextAlign.end))]));}
class _BulletList extends StatelessWidget{final List<String> items;const _BulletList(this.items);@override Widget build(BuildContext context)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:items.map((s)=>Padding(padding:const EdgeInsets.symmetric(vertical:4),child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(appText(context, "•  ", "•  ")),Expanded(child:Text(appText(context, s, s)))]))).toList());}
