import 'dart:io';
import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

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
          color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.account_balance_wallet_rounded,
                color: Theme.of(context).colorScheme.primary, size: 25),
            ),
            const SizedBox(height: 6),
            Text(appText(context, "MY FINANCE", "MY FINANCE"),
              style: TextStyle(color: Theme.of(context).colorScheme.onSurface,
                fontSize: 17, fontWeight: FontWeight.w900, letterSpacing: 2.1)),
            const SizedBox(height: 3),
            Text(appText(context, "Smart • Simple • Secure", "Smart • Simple • Secure"),
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 11)),
            const SizedBox(height: 4),
            Text('© ${DateTime.now().year} My Finance. ${appText(context, 'All rights reserved.', 'All rights reserved.')}',
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 10)),
            const SizedBox(height: 3),
            Text(appText(context, 'Made in Pakistan by Shahid Laashary', 'Made in Pakistan by Shahid Laashary'),
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant,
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
class _WhatsNewPage extends StatelessWidget{
  const _WhatsNewPage();
  @override Widget build(BuildContext context)=>const _InfoPage(title:"What's New",icon:Icons.new_releases_outlined,children:[
    _SectionTitle('Current app version • 1.0.0'),_BodyText('This section is reserved for version-by-version release notes. Updates will be listed here as they are included in published app releases.'),
    _SectionTitle('Main app areas'),_BulletList(['Multi-currency wallets','Income, expense and transfer tracking','Budgets, savings goals and reports','Loans and repayments','Assets, vehicles and recurring transactions','Documents and local attachments']),
    _BodyText('Note: Features shown in development builds may change before a public release.'),
  ]);
}
class _FeaturesGuidePage extends StatelessWidget {
  const _FeaturesGuidePage();

  @override
  Widget build(BuildContext context) => const _InfoPage(
    title: 'Features & How It Works',
    icon: Icons.auto_awesome_mosaic_outlined,
    children: [
      _BodyText('My Finance brings your everyday money records together in one place. Use the sections below to understand what each feature does and how to work with it. Available options may depend on the modules enabled in App Modules.'),
      _SectionTitle('1. Home Dashboard'),
      _BodyText('The Home screen gives you a live overview based on the records saved in the app. Financial Snapshot shows your estimated net worth, assets, money receivable and money payable. The dashboard also summarizes this month’s income, expenses and net savings, highlights budget alerts, shows savings-goal progress and lists recent transactions. Tap a summary or View All action to open the related records. Foreign-currency wallet totals are shown separately and can be viewed in the selected base currency where exchange rates are available.'),
      _SectionTitle('2. Wallets & Multiple Currencies'),
      _BodyText('Create separate wallets for cash, bank accounts or other places where you keep money. Give each wallet a name, choose its currency and enter its opening balance. You can maintain wallets in different currencies at the same time. The Wallets overview separates the total in your base currency from other currency balances. A wallet can be excluded from the combined total when needed. Manage Wallets lets you edit, hide, archive or delete wallets; hidden and archived wallets are kept out of the active wallet list.'),
      _SectionTitle('3. Income, Expenses & Transfers'),
      _BodyText('Use the Add button to record Income, Expense or Transfer. Select the relevant wallet, enter the amount, category and date, and add a description, notes or supporting attachment when needed. Income increases the selected wallet balance; an expense decreases it. A transfer moves money between two wallets and records both sides of the movement, so it is not treated as income or an expense. Transaction history can be filtered and opened to view, edit or delete an entry. Deleting an entry reverses its effect on the wallet balance.'),
      _SectionTitle('4. Transaction History & Balance Adjustment'),
      _BodyText('The Transactions screen keeps your financial entries in one list. Use the available type and wallet filters to narrow the list, open an item for full details, or edit and delete it. If a wallet balance needs to be corrected, use Adjust Balance and enter the new balance or a positive/negative adjustment with a description and date. The app records the correction as an adjustment transaction so the change remains visible in your history.'),
      _SectionTitle('5. Loans, Parties & Repayments'),
      _BodyText('Record money you lend as Loan Given and money you borrow as Loan Taken. Link a loan to a party, keep its amount, dates, due date, description and notes, and follow its remaining balance and repayment progress. For money you lent, record Receive Repayment; for money you borrowed, record Make Repayment. Loan activity also supports Increase and Interest entries. Increase changes the loan principal, while Interest is tracked separately as accrued interest rather than being treated as a wallet cash movement. Wallet impact can be selected for supported loan actions. Open a party to review its loan ledger and related payment history.'),
      _SectionTitle('6. Assets'),
      _BodyText('Add assets such as property, vehicles or other valuable items and record their purchase information, value, date and payment details. Open an asset to review its details and related entries. You can update its valuation over time, record a sale, and track credit purchases or credit-sale recoveries with their payment progress. Asset totals contribute to the asset overview and the estimated net-worth picture. Sold assets can be shown separately from active assets.'),
      _SectionTitle('7. Budgets'),
      _BodyText('Create a budget, choose its limit, currency and period, and monitor spending against that limit. As expense transactions are recorded, the budget usage and remaining amount update. The Home dashboard can show alerts when an active budget is approaching its limit. Open Budgets to review progress and manage your budget records.'),
      _SectionTitle('8. Savings Goals'),
      _BodyText('Create a goal with a target amount and track how much you have saved toward it. Add Savings when you contribute money and use Withdraw when you take money back out. The goal screen shows the saved amount, target and completion percentage so you can follow progress. Active goal progress is also summarized on Home.'),
      _SectionTitle('9. Statistics & Reports'),
      _BodyText('Stats presents visual summaries of income, expenses and financial activity for the selected period. Choose a preset period or a custom date range to change the figures and charts. Reports & Analytics provides a broader financial summary, current wallet balances, monthly income and expense trends, category-wise expenses, wallet-wise summaries and transaction history. Filter reports by currency and period, then export a PDF financial report or share a wallet statement.'),
      _SectionTitle('10. Categories'),
      _BodyText('Manage the categories used to classify income and expenses. Keeping categories organized makes transaction lists, spending breakdowns and reports easier to understand. Choose the appropriate category when entering a transaction and update your category list as your needs change.'),
      _SectionTitle('11. Recurring Transactions'),
      _BodyText('Create a schedule for a repeating Income, Expense or Transfer. Set its title, wallet or source and destination wallets where relevant, optional category, amount, frequency and start date; an optional end date can limit the schedule. Supported repeat intervals include daily, weekly, monthly and yearly. Review scheduled dates, edit a schedule, pause it temporarily, resume it or delete it. A schedule is a planning record; check the transaction list for entries actually recorded.'),
      _SectionTitle('12. Exchange Rates & Currency Converter'),
      _BodyText('Use Exchange Rates to view and refresh available currency rates and convert an amount between currencies. The converter calculates the result using the displayed rate. You can also add or edit a manual currency pair when you need a rate of your own, and remove manual pairs that are no longer required. Rate availability and freshness depend on the rate source and your connection.'),
      _SectionTitle('13. Search'),
      _BodyText('Global Search helps you find saved records without opening each section separately. Search by a record name or relevant details, then open a matching result to view its information. Search results can include supported transactions, wallets, loans, parties, budgets, goals and assets.'),
      _SectionTitle('14. Reminders & Notifications'),
      _BodyText('Create a reminder by entering a title, optional notes and reminder type, then choose its date and time. Use reminders for bills, loan follow-ups or savings goals. Review your scheduled reminders in Notifications & Reminders and remove reminders that are no longer needed.'),
      _SectionTitle('15. Attachments & Record Details'),
      _BodyText('Where an attachment option is available, add a photo using the camera or gallery, or attach a PDF. Attachments help keep receipts and supporting documents alongside the relevant wallet, transaction, party or other record. Descriptions and notes provide additional context for future reference.'),
      _SectionTitle('16. Backup & Restore'),
      _BodyText('Create a full backup ZIP containing the app databases and managed files, then save it to a location you choose. Restore lets you select an existing backup ZIP and restore its data. The app also offers an automatic local backup option that keeps the seven newest backups on the device; a due backup is attempted when the app starts. Keep a separate copy of important backups in a safe location, because a backup stored only on the same device may be lost with that device.'),
      _SectionTitle('17. App Lock & Security'),
      _BodyText('Protect access to the app with a 4–8 digit PIN. When supported by your device, enable face or fingerprint unlock, with the PIN available as a backup. You can change your PIN and choose an automatic lock delay, including immediately, 30 seconds, one minute or five minutes. The PIN is stored as a salted hash in secure device storage.'),
      _SectionTitle('18. Settings & App Modules'),
      _BodyText('Use Settings to manage the app’s available preferences and personalization options. App Modules controls which supported modules appear in the app, allowing you to keep the navigation focused on the sections you use. Some optional modules and tools may be hidden until enabled.'),
      _SectionTitle('19. Local Data & Storage'),
      _BodyText('Financial records are stored locally in the app’s SQLite database, while attached photos and documents are stored in the app’s local files area. Storage Information shows the measured database and attachment sizes and their storage paths. The current documented setup is device-local; do not assume that records automatically synchronize to a cloud account. Create backups before changing devices or removing app data.'),
      _SectionTitle('20. WhatsApp Sharing'),
      _BodyText('For supported loan-related actions, you can prepare and share a WhatsApp message using the available manual message and template options. Review the message and send it yourself from WhatsApp. My Finance does not automatically send WhatsApp messages in the background.'),
      _SectionTitle('Helpful Note'),
      _BodyText('My Finance is a record-keeping and organization tool, not a bank or financial adviser. Review important entries, compare them with your actual statements and keep regular backups of your data.'),
    ],
  );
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
class _StoragePage extends StatefulWidget{const _StoragePage();@override State<_StoragePage> createState()=>_StoragePageState();}
class _StoragePageState extends State<_StoragePage>{
  bool _loading=false;String? _dbPath,_attachmentPath;int _dbBytes=0,_attachmentBytes=0,_attachmentFiles=0;String? _error;
  @override void initState(){super.initState();_load();}
  Future<int> _folderSize(Directory dir) async {
    if (!await dir.exists()) return 0;
    final entries = await dir
        .list(recursive: true, followLinks: false)
        .where((entry) => entry is File)
        .toList();
    final files = entries.whereType<File>().toList();
    _attachmentFiles = files.length;
    final sizes = await Future.wait<int>(
      files.map((file) => file.length().catchError((_) => 0)),
    );
    return sizes.fold<int>(0, (total, size) => total + size);
  }
  String _size(int n){if(n<1024)return '$n B';if(n<1024*1024)return '${(n/1024).toStringAsFixed(1)} KB';if(n<1024*1024*1024)return '${(n/1024/1024).toStringAsFixed(2)} MB';return '${(n/1024/1024/1024).toStringAsFixed(2)} GB';}
  Future<void> _refresh()async{setState((){_loading=true;_dbBytes=0;_attachmentBytes=0;_attachmentFiles=0;_error=null;});await _load();}
  Future<void> _load()async{try{final dbDir=await getDatabasesPath();final dbPath=p.join(dbDir,'finance.db');final dbFile=File(dbPath);final docs=await getApplicationDocumentsDirectory();final attach=Directory(p.join(docs.path,'my_finance_attachments'));final bytes=await _folderSize(attach);if(mounted)setState(()=>_dbPath=dbPath);if(mounted)setState(()=>_attachmentPath=attach.path);if(await dbFile.exists())_dbBytes=await dbFile.length();_attachmentBytes=bytes;}catch(e){_error=e.toString();}finally{if(mounted)setState(()=>_loading=false);}}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(appText(context, "Storage Information", "Storage Information")),actions:[IconButton(onPressed:_refresh,icon:const Icon(Icons.refresh))]),body:_loading?const Center(child:CircularProgressIndicator()):ListView(padding:EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal,18,AppPagePadding.defaultHorizontal,18),children:[
    if(_error!=null)Text('${appText(context, 'Could not read storage information', 'Could not read storage information')}: $_error'),
    _SectionTitle('Storage Summary'),_InfoLine('Database size',_size(_dbBytes)),_InfoLine('Attachments size',_size(_attachmentBytes)),_InfoLine('Attachment files','$_attachmentFiles'),_InfoLine('Total measured size',_size(_dbBytes+_attachmentBytes)),
    const SizedBox(height:16),_SectionTitle('Database Storage'),_BodyText('Financial records are stored in the app’s local SQLite database.'),_PathCard(path:_dbPath??'Not available'),
    const SizedBox(height:16),_SectionTitle('Attachments Storage'),_BodyText('Photos and documents attached to records are stored separately in the app documents folder.'),_PathCard(path:_attachmentPath??'Not available'),
    const SizedBox(height:16),const _BodyText('These figures cover the database file and the app attachment folder only. They do not include temporary files, cached files or backups exported to another location. Storage details are read-only here; no files are deleted from this screen.'),
  ]));
}
class _PathCard extends StatelessWidget{final String path;const _PathCard({required this.path});@override Widget build(BuildContext context)=>Card(child:Padding(padding:const EdgeInsets.all(12),child:SelectableText(path == 'Not available' ? appText(context, 'Not available', 'Not available') : path,style:Theme.of(context).textTheme.bodySmall)));}
class _SectionTitle extends StatelessWidget{final String text;const _SectionTitle(this.text);@override Widget build(BuildContext context)=>Padding(padding:const EdgeInsets.only(top:14,bottom:7),child:Text(appText(context, text, text),style:Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight:FontWeight.w800)));}
class _BodyText extends StatelessWidget{final String text;const _BodyText(this.text);@override Widget build(BuildContext context)=>Padding(padding:const EdgeInsets.only(bottom:8),child:Text(appText(context, text, text),style:Theme.of(context).textTheme.bodyMedium?.copyWith(height:1.5)));}
class _InfoLine extends StatelessWidget{final String label,value;const _InfoLine(this.label,this.value);@override Widget build(BuildContext context)=>Padding(padding:const EdgeInsets.symmetric(vertical:5),child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[Expanded(child:Text(appText(context, label, label),style:const TextStyle(fontWeight:FontWeight.w600))),const SizedBox(width:12),Expanded(child:Text(value,textAlign:TextAlign.end))]));}
class _BulletList extends StatelessWidget{final List<String> items;const _BulletList(this.items);@override Widget build(BuildContext context)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:items.map((s)=>Padding(padding:const EdgeInsets.symmetric(vertical:4),child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(appText(context, "•  ", "•  ")),Expanded(child:Text(appText(context, s, s)))]))).toList());}
