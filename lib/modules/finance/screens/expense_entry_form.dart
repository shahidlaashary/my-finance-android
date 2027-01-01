import 'package:flutter/material.dart' hide BottomSheet;
import 'package:my_finance/shared/widgets/local_attachment_preview_grid.dart';
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/core/theme/app_colors.dart';
import 'package:my_finance/modules/finance/utils/finance_icon_resolver.dart';
import 'package:my_finance/modules/finance/navigation/finance_navigation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:my_finance/core/preferences/general_preferences.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';

import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/finance/services/category_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'package:my_finance/core/files/attachment_service.dart';
import 'package:my_finance/modules/finance/services/transactions_service.dart';
import 'package:my_finance/modules/finance/screens/categories_management_screen.dart' show CategoriesPage;
import 'package:my_finance/modules/finance/models/recurring_transaction_model.dart';
import 'package:my_finance/modules/finance/services/recurring_transaction_service.dart';

/// Naya expense transaction enter aur save karne ka form.
class ExpenseEntryForm extends StatefulWidget {
  const ExpenseEntryForm({super.key});

  @override
  State<ExpenseEntryForm> createState() => _ExpenseEntryFormState();
}

class _ExpenseEntryFormState extends State<ExpenseEntryForm> {
  final formKey = GlobalKey<FormState>();

  final amountController = TextEditingController();
  final descriptionController = TextEditingController();
  final noteController = TextEditingController();

  final ImagePicker _imagePicker = ImagePicker();

  List<Map<String, dynamic>> wallets = [];
  List<Map<String, dynamic>> transactionCategories = [];

  int? selectedWalletId;

  DateTime selectedDate = DateTime.now();
  String selectedRecurring = 'None';
  final List<XFile> selectedNoteImages = [];
  final List<PlatformFile> selectedNotePdfs = [];

  bool saving = false;
  bool loading = false;

  String selectedCategory = '';
  String _dateFormat = 'dd/MM/yyyy';
  String _weekStart = 'Monday';


  @override
  void initState() {
    super.initState();
    AppRefreshController.revision.addListener(_onAppDataChanged);
    loadWallets();
  }

  void _onAppDataChanged() {
    if (mounted) loadWallets(preserveSelections: true);
  }

  @override
  void dispose() {
    AppRefreshController.revision.removeListener(_onAppDataChanged);
    amountController.dispose();
    descriptionController.dispose();
    noteController.dispose();
    super.dispose();
  }

  Future<void> loadWallets({bool preserveSelections = false}) async {
    final previousWalletId = selectedWalletId;
    final previousDate = selectedDate;
    final values = await Future.wait<dynamic>([
      SharedPreferences.getInstance(),
      GeneralPreferences.instance.rememberWallet,
      GeneralPreferences.instance.defaultDate,
      GeneralPreferences.instance.weekStart,
      WalletService.getWallets(),
      CategoryService.getActiveCategoryMaps('Expense'),
    ]);
    final prefs = values[0] as SharedPreferences;
    final rememberWallet = values[1] as bool;
    final defaultDate = values[2] as String;
    final weekStart = values[3] as String;
    final savedDate = prefs.getString('general_last_transaction_date');
    final result = values[4] as List<Map<String, dynamic>>;
    final categories = values[5] as List<Map<String, dynamic>>;

    if (!mounted) return;

    setState(() {
      wallets = result;
      transactionCategories = categories;
      loading = false;

      _dateFormat = prefs.getString('general_date_format') ?? 'dd/MM/yyyy';
      _weekStart = weekStart;
      if (preserveSelections) {
        selectedDate = previousDate;
      } else if (defaultDate == 'Last Selected Date' && savedDate != null) {
        selectedDate = DateTime.tryParse(savedDate) ?? DateTime.now();
      }
      if (wallets.isNotEmpty) {
        final savedWalletId = rememberWallet ? prefs.getInt('general_last_wallet_id') : null;
        final preferredWalletId = preserveSelections ? previousWalletId : savedWalletId;
        selectedWalletId = wallets.any((w) => w['id'] == preferredWalletId)
            ? preferredWalletId : wallets.first['id'] as int;
      }

      if (transactionCategories.isNotEmpty &&
          !transactionCategories.any(
            (category) => category['name'] == selectedCategory,
          )) {
        selectedCategory = transactionCategories.first['name'] as String;
      }
    });
  }

  Map<String, dynamic>? get selectedWallet {
    for (final wallet in wallets) {
      if (wallet['id'] == selectedWalletId) return wallet;
    }
    return null;
  }


  InputDecoration decoration(String label, {IconData? icon, bool multiline = false, bool shiftTextLeft = false}) {
    final base = InputDecoration(
      labelText: shiftTextLeft ? null : label,
      label: shiftTextLeft
          ? Transform.translate(
              offset: const Offset(8, 0),
              child: Text(label),
            )
          : null,
      prefixIcon: icon == null ? null : Icon(icon),
    );
    final shared = BottomSheet.fieldDecoration(context, base, multiline: multiline);
    if (!shiftTextLeft) return shared;
    final padding = shared.contentPadding as EdgeInsets? ?? BottomSheet.fieldContentPadding;
    return shared.copyWith(
      contentPadding: EdgeInsets.fromLTRB(
        (padding.left - 8).clamp(0.0, padding.left),
        padding.top,
        padding.right,
        padding.bottom,
      ),
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: selectedDate,
      locale: _weekStart == 'Sunday' ? const Locale('en', 'US') : const Locale('en', 'GB'),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );

    if (picked == null || !mounted) return;

    setState(() {
      selectedDate = DateTime(
        picked.year,
        picked.month,
        picked.day,
        selectedDate.hour,
        selectedDate.minute,
      );
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(selectedDate),
    );

    if (picked == null || !mounted) return;

    setState(() {
      selectedDate = DateTime(
        selectedDate.year,
        selectedDate.month,
        selectedDate.day,
        picked.hour,
        picked.minute,
      );
    });
  }

  Future<void> _showRecurringOptions() async {
    const options = ['None', 'Daily', 'Weekly', 'Monthly', 'Yearly'];

    final selected = await BottomSheet.show<String>(
      context: context,
      title: appText(context, "Recurring", "بار بار ہونے والا"),
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ...options.map(
            (option) => ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: AppPagePadding.defaultHorizontal),
              title: Text(option),
              trailing: selectedRecurring == option
                  ? Icon(Icons.check_circle, color: Theme.of(context).colorScheme.primary)
                  : Icon(Icons.circle_outlined, color: Theme.of(context).hintColor),
              onTap: () => Navigator.pop(sheetContext, option),
            ),
          ),
        ],
      ),
    );

    if (selected != null && mounted) {
      setState(() => selectedRecurring = selected);
    }
  }

  Widget _buildDateTimeRecurringBox() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border.all(color: Theme.of(context).colorScheme.outline),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 1,
            child: InkWell(
              onTap: _pickDate,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(appText(context, "Date", "تاریخ"), style: TextStyle(fontSize: 10, color: Theme.of(context).hintColor)),
                    SizedBox(height: 3),
                    Row(
                      children: [
                        const Icon(Icons.calendar_today_outlined, size: 15),
                        SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            DateFormat(_dateFormat).format(selectedDate),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          Container(width: 1, height: 30, color: Theme.of(context).dividerColor),
          Expanded(
            flex: 1,
            child: InkWell(
              onTap: _pickTime,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(appText(context, "Time", "وقت"), style: TextStyle(fontSize: 10, color: Theme.of(context).hintColor)),
                    SizedBox(height: 3),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.access_time_rounded, size: 15),
                        SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            DateFormat('h:mm a').format(selectedDate),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          Container(width: 1, height: 30, color: Theme.of(context).dividerColor),
          Expanded(
            flex: 1,
            child: InkWell(
              onTap: _showRecurringOptions,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(appText(context, "Recurring", "بار بار ہونے والا"), style: TextStyle(fontSize: 10, color: Theme.of(context).hintColor)),
                    SizedBox(height: 3),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        const Icon(Icons.repeat_rounded, size: 15),
                        SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            selectedRecurring,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _amountField() {
    return BottomSheet.validatedTextFormField(
      context: context,
      controller: amountController,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: decoration('Amount', icon: Icons.payments_outlined),
      textLeftShift: 8,
      validator: (value) {
        final amount = double.tryParse(value?.trim() ?? '');
        if (amount == null || !amount.isFinite || amount <= 0) {
          return 'Valid amount enter karein.';
        }
        return null;
      },
    );
  }

  Widget _walletField() {
    return DropdownButtonFormField<int>(
      value: selectedWalletId,
      isExpanded: true,
      decoration: decoration(
        'Wallet',
        icon: Icons.account_balance_wallet_outlined,
      ),
      items: wallets.map((wallet) => DropdownMenuItem<int>(
        value: wallet['id'] as int,
        child: Text(
          '${wallet['name']} (${wallet['currency']})',
          overflow: TextOverflow.ellipsis,
        ),
      )).toList(),
      onChanged: (value) => setState(() => selectedWalletId = value),
    );
  }


  Future<void> _manageCategories() async {
    await financeNavigator(context).push<void>(
      MaterialPageRoute(
        builder: (_) => CategoriesPage(initialType: 'Expense'),
      ),
    );

    if (!mounted) return;
    final categories = await CategoryService.getCategoryMaps(
      'Expense',
    );
    if (!mounted) return;

    setState(() {
      transactionCategories = categories;
      if (!categories.any(
        (category) => category['name'] == selectedCategory,
      )) {
        selectedCategory = categories.isEmpty
            ? ''
            : categories.first['name'] as String;
      }
    });
  }

  Widget _categoryField() {
    return DropdownButtonFormField<String>(
      value: transactionCategories.any(
        (category) => category['name'] == selectedCategory,
      ) ? selectedCategory : null,
      isExpanded: true,
      decoration: decoration('Category', icon: Icons.category_outlined).copyWith(
        suffixIcon: IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 32, height: 48),
          alignment: Alignment.centerRight,
          tooltip: appText(context, 'Manage Categories', 'زمرے منظم کریں'),
          icon: const Icon(Icons.tune_rounded),
          onPressed: _manageCategories,
        ),
      ),
      hint: Text(appText(context, 'Select Category', 'زمرہ منتخب کریں')),
      selectedItemBuilder: (context) {
        return transactionCategories.map((category) {
          final iconCode = category['icon'] as int;
          return Transform.translate(
            offset: const Offset(-8, 0),
            child: Row(
              children: [
                Icon(
                  FinanceIconResolver.fromCodePoint(iconCode),
                  size: 19,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    category['name'] as String,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          );
        }).toList();
      },
      items: transactionCategories.map((category) {
        final iconCode = category['icon'] as int;
        return DropdownMenuItem<String>(
          value: category['name'] as String,
          child: Row(
            children: [
              Icon(
                FinanceIconResolver.fromCodePoint(iconCode),
                size: 19,
                color: Theme.of(context).colorScheme.primary,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  category['name'] as String,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        );
      }).toList(),
      onChanged: (value) {
        if (value != null) setState(() => selectedCategory = value);
      },
    );
  }

  Widget _descriptionField() {
    return TextFormField(
      controller: descriptionController,
      maxLines: 1,
      decoration: decoration('Description', icon: Icons.description_outlined, shiftTextLeft: true),
    );
  }

  Widget _notesField() {
    return TextFormField(
      controller: noteController,
      maxLines: 2,
      decoration: decoration('Notes', icon: Icons.notes_rounded, multiline: true, shiftTextLeft: true).copyWith(
        suffixIcon: PopupMenuButton<String>(
          tooltip: appText(context, 'Add attachment', 'منسلک فائل شامل کریں'),
          icon: Icon(Icons.attach_file_rounded, color: Theme.of(context).colorScheme.primary),
          onSelected: (value) {
            if (value == 'camera') {
              _pickNoteImage(ImageSource.camera);
            } else if (value == 'gallery') {
              _pickNoteImage(ImageSource.gallery);
            } else if (value == 'pdf') {
              _pickNotePdfs();
            }
          },
          itemBuilder: (context) => [
            PopupMenuItem(value: 'camera', child: Text(appText(context, 'Camera', 'کیمرہ'))),
            PopupMenuItem(value: 'gallery', child: Text(appText(context, 'Gallery', 'گیلری'))),
            PopupMenuItem(value: 'pdf', child: Text(appText(context, 'Add PDFs', 'PDF فائلیں شامل کریں'))),
          ],
        ),
      ),
    );
  }

  Future<void> _pickNoteImage(ImageSource source) async {
    try {
      if (source == ImageSource.gallery) {
        final pickedImages = await _imagePicker.pickMultiImage(imageQuality: 85);
        if (pickedImages.isNotEmpty && mounted) {
          setState(() => selectedNoteImages.addAll(pickedImages));
        }
      } else {
        final picked = await _imagePicker.pickImage(source: source, imageQuality: 85);
        if (picked != null && mounted) {
          setState(() => selectedNoteImages.add(picked));
        }
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${appText(context, 'Image could not be selected', 'تصویر منتخب نہیں ہو سکی')}: $e')),
      );
    }
  }

  Future<void> _pickNotePdfs() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
        allowMultiple: true,
      );
      if (result != null && mounted) {
        setState(() => selectedNotePdfs.addAll(result.files.where((file) => file.path != null)));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${appText(context, 'PDF could not be selected', 'PDF منتخب نہیں ہو سکی')}: $e')),
      );
    }
  }



  DateTime _nextRecurringDate(DateTime date, String frequency) {
    final current = DateTime(date.year, date.month, date.day);
    switch (frequency.toLowerCase()) {
      case 'daily': return current.add(const Duration(days: 1));
      case 'weekly': return current.add(const Duration(days: 7));
      case 'monthly':
        final next = DateTime(current.year, current.month + 1, 1);
        final last = DateTime(next.year, next.month + 1, 0).day;
        return DateTime(next.year, next.month, current.day > last ? last : current.day);
      case 'yearly':
        final year = current.year + 1;
        final last = DateTime(year, current.month + 1, 0).day;
        return DateTime(year, current.month, current.day > last ? last : current.day);
      default: return current;
    }
  }

  Future<void> _createRecurringSchedule({
    required double amount,
  }) async {
    if (selectedRecurring == 'None') return;
    final type = 'expense';
    final frequency = selectedRecurring.toLowerCase();
    final title = selectedCategory.trim().isNotEmpty
        ? selectedCategory.trim()
        : noteController.text.trim().isNotEmpty
            ? noteController.text.trim()
            : 'Recurring Expense';
    final schedule = RecurringTransactionModel(
      title: title,
      type: type,
      amount: amount,
      transferFee: 0,
      walletId: selectedWalletId!,
      toWalletId: null,
      category: selectedCategory,
      note: noteController.text.trim(),
      frequency: frequency,
      startDate: selectedDate,
      nextRunDate: _nextRecurringDate(selectedDate, frequency),
      isActive: true,
      createdAt: DateTime.now(),
    );
    await RecurringTransactionService().addRecurringTransaction(schedule);
  }

  Future<void> save() => _saveTransaction();

  Future<void> _saveTransaction() async {
    if (!formKey.currentState!.validate()) return;

    final amount = double.tryParse(amountController.text.trim());
    if (amount == null || !amount.isFinite || amount <= 0) return;

    if (selectedWalletId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appText(context, "Select a wallet.", "والٹ منتخب کریں۔"))),
      );
      return;
    }


    setState(() => saving = true);

    try {
      final preferences = await SharedPreferences.getInstance();
      if (await GeneralPreferences.instance.rememberWallet) {
        await preferences.setInt('general_last_wallet_id', selectedWalletId!);
      }
      await preferences.setString('general_last_transaction_date', selectedDate.toIso8601String());
      if (await GeneralPreferences.instance.hapticFeedback) {
        await HapticFeedback.selectionClick();
      }
      final transactionId = await TransactionsService.addTransaction(
        type: 'Expense',
        amount: amount,
        walletId: selectedWalletId!,
        toWalletId: null,
        toAmount: null,
        transferFee: 0,
        category: selectedCategory,
        note: noteController.text.trim(),
        description: descriptionController.text.trim(),
        date: selectedDate.toIso8601String(),
      );

      String? scheduleWarning;
      if (selectedRecurring != 'None') {
        try {
          await _createRecurringSchedule(
            amount: amount,
          );
        } catch (e) {
          scheduleWarning = e.toString().replaceFirst('Exception: ', '');
        }
      }

      String? attachmentWarning;
      final selectedAttachments = <({String path, String name})>[];
      for (final image in selectedNoteImages) {
        selectedAttachments.add((path: image.path, name: image.name));
      }
      for (final pdf in selectedNotePdfs) {
        if (pdf.path != null) selectedAttachments.add((path: pdf.path!, name: pdf.name));
      }
      for (final attachment in selectedAttachments) {
        try {
          await AttachmentService.addAttachment(
            ownerType: AttachmentOwnerTypes.transaction,
            ownerId: transactionId,
            sourcePath: attachment.path,
            originalFileName: attachment.name,
          );
        } catch (e) {
          attachmentWarning ??= e.toString().replaceFirst('Exception: ', '');
        }
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            scheduleWarning == null
                ? (attachmentWarning == null
                    ? 'Transaction successfully saved.'
                    : 'Transaction saved, but an attachment could not be added: $attachmentWarning')
                : (attachmentWarning == null
                    ? 'Transaction saved, but recurring schedule could not be created: $scheduleWarning'
                    : 'Transaction saved. Attachment and recurring schedule warnings: $attachmentWarning; $scheduleWarning'),
          ),
        ),
      );

      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
        ),
      );

      setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accentColor = AppColors.expenseOf(context);

    if (loading) {
      return Center(child: CircularProgressIndicator());
    }
    if (wallets.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(appText(context, "Add a wallet first.", "پہلے ایک والٹ شامل کریں۔")),
        ),
      );
    }

    return Form(
      key: formKey,
      child: AppBottomSheetScrollView(
        primary: false,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildDateTimeRecurringBox(),
            SizedBox(height: BottomSheet.fieldVerticalGap),
            _amountField(),
            SizedBox(height: BottomSheet.fieldVerticalGap),
            _descriptionField(),
            SizedBox(height: BottomSheet.fieldVerticalGap),
            _walletField(),
            SizedBox(height: BottomSheet.fieldVerticalGap),
            _categoryField(),
            SizedBox(height: BottomSheet.fieldVerticalGap),
            _notesField(),
              LocalAttachmentPreviewGrid(
        images: selectedNoteImages,
        pdfs: selectedNotePdfs,
        onRemoveImage: (index) => setState(() => selectedNoteImages.removeAt(index)),
        onRemovePdf: (index) => setState(() => selectedNotePdfs.removeAt(index)),
      ),
            SizedBox(height: 20),
            FilledButton(
              onPressed: saving ? null : save,
              style: FilledButton.styleFrom(
                backgroundColor: accentColor,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: saving
                  ? SizedBox(
                      height: 21,
                      width: 21,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : Text(appText(context, "Save Transaction", "لین دین محفوظ کریں"),
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
