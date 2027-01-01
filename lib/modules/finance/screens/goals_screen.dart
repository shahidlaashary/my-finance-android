import 'package:flutter/material.dart' hide BottomSheet;
import 'package:my_finance/shared/widgets/local_attachment_preview_grid.dart';
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:my_finance/core/preferences/general_preferences.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:intl/intl.dart';
import 'package:my_finance/modules/finance/models/goals_model.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'package:my_finance/modules/finance/services/goals_service.dart';
import 'package:my_finance/shared/widgets/attachment_section.dart';
import 'package:my_finance/core/files/attachment_service.dart';
import 'package:my_finance/core/localization/app_text.dart';
/// Savings goals create, update aur track karne ki screen.
class GoalsScreen extends StatefulWidget {
  const GoalsScreen({super.key});
  @override
  State<GoalsScreen> createState() => _GoalsScreenState();
}
class _GoalsScreenState extends State<GoalsScreen> {
  final NumberFormat _numberFormat = NumberFormat('#,##0.00');
  List<GoalsModel> _goals = [];
  List<Map<String, dynamic>> _wallets = [];
  bool _loading = false;
  bool _refreshInProgress = false;
  bool _refreshPending = false;
  bool _hideBalances = false;
  String _money(double amount) => _hideBalances ? '••••••' : _numberFormat.format(amount);
  @override
  void initState() {
    super.initState();
    GeneralPreferences.instance.revision.addListener(_onPreferencesChanged);
    AppRefreshController.revision.addListener(_onAppDataChanged);
    _loadData();
  }
  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }
  void _onAppDataChanged() {
    if (mounted) _refreshInBackground();
  }

  Future<void> _refreshInBackground() async {
    if (!mounted) return;
    if (_refreshInProgress) {
      _refreshPending = true;
      return;
    }
    _refreshInProgress = true;
    try {
      await _loadData(showLoading: false);
    } finally {
      _refreshInProgress = false;
      if (mounted && _refreshPending) {
        _refreshPending = false;
        _refreshInBackground();
      }
    }
  }

  void _onPreferencesChanged() async {
    final hidden = await GeneralPreferences.instance.hideBalances;
    if (mounted && hidden != _hideBalances) {
      setState(() => _hideBalances = hidden);
    }
  }

  @override
  void dispose() {
    GeneralPreferences.instance.revision.removeListener(_onPreferencesChanged);
    AppRefreshController.revision.removeListener(_onAppDataChanged);
    super.dispose();
  }

  Future<void> _loadData({bool showLoading = false}) async {
    if (mounted && showLoading) setState(() => _loading = true);
    try {
      final results = await Future.wait<dynamic>([
        GeneralPreferences.instance.hideBalances,
        WalletService.getWallets(orderBy: 'name ASC'),
        GoalsService.getGoals(),
      ]);
      final hideBalances = results[0] as bool;
      final wallets = results[1] as List<Map<String, dynamic>>;
      final goals = results[2] as List<GoalsModel>;
      if (!mounted) return;
      setState(() {
        _hideBalances = hideBalances;
        _wallets = wallets;
        _goals = goals;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      if (showLoading) _message('Error loading savings: $e');
    }
  }
  List<DropdownMenuItem<int?>> _walletItems() {
    return [
      DropdownMenuItem<int?>(
        value: null,
        child: Text(appText(context, "No linked wallet", "کوئی والٹ منسلک نہیں")),
      ),
      ..._wallets.map((wallet) {
        final id = wallet['id'] as int;
        final name = wallet['name'].toString();
        final currency = wallet['currency']?.toString() ?? 'PKR';
        return DropdownMenuItem<int?>(
          value: id,
          child: Text('$name ($currency)'),
        );
      }),
    ];
  }
  Future<void> _showGoalDialog({GoalsModel? goal}) async {
    final formKey = GlobalKey<FormState>();
    final nameController = TextEditingController(text: goal?.name ?? '');
    final targetController = TextEditingController(text: goal?.targetAmount.toString() ?? '');
    final notesController = TextEditingController(text: goal?.notes ?? '');
    DateTime startDate = goal?.startDate ?? goal?.createdAt ?? DateTime.now();
    DateTime targetDate = goal?.targetDate ?? DateTime.now().add(const Duration(days: 30));
    if (startDate.isAfter(targetDate)) {
      startDate = targetDate;
    }
    int? walletId = goal?.walletId;
    int? attachmentGoalId = goal?.id;
    final imagePicker = ImagePicker();
    final List<XFile> selectedNoteImages = [];
    final List<PlatformFile> selectedNotePdfs = [];

    Future<void> pickGoalAttachment(String type, StateSetter setSheetState) async {
      try {
        if (type == 'camera' || type == 'gallery') {
          if (type == 'gallery') {
            final images = await imagePicker.pickMultiImage(imageQuality: 85);
            if (images.isNotEmpty) setSheetState(() => selectedNoteImages.addAll(images));
          } else {
            final image = await imagePicker.pickImage(
              source: ImageSource.camera,
              imageQuality: 85,
            );
            if (image != null) setSheetState(() => selectedNoteImages.add(image));
          }
          return;
        }
        final result = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['pdf'],
          allowMultiple: true,
        );
        if (result != null) {
          setSheetState(() => selectedNotePdfs.addAll(
            result.files.where((file) => file.path != null),
          ));
        }
      } catch (e) {
        _message('Attachment could not be selected: $e');
      }
    }
    InputDecoration decoration(String label, IconData icon, {bool multiline = false}) => BottomSheet.fieldDecoration(context, InputDecoration(labelText: label, prefixIcon: Icon(icon, size: 19),), multiline: multiline);

    await BottomSheet.show<void>(
      context: context,
      title: goal == null
          ? appText(context, 'New Goal', 'نیا ہدف')
          : appText(context, 'Edit Goal', 'ہدف میں ترمیم کریں'),
      builder: (sheetContext) => StatefulBuilder(builder: (context, setSheetState) {
        return Padding(padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 10, AppPagePadding.defaultHorizontal, 12), child: Form(key: formKey, child: AppBottomSheetScrollView(primary: false, keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  BottomSheet.validatedTextFormField(context: context,controller: nameController, decoration: decoration('Goal Name', Icons.flag_outlined),
                    validator: (v) => v == null || v.trim().isEmpty ? appText(context, 'Enter goal name', 'ہدف کا نام درج کریں') : null),
                  SizedBox(height: BottomSheet.fieldVerticalGap),
                  Row(children: [
                    Expanded(child: BottomSheet.validatedTextFormField(context: context,
                      controller: targetController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: decoration('Target Amount', Icons.savings_outlined),
                      validator: (v) { final n = double.tryParse(v ?? ''); return n == null || !n.isFinite || n <= 0 ? appText(context, 'Enter a valid target amount', 'درست ہدف کی رقم درج کریں۔') : null; },
                    )),
                    SizedBox(width: BottomSheet.fieldHorizontalGap),
                    Expanded(child: DropdownButtonFormField<int?>(
                      value: walletId, isExpanded: true,
                      decoration: decoration('Linked Wallet', Icons.account_balance_wallet_outlined),
                      items: _walletItems(), onChanged: (v) => setSheetState(() => walletId = v),
                    )),
                  ]),
                  SizedBox(height: BottomSheet.fieldVerticalGap),
                  Row(children: [
                    Expanded(child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () async {
                        final v = await showDatePicker(
                          context: context,
                          initialDate: startDate,
                          firstDate: DateTime(2000),
                          lastDate: targetDate,
                        );
                        if (v != null) setSheetState(() => startDate = v);
                      },
                      child: InputDecorator(
                        decoration: decoration('Start Date', Icons.calendar_today_outlined),
                        child: Text(DateFormat('dd MMM yyyy').format(startDate),
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      ),
                    )),
                    SizedBox(width: BottomSheet.fieldHorizontalGap),
                    Expanded(child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () async {
                        final v = await showDatePicker(
                          context: context,
                          initialDate: targetDate,
                          firstDate: startDate,
                          lastDate: DateTime(2100),
                        );
                        if (v != null) setSheetState(() => targetDate = v);
                      },
                      child: InputDecorator(
                        decoration: decoration('Target Date', Icons.event_outlined),
                        child: Text(DateFormat('dd MMM yyyy').format(targetDate),
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      ),
                    )),
                  ]),
                  SizedBox(height: BottomSheet.fieldVerticalGap),
                  TextFormField(
                    controller: notesController,
                    maxLines: 2,
                    decoration: decoration('Notes (optional)', Icons.notes_outlined, multiline: true).copyWith(
                      suffixIcon: PopupMenuButton<String>(
                        tooltip: appText(context, 'Add attachment', 'منسلک فائل شامل کریں'),
                        icon: Icon(Icons.attach_file_rounded, color: Theme.of(context).colorScheme.primary),
                        onSelected: (value) => pickGoalAttachment(value, setSheetState),
                        itemBuilder: (context) => [
                          PopupMenuItem(value: 'camera', child: Text(appText(context, 'Camera', 'کیمرہ'))),
                          PopupMenuItem(value: 'gallery', child: Text(appText(context, 'Gallery', 'گیلری'))),
                          PopupMenuItem(value: 'pdf', child: Text(appText(context, 'Add PDFs', 'PDF فائلیں شامل کریں'))),
                        ],
                      ),
                    ),
                  ),
                  LocalAttachmentPreviewGrid(
                    images: selectedNoteImages,
                    pdfs: selectedNotePdfs,
                    onRemoveImage: (index) => setSheetState(() => selectedNoteImages.removeAt(index)),
                    onRemovePdf: (index) => setSheetState(() => selectedNotePdfs.removeAt(index)),
                  ),
                  if (goal != null) ...[
                    const SizedBox(height: 8),
                    AttachmentSection(ownerType: 'goal', ownerId: attachmentGoalId!),
                  ],
                  SizedBox(height: 16),
                  Row(children: [Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(sheetContext), child: Text(appText(context, 'Cancel', 'منسوخ کریں')))), SizedBox(width: BottomSheet.fieldHorizontalGap),
                    Expanded(child: ElevatedButton.icon(icon: Icon(Icons.check_rounded), label: Text(goal == null ? appText(context, 'Create Goal', 'ہدف بنائیں') : appText(context, 'Update Goal', 'ہدف اپ ڈیٹ کریں')),
                      style: ElevatedButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.primary, foregroundColor: Theme.of(context).colorScheme.onPrimary, padding: const EdgeInsets.symmetric(vertical: 13)),
                      onPressed: () async {
                        if (!formKey.currentState!.validate()) return;
                        if (startDate.isAfter(targetDate)) {
                          _message(appText(context, 'Start date cannot be after target date.', 'آغاز کی تاریخ ہدف کی تاریخ کے بعد نہیں ہو سکتی۔'));
                          return;
                        }
                        try {
                          final model = GoalsModel(id: attachmentGoalId, name: nameController.text.trim(), targetAmount: double.parse(targetController.text),
                            savedAmount: goal?.savedAmount ?? 0, startDate: startDate, targetDate: targetDate, walletId: walletId, notes: notesController.text.trim(),
                            isCompleted: goal?.isCompleted ?? false, createdAt: goal?.createdAt ?? DateTime.now());
                          if (attachmentGoalId == null) {
                            attachmentGoalId = await GoalsService.addGoal(model);
                          } else {
                            await GoalsService.updateGoal(model);
                          }
                          var failedAttachments = 0;
                          final selectedAttachments = <({String path, String name})>[
                            ...selectedNoteImages.map((image) => (path: image.path, name: image.name)),
                            ...selectedNotePdfs.where((pdf) => pdf.path != null).map(
                              (pdf) => (path: pdf.path!, name: pdf.name),
                            ),
                          ];
                          for (final attachment in selectedAttachments) {
                            try {
                              await AttachmentService.addAttachment(
                                ownerType: 'goal',
                                ownerId: attachmentGoalId!,
                                sourcePath: attachment.path,
                                originalFileName: attachment.name,
                              );
                            } catch (_) {
                              failedAttachments++;
                            }
                          }
                          if (failedAttachments > 0) {
                            _message('$failedAttachments attachment(s) could not be saved.');
                          }
                          if (!sheetContext.mounted) return;
                          Navigator.pop(sheetContext);
                          await _loadData(showLoading: false);
                          _message(goal == null ? appText(context, 'Savings goal created.', 'بچت کا ہدف بنا دیا گیا۔') : appText(context, 'Savings goal updated.', 'بچت کا ہدف اپ ڈیٹ ہو گیا۔'));
                        } catch (e) { _message('Error: $e'); }
                      }))]),
                ]))));
      }),
    );
    nameController.dispose(); targetController.dispose(); notesController.dispose();
  }
  Future<void> _showContributionDialog(
    GoalsModel goal,
  ) async {
    if (goal.id == null) return;
    if (goal.walletId == null) {
      _message(appText(context, 'Please edit this goal and select a linked wallet first.', 'پہلے اس ہدف میں ترمیم کریں اور منسلک والٹ منتخب کریں۔'));
      return;
    }
    final controller = TextEditingController();
    final amount = await showDialog<double>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(appText(context, 'Add Savings', 'بچت شامل کریں')),
          content: TextField(
            controller: controller,
            autofocus: true,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            decoration: BottomSheet.fieldDecoration(context, InputDecoration(
              labelText: appText(context, "Contribution Amount", "جمع کرانے کی رقم"),
            )),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(appText(context, 'Cancel', 'منسوخ کریں')),
            ),
            ElevatedButton(
              onPressed: () {
                final value = double.tryParse(controller.text);
                if (value == null || !value.isFinite || value <= 0) return;
                Navigator.pop(context, value);
              },
              child: Text(appText(context, 'Continue', 'جاری رکھیں')),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (amount == null) return;
    try {
      final wasCompleted = goal.savedAmount >= goal.targetAmount;
      await GoalsService.addContribution(
        goalId: goal.id!,
        walletId: goal.walletId!,
        amount: amount,
      );
      if (!wasCompleted && goal.savedAmount + amount >= goal.targetAmount) {
      } else {
      }
      await _loadData(showLoading: false);
      _message(appText(context, 'Savings contribution added.', 'بچت کی رقم شامل کر دی گئی۔'));
    } catch (e) {
      _message('Error adding savings: $e');
    }
  }
  Future<void> _withdraw(GoalsModel goal) async {
    if (goal.id == null) return;
    final controller = TextEditingController();
    final amount = await showDialog<double>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(appText(context, 'Withdraw Savings', 'بچت نکالیں')),
          content: TextField(
            controller: controller,
            autofocus: true,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            decoration: BottomSheet.fieldDecoration(context, InputDecoration(
              labelText: appText(context, "Withdrawal Amount", "نکالنے کی رقم"),
            )),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(appText(context, 'Cancel', 'منسوخ کریں')),
            ),
            ElevatedButton(
              onPressed: () {
                final value = double.tryParse(controller.text);
                if (value == null || !value.isFinite || value <= 0) return;
                Navigator.pop(context, value);
              },
              child: Text(appText(context, 'Withdraw', 'نکالیں')),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (amount == null) return;
    try {
      await GoalsService.withdraw(
        goalId: goal.id!,
        amount: amount,
      );
      await _loadData(showLoading: false);
      _message(appText(context, 'Withdrawal completed.', 'رقم نکالنے کا عمل مکمل ہو گیا۔'));
    } catch (e) {
      _message('Error withdrawing savings: $e');
    }
  }
  Future<void> _deleteGoal(GoalsModel goal) async {
    if (goal.id == null) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(appText(context, 'Delete Savings Goal', 'بچت کا ہدف حذف کریں')),
          content: Text(
            'Delete "${goal.name}" and its savings history?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(appText(context, 'Cancel', 'منسوخ کریں')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
              ),
              child: Text(appText(context, "Delete", "حذف کریں")),
            ),
          ],
        );
      },
    );
    if (confirm != true) return;
    try {
      await GoalsService.deleteGoal(goal.id!);
      await _loadData(showLoading: false);
      _message(appText(context, 'Savings goal deleted.', 'بچت کا ہدف حذف کر دیا گیا۔'));
    } catch (e) {
      _message('Error deleting goal: $e');
    }
  }
  Widget _goalCard(GoalsModel goal, {bool isLast = false}) {
    final progress = goal.targetAmount <= 0
        ? 0.0
        : (goal.savedAmount / goal.targetAmount).clamp(0.0, 1.0);
    final remaining =
        (goal.targetAmount - goal.savedAmount).clamp(0.0, double.infinity);
    final completed = goal.savedAmount >= goal.targetAmount;
    final targetDate = goal.targetDate ?? DateTime.now();
    final linkedWallet = _wallets.where(
      (wallet) => wallet['id'] == goal.walletId,
    );
    final walletLabel = linkedWallet.isEmpty
        ? 'No linked wallet'
        : '${linkedWallet.first['name']} '
            '(${linkedWallet.first['currency'] ?? 'PKR'})';
    final currency = linkedWallet.isEmpty
        ? 'Unassigned'
        : linkedWallet.first['currency']?.toString() ?? 'PKR';
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 19,
                  backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                  child: Icon(Icons.savings, color: Theme.of(context).colorScheme.primary, size: 20),
                ),
                SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        goal.name,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        '${DateFormat('dd MMM yyyy').format(goal.startDate ?? goal.createdAt ?? targetDate)}  →  ${DateFormat('dd MMM yyyy').format(targetDate)}',
                        style: TextStyle(
                          color: Theme.of(context).hintColor,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'edit') {
                      _showGoalDialog(goal: goal);
                    } else if (value == 'delete') {
                      _deleteGoal(goal);
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'edit',
                      child: Text(appText(context, 'Edit Goal', 'ہدف میں ترمیم کریں')),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text(appText(context, "Delete Goal", "ہدف حذف کریں")),
                    ),
                  ],
                ),
              ],
            ),
            SizedBox(height: 8),
            Text(
              'Wallet: $walletLabel',
              style: TextStyle(
                color: Theme.of(context).hintColor,
                fontSize: 12,
              ),
            ),
            SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(appText(context, 'Saved Amount', 'محفوظ شدہ رقم')),
                Text(
                  '${_money(goal.savedAmount)} $currency',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 10,
                backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                color: completed ? Theme.of(context).colorScheme.secondary : Theme.of(context).colorScheme.primary,
              ),
            ),
            SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('${(progress * 100).toStringAsFixed(1)}% ${appText(context, 'completed', 'مکمل')}'),
                Text('${appText(context, 'Target:', 'ہدف:')} ${_money(goal.targetAmount)} $currency'),
              ],
            ),
            SizedBox(height: 7),
            Text(
              completed
                  ? 'Goal completed!'
                  : 'Remaining: ${_money(remaining)} $currency',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: completed ? Theme.of(context).colorScheme.secondary : Theme.of(context).hintColor,
              ),
            ),
            if (goal.notes.isNotEmpty) ...[
              SizedBox(height: 8),
              Text(
                goal.notes,
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
            SizedBox(height: 9),
            Wrap(
              spacing: 7,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () => _showContributionDialog(goal),
                  icon: Icon(Icons.add),
                  label: Text(appText(context, 'Add Savings', 'بچت شامل کریں')),
                ),
                OutlinedButton.icon(
                  onPressed: () => _withdraw(goal),
                  icon: Icon(Icons.remove),
                  label: Text(appText(context, 'Withdraw', 'نکالیں')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showGoalDialog(),
        tooltip: appText(context, 'New Goal', 'نیا ہدف'),
        mini: true,
        child: const Icon(Icons.add_rounded),
      ),
            body: Padding(
          padding: AppPagePadding.horizontalInsets,
          child: _loading
          ? Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _loadData,
                    child: _goals.isEmpty
                        ? CustomScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            slivers: [
                              SliverFillRemaining(
                                hasScrollBody: false,
                                child: Padding(
                                  padding: const EdgeInsets.only(bottom: 16),
                                  child: Center(
                                    child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.savings_outlined, size: 48, color: Theme.of(context).colorScheme.primary),
                                      SizedBox(height: BottomSheet.fieldVerticalGap),
                                      Text(
                                        appText(context, "No savings goals yet.", "ابھی بچت کا کوئی ہدف موجود نہیں۔"),
                                        textAlign: TextAlign.center,
                                        style: TextStyle(fontWeight: FontWeight.w700),
                                      ),
                                    ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          )
                        : ListView(
                            padding: const EdgeInsets.only(bottom: 16),
                            children: _goals.asMap().entries
                                .map((entry) => _goalCard(
                                      entry.value,
                                      isLast: entry.key == _goals.length - 1,
                                    ))
                                .toList(),
                          ),
                  ),
                ),
              ],
            ),
        ),
    );
  }
}
