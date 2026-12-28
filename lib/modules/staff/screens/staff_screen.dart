import 'package:flutter/material.dart';
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:intl/intl.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/staff/services/staff_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';

/// Staff members, attendance, salary aur staff records manage karne ki screen.
class StaffScreen extends StatefulWidget {
  const StaffScreen({super.key});
  @override
  State<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<StaffScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  List<Map<String, dynamic>> _staff = [], _salaries = [], _attendance = [], _wallets = [];
  bool _loading = true;
  bool _searchVisible = false;
  String _staffSearch = '';
  @override
  void initState() { super.initState(); AppRefreshController.revision.addListener(_onAppDataChanged); _load(); }
  void _onAppDataChanged() { if (mounted) _load(); }
  @override
  void dispose() { AppRefreshController.revision.removeListener(_onAppDataChanged); _tabs.dispose(); super.dispose(); }

  String tr(String value) => appText(context, value, const {
    'Add Staff': 'عملہ شامل کریں',
    'Edit Staff': 'عملے میں ترمیم کریں',
    'Joining Date': 'شمولیت کی تاریخ',
    'Save Staff': 'عملہ محفوظ کریں',
    'Required': 'ضروری ہے',
    'Add staff first.': 'پہلے عملے کا ریکارڈ شامل کریں۔',
    'Add a wallet first.': 'پہلے ایک والٹ شامل کریں۔',
    'Pay Salary': 'تنخواہ ادا کریں',
    'Staff Member': 'عملے کا رکن',
    'Enter a valid amount': 'درست رقم درج کریں',
    'Amount': 'رقم',
    'Wallet': 'والٹ',
    'Payment Date': 'ادائیگی کی تاریخ',
    'Notes (optional)': 'نوٹس (اختیاری)',
    'Save Salary Payment': 'تنخواہ کی ادائیگی محفوظ کریں',
    'Mark Attendance': 'حاضری درج کریں',
    'Status': 'حیثیت',
    'Date': 'تاریخ',
    'Save Attendance': 'حاضری محفوظ کریں',
    'Staff member': 'عملے کا رکن',
    'Search staff': 'عملہ تلاش کریں',
    'Staff Manager': 'عملے کا انتظام',
    'Staff': 'عملہ',
    'Salary': 'تنخواہ',
    'Attendance': 'حاضری',
    'Delete Staff?': 'عملے کا رکن حذف کریں؟',
    'Delete this staff member and their salary and attendance history?': 'کیا اس عملے کے رکن اور اس کی تنخواہ و حاضری کی تاریخ حذف کرنی ہے؟',
    'Cancel': 'منسوخ کریں',
    'Delete': 'حذف کریں',
    'Edit': 'ترمیم کریں',
  }[value] ?? value);
  /// Staff service se employees aur un ki summary load karta hai.
  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      await StaffService.ensureTables();
      final values = await Future.wait([
        StaffService.getStaff(), StaffService.getSalaries(),
        StaffService.getAttendance(), WalletService.getWallets(),
      ]);
      if (!mounted) return;
      setState(() { _staff = values[0]; _salaries = values[1]; _attendance = values[2]; _wallets = values[3]; _loading = false; });
    } catch (e) {
      if (mounted) setState(() => _loading = false);
      _message(e.toString());
    }
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _form({Map<String, dynamic>? member}) async {
    final key = GlobalKey<FormState>();
    final name = TextEditingController(text: member?['name']?.toString() ?? '');
    final phone = TextEditingController(text: member?['phone']?.toString() ?? '');
    final role = TextEditingController(text: member?['role']?.toString() ?? '');
    final salary = TextEditingController(text: member?['salary']?.toString() ?? '');
    final notes = TextEditingController(text: member?['notes']?.toString() ?? '');
    DateTime joined = DateTime.tryParse(member?['joined_at']?.toString() ?? '') ?? DateTime.now();
    await AppBottomSheet.show<void>(
      context: context,
      useSharedSurface: true,
      maxHeightFactor: .88,
      keyboardHeightFactor: .95,
      cornerRadius: 24,
      builder: (sheet) => StatefulBuilder(
        builder: (context, refresh) => Column(
          children: [
            const SizedBox(height: AppBottomSheet.fieldVerticalGap),
            Container(width: 42, height: 4, decoration: BoxDecoration(color: Theme.of(context).hintColor.withOpacity(.4), borderRadius: BorderRadius.circular(8))),
            AppBottomSheet.header(
              title: member == null ? tr('Add Staff') : tr('Edit Staff'),
              onClose: () => Navigator.pop(sheet),
            ),
            Expanded(
              child: Form(key: key, child: ListView(padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 0, AppPagePadding.defaultHorizontal, 22), children: [
                _field(name, 'Staff Name', Icons.person_outline, requiredField: true),
                const SizedBox(height: AppBottomSheet.fieldVerticalGap), _field(phone, 'Phone', Icons.phone_outlined, keyboard: TextInputType.phone),
                const SizedBox(height: AppBottomSheet.fieldVerticalGap), _field(role, 'Job Title', Icons.work_outline),
                const SizedBox(height: AppBottomSheet.fieldVerticalGap), _field(salary, 'Monthly Salary', Icons.payments_outlined, keyboard: const TextInputType.numberWithOptions(decimal: true)),
                const SizedBox(height: AppBottomSheet.fieldVerticalGap), ListTile(contentPadding: EdgeInsets.zero, title: Text(tr('Joining Date')), subtitle: Text(DateFormat.yMMMd().format(joined)), trailing: const Icon(Icons.calendar_month), onTap: () async { final d = await showDatePicker(context: context, initialDate: joined, firstDate: DateTime(1990), lastDate: DateTime(2100)); if (d != null) refresh(() => joined = d); }),
                const SizedBox(height: AppBottomSheet.fieldVerticalGap), _field(notes, 'Notes', Icons.notes_outlined, maxLines: 3),
                const SizedBox(height: 20), FilledButton(onPressed: () async {
                  if (!key.currentState!.validate()) return;
                  try { await StaffService.saveStaff(id: member?['id'] as int?, name: name.text, phone: phone.text, role: role.text, salary: double.tryParse(salary.text) ?? 0, joinedAt: joined, notes: notes.text);  if (sheet.mounted) Navigator.pop(sheet); await _load(); }
                  catch (e) { _message(e.toString()); }
                }, child: Text(tr('Save Staff'))),
              ])),
            ),
          ],
        ),
      ),
    );
    name.dispose(); phone.dispose(); role.dispose(); salary.dispose(); notes.dispose();
  }

  Widget _field(TextEditingController c, String label, IconData icon, {bool requiredField = false, TextInputType? keyboard, int maxLines = 1}) =>
    TextFormField(controller: c, keyboardType: keyboard, maxLines: maxLines,
      validator: requiredField ? (v) => (v == null || v.trim().isEmpty) ? tr('Required') : null : null,
      decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: tr(label), prefixIcon: Icon(icon),), multiline: maxLines > 1));

  Future<void> _salaryForm() async {
    if (_staff.isEmpty || _wallets.isEmpty) { _message(_staff.isEmpty ? tr('Add staff first.') : tr('Add a wallet first.')); return; }
    int staffId = _staff.first['id'] as int, walletId = _wallets.first['id'] as int;
    final amount = TextEditingController(text: (_staff.first['salary'] ?? '').toString());
    final note = TextEditingController();
    DateTime date = DateTime.now();
    final key = GlobalKey<FormState>();
    await AppBottomSheet.show<void>(
      context: context,
      useSharedSurface: true,
      maxHeightFactor: .82,
      keyboardHeightFactor: .95,
      cornerRadius: 24,
      builder: (sheet) => StatefulBuilder(
        builder: (context, refresh) => Form(
          key: key,
          child: ListView(padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 18, AppPagePadding.defaultHorizontal, 18), children: [
            AppBottomSheet.header(title: tr('Pay Salary'), onClose: () => Navigator.pop(sheet), padding: EdgeInsets.zero),
            const SizedBox(height: AppBottomSheet.fieldVerticalGap), DropdownButtonFormField<int>(value: staffId, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: tr('Staff Member'),)), items: _staff.map((s) => DropdownMenuItem(value: s['id'] as int, child: Text(s['name'].toString()))).toList(), onChanged: (v) { if (v != null) refresh(() { staffId = v; amount.text = _staff.firstWhere((s) => s['id'] == v)['salary'].toString(); }); }),
            const SizedBox(height: AppBottomSheet.fieldVerticalGap), TextFormField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), validator: (v) { final parsed = double.tryParse((v ?? '').trim()); return parsed == null || !parsed.isFinite || parsed <= 0 ? tr('Enter a valid amount') : null; }, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: tr('Amount'), prefixIcon: const Icon(Icons.payments_outlined),))),
            const SizedBox(height: AppBottomSheet.fieldVerticalGap), DropdownButtonFormField<int>(value: walletId, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: tr('Wallet'),)), items: _wallets.map((w) => DropdownMenuItem(value: w['id'] as int, child: Text(w['name'].toString()))).toList(), onChanged: (v) { if (v != null) refresh(() => walletId = v); }),
            const SizedBox(height: AppBottomSheet.fieldVerticalGap), ListTile(contentPadding: EdgeInsets.zero, title: Text(tr('Payment Date')), subtitle: Text(DateFormat.yMMMd().format(date)), trailing: const Icon(Icons.calendar_month), onTap: () async { final d = await showDatePicker(context: context, initialDate: date, firstDate: DateTime(2000), lastDate: DateTime(2100)); if (d != null) refresh(() => date = d); }),
            const SizedBox(height: AppBottomSheet.fieldVerticalGap), TextFormField(controller: note, maxLines: 2, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: tr('Notes (optional)'),), multiline: true)),
            const SizedBox(height: 20), FilledButton(onPressed: () async { if (!key.currentState!.validate()) return; try { await StaffService.paySalary(staffId: staffId, amount: double.parse(amount.text), walletId: walletId, date: date, note: note.text);  if (sheet.mounted) Navigator.pop(sheet); await _load(); } catch (e) { _message(e.toString()); } }, child: Text(tr('Save Salary Payment'))),
          ]),
        ),
      ),
    );
    amount.dispose(); note.dispose();
  }

  Future<void> _attendanceForm() async {
    if (_staff.isEmpty) { _message(tr('Add staff first.')); return; }
    int staffId = _staff.first['id'] as int; String status = 'Present'; DateTime date = DateTime.now();
    final note = TextEditingController();
    await AppBottomSheet.show<void>(
      context: context,
      useSharedSurface: true,
      maxHeightFactor: .72,
      keyboardHeightFactor: .95,
      cornerRadius: 24,
      builder: (sheet) => StatefulBuilder(
        builder: (context, refresh) => ListView(padding: EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 18, AppPagePadding.defaultHorizontal, 18), children: [
          AppBottomSheet.header(title: tr('Mark Attendance'), onClose: () => Navigator.pop(sheet), padding: EdgeInsets.zero),
          const SizedBox(height: AppBottomSheet.fieldVerticalGap), DropdownButtonFormField<int>(value: staffId, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: tr('Staff Member'),)), items: _staff.map((s) => DropdownMenuItem(value: s['id'] as int, child: Text(s['name'].toString()))).toList(), onChanged: (v) { if (v != null) refresh(() => staffId = v); }),
          const SizedBox(height: AppBottomSheet.fieldVerticalGap), DropdownButtonFormField<String>(value: status, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: tr('Status'),)), items: ['Present','Absent','Late','Leave','Half Day'].map((s) => DropdownMenuItem(value: s, child: Text(tr(s)))).toList(), onChanged: (v) { if (v != null) refresh(() => status = v); }),
          const SizedBox(height: AppBottomSheet.fieldVerticalGap), ListTile(contentPadding: EdgeInsets.zero, title: Text(tr('Date')), subtitle: Text(DateFormat.yMMMd().format(date)), trailing: const Icon(Icons.calendar_month), onTap: () async { final d = await showDatePicker(context: context, initialDate: date, firstDate: DateTime(2000), lastDate: DateTime(2100)); if (d != null) refresh(() => date = d); }),
          const SizedBox(height: AppBottomSheet.fieldVerticalGap),
          TextField(controller: note, maxLines: 2, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: tr('Notes (optional)'),), multiline: true)),
          const SizedBox(height: 20), FilledButton(onPressed: () async { try { await StaffService.saveAttendance(staffId: staffId, date: date, status: status, note: note.text);  if (sheet.mounted) Navigator.pop(sheet); await _load(); } catch (e) { _message(e.toString()); } }, child: Text(tr('Save Attendance'))),
        ]),
      ),
    );
    note.dispose();
  }

  Widget _compactRecordCard({
    required IconData icon,
    required String title,
    required String subtitle,
    Widget? trailing,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(top: 5, bottom: 4),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 22, color: colors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 8),
              trailing,
            ],
          ],
        ),
      ),
    );
  }

  String _staffName(int id) { final rows = _staff.where((s) => s['id'] == id).toList(); return rows.isEmpty ? tr('Staff member') : rows.first['name'].toString(); }
  Widget _empty(String label) => Center(child: Padding(padding: const EdgeInsets.all(28), child: Text(tr(label), textAlign: TextAlign.center)));
  List<Map<String, dynamic>> get _filteredStaff {
    final q = _staffSearch.trim().toLowerCase();
    if (q.isEmpty) return _staff;
    return _staff.where((s) => [s['name'], s['role'], s['phone'], s['notes']]
      .any((v) => (v?.toString() ?? '').toLowerCase().contains(q))).toList();
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: _searchVisible && _tabs.index == 0
        ? TextField(autofocus: true, onChanged: (v) => setState(() => _staffSearch = v),
            decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(hintText: tr('Search staff'), hintStyle: TextStyle(color: Theme.of(context).hintColor))))
        : Text(tr('Staff Manager')),
      actions: [
        AnimatedBuilder(animation: _tabs, builder: (context, _) => Row(mainAxisSize: MainAxisSize.min, children: [
          if (_tabs.index == 0) IconButton(
            tooltip: tr('Search staff'), icon: Icon(_searchVisible ? Icons.close_rounded : Icons.search_rounded),
            onPressed: () => setState(() { _searchVisible = !_searchVisible; if (!_searchVisible) _staffSearch = ''; }),
          ),
          IconButton(
            tooltip: tr(_tabs.index == 0 ? 'Add Staff' : _tabs.index == 1 ? 'Pay Salary' : 'Mark Attendance'),
            icon: Icon(_tabs.index == 0 ? Icons.person_add_alt_1_rounded : _tabs.index == 1 ? Icons.payments_outlined : Icons.event_available_outlined),
            onPressed: () { if (_tabs.index == 0) { _form(); } else if (_tabs.index == 1) { _salaryForm(); } else { _attendanceForm(); } },
          ),
        ])),
      ],
      bottom: TabBar(controller: _tabs, tabs: [Tab(text: tr('Staff')), Tab(text: tr('Salary')), Tab(text: tr('Attendance'))]),
    ),
    body: _loading ? const Center(child: CircularProgressIndicator()) : TabBarView(controller: _tabs, children: [
      _filteredStaff.isEmpty ? _empty(_staff.isEmpty ? 'No staff added yet' : 'No matching staff found') : ListView.builder(padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 0, AppPagePadding.defaultHorizontal, 16), itemCount: _filteredStaff.length, itemBuilder: (context, i) { final s = _filteredStaff[i]; return _compactRecordCard(
        icon: Icons.person_outline_rounded,
        title: s['name'].toString(),
        subtitle: [s['role'], s['phone']].where((v) => v != null && v.toString().isNotEmpty).join(' • '),
        trailing: PopupMenuButton<String>(
          onSelected: (v) async {
            if (v == 'edit') await _form(member: s);
            if (v == 'delete') {
              final yes = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
                title: Text(tr('Delete Staff?')),
                content: Text(tr('Delete this staff member and their salary and attendance history?')),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Cancel'))),
                  FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('Delete'))),
                ],
              ));
              if (yes == true) {
                try { await StaffService.deleteStaff(s['id'] as int); await _load(); }
                catch (e) { _message(e.toString()); }
              }
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(value: 'edit', child: Text(tr('Edit'))),
            PopupMenuItem(value: 'delete', child: Text(tr('Delete'))),
          ],
        ),
      ); }),
      _salaries.isEmpty ? _empty('No salary payments yet') : ListView.builder(padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 0, AppPagePadding.defaultHorizontal, 16), itemCount: _salaries.length, itemBuilder: (context, i) { final s = _salaries[i]; return _compactRecordCard(icon: Icons.payments_outlined, title: _staffName(s['staff_id'] as int), subtitle: DateFormat.yMMMd().format(DateTime.parse(s['paid_at'].toString())), trailing: Text(s['amount'].toString(), style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700))); }),
      _attendance.isEmpty ? _empty('No attendance records yet') : ListView.builder(padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 0, AppPagePadding.defaultHorizontal, 16), itemCount: _attendance.length, itemBuilder: (context, i) { final a = _attendance[i]; return _compactRecordCard(icon: Icons.event_available_outlined, title: _staffName(a['staff_id'] as int), subtitle: DateFormat.yMMMd().format(DateTime.parse(a['attendance_date'].toString())), trailing: Chip(label: Text(tr(a['status'].toString())))); }),
    ]),
  );
}
