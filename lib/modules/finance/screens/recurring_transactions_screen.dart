import 'package:flutter/material.dart' hide BottomSheet;
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:my_finance/core/preferences/general_preferences.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/core/platform/platform_info.dart';

import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/finance/models/recurring_transaction_model.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'package:my_finance/modules/finance/services/recurring_transaction_service.dart';
import 'package:my_finance/modules/finance/services/category_service.dart';
import 'package:my_finance/shared/widgets/attachment_section.dart';
import 'package:my_finance/core/files/attachment_service.dart';

/// Scheduled income, expense aur transfer records manage karne ki screen.
class RecurringTransactionsScreen extends StatefulWidget {
  const RecurringTransactionsScreen({super.key});

  @override
  State<RecurringTransactionsScreen> createState() =>
      _RecurringTransactionsScreenState();
}

class _RecurringTransactionsScreenState
    extends State<RecurringTransactionsScreen> {
  final RecurringTransactionService _service =
      RecurringTransactionService();

  List<RecurringTransactionModel> _items = [];
  List<Map<String, dynamic>> _wallets = [];
  List<Map<String, dynamic>> _categories = [];

  bool _loading = true;
  bool _refreshInProgress = false;
  bool _refreshPending = false;
  bool _hideBalances = false;

  @override
  void initState() {
    super.initState();
    GeneralPreferences.instance.revision.addListener(_onPreferencesChanged);
    AppRefreshController.revision.addListener(_onAppDataChanged);
    _loadData();
  }

  void _onAppDataChanged() {
    if (mounted) _refreshInBackground();
  }

  Future<void> _refreshInBackground() async {
    if (!mounted) return;
    if (_refreshInProgress) { _refreshPending = true; return; }
    _refreshInProgress = true;
    try { await _loadData(showLoading: false); }
    finally {
      _refreshInProgress = false;
      if (mounted && _refreshPending) { _refreshPending = false; _refreshInBackground(); }
    }
  }

  void _onPreferencesChanged() async {
    final hidden = await GeneralPreferences.instance.hideBalances;
    if (mounted && hidden != _hideBalances) {
      setState(() => _hideBalances = hidden);
    }
  }

  Future<void> _loadData({bool showLoading = true}) async {
    try {
      final hideBalances = await GeneralPreferences.instance.hideBalances;
      final wallets = await WalletService.getWallets(orderBy: 'name ASC');

      final categoryItems = [
        ...await CategoryService.getCategories('income'),
        ...await CategoryService.getCategories('expense'),
      ];
      final categories = categoryItems
          .map((item) => {'name': item.name, 'type': item.type})
          .toList();

      final items = await _service.getRecurringTransactions();

      if (!mounted) return;

      setState(() {
        _hideBalances = hideBalances;
        _wallets = wallets;
        _categories = categories;
        _items = items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => _loading = false);

      if (showLoading) _showMessage('Data load error: $e', isError: true);
    }
  }

  String _money(double amount, String currency) {
    return '$currency ${_hideBalances ? '••••••' : amount.toStringAsFixed(2)}';
  }

  String _date(DateTime? value) {
    if (value == null) return 'Not set';

    return '${value.day.toString().padLeft(2, '0')}/'
        '${value.month.toString().padLeft(2, '0')}/'
        '${value.year}';
  }

  String _walletName(int? id) {
    if (id == null) return 'Unknown wallet';

    final matches = _wallets.where(
      (wallet) => wallet['id'] == id,
    );

    if (matches.isEmpty) return 'Unknown wallet';

    return matches.first['name'].toString();
  }

  String _currency(int? id) {
    if (id == null) return '';

    final matches = _wallets.where(
      (wallet) => wallet['id'] == id,
    );

    if (matches.isEmpty) return '';

    return (matches.first['currency'] ?? 'PKR').toString();
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
      ),
    );
  }

  Future<void> _toggleStatus(
    RecurringTransactionModel item,
  ) async {
    if (item.id == null) return;

    try {
      await _service.setRecurringTransactionStatus(
        item.id!,
        !item.isActive,
      );

      await _loadData(showLoading: false);
    } catch (e) {
      _showMessage('Status update failed: $e', isError: true);
    }
  }

  Future<void> _deleteItem(
    RecurringTransactionModel item,
  ) async {
    if (item.id == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(appText(context, "Delete Schedule", "Delete Schedule")),
        content: Text(appText(context, "Are you sure you want to delete this recurring schedule?", "Are you sure you want to delete this recurring schedule?"),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(appText(context, 'Cancel', 'منسوخ کریں')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(appText(context, "Delete", "Delete")),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await AttachmentService.deleteOwnerAttachments(ownerType: 'recurring', ownerId: item.id!);
      await _service.deleteRecurringTransaction(item.id!);
      await _loadData(showLoading: false);
      _showMessage('Schedule deleted successfully.');
    } catch (e) {
      _showMessage('Delete failed: $e', isError: true);
    }
  }

  Future<void> _openForm({
    RecurringTransactionModel? existing,
  }) async {
    if (_wallets.isEmpty) {
      _showMessage(
        'Please create an wallet before adding a recurring transaction.',
        isError: true,
      );
      return;
    }

    final result = await BottomSheet.show<bool>(
      context: context,
      title: existing == null
          ? appText(context, 'Add Recurring Transaction', 'بار بار ہونے والا لین دین شامل کریں')
          : appText(context, 'Edit Recurring Transaction', 'بار بار ہونے والے لین دین میں ترمیم کریں'),
      useSharedSurface: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _RecurringTransactionDialog(
        wallets: _wallets,
        categories: _categories,
        existing: existing,
      ),
    );

    if (result == true) {
      await _loadData(showLoading: false);
    }
  }

  bool _scheduleOccursOn(RecurringTransactionModel item, DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    final start = DateTime(item.startDate.year, item.startDate.month, item.startDate.day);
    if (day.isBefore(start)) return false;
    if (item.endDate != null) {
      final end = DateTime(item.endDate!.year, item.endDate!.month, item.endDate!.day);
      if (day.isAfter(end)) return false;
    }
    if (!item.isActive || item.hasEnded) return false;

    final frequency = item.frequency.toLowerCase();
    final difference = day.difference(start).inDays;
    if (frequency == 'daily') return true;
    if (frequency == 'weekly') return difference % 7 == 0;
    if (frequency == 'monthly') {
      final months = (day.year - start.year) * 12 + day.month - start.month;
      final targetDay = start.day.clamp(1, DateUtils.getDaysInMonth(day.year, day.month));
      return months >= 0 && day.day == targetDay;
    }
    if (frequency == 'yearly') {
      return day.month == start.month &&
          day.day == start.day &&
          day.year >= start.year;
    }
    return false;
  }

  Future<void> _showScheduleCalendar() async {
    var visibleMonth = DateTime(DateTime.now().year, DateTime.now().month);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final firstDay = DateTime(visibleMonth.year, visibleMonth.month, 1);
          final leading = (firstDay.weekday + 6) % 7;
          final daysInMonth =
              DateUtils.getDaysInMonth(visibleMonth.year, visibleMonth.month);
          final cellCount = ((leading + daysInMonth + 6) ~/ 7) * 7;
          final monthLabel =
              MaterialLocalizations.of(context).formatMonthYear(visibleMonth);
          final scheme = Theme.of(context).colorScheme;

          return Dialog(
            insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: appText(context, 'Previous month', 'Previous month'),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => setDialogState(() {
                          visibleMonth =
                              DateTime(visibleMonth.year, visibleMonth.month - 1);
                        }),
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                      Expanded(
                        child: Center(
                          child: Text(
                            monthLabel,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: appText(context, 'Next month', 'Next month'),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => setDialogState(() {
                          visibleMonth =
                              DateTime(visibleMonth.year, visibleMonth.month + 1);
                        }),
                        icon: const Icon(Icons.chevron_right_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: BottomSheet.fieldVerticalGap),
                  Row(
                    children: ['M', 'T', 'W', 'T', 'F', 'S', 'S']
                        .map((label) => Expanded(
                              child: Center(
                                child: Text(
                                  label,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ))
                        .toList(),
                  ),
                  const SizedBox(height: BottomSheet.fieldVerticalGap),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: cellCount,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 7,
                      mainAxisSpacing: 6,
                      crossAxisSpacing: 4,
                    ),
                    itemBuilder: (context, index) {
                      final dayNumber = index - leading + 1;
                      if (dayNumber < 1 || dayNumber > daysInMonth) {
                        return const SizedBox();
                      }

                      final date = DateTime(
                        visibleMonth.year,
                        visibleMonth.month,
                        dayNumber,
                      );
                      final hasSchedules =
                          _items.any((item) => _scheduleOccursOn(item, date));
                      final isToday = DateUtils.isSameDay(date, DateTime.now());

                      return Center(
                        child: Container(
                          width: 36,
                          height: 40,
                          decoration: BoxDecoration(
                            color: hasSchedules ? scheme.primaryContainer : null,
                            borderRadius: BorderRadius.circular(11),
                            border: isToday
                                ? Border.all(color: scheme.primary, width: 1.2)
                                : null,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                '$dayNumber',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: hasSchedules
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                  color: hasSchedules
                                      ? scheme.onPrimaryContainer
                                      : scheme.onSurface,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Container(
                                width: 4,
                                height: 4,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: hasSchedules
                                      ? scheme.primary
                                      : Colors.transparent,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _emptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.repeat_rounded,
            size: 48,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: BottomSheet.fieldVerticalGap),
          Text(
            appText(context, 'No recurring transactions yet', 'No recurring transactions yet'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  Widget _transactionCard(RecurringTransactionModel item) {
    final isIncome = item.type.toLowerCase() == 'income';
    final isTransfer = item.isTransfer;
    final scheme = Theme.of(context).colorScheme;
    final accent = isIncome ? scheme.tertiary : isTransfer ? scheme.primary : scheme.error;
    final icon = isIncome ? Icons.south_west_rounded : isTransfer ? Icons.swap_horiz_rounded : Icons.north_east_rounded;
    Widget detail(IconData glyph, String text) => Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(glyph, size: 14, color: scheme.onSurfaceVariant),
      const SizedBox(width: 5),
      Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant, fontWeight: FontWeight.w500))),
    ]);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      shadowColor: Colors.black.withOpacity(0.08),
      color: scheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: scheme.outlineVariant.withOpacity(0.75))),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(11, 9, 7, 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(width: 38, height: 38, decoration: BoxDecoration(color: accent.withOpacity(.12), borderRadius: BorderRadius.circular(11)),
              child: Icon(icon, size: 19, color: accent)),
            const SizedBox(width: 9),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
              const SizedBox(height: 3),
              Text('${appText(context, item.type, item.type)} · ${appText(context, item.frequency, item.frequency)}',
                style: TextStyle(fontSize: 10, letterSpacing: .3, fontWeight: FontWeight.w700, color: scheme.onSurfaceVariant)),
            ])),
            const SizedBox(width: 4),
            Text(_money(item.amount, _currency(item.walletId)), maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: accent)),
          ]),
          const SizedBox(height: 7),
          Wrap(spacing: 10, runSpacing: 5, children: [
            detail(Icons.account_balance_wallet_outlined, isTransfer ? _walletName(item.walletId) + ' → ' + _walletName(item.toWalletId) : _walletName(item.walletId)),
            detail(Icons.repeat_rounded, 'Next: ${_date(item.nextRunDate)}'),
            if (!isTransfer && (item.category ?? '').trim().isNotEmpty)
              detail(Icons.category_outlined, item.category!.trim()),
            if (isTransfer && item.transferFee > 0)
              detail(Icons.payments_outlined, 'Fee: ${_money(item.transferFee, _currency(item.walletId))}'),
            detail(Icons.calendar_month_outlined, 'Start: ${_date(item.startDate)}'),
            detail(Icons.event_outlined, item.endDate == null ? 'No end date' : 'End: ${_date(item.endDate)}'),
          ]),
          if (item.note.trim().isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(item.note, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant)),
          ],
          const SizedBox(height: 3),
          Row(children: [
            Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(color: item.isActive ? scheme.secondaryContainer : scheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(20)),
              child: Text(item.isActive ? appText(context, 'ACTIVE', 'ACTIVE') : appText(context, 'PAUSED', 'PAUSED'), style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800,
                color: item.isActive ? scheme.onSecondaryContainer : scheme.onSurfaceVariant))),
            const Spacer(),
            IconButton(tooltip: appText(context, 'Edit', 'Edit'), visualDensity: VisualDensity.compact, onPressed: () => _openForm(existing: item),
              icon: Icon(Icons.edit_outlined, size: 18, color: scheme.primary)),
            IconButton(tooltip: item.isActive ? appText(context, 'Pause', 'Pause') : appText(context, 'Resume', 'Resume'), visualDensity: VisualDensity.compact, onPressed: () => _toggleStatus(item),
              icon: Icon(item.isActive ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 19, color: scheme.onSurfaceVariant)),
            IconButton(tooltip: appText(context, 'Delete', 'Delete'), visualDensity: VisualDensity.compact, onPressed: () => _deleteItem(item),
              icon: Icon(Icons.delete_outline_rounded, size: 19, color: scheme.error)),
          ]),
        ]),
      ),
    );
  }

  @override
  void dispose() {
    GeneralPreferences.instance.revision.removeListener(_onPreferencesChanged);
    AppRefreshController.revision.removeListener(_onAppDataChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeCount = _items.where((e) => e.isActive).length;

    return Scaffold(
      appBar: AppBar(
        title: Text(appText(context, 'Recurring Transactions', 'بار بار ہونے والے لین دین')),
        actions: [
          IconButton(
            tooltip: appText(context, 'View recurring dates', 'View recurring dates'),
            onPressed: _loading ? null : _showScheduleCalendar,
            icon: const Icon(Icons.calendar_month_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _loading ? null : () => _openForm(),
        tooltip: appText(context, 'Add Schedule', 'شیڈول شامل کریں'),
        mini: true,
        child: const Icon(Icons.add_rounded),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) => _loading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _loadData,
                child: _items.isEmpty
                    ? ListView(
                        padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 0, AppPagePadding.defaultHorizontal, 16),
                        children: [
                          SizedBox(
                            height: constraints.maxHeight - 16,
                            child: _emptyState(),
                          ),
                        ],
                      )
                    : ListView(
                      padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 16, AppPagePadding.defaultHorizontal, 16),
                      children: [
                        Card(
                          elevation: 0,
                          margin: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                            side: BorderSide(color: Theme.of(context).colorScheme.primary.withOpacity(0.14)),
                          ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(18),
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  Theme.of(context).colorScheme.primaryContainer.withOpacity(0.72),
                                  Theme.of(context).colorScheme.surface,
                                ],
                              ),
                            ),
                            child: Row(children: [
                              Container(
                                width: 42, height: 42,
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.primary.withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Icon(Icons.event_repeat_rounded, size: 23, color: Theme.of(context).colorScheme.primary),
                              ),
                              const SizedBox(width: 11),
                              Expanded(child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(appText(context, "Recurring Schedule", "Recurring Schedule"),
                                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                                  const SizedBox(height: 3),
                                  Text('${_items.length} ${appText(context, 'total schedules', 'total schedules')}',
                                    style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                                ],
                              )),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.secondaryContainer,
                                  borderRadius: BorderRadius.circular(13),
                                ),
                                child: Column(children: [
                                  Text('$activeCount', style: TextStyle(
                                    fontSize: 19, height: 1, fontWeight: FontWeight.w900,
                                    color: Theme.of(context).colorScheme.onSecondaryContainer)),
                                  const SizedBox(height: 3),
                                  Text(appText(context, "Active", "Active"), style: TextStyle(
                                    fontSize: 9, fontWeight: FontWeight.w700,
                                    color: Theme.of(context).colorScheme.onSecondaryContainer)),
                                ]),
                              ),
                            ]),
                          ),
                        ),
                        SizedBox(height: BottomSheet.fieldVerticalGap),
                        Text(appText(context, "Your Schedules", "Your Schedules"),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: BottomSheet.fieldVerticalGap),
                        ..._items.map(_transactionCard),
                        SizedBox(height: 4),
                      ],
                    ),
              ),
      ),
    );
  }
}

class _RecurringTransactionDialog extends StatefulWidget {
  final List<Map<String, dynamic>> wallets;
  final List<Map<String, dynamic>> categories;
  final RecurringTransactionModel? existing;

  const _RecurringTransactionDialog({
    required this.wallets,
    required this.categories,
    this.existing,
  });

  @override
  State<_RecurringTransactionDialog> createState() =>
      _RecurringTransactionDialogState();
}

class _RecurringTransactionDialogState
    extends State<_RecurringTransactionDialog> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _titleController;
  late final TextEditingController _amountController;
  late final TextEditingController _transferFeeController;
  late final TextEditingController _noteController;

  late String _type;
  late String _frequency;

  int? _walletId;
  int? _toWalletId;
  String? _category;

  late DateTime _startDate;
  DateTime? _endDate;

  bool _saving = false;
  bool _transferFeeEnabled = false;
  final List<Map<String, String>> _pendingAttachments = [];
  final ImagePicker _attachmentPicker = ImagePicker();

  bool get _isTransfer => _type == 'transfer';

  @override
  void initState() {
    super.initState();

    final item = widget.existing;

    _titleController = TextEditingController(
      text: item?.title ?? '',
    );

    _amountController = TextEditingController(
      text: item?.amount.toString() ?? '',
    );

    _transferFeeController = TextEditingController(
      text: item != null && item.transferFee > 0 ? item.transferFee.toString() : '',
    );
    _transferFeeEnabled = item != null && item.transferFee > 0;

    _noteController = TextEditingController(
      text: item?.note ?? '',
    );

    _type = item?.type.toLowerCase() ?? 'expense';
    _frequency = item?.frequency.toLowerCase() ?? 'monthly';

    _walletId = item?.walletId;
    _toWalletId = item?.toWalletId;
    _category = item?.category;

    _startDate = item?.startDate ?? DateTime.now();
    _endDate = item?.endDate;

    if (!_accountExists(_walletId)) {
      _walletId = null;
    }

    if (!_accountExists(_toWalletId)) {
      _toWalletId = null;
    }
  }

  bool _accountExists(int? id) {
    if (id == null) return false;

    return widget.wallets.any(
      (wallet) => wallet['id'] == id,
    );
  }

  List<Map<String, dynamic>> get _availableCategories {
    if (_isTransfer) return [];

    return widget.categories.where((category) {
      return category['type'].toString().toLowerCase() == _type;
    }).toList();
  }

  Future<void> _pickDate({required bool isEndDate}) async {
    final selected = await showDatePicker(
      context: context,
      initialDate: isEndDate
          ? (_endDate ?? _startDate)
          : _startDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );

    if (selected == null) return;

    setState(() {
      if (isEndDate) {
        _endDate = selected;
      } else {
        _startDate = selected;

        if (_endDate != null && _endDate!.isBefore(_startDate)) {
          _endDate = null;
        }
      }
    });
  }

  String _formatDate(DateTime date) {
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year}';
  }

  Future<void> _stagePhotos({bool camera = false}) async {
    try {
      List<XFile> photos = [];
      if (camera) {
        final photo = await _attachmentPicker.pickImage(source: ImageSource.camera, imageQuality: 85);
        if (photo != null) photos = [photo];
      } else {
        photos = await _attachmentPicker.pickMultiImage(imageQuality: 85);
      }
      for (final photo in photos) {
        _pendingAttachments.add({'path': photo.path, 'name': photo.name});
      }
      if (mounted) setState(() {});
    } catch (e) {
      _message('Photo selection failed: $e');
    }
  }

  Future<void> _stagePdfs() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom, allowedExtensions: ['pdf'], allowMultiple: true,
      );
      if (result == null) return;
      for (final file in result.files) {
        if (file.path != null) _pendingAttachments.add({'path': file.path!, 'name': file.name});
      }
      if (mounted) setState(() {});
    } catch (e) {
      _message('PDF selection failed: $e');
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    if (_walletId == null) {
      _message('Please select an wallet.');
      return;
    }

    if (_isTransfer) {
      if (_toWalletId == null) {
        _message('Please select destination wallet.');
        return;
      }

      if (_toWalletId == _walletId) {
        _message('Source and destination wallets must be different.');
        return;
      }

      final source = widget.wallets.firstWhere(
        (a) => a['id'] == _walletId,
      );

      final destination = widget.wallets.firstWhere(
        (a) => a['id'] == _toWalletId,
      );

      if (source['currency'] != destination['currency']) {
        _message('Transfer wallets must have the same currency.');
        return;
      }
    }

    if (_endDate != null && _endDate!.isBefore(_startDate)) {
      _message(appText(context, 'End date cannot be before start date.', 'اختتامی تاریخ، آغاز کی تاریخ سے پہلے نہیں ہو سکتی۔'));
      return;
    }

    final amount = double.tryParse(_amountController.text.trim());
    final transferFee = _isTransfer && _transferFeeEnabled
        ? (double.tryParse(_transferFeeController.text.trim()) ?? double.nan)
        : 0.0;

    if (_isTransfer && _transferFeeEnabled &&
        (!transferFee.isFinite || transferFee < 0)) {
      _message('Please enter a valid transfer fee.');
      return;
    }

    if (amount == null || amount <= 0) {
      _message(appText(context, 'Please enter a valid amount.', 'براہ کرم درست رقم درج کریں۔'));
      return;
    }

    setState(() => _saving = true);

    try {
      final model = RecurringTransactionModel(
        id: widget.existing?.id,
        title: _titleController.text.trim(),
        type: _type,
        amount: amount,
        transferFee: transferFee,
        walletId: _walletId!,
        toWalletId: _isTransfer ? _toWalletId : null,
        category: _isTransfer ? null : _category,
        note: _noteController.text.trim(),
        frequency: _frequency,
        startDate: _startDate,
        endDate: _endDate,
        nextRunDate: widget.existing?.nextRunDate != null && !widget.existing!.nextRunDate!.isBefore(_startDate)
            ? widget.existing!.nextRunDate
            : _startDate,
        isActive: widget.existing?.isActive ?? true,
        createdAt: widget.existing?.createdAt ?? DateTime.now(),
      );

      if (widget.existing == null) {
        final createdId = await RecurringTransactionService().addRecurringTransaction(model);
        try {
          for (final attachment in _pendingAttachments) {
            await AttachmentService.addAttachment(ownerType: 'recurring', ownerId: createdId, sourcePath: attachment['path']!, originalFileName: attachment['name']);
          }
        } catch (attachmentError) {
          await AttachmentService.deleteOwnerAttachments(ownerType: 'recurring', ownerId: createdId);
          await RecurringTransactionService().rollbackNewRecurringTransaction(createdId);
          throw Exception('Attachment save failed. Schedule was rolled back. $attachmentError');
        }
      } else {
        await RecurringTransactionService().updateRecurringTransaction(
          model,
        );
        for (final attachment in _pendingAttachments) {
          await AttachmentService.addAttachment(
            ownerType: 'recurring',
            ownerId: widget.existing!.id!,
            sourcePath: attachment['path']!,
            originalFileName: attachment['name'],
          );
        }
      }

      if (!mounted) return;

      Navigator.pop(context, true);
    } catch (e) {
      _message('Save failed: $e');
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  void _message(String value) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(value)),
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _transferFeeController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  InputDecoration _decoration(String label, {IconData? icon, bool multiline = false}) {
    return BottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, label, label), prefixIcon: icon == null ? null : Icon(icon),), multiline: multiline);
  }

  @override
  Widget build(BuildContext context) {
    final categories = _availableCategories;
    return Column(children: [
        
        Expanded(child: SingleChildScrollView(keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 10, AppPagePadding.defaultHorizontal, 20), child: Form(key: _formKey, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SegmentedButton<String>(segments: [ButtonSegment(value: 'income', label: Text(appText(context, "Income", "Income"))), ButtonSegment(value: 'expense', label: Text(appText(context, "Expense", "Expense"))), ButtonSegment(value: 'transfer', label: Text(appText(context, "Transfer", "Transfer")))], selected: {_type}, onSelectionChanged: _saving ? null : (value) => setState(() { _type = value.first; _category = null; _toWalletId = null; })),
          SizedBox(height: BottomSheet.fieldVerticalGap),
          BottomSheet.validatedTextFormField(context: context,controller: _titleController, decoration: _decoration('Schedule Title', icon: Icons.title), validator: (value) => value == null || value.trim().isEmpty ? appText(context, 'Please enter a title.', 'براہ کرم عنوان درج کریں۔') : null),
          SizedBox(height: BottomSheet.fieldVerticalGap),
          if (_isTransfer) ...[
            Row(children: [
              Expanded(child: BottomSheet.validatedDropdownFormField<int>(context: context,value: _walletId, isExpanded: true, decoration: _decoration('From Wallet', icon: Icons.account_balance_wallet_outlined), items: widget.wallets.map((wallet) => DropdownMenuItem<int>(value: wallet['id'] as int, child: Text('${wallet['name']} (${wallet['currency'] ?? 'PKR'})', overflow: TextOverflow.ellipsis))).toList(), onChanged: (value) => setState(() { _walletId = value; if (_toWalletId == value) _toWalletId = null; }), validator: (value) => value == null ? appText(context, 'Select wallet', 'Select wallet') : null)),
              SizedBox(width: BottomSheet.fieldHorizontalGap),
              Expanded(child: BottomSheet.validatedDropdownFormField<int>(context: context,value: _toWalletId, isExpanded: true, decoration: _decoration('To Wallet', icon: Icons.account_balance_outlined), items: widget.wallets.where((a) => a['id'] != _walletId).map((wallet) => DropdownMenuItem<int>(value: wallet['id'] as int, child: Text('${wallet['name']} (${wallet['currency'] ?? 'PKR'})', overflow: TextOverflow.ellipsis))).toList(), onChanged: (value) => setState(() => _toWalletId = value), validator: (value) => value == null ? appText(context, 'Select wallet', 'Select wallet') : null)),
            ]),
            SizedBox(height: BottomSheet.fieldVerticalGap),
            Row(
              children: [
                Expanded(
                  child: BottomSheet.validatedTextFormField(
                    context: context,
                    controller: _amountController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: _decoration('Amount', icon: Icons.payments_outlined),
                    validator: (value) {
                      final amount = double.tryParse(value ?? '');
                      return amount == null || amount <= 0 ? 'Enter a valid amount.' : null;
                    },
                  ),
                ),
                SizedBox(width: BottomSheet.fieldHorizontalGap),
                Expanded(
                  child: Container(
                    height: BottomSheet.fieldHeight,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                appText(context, 'Transfer Fee', 'منتقلی کی فیس'),
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 0),
                              Text(
                                appText(context, 'Add fee (Optional)', 'فیس شامل کریں (اختیاری)'),
                                style: TextStyle(fontSize: 10, color: Theme.of(context).hintColor),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        Transform.scale(
                          scale: 0.8,
                          child: Switch.adaptive(
                            value: _transferFeeEnabled,
                            activeColor: Theme.of(context).colorScheme.primary,
                            activeTrackColor: Theme.of(context).colorScheme.primary,
                            activeThumbColor: Colors.white,
                            onChanged: _saving ? null : (value) => setState(() {
                              _transferFeeEnabled = value;
                              if (!value) _transferFeeController.clear();
                            }),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (_transferFeeEnabled) ...[
              SizedBox(height: BottomSheet.fieldVerticalGap),
              BottomSheet.validatedTextFormField(context: context,
                controller: _transferFeeController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: _decoration('Fee Amount (${widget.wallets.firstWhere((a) => a['id'] == _walletId, orElse: () => {'currency': ''})['currency'] ?? ''})', icon: Icons.payments_outlined),
                validator: (value) {
                  if (!_transferFeeEnabled) return null;
                  final fee = double.tryParse(value ?? '');
                  return fee == null || !fee.isFinite || fee < 0 ? 'Enter a valid fee amount.' : null;
                },
              ),
            ],
          ] else ...[
            Row(children: [
              Expanded(child: BottomSheet.validatedTextFormField(context: context,controller: _amountController, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: _decoration('Amount', icon: Icons.payments_outlined), validator: (value) { final amount = double.tryParse(value ?? ''); return amount == null || amount <= 0 ? 'Enter a valid amount.' : null; })),
              SizedBox(width: BottomSheet.fieldHorizontalGap),
              Expanded(child: BottomSheet.validatedDropdownFormField<int>(context: context,value: _walletId, isExpanded: true, decoration: _decoration('Wallet', icon: Icons.account_balance_wallet_outlined), items: widget.wallets.map((wallet) => DropdownMenuItem<int>(value: wallet['id'] as int, child: Text('${wallet['name']} (${wallet['currency'] ?? 'PKR'})', overflow: TextOverflow.ellipsis))).toList(), onChanged: (value) => setState(() => _walletId = value), validator: (value) => value == null ? appText(context, 'Select wallet', 'Select wallet') : null)),
            ]),
            SizedBox(height: BottomSheet.fieldVerticalGap),
            DropdownButtonFormField<String>(value: categories.any((item) => item['name'] == _category) ? _category : null, isExpanded: true, decoration: _decoration('Category', icon: Icons.category_outlined), hint: Text(appText(context, 'Optional', 'اختیاری')), items: categories.map((item) => DropdownMenuItem<String>(value: item['name'].toString(), child: Text(item['name'].toString(), overflow: TextOverflow.ellipsis))).toList(), onChanged: (value) => setState(() => _category = value)),
          ],
          SizedBox(height: BottomSheet.fieldVerticalGap),
          DropdownButtonFormField<String>(value: _frequency, isExpanded: true, decoration: _decoration('Repeat Schedule', icon: Icons.repeat_rounded), items: [DropdownMenuItem(value: 'daily', child: Text(appText(context, 'Daily', 'روزانہ'))), DropdownMenuItem(value: 'weekly', child: Text(appText(context, 'Weekly', 'ہفتہ وار'))), DropdownMenuItem(value: 'monthly', child: Text(appText(context, 'Monthly', 'ماہانہ'))), DropdownMenuItem(value: 'yearly', child: Text(appText(context, 'Yearly', 'سالانہ')))], onChanged: (value) { if (value != null) setState(() => _frequency = value); }),
          SizedBox(height: BottomSheet.fieldVerticalGap),
          Row(children: [
            Expanded(child: InkWell(onTap: () => _pickDate(isEndDate: false), borderRadius: BorderRadius.circular(12), child: InputDecorator(decoration: _decoration(appText(context, 'Start Date', 'Start Date'), icon: Icons.calendar_month_outlined), child: Text(_formatDate(_startDate), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))))),
            SizedBox(width: BottomSheet.fieldHorizontalGap),
            Expanded(child: InkWell(onTap: () => _pickDate(isEndDate: true), borderRadius: BorderRadius.circular(12), child: InputDecorator(decoration: _decoration(appText(context, 'End Date (Optional)', 'End Date (Optional)'), icon: Icons.event_outlined).copyWith(suffixIcon: _endDate == null ? null : IconButton(onPressed: () => setState(() => _endDate = null), icon: Icon(Icons.close))), child: Text(_endDate == null ? appText(context, 'No end date', 'No end date') : _formatDate(_endDate!), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))))),
          ]),
          SizedBox(height: BottomSheet.fieldVerticalGap),
          TextFormField(
            controller: _noteController,
            maxLines: 2,
            decoration: _decoration('Notes (Optional)', icon: Icons.notes_rounded, multiline: true).copyWith(
              suffixIcon: PopupMenuButton<String>(
                tooltip: appText(context, 'Add attachment', 'Add attachment'),
                icon: Icon(Icons.attach_file_rounded, color: Theme.of(context).colorScheme.primary),
                onSelected: (value) {
                  if (value == 'camera') {
                    _stagePhotos(camera: true);
                  } else if (value == 'gallery') {
                    _stagePhotos();
                  } else if (value == 'pdf') {
                    _stagePdfs();
                  }
                },
                itemBuilder: (context) => [
                  if (PlatformInfo.current.isMobile)
                    PopupMenuItem(value: 'camera', child: Text(appText(context, 'Camera', 'Camera'))),
                  PopupMenuItem(value: 'gallery', child: Text(appText(context, 'Gallery', 'Gallery'))),
                  PopupMenuItem(value: 'pdf', child: Text(appText(context, 'Add PDFs', 'Add PDFs'))),
                ],
              ),
            ),
          ),
          if (_pendingAttachments.isNotEmpty) ...[
            SizedBox(height: BottomSheet.fieldVerticalGap),
            ..._pendingAttachments.asMap().entries.map((entry) => ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(entry.value['name']!.toLowerCase().endsWith('.pdf') ? Icons.picture_as_pdf : Icons.image_outlined),
              title: Text(entry.value['name']!, maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: IconButton(
                onPressed: _saving ? null : () => setState(() => _pendingAttachments.removeAt(entry.key)),
                icon: Icon(Icons.close),
              ),
            )),
          ],
          if (widget.existing?.id != null)
            AttachmentSection(ownerType: 'recurring', ownerId: widget.existing!.id!, compact: true),
        ])))),
        Padding(padding: EdgeInsets.fromLTRB(12, 10, 12, 14 + MediaQuery.of(context).padding.bottom), child: Row(children: [
          Expanded(child: OutlinedButton(onPressed: _saving ? null : () => Navigator.pop(context, false), style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)), child: Text(appText(context, 'Cancel', 'منسوخ کریں')))),
          SizedBox(width: 12),
          Expanded(child: FilledButton(onPressed: _saving ? null : _save, style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)), child: _saving ? SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text(widget.existing == null ? appText(context, 'Save Schedule', 'Save Schedule') : appText(context, 'Update Schedule', 'Update Schedule')))),
        ])),
      ]);
  }}
