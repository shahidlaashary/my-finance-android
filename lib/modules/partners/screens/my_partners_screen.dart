import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/app/theme/app_theme.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/modules/partners/services/my_partners_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';

/// Business partners aur un ke shared financial records manage karne ki screen.
class MyPartnersScreen extends StatefulWidget {
  const MyPartnersScreen({super.key});
  @override
  State<MyPartnersScreen> createState() => _MyPartnersScreenState();
}

class _MyPartnersScreenState extends State<MyPartnersScreen> {
  final _service = MyPartnersService.instance;
  List<Map<String, dynamic>> _partners = [];
  bool _loading = true;
  bool _searchVisible = false;
  String _search = '';
  String _filter = 'All';

  @override
  void initState() { super.initState(); AppRefreshController.revision.addListener(_onAppDataChanged); _load(); }
  void _onAppDataChanged() { if (mounted) _load(); }
  @override
  void dispose() { AppRefreshController.revision.removeListener(_onAppDataChanged); super.dispose(); }

  /// Partners service se latest partner records load karta hai.
  Future<void> _load() async {
    try {
      final rows = await _service.getPartners();
      if (!mounted) return;
      setState(() { _partners = rows; _loading = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      _message('Unable to load partners: ' + e.toString());
    }
  }

  void _message(String value) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  String _money(dynamic value) => 'PKR ' + ((value as num?)?.toDouble() ?? 0).toStringAsFixed(2);

  Future<T?> _sheet<T>({
    required String title,
    required String saveLabel,
    required Widget Function(BuildContext, StateSetter) body,
    required VoidCallback onSave,
  }) => AppBottomSheet.show<T>(
      context: context,
      useSharedSurface: true,
    maxHeightFactor: .82,
    keyboardHeightFactor: .96,
    cornerRadius: 25,
    builder: (sheetContext) => StatefulBuilder(
      builder: (context, setS) => Column(
        children: [
          const SizedBox(height: AppBottomSheet.fieldVerticalGap),
          Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: Theme.of(context).dividerColor,
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          AppBottomSheet.header(
            title: title,
            onClose: () => Navigator.pop(sheetContext),

          ),
          Expanded(
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 4, AppPagePadding.defaultHorizontal, 18),
              child: body(context, setS),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 14),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    child: Text(appText(context, "Cancel", "منسوخ کریں")),
                  ),
                ),
                const SizedBox(width: AppBottomSheet.fieldHorizontalGap),
                Expanded(
                  child: FilledButton(onPressed: onSave, child: Text(saveLabel)),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Future<void> _editPartner([Map<String, dynamic>? partner]) async {
    final name = TextEditingController(text: partner?['name']?.toString() ?? '');
    final phone = TextEditingController(text: partner?['phone']?.toString() ?? '');
    final notes = TextEditingController(text: partner?['notes']?.toString() ?? '');
    final opening = TextEditingController(text: partner?['opening_balance']?.toString() ?? '0');
    final share = TextEditingController(text: partner?['profit_share']?.toString() ?? '50');
    final key = GlobalKey<FormState>();
    String type = partner?['type']?.toString() ?? 'Business';
    final saved = await _sheet<bool>(
      title: partner == null ? 'Add Partner' : 'Edit Partner',
      saveLabel: 'Save Partner',
      onSave: () { if (key.currentState?.validate() == true) Navigator.pop(context, true); },
      body: (context, setS) => Form(key: key, child: Column(children: [
        DropdownButtonFormField<String>(
          value: type, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Partner Type", "پارٹنر کی قسم"))),
          items: [DropdownMenuItem(value: 'Business', child: Text(appText(context, "Business Partner", "کاروباری پارٹنر"))), DropdownMenuItem(value: 'Personal', child: Text(appText(context, "Personal Partner", "ذاتی پارٹنر")))],
          onChanged: (v) => setS(() => type = v ?? type),
        ),
        TextFormField(controller: name, textCapitalization: TextCapitalization.words, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Partner Name *", "پارٹنر کا نام *"))), validator: (v) => v == null || v.trim().isEmpty ? 'Enter partner name.' : null),
        TextFormField(controller: phone, keyboardType: TextInputType.phone, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Phone Number (optional)", "فون نمبر (اختیاری)")))),
        if (type == 'Business') TextFormField(controller: share, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Profit Share (%)", "منافع میں حصہ (%)"))), validator: (v) { final n = double.tryParse(v ?? ''); return n == null || n < 0 || n > 100 ? 'Enter 0–100%.' : null; }),
        TextFormField(controller: opening, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Opening Balance", "ابتدائی بیلنس")))),
        TextFormField(controller: notes, maxLines: 3, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Notes / Memo", "نوٹس / یادداشت")), multiline: true)),
      ])),
    );
    if (saved == true) {
      try {
        await _service.savePartner(id: partner?['id'] as int?, name: name.text, type: type, phone: phone.text, notes: notes.text, profitShare: double.tryParse(share.text) ?? 50, openingBalance: double.tryParse(opening.text) ?? 0);
        await _load();
      } catch (e) { _message(e.toString()); }
    }
    name.dispose(); phone.dispose(); notes.dispose(); opening.dispose(); share.dispose();
  }

  Future<void> _open(Map<String, dynamic> partner) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => PartnerDetailScreen(partnerId: partner['id'] as int)));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.trim().toLowerCase();
    final visible = _partners.where((p) {
      final matchesType = _filter == 'All' || p['type'] == _filter;
      final searchable = [
        p['name'], p['phone'], p['notes'], p['type'],
      ].map((value) => value?.toString().toLowerCase() ?? '').join(' ');
      return matchesType && (query.isEmpty || searchable.contains(query));
    }).toList();
    final businesses = _partners.where((p) => p['type'] == 'Business').length;
    final personals = _partners.where((p) => p['type'] == 'Personal').length;
    return Scaffold(
      appBar: AppBar(
        title: Text(appText(context, "My Partners", "میرے پارٹنرز"), style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            tooltip: _searchVisible ? 'Close search' : 'Search partners',
            onPressed: () => setState(() {
              _searchVisible = !_searchVisible;
              if (!_searchVisible) _search = '';
            }),
            icon: Icon(_searchVisible ? Icons.close_rounded : Icons.search_rounded),
          ),
          IconButton(
            tooltip: appText(context, "Add Partner", "پارٹنر شامل کریں"),
            onPressed: () => _editPartner(),
            icon: const Icon(Icons.person_add_alt_1_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: _loading ? Center(child: CircularProgressIndicator()) : Column(
        children: [
          if (_searchVisible)
            Padding(
              padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 10, AppPagePadding.defaultHorizontal, 8),
              child: TextField(
                autofocus: true,
                onChanged: (value) => setState(() => _search = value),
                decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(
                  hintText: appText(context, "Search name, phone or notes", "نام، فون یا نوٹس سے تلاش کریں"),
                  prefixIcon: Icon(Icons.search_rounded, color: Theme.of(context).colorScheme.primary),
                  suffixIcon: _search.isEmpty ? null : IconButton(
                    tooltip: appText(context, "Clear search", "تلاش صاف کریں"),
                    onPressed: () => setState(() => _search = ''),
                    icon: const Icon(Icons.close_rounded),
                  ),
                  filled: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide(color: Theme.of(context).dividerColor.withValues(alpha: .45))),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 1.3)),
                )),
              ),
            ),
          Expanded(child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 12, AppPagePadding.defaultHorizontal, 16), children: [
          Container(padding: const EdgeInsets.all(17), decoration: BoxDecoration(gradient: AppTheme.sectionCardGradient(context), borderRadius: BorderRadius.circular(18)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(appText(context, "Partner Overview", "پارٹنر کا جائزہ"), style: TextStyle(color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: .78), fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text(_partners.length.toString() + ' Partners', style: TextStyle(color: Theme.of(context).colorScheme.onPrimary, fontSize: 25, fontWeight: FontWeight.w800)),
            const SizedBox(height: AppBottomSheet.fieldVerticalGap),
            Row(children: [
              Expanded(child: _overview('Business', businesses, Icons.business_center_outlined)),
              Expanded(child: _overview('Personal', personals, Icons.people_alt_outlined)),
            ]),
          ])),
          const SizedBox(height: 14),
          Wrap(spacing: 8, children: ['All', 'Business', 'Personal'].map((v) => ChoiceChip(label: Text(v), selected: _filter == v, onSelected: (_) => setState(() => _filter = v))).toList()),
          const SizedBox(height: 8),
          if (visible.isEmpty) Padding(padding: EdgeInsets.only(top: 55), child: Column(children: [
            Icon(Icons.handshake_outlined, size: 56, color: Theme.of(context).colorScheme.primary),
            SizedBox(height: AppBottomSheet.fieldVerticalGap),
            Text(appText(context, "No partners added yet", "ابھی کوئی پارٹنر شامل نہیں کیا گیا"), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            SizedBox(height: 5),
            Text(appText(context, "Add a business or personal partner to get started.", "شروع کرنے کے لیے کاروباری یا ذاتی پارٹنر شامل کریں۔"), textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).hintColor)),
          ])) else ...visible.map((p) => Card(
            color: Theme.of(context).colorScheme.surface, margin: const EdgeInsets.only(bottom: 9),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              leading: CircleAvatar(backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: .11), child: Icon(p['type'] == 'Business' ? Icons.business_center_outlined : Icons.person_outline, color: Theme.of(context).colorScheme.primary)),
              title: Text(p['name'].toString(), style: TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(p['type'].toString() + ' Partner • ' + p['transaction_count'].toString() + ' transactions'),
              trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(_money(p['current_balance']), style: TextStyle(fontWeight: FontWeight.w800)),
                Icon(Icons.chevron_right_rounded, size: 18),
              ]),
              onTap: () => _open(p),
              onLongPress: () => _editPartner(p),
            ),
          )),
        ]),
      )),
        ],
      ),
    );
  }

  Widget _overview(String label, int value, IconData icon) => Row(children: [
    Icon(icon, color: Theme.of(context).colorScheme.surface, size: 20), const SizedBox(width: 7),
    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(value.toString(), style: TextStyle(color: Theme.of(context).colorScheme.onPrimary, fontWeight: FontWeight.w800, fontSize: 18)),
      Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: .78), fontSize: 11)),
    ]),
  ]);
}

/// Shows a partner's linked records and the actions available for that partner.
class PartnerDetailScreen extends StatefulWidget {
  final int partnerId;
  const PartnerDetailScreen({super.key, required this.partnerId});
  @override
  State<PartnerDetailScreen> createState() => _PartnerDetailScreenState();
}

class _PartnerDetailScreenState extends State<PartnerDetailScreen> {
  final _service = MyPartnersService.instance;
  Map<String, dynamic>? _partner;
  List<Map<String, dynamic>> _transactions = [];
  List<Map<String, dynamic>> _wallets = [];
  List<Map<String, dynamic>> _linked = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); AppRefreshController.revision.addListener(_onAppDataChanged); _load(); }
  void _onAppDataChanged() { if (mounted) _load(); }
  @override
  void dispose() { AppRefreshController.revision.removeListener(_onAppDataChanged); super.dispose(); }

  Future<void> _load() async {
    try {
      final partners = await _service.getPartners();
      final p = partners.firstWhere((v) => v['id'] == widget.partnerId);
      final tx = await _service.getTransactions(widget.partnerId);
      final wallets = await WalletService.getWallets();
      final linked = await _service.getWalletLinks(widget.partnerId);
      if (!mounted) return;
      setState(() { _partner = p; _transactions = tx; _wallets = wallets; _linked = linked; _loading = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(appText(context, "Could not load partner: ", "پارٹنر لوڈ نہیں ہو سکا: ") + e.toString())));
    }
  }

  String _money(dynamic value, [String currency = 'PKR']) => currency + ' ' + ((value as num?)?.toDouble() ?? 0).toStringAsFixed(2);

  Future<T?> _sheet<T>({
    required String title,
    required String save,
    required Widget Function(BuildContext, StateSetter) body,
    required VoidCallback onSave,
  }) => AppBottomSheet.show<T>(
      context: context,
      useSharedSurface: true,
    maxHeightFactor: .82,
    keyboardHeightFactor: .96,
    cornerRadius: 25,
    builder: (sheetContext) => StatefulBuilder(
      builder: (context, setS) => Column(
        children: [
          const SizedBox(height: AppBottomSheet.fieldVerticalGap),
          Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: Theme.of(context).dividerColor,
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 10, AppPagePadding.defaultHorizontal, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(sheetContext),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 4, AppPagePadding.defaultHorizontal, 18),
              child: body(context, setS),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 14),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    child: Text(appText(context, "Cancel", "منسوخ کریں")),
                  ),
                ),
                const SizedBox(width: AppBottomSheet.fieldHorizontalGap),
                Expanded(
                  child: FilledButton(onPressed: onSave, child: Text(save)),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Future<void> _manageWallets() async {
    final selected = _linked.map((w) => w['id'] as int).toSet();
    final result = await _sheet<bool>(title: appText(context, "Link Wallets", "والٹس منسلک کریں"), save: 'Save Wallet Links', onSave: () => Navigator.pop(context, true), body: (context, setS) => Column(children: [
      Align(alignment: Alignment.centerLeft, child: Text(appText(context, "Select wallets used for this partner.", "اس پارٹنر کے لیے استعمال ہونے والے والٹس منتخب کریں۔"), style: TextStyle(color: Theme.of(context).hintColor))),
      const SizedBox(height: 8),
      ..._wallets.map((w) => CheckboxListTile(contentPadding: EdgeInsets.zero, value: selected.contains(w['id']), title: Text(w['name'].toString()), subtitle: Text(w['currency'].toString()), onChanged: (v) => setS(() { if (v == true) { selected.add(w['id'] as int); } else { selected.remove(w['id']); } }))),
      if (_wallets.isEmpty) Text(appText(context, "Create a wallet first.", "پہلے ایک والٹ بنائیں۔")),
    ]));
    if (result == true) { await _service.setWalletLinks(widget.partnerId, selected.toList()); await _load(); }
  }

  Future<void> _transfer() async {
    if (_linked.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(appText(context, "Link at least one wallet to this partner first.", "پہلے اس پارٹنر کے ساتھ کم از کم ایک والٹ منسلک کریں۔"))));
      return;
    }
    final amount = TextEditingController();
    final note = TextEditingController();
    int? walletId = _linked.first['id'] as int;
    bool walletToPartner = true;
    DateTime date = DateTime.now();
    final result = await _sheet<bool>(
      title: appText(context, "Transfer with Partner", "پارٹنر کے ساتھ رقم منتقل کریں"),
      save: 'Confirm Transfer',
      onSave: () {
        final value = double.tryParse(amount.text);
        if (value == null || !value.isFinite || value <= 0) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(appText(context, "Enter a valid amount.", "درست رقم درج کریں۔"))));
          return;
        }
        Navigator.pop(context, true);
      },
      body: (context, setS) => Column(children: [
        DropdownButtonFormField<bool>(
          value: walletToPartner,
          decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Transfer Direction", "منتقلی کی سمت"))),
          items: [
            DropdownMenuItem(value: true, child: Text(appText(context, "Existing Wallet → Partner", "موجودہ والٹ → پارٹنر"))),
            DropdownMenuItem(value: false, child: Text(appText(context, "Partner → Existing Wallet", "پارٹنر → موجودہ والٹ"))),
          ],
          onChanged: (v) => setS(() => walletToPartner = v ?? walletToPartner),
        ),
        TextFormField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Amount *", "رقم *")))),
        DropdownButtonFormField<int>(
          value: walletId,
          isExpanded: true,
          decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Linked Wallet", "منسلک والٹ"))),
          items: _linked.map((w) => DropdownMenuItem(value: w['id'] as int, child: Text(w['name'].toString() + ' (' + w['currency'].toString() + ')'))).toList(),
          onChanged: (v) => setS(() => walletId = v),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(appText(context, "Transfer Date", "منتقلی کی تاریخ")),
          subtitle: Text(date.toIso8601String().split('T').first),
          trailing: Icon(Icons.calendar_month),
          onTap: () async {
            final d = await showDatePicker(context: context, initialDate: date, firstDate: DateTime(2000), lastDate: DateTime(2100));
            if (d != null) setS(() => date = d);
          },
        ),
        TextFormField(controller: note, maxLines: 2, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Notes / Memo", "نوٹس / یادداشت")), multiline: true)),
      ]),
    );
    if (result == true && walletId != null) {
      try {
        await _service.transferWithPartner(
          partnerId: widget.partnerId,
          walletId: walletId!,
          amount: double.parse(amount.text),
          walletToPartner: walletToPartner,
          note: note.text,
          date: date,
        );
        await _load();
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(appText(context, "Partner transfer saved successfully.", "پارٹنر کی منتقلی کامیابی سے محفوظ ہو گئی۔"))));
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
    amount.dispose();
    note.dispose();
  }

  Future<void> _addTransaction() async {
    if (_wallets.isEmpty) { ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(appText(context, "Create a wallet first.", "پہلے ایک والٹ بنائیں۔")))); return; }
    final amount = TextEditingController();
    final note = TextEditingController();
    final category = TextEditingController();
    String type = 'Money Given';
    int? walletId = _linked.isNotEmpty ? _linked.first['id'] as int : _wallets.first['id'] as int;
    DateTime date = DateTime.now();
    const types = ['Money Given','Money Received','Partner Contribution','Shared Expense','Partner Withdrawal','Profit Received','Profit Paid'];
    final result = await _sheet<bool>(title: appText(context, "Add Partner Transaction", "پارٹنر کا لین دین شامل کریں"), save: 'Save Transaction', onSave: () {
      final n = double.tryParse(amount.text);
      if (n == null || !n.isFinite || n <= 0) { ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(appText(context, "Enter a valid amount.", "درست رقم درج کریں۔")))); return; }
      Navigator.pop(context, true);
    }, body: (context, setS) => Column(children: [
      DropdownButtonFormField<String>(value: type, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Transaction Type", "لین دین کی قسم"))), items: types.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(), onChanged: (v) => setS(() => type = v ?? type)),
      TextFormField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Amount *", "رقم *")))),
      DropdownButtonFormField<int>(value: walletId, isExpanded: true, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Wallet", "والٹ"))), items: _wallets.map((w) => DropdownMenuItem(value: w['id'] as int, child: Text(w['name'].toString() + ' (' + w['currency'].toString() + ')'))).toList(), onChanged: (v) => setS(() => walletId = v)),
      TextFormField(controller: category, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Category", "زمرہ")))),
      ListTile(contentPadding: EdgeInsets.zero, title: Text(appText(context, "Transaction Date", "لین دین کی تاریخ")), subtitle: Text(date.toIso8601String().split('T').first), trailing: Icon(Icons.calendar_month), onTap: () async { final d = await showDatePicker(context: context, initialDate: date, firstDate: DateTime(2000), lastDate: DateTime(2100)); if (d != null) setS(() => date = d); }),
      TextFormField(controller: note, maxLines: 3, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Notes / Memo", "نوٹس / یادداشت")), multiline: true)),
    ]));
    if (result == true) {
      try { await _service.addTransaction(partnerId: widget.partnerId, type: type, amount: double.parse(amount.text), walletId: walletId, category: category.text, note: note.text, date: date);  await _load(); }
      catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString()))); }
    }
    amount.dispose(); note.dispose(); category.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = _partner;
    return Scaffold(
      appBar: AppBar(title: Text(p?['name']?.toString() ?? 'Partner Details', style: TextStyle(fontWeight: FontWeight.w800)), actions: [
        PopupMenuButton<String>(onSelected: (v) async {
          if (v == 'active') { await _service.setActive(widget.partnerId, (p?['is_active'] as int? ?? 1) == 0); await _load(); }
          if (v == 'delete') {
            final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
              title: Text(appText(context, "Move partner to Recycle Bin?", "پارٹنر کو ری سائیکل بن میں منتقل کریں؟")),
              content: Text(appText(context, "Partner profile, wallet links and transaction history will be archived. Linked wallet balances will be reversed.", "پارٹنر کی پروفائل، والٹ لنکس اور لین دین کی تاریخ آرکائیو ہو جائے گی۔ منسلک والٹس کے بیلنس واپس ایڈجسٹ ہوں گے۔")),
              actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(appText(context, "Cancel", "منسوخ کریں"))),
                FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(appText(context, "Delete", "حذف کریں")))],
            ));
            if (confirmed == true) {
              try {  await _service.deletePartner(widget.partnerId);  if (mounted) Navigator.pop(context); }
              catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${appText(context, 'Could not delete partner:', 'پارٹنر حذف نہیں ہو سکا:')} $e'))); }
            }
          }
        }, itemBuilder: (_) => [
          PopupMenuItem(value: 'active', child: Text((p?['is_active'] as int? ?? 1) == 1 ? 'Deactivate Partner' : 'Activate Partner')),
          PopupMenuItem(value: 'delete', child: Text(appText(context, "Move to Recycle Bin", "ری سائیکل بن میں منتقل کریں"))),
        ]),
      ]),
      floatingActionButton: FloatingActionButton.extended(onPressed: _addTransaction, backgroundColor: Theme.of(context).colorScheme.primary, foregroundColor: Theme.of(context).colorScheme.onPrimary, icon: Icon(Icons.add), label: Text(appText(context, "Add Transaction", "لین دین شامل کریں"))),
      body: _loading ? Center(child: CircularProgressIndicator()) : p == null ? Center(child: Text(appText(context, "Partner not found", "پارٹنر نہیں ملا"))) : RefreshIndicator(onRefresh: _load, child: ListView(padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal,12,AppPagePadding.defaultHorizontal,16), children: [
        Container(padding: const EdgeInsets.all(17), decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(17)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(p['type'].toString() + ' Partner', style: TextStyle(color: Theme.of(context).hintColor, fontWeight: FontWeight.w600)),
          const SizedBox(height: 5),
          Text(_money(p['current_balance']), style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurface)),
          Text(appText(context, "Net partner balance", "پارٹنر کا خالص بیلنس"), style: TextStyle(color: Theme.of(context).hintColor, fontSize: 11)),
          if ((p['phone'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(p['phone'].toString())),
          if (p['type'] == 'Business') Padding(padding: const EdgeInsets.only(top: 6), child: Text(appText(context, "Profit share: ", "منافع میں حصہ: ") + p['profit_share'].toString() + '%')),
        ])),
        const SizedBox(height: AppBottomSheet.fieldVerticalGap),
        Card(color: Theme.of(context).colorScheme.surface, child: ListTile(leading: Icon(Icons.account_balance_wallet_outlined, color: Theme.of(context).colorScheme.primary), title: Text(appText(context, "Linked Wallets", "منسلک والٹس"), style: TextStyle(fontWeight: FontWeight.w700)), subtitle: Text(_linked.isEmpty ? 'No wallets linked' : _linked.length.toString() + ' wallet(s) linked'), trailing: Icon(Icons.chevron_right_rounded), onTap: _manageWallets)),
        Card(color: Theme.of(context).colorScheme.surface, child: ListTile(
          leading: Icon(Icons.swap_horiz_rounded, color: Theme.of(context).colorScheme.primary),
          title: Text(appText(context, "Transfer Between Wallet & Partner", "والٹ اور پارٹنر کے درمیان منتقلی"), style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(appText(context, "Move money in either direction", "دونوں سمتوں میں رقم منتقل کریں")),
          trailing: Icon(Icons.chevron_right_rounded),
          onTap: _transfer,
        )),
        Padding(padding: EdgeInsets.fromLTRB(4,16,4,8), child: Text(appText(context, "Transaction History", "لین دین کی تاریخ"), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
        if (_transactions.isEmpty) Padding(padding: EdgeInsets.all(24), child: Center(child: Text(appText(context, "No transactions yet", "ابھی کوئی لین دین موجود نہیں"), style: TextStyle(color: Theme.of(context).hintColor)))),
        ..._transactions.map((t) {
          // History direction is CASH movement, not partner receivable balance.
          // A received payment reduces the partner's outstanding ledger (negative
          // balance_delta) but must still be shown as money IN (+) in history.
          const cashInTypes = {
            'Money Given',
            'Partner Contribution',
            'Profit Received',
            'Wallet Transfer Out',
          };
          const cashOutTypes = {
            'Money Received',
            'Shared Expense',
            'Partner Withdrawal',
            'Profit Paid',
            'Wallet Transfer In',
          };
          final transactionType = t['type']?.toString() ?? '';
          final incoming = cashInTypes.contains(transactionType)
              ? true
              : cashOutTypes.contains(transactionType)
                  ? false
                  : ((t['balance_delta'] as num?)?.toDouble() ?? 0) < 0;
          final currency = t['currency']?.toString() ?? 'PKR';
          return Card(color: Theme.of(context).colorScheme.surface, margin: const EdgeInsets.only(bottom: 8), child: ListTile(
            leading: CircleAvatar(backgroundColor: (incoming ? Theme.of(context).colorScheme.secondary : Theme.of(context).colorScheme.error).withValues(alpha: .12), child: Icon(incoming ? Icons.south_west_rounded : Icons.north_east_rounded, color: incoming ? Theme.of(context).colorScheme.secondary : Theme.of(context).colorScheme.error)),
            title: Text(t['type'].toString(), style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text((t['wallet_name'] ?? 'No wallet').toString() + ' • ' + (t['date'] ?? '').toString().split('T').first),
            trailing: Text((incoming ? '+' : '−') + _money(t['amount'], currency), style: TextStyle(fontWeight: FontWeight.w800, color: incoming ? Theme.of(context).colorScheme.secondary : Theme.of(context).colorScheme.error)),
          ));
        }),
      ])),
    );
  }
}
