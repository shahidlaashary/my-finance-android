import 'package:flutter/material.dart' hide BottomSheet;
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:my_finance/core/preferences/general_preferences.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/shared/widgets/shared_app_bar_actions.dart';
import 'package:intl/intl.dart';
import 'package:my_finance/modules/finance/models/budgets_model.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'package:my_finance/modules/finance/services/budgets_service.dart';
import 'package:my_finance/modules/finance/services/category_service.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/files/attachment_service.dart';
/// Budget limits, spending progress aur budget alerts ki screen hai.
class BudgetsScreen extends StatefulWidget {
  const BudgetsScreen({super.key});
  @override
  State<BudgetsScreen> createState() => _BudgetsScreenState();
}
class _BudgetsScreenState extends State<BudgetsScreen> {
  final NumberFormat _format = NumberFormat('#,##0.00');
  List<BudgetsModel> _budgets = [];
  List<Map<String, dynamic>> _categories = [];
  List<String> _currencies = ['PKR'];
  bool _loading = true;
  bool _refreshInProgress = false;
  bool _refreshPending = false;
  bool _hideBalances = false;
  String _filter = 'All';
  final Map<int, bool> _budgetLimitReached = {};
  bool _hasBudgetSnapshot = false;
  String _money(double amount) => _hideBalances ? '••••••' : _format.format(amount);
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

  Future<void> _loadData({bool showLoading = true}) async {
    if (showLoading && mounted) setState(() => _loading = true);
    try {
      final hideBalances = await GeneralPreferences.instance.hideBalances;
      final budgets = await BudgetsService.getBudgets();
      final categoryItems = await CategoryService.getCategories('expense');
      final categories = categoryItems.map((item) => {'name': item.name}).toList();
      final wallets = await WalletService.getWallets(includeArchived: true);
      final currencies = wallets
          .map((e) => e['currency']?.toString() ?? 'PKR')
          .toSet()
          .toList();
      if (!mounted) return;
      final newlyExceeded = <int>[];
      for (final budget in budgets) {
        final id = budget.id;
        if (id == null) continue;
        final reached = budget.limitAmount > 0 && budget.spentAmount >= budget.limitAmount;
        if (_hasBudgetSnapshot && reached && _budgetLimitReached[id] != true) {
          newlyExceeded.add(id);
        }
        _budgetLimitReached[id] = reached;
      }
      _hasBudgetSnapshot = true;
      setState(() {
        _hideBalances = hideBalances;
        _budgets = budgets;
        _categories = categories;
        _currencies = currencies.isEmpty ? ['PKR'] : currencies;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      if (showLoading) _message('Error loading budgets: $e');
    }
  }
  String _categoryName(String? name) => name == null || name.isEmpty ? 'All Categories' : name;
  Future<void> _showBudgetDialog({BudgetsModel? budget}) async {
    final formKey = GlobalKey<FormState>();
    final nameController = TextEditingController(text: budget?.name ?? '');
    final amountController = TextEditingController(text: budget?.limitAmount.toString() ?? '');
    final notesController = TextEditingController(text: budget?.notes ?? '');
    String? category = budget?.category;
    String currency = budget?.currency ?? _currencies.first;
    String period = budget?.period ?? 'Monthly';
    int? attachmentBudgetId = budget?.id;
    final List<PlatformFile> pendingPdfs = [];
    String? pendingImagePath;
    String? pendingImageName;
    DateTime startDate = budget == null ? DateTime(DateTime.now().year, DateTime.now().month, 1) : budget.startDate;
    DateTime endDate = budget == null ? DateTime(DateTime.now().year, DateTime.now().month + 1, 0) : budget.endDate;
    InputDecoration decoration(String label, IconData icon, {bool multiline = false}) => BottomSheet.fieldDecoration(context, InputDecoration(labelText: label, prefixIcon: Icon(icon, size: 19),), multiline: multiline);

    Future<void> pickBudgetAttachment(String type, StateSetter setSheetState) async {
      if (type == 'camera' || type == 'gallery') {
        final file = await ImagePicker().pickImage(
          source: type == 'camera' ? ImageSource.camera : ImageSource.gallery,
          imageQuality: 85,
        );
        if (file != null) {
          setSheetState(() {
            pendingImagePath = file.path;
            pendingImageName = file.name;
          });
        }
        return;
      }
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
        allowMultiple: true,
      );
      if (result != null) {
        setSheetState(() => pendingPdfs.addAll(result.files.where((file) => file.path != null)));
      }
    }

    Future<int> saveBudgetAttachments(int budgetId) async {
      var failed = 0;
      if (pendingImagePath != null) {
        try {
          await AttachmentService.addAttachment(
            ownerType: 'budget', ownerId: budgetId,
            sourcePath: pendingImagePath!, originalFileName: pendingImageName,
          );
        } catch (_) { failed++; }
      }
      for (final file in pendingPdfs) {
        try {
          await AttachmentService.addAttachment(
            ownerType: 'budget', ownerId: budgetId,
            sourcePath: file.path!, originalFileName: file.name,
          );
        } catch (_) { failed++; }
      }
      return failed;
    }

    await BottomSheet.show<void>(
      context: context,
      title: budget == null
          ? appText(context, 'Create Budget', 'بجٹ بنائیں')
          : appText(context, 'Edit Budget', 'بجٹ میں ترمیم کریں'),
      builder: (sheetContext) => StatefulBuilder(builder: (context, setSheetState) {
        return Padding(padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 10, AppPagePadding.defaultHorizontal, 12), child: Form(key: formKey, child: AppBottomSheetScrollView(primary: false,
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  BottomSheet.validatedTextFormField(context: context,controller: nameController, decoration: decoration('Budget Name', Icons.pie_chart_outline),
                    validator: (v) => v == null || v.trim().isEmpty ? appText(context, 'Enter budget name', 'بجٹ کا نام درج کریں') : null),
                  SizedBox(height: BottomSheet.fieldVerticalGap),
                  Row(children: [
                    Expanded(child: BottomSheet.validatedTextFormField(context: context,
                      controller: amountController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: decoration('Budget Limit', Icons.currency_exchange),
                      validator: (v) { final n = double.tryParse(v ?? ''); return n == null || !n.isFinite || n <= 0 ? 'Enter a valid budget amount' : null; },
                    )),
                    SizedBox(width: BottomSheet.fieldHorizontalGap),
                    Expanded(child: DropdownButtonFormField<String>(
                      value: currency, isExpanded: true,
                      decoration: decoration('Currency', Icons.payments_outlined),
                      items: _currencies.map((v) => DropdownMenuItem(value: v, child: Text(appText(context, v, v)))).toList(),
                      onChanged: (v) { if (v != null) setSheetState(() => currency = v); },
                    )),
                  ]),
                  SizedBox(height: BottomSheet.fieldVerticalGap),
                  Row(children: [
                    Expanded(child: DropdownButtonFormField<String?>(
                      value: category, isExpanded: true,
                      decoration: decoration('Category', Icons.category_outlined),
                      items: [DropdownMenuItem<String?>(value: null, child: Text(appText(context, 'All Categories', 'تمام زمرے'))),
                        ..._categories.map((c) => DropdownMenuItem<String?>(value: c['name'].toString(), child: Text(c['name'].toString(), overflow: TextOverflow.ellipsis)))],
                      onChanged: (v) => setSheetState(() => category = v),
                    )),
                    SizedBox(width: BottomSheet.fieldHorizontalGap),
                    Expanded(child: DropdownButtonFormField<String>(
                      value: period, isExpanded: true,
                      decoration: decoration('Budget Period', Icons.calendar_view_month),
                      items: ['Daily','Weekly','Monthly','Yearly','Custom'].map((v) => DropdownMenuItem(value: v, child: Text(appText(context, v, v)))).toList(),
                      onChanged: (v) { if (v != null) setSheetState(() => period = v); },
                    )),
                  ]),
                  SizedBox(height: BottomSheet.fieldVerticalGap),
                  Row(children: [
                    Expanded(child: InkWell(
                      borderRadius: BorderRadius.circular(BottomSheet.fieldRadius),
                      onTap: () async {
                        final v = await showDatePicker(context: context, initialDate: startDate, firstDate: DateTime(2000), lastDate: DateTime(2100));
                        if (v != null) setSheetState(() { startDate = v; if (endDate.isBefore(startDate)) endDate = startDate; });
                      },
                      child: Container(
                        height: BottomSheet.fieldHeight,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          border: Border.all(color: Theme.of(context).colorScheme.outline, width: 1),
                          borderRadius: BorderRadius.circular(BottomSheet.fieldRadius),
                        ),
                        child: Row(children: [
                          Icon(Icons.calendar_month, color: Theme.of(context).colorScheme.primary, size: 18),
                          SizedBox(width: 8),
                          Expanded(child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(appText(context, "Start Date", "آغاز کی تاریخ"), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                              Text(DateFormat('dd MMM yyyy').format(startDate), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.primary)),
                            ],
                          )),
                        ]),
                      ),
                    )),
                    SizedBox(width: BottomSheet.fieldHorizontalGap),
                    Expanded(child: InkWell(
                      borderRadius: BorderRadius.circular(BottomSheet.fieldRadius),
                      onTap: () async {
                        final v = await showDatePicker(context: context, initialDate: endDate, firstDate: startDate, lastDate: DateTime(2100));
                        if (v != null) setSheetState(() => endDate = v);
                      },
                      child: Container(
                        height: BottomSheet.fieldHeight,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          border: Border.all(color: Theme.of(context).colorScheme.outline, width: 1),
                          borderRadius: BorderRadius.circular(BottomSheet.fieldRadius),
                        ),
                        child: Row(children: [
                          Icon(Icons.event, color: Theme.of(context).colorScheme.primary, size: 18),
                          SizedBox(width: 8),
                          Expanded(child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(appText(context, "End Date", "اختتامی تاریخ"), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                              Text(DateFormat('dd MMM yyyy').format(endDate), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.primary)),
                            ],
                          )),
                        ]),
                      ),
                    )),
                  ]),
                  const SizedBox(height: BottomSheet.fieldVerticalGap),
                  TextFormField(
                    controller: notesController,
                    maxLines: 2,
                    decoration: decoration('Notes', Icons.notes_outlined, multiline: true).copyWith(
                      suffixIcon: PopupMenuButton<String>(
                        tooltip: appText(context, 'Add attachment', 'منسلک فائل شامل کریں'),
                        icon: Icon(Icons.attach_file_rounded, color: Theme.of(context).colorScheme.primary),
                        onSelected: (value) => pickBudgetAttachment(value, setSheetState),
                        itemBuilder: (context) => [
                          PopupMenuItem(value: 'camera', child: Text(appText(context, 'Camera', 'کیمرہ'))),
                          PopupMenuItem(value: 'gallery', child: Text(appText(context, 'Gallery', 'گیلری'))),
                          PopupMenuItem(value: 'pdf', child: Text(appText(context, 'Add PDFs', 'PDF فائلیں شامل کریں'))),
                        ],
                      ),
                    ),
                  ),
                  if (pendingImagePath != null || pendingPdfs.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        '${pendingImagePath == null ? '' : '1 image, '}${pendingPdfs.length} PDF(s)',
                        style: TextStyle(color: Theme.of(context).colorScheme.primary),
                      ),
                    ),
                  SizedBox(height: BottomSheet.fieldVerticalGap),
                  Row(children: [Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(sheetContext), child: Text(appText(context, 'Cancel', 'منسوخ کریں')))), SizedBox(width: BottomSheet.fieldHorizontalGap),
                    Expanded(child: ElevatedButton.icon(icon: Icon(Icons.check_rounded), label: Text(budget == null ? appText(context, 'Create Budget', 'بجٹ بنائیں') : appText(context, 'Update Budget', 'بجٹ اپ ڈیٹ کریں')),
                      style: ElevatedButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.primary, foregroundColor: Theme.of(context).colorScheme.onPrimary, padding: const EdgeInsets.symmetric(vertical: 13)),
                      onPressed: () async {
                        if (!formKey.currentState!.validate()) return;
                        if (endDate.isBefore(startDate)) { _message('End date cannot be before start date.'); return; }
                        try {
                          final model = BudgetsModel(id: attachmentBudgetId, name: nameController.text.trim(), category: category,
                            limitAmount: double.parse(amountController.text), spentAmount: budget?.spentAmount ?? 0, period: period,
                            startDate: startDate, endDate: endDate, currency: currency, notes: notesController.text.trim(), isActive: budget?.isActive ?? true, createdAt: budget?.createdAt ?? DateTime.now());
                          final isNewBudget = attachmentBudgetId == null;
                          if (isNewBudget) {
                            attachmentBudgetId = await BudgetsService.addBudget(model);
                          } else {
                            await BudgetsService.updateBudget(model);
                          }
                          final failedAttachments = await saveBudgetAttachments(attachmentBudgetId!);
                          if (!sheetContext.mounted) return;
                          Navigator.pop(sheetContext);
                          await _loadData(showLoading: false);
                          _message(
                            failedAttachments == 0
                                ? (isNewBudget ? 'Budget created successfully.' : 'Budget updated successfully.')
                                : '${isNewBudget ? 'Budget created' : 'Budget updated'}, but $failedAttachments attachment(s) could not be added.',
                          );
                        } catch (e) { _message('Error: $e'); }
                      }))]),
                ]))));;
      }),
    );
    nameController.dispose(); amountController.dispose(); notesController.dispose();
  }
  Future<void> _toggleBudget(BudgetsModel budget) async {
    if (budget.id == null) return;
    try {
      await BudgetsService.setBudgetStatus(
        budget.id!,
        !budget.isActive,
      );
      await _loadData(showLoading: false);
      _message(
        budget.isActive ? 'Budget paused.' : 'Budget activated.',
      );
    } catch (e) {
      _message('Error: $e');
    }
  }
  Future<void> _deleteBudget(BudgetsModel budget) async {
    if (budget.id == null) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(appText(context, 'Delete Budget', 'بجٹ حذف کریں')),
          content: Text(
            'Are you sure you want to delete "${budget.name}"?',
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
      await BudgetsService.deleteBudget(budget.id!);
      await _loadData(showLoading: false);
      _message('Budget deleted.');
    } catch (e) {
      _message('Error: $e');
    }
  }
  Widget _budgetCard(BudgetsModel budget, {bool isLast = false}) {
    final spent = budget.spentAmount;
    final limit = budget.limitAmount;
    final progress = limit <= 0
        ? 0.0
        : (spent / limit).clamp(0.0, 1.0);
    final exceeded = spent > limit;
    final remaining = limit - spent;
    final color = exceeded
        ? Theme.of(context).colorScheme.error
        : progress >= 0.8
            ? Theme.of(context).colorScheme.tertiary
            : Theme.of(context).colorScheme.secondary;
    return Card(
      margin: EdgeInsets.only(
        top: 6,
        bottom: isLast ? 4 : 6,
      ),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                  child: Icon(
                    Icons.pie_chart,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        budget.name,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '${budget.period} • ${_categoryName(budget.category)}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).hintColor,
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'edit') {
                      _showBudgetDialog(budget: budget);
                    } else if (value == 'toggle') {
                      _toggleBudget(budget);
                    } else if (value == 'delete') {
                      _deleteBudget(budget);
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'edit',
                      child: Text(appText(context, 'Edit Budget', 'بجٹ میں ترمیم کریں')),
                    ),
                    PopupMenuItem(
                      value: 'toggle',
                      child: Text(
                        budget.isActive ? 'Pause Budget' : 'Activate Budget',
                      ),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text(appText(context, 'Delete Budget', 'بجٹ حذف کریں')),
                    ),
                  ],
                ),
              ],
            ),
            SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Spent: ${budget.currency} ${_money(spent)}',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  'Limit: ${budget.currency} ${_money(limit)}',
                ),
              ],
            ),
            SizedBox(height: 9),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 7,
                backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                color: color,
              ),
            ),
            SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${(progress * 100).toStringAsFixed(1)}% used',
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  exceeded
                      ? 'Exceeded: ${budget.currency} ${_money(-remaining)}'
                      : 'Remaining: ${budget.currency} ${_money(remaining)}',
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            SizedBox(height: BottomSheet.fieldVerticalGap),
            Text(
              '${DateFormat('dd MMM yyyy').format(budget.startDate)}  —  ${DateFormat('dd MMM yyyy').format(budget.endDate)}',
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).hintColor,
              ),
            ),
            if (!budget.isActive)
              Padding(
                padding: EdgeInsets.only(top: 8),
                child: Chip(
                  label: Text(appText(context, 'Paused', 'روکا گیا')),
                  backgroundColor: Theme.of(context).colorScheme.tertiaryContainer,
                ),
              ),
          ],
        ),
      ),
    );
  }
  @override
  Widget build(BuildContext context) {
    final visibleBudgets = _budgets.where((budget) {
      if (_filter == 'Active') return budget.isActive;
      if (_filter == 'Paused') return !budget.isActive;
      return true;
    }).toList();
    return Scaffold(
      resizeToAvoidBottomInset: false,
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showBudgetDialog(),
        tooltip: appText(context, 'Create Budget', 'بجٹ بنائیں'),
        mini: true,
        child: const Icon(Icons.add_rounded),
      ),
            body: _loading
          ? Center(child: CircularProgressIndicator())
          : Column(
              children: [
                if (_budgets.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                    child: LayoutBuilder(
                    builder: (context, constraints) {
                      final segmentLabelWidth = (constraints.maxWidth - 24) / 3;
                      return SegmentedButton<String>(
                        showSelectedIcon: false,
                        style: ButtonStyle(
                          visualDensity: VisualDensity.compact,
                          padding: const WidgetStatePropertyAll(
                            EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                          ),
                          textStyle: const WidgetStatePropertyAll(
                            TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                        ),
                        segments: [
                          ButtonSegment(
                            value: 'All',
                            label: SizedBox(
                              width: segmentLabelWidth,
                              child: Center(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(appText(context, 'All', 'تمام'), maxLines: 1, softWrap: false),
                                ),
                              ),
                            ),
                          ),
                          ButtonSegment(
                            value: 'Active',
                            label: SizedBox(
                              width: segmentLabelWidth,
                              child: Center(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(appText(context, 'Active', 'فعال'), maxLines: 1, softWrap: false),
                                ),
                              ),
                            ),
                          ),
                          ButtonSegment(
                            value: 'Paused',
                            label: SizedBox(
                              width: segmentLabelWidth,
                              child: Center(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(appText(context, 'Paused', 'روکا گیا'), maxLines: 1, softWrap: false),
                                ),
                              ),
                            ),
                          ),
                        ],
                        selected: {_filter},
                        onSelectionChanged: (selection) {
                          setState(() {
                            _filter = selection.first;
                          });
                        },
                      );
                    },
                  ),
                  ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _loadData,
                    child: visibleBudgets.isEmpty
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
                                      Icon(Icons.pie_chart_outline, size: 48, color: Theme.of(context).colorScheme.primary),
                                      SizedBox(height: BottomSheet.fieldVerticalGap),
                                      Text(
                                        appText(context, "No budgets found.", "کوئی بجٹ نہیں ملا۔"),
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
                            padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 0, AppPagePadding.defaultHorizontal, 16),
                            children: visibleBudgets.asMap().entries
                                .map((entry) => _budgetCard(
                                      entry.value,
                                      isLast: entry.key == visibleBudgets.length - 1,
                                    ))
                                .toList(),
                          ),
                  ),
                ),
              ],
            ),
    );
  }
}
