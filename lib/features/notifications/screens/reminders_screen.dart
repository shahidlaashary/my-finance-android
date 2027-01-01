import 'package:flutter/material.dart' hide BottomSheet;
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:intl/intl.dart';
import 'package:my_finance/features/notifications/services/reminder_service.dart';
import 'package:my_finance/modules/finance/screens/whatsapp_message_template_settings_screen.dart';

/// Saved reminders ko list, refresh aur manage karne wali screen.
class RemindersScreen extends StatefulWidget {
  const RemindersScreen({super.key});

  @override
  State<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends State<RemindersScreen> {
  final _service = ReminderService.instance;
  List<Map<String, dynamic>> _items = [];
  bool _loading = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    AppRefreshController.revision.addListener(_onAppDataChanged);
    _load();
  }

  /// App ke kisi module mein data update ho to reminders dobara load karta hai.
  void _onAppDataChanged() {
    if (mounted) _load();
  }

  @override
  void dispose() {
    AppRefreshController.revision.removeListener(_onAppDataChanged);
    super.dispose();
  }

  /// Reminder service se latest reminders hasil karta hai.
  Future<void> _load() async {
    try {
      await _service.initialize();
      final items = await _service.getReminders();
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      _message('Reminders load nahi ho sake: $error');
    }
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _addReminder() async {
    final formKey = GlobalKey<FormState>();
    final title = TextEditingController();
    final note = TextEditingController();
    DateTime selectedDate = DateTime.now().add(const Duration(hours: 1));
    TimeOfDay selectedTime = TimeOfDay.fromDateTime(selectedDate);
    String category = 'Personal';
    final result = await BottomSheet.show<bool>(
      context: context,
      useSharedSurface: true,
      title: appText(context, 'New Reminder', 'نئی یاددہانی'),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: const EdgeInsets.all(18),
          child: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: BottomSheet.fieldVerticalGap),
                  BottomSheet.validatedTextFormField(context: context,
                    controller: title,
                    autofocus: true,
                    decoration: BottomSheet.fieldDecoration(context, InputDecoration(
                      labelText: appText(context, 'Reminder title', 'یاددہانی کا عنوان'),
                    )),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? appText(context, 'Title is required', 'عنوان درج کرنا ضروری ہے')
                        : null,
                  ),
                  const SizedBox(height: BottomSheet.fieldVerticalGap),
                  TextFormField(
                    controller: note,
                    maxLines: 2,
                    decoration: BottomSheet.fieldDecoration(context, InputDecoration(
                      labelText: appText(context, 'Notes (optional)', 'نوٹس (اختیاری)'),
                    ), multiline: true),
                  ),
                  const SizedBox(height: BottomSheet.fieldVerticalGap),
                  DropdownButtonFormField<String>(
                    value: category,
                    decoration: BottomSheet.fieldDecoration(context, InputDecoration(
                      labelText: appText(context, 'Reminder type', 'یاددہانی کی قسم'),
                    )),
                    items: const ['Personal', 'Bill payment', 'Loan payment',
                      'Budget review', 'Savings goal']
                        .map((value) => DropdownMenuItem(
                          value: value, child: Text(appText(context, value, value)),
                        )).toList(),
                    onChanged: (value) {
                      if (value != null) setSheetState(() => category = value);
                    },
                  ),
                  const SizedBox(height: 8),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.calendar_month_outlined),
                    title: Text(appText(context, 'Date', 'تاریخ')),
                    subtitle: Text(DateFormat('EEE, dd MMM yyyy').format(selectedDate)),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: selectedDate,
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(const Duration(days: 3650)),
                      );
                      if (picked != null) setSheetState(() => selectedDate = DateTime(
                        picked.year, picked.month, picked.day,
                        selectedTime.hour, selectedTime.minute,
                      ));
                    },
                  ),
                  const SizedBox(height: BottomSheet.fieldVerticalGap),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.access_time),
                    title: Text(appText(context, 'Time', 'وقت')),
                    subtitle: Text(selectedTime.format(context)),
                    onTap: () async {
                      final picked = await showTimePicker(
                        context: context, initialTime: selectedTime,
                      );
                      if (picked != null) setSheetState(() {
                        selectedTime = picked;
                        selectedDate = DateTime(selectedDate.year, selectedDate.month,
                          selectedDate.day, picked.hour, picked.minute);
                      });
                    },
                  ),
                  const SizedBox(height: BottomSheet.fieldVerticalGap),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () {
                        if (formKey.currentState!.validate()) {
                          Navigator.pop(sheetContext, true);
                        }
                      },
                      icon: const Icon(Icons.notifications_active_outlined),
                      label: Text(appText(context, 'Schedule Reminder', 'یاددہانی شیڈول کریں')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (result != true) {
      title.dispose();
      note.dispose();
      return;
    }
    final when = DateTime(selectedDate.year, selectedDate.month, selectedDate.day,
      selectedTime.hour, selectedTime.minute);
    setState(() => _saving = true);
    try {
      await _service.addReminder(
        title: title.text,
        note: note.text,
        when: when,
        category: category,
      );
      await _load();
      _message('Reminder scheduled successfully.');
    } catch (error) {
      _message('Reminder schedule nahi ho saka: $error');
    } finally {
      title.dispose();
      note.dispose();
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete(Map<String, dynamic> item) async {
    await _service.deleteReminder((item['id'] as num).toInt());
    await _load();
    _message('Reminder removed.');
  }

  Widget _buildWhatsAppMessageTile(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        leading: const Icon(Icons.chat_outlined),
        title: Text(
          appText(context, 'WhatsApp Message', 'واٹس ایپ پیغام'),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(appText(
          context,
          'Manage your English and Urdu payment reminder messages.',
          'ادائیگی کی یاددہانی کے انگریزی اور اردو پیغامات منظم کریں۔',
        )),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const WhatsAppMessageTemplateSettingsScreen(),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(appText(context, 'Notifications & Reminders', 'اطلاعات اور یاددہانیاں'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _saving ? null : _addReminder,
        icon: _saving
            ? const SizedBox(width: 18, height: 18,
                child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.add_alert),
        label: Text(appText(context, 'Add Reminder', 'یاددہانی شامل کریں')),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _items.isEmpty
                  ? ListView(
                      padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 16, AppPagePadding.defaultHorizontal, 100),
                      children: [
                      _buildWhatsAppMessageTile(context),
                      const SizedBox(height: 84),
                      Icon(Icons.notifications_none, size: 58, color: Theme.of(context).hintColor),
                      const SizedBox(height: BottomSheet.fieldVerticalGap),
                      Center(child: Text(appText(context, 'No reminders scheduled yet.', 'ابھی کوئی یاددہانی شیڈول نہیں کی گئی۔'))),
                      const SizedBox(height: 8),
                      Center(child: Text(appText(context, 'Add a reminder for bills, loans or savings goals.', 'بلوں، قرضوں یا بچت کے اہداف کے لیے یاددہانی شامل کریں۔'))),
                    ])
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 16, AppPagePadding.defaultHorizontal, 100),
                      itemCount: _items.length + 1,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        if (index == 0) return _buildWhatsAppMessageTile(context);
                        final item = _items[index - 1];
                        final when = DateTime.parse(item['when'] as String).toLocal();
                        final past = !when.isAfter(DateTime.now());
                        return Card(
                          child: ListTile(
                            leading: CircleAvatar(
                              child: Icon(past ? Icons.history : Icons.notifications_active_outlined),
                            ),
                            title: Text(item['title'] as String,
                                style: const TextStyle(fontWeight: FontWeight.w700)),
                            subtitle: Text(
                              '${item['category']} • ${DateFormat('dd MMM yyyy, hh:mm a').format(when)}'
                              '${(item['note'] as String).isEmpty ? '' : '\n${item['note']}'}',
                            ),
                            isThreeLine: (item['note'] as String).isNotEmpty,
                            trailing: IconButton(
                              tooltip: appText(context, 'Delete reminder', 'یاددہانی حذف کریں'),
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () => _delete(item),
                            ),
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}
