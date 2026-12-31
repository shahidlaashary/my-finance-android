import 'package:flutter/material.dart';
import 'package:my_finance/modules/finance/utils/finance_icon_resolver.dart';

import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/finance/services/category_service.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';

/// Income aur expense categories ko create, edit aur manage karne ki screen.
class CategoriesPage extends StatefulWidget {
  final String initialType;

  const CategoriesPage({super.key, this.initialType = 'Income'});

  @override
  State<CategoriesPage> createState() => _CategoriesPageState();
}

class _CategoriesPageState extends State<CategoriesPage> {
  String selectedType = 'Income';
  List<Map<String, dynamic>> categories = [];
  bool loading = true;
  bool _refreshInProgress = false;
  bool _refreshPending = false;

  final List<IconData> availableIcons = [
    Icons.account_balance_wallet_outlined,
    Icons.business_center_outlined,
    Icons.trending_up_outlined,
    Icons.card_giftcard_outlined,
    Icons.home_work_outlined,
    Icons.laptop_mac_outlined,
    Icons.savings_outlined,
    Icons.restaurant_outlined,
    Icons.directions_car_outlined,
    Icons.shopping_bag_outlined,
    Icons.receipt_long_outlined,
    Icons.health_and_safety_outlined,
    Icons.school_outlined,
    Icons.checkroom_outlined,
    Icons.phone_android_outlined,
    Icons.people_outline,
    Icons.flight_outlined,
    Icons.movie_outlined,
    Icons.volunteer_activism_outlined,
    Icons.more_horiz_rounded,
  ];

  Color get categoryColor => selectedType == 'Income'
      ? Theme.of(context).colorScheme.secondary
      : Theme.of(context).colorScheme.tertiary;

  @override
  void initState() {
    super.initState();
    selectedType = widget.initialType == 'Expense' ? 'Expense' : 'Income';
    AppRefreshController.revision.addListener(_onAppDataChanged);
    loadCategories();
  }

  void _onAppDataChanged() {
    if (mounted) _refreshInBackground();
  }

  Future<void> _refreshInBackground() async {
    if (!mounted) return;
    if (_refreshInProgress) { _refreshPending = true; return; }
    _refreshInProgress = true;
    try { await loadCategories(showLoading: false); }
    finally {
      _refreshInProgress = false;
      if (mounted && _refreshPending) { _refreshPending = false; _refreshInBackground(); }
    }
  }

  @override
  void dispose() {
    AppRefreshController.revision.removeListener(_onAppDataChanged);
    super.dispose();
  }

  Future<void> loadCategories({bool showLoading = true}) async {
    if (showLoading) setState(() => loading = true);
    final result = await CategoryService.getCategoryMaps(selectedType);
    if (!mounted) return;
    setState(() {
      categories = result;
      loading = false;
    });
  }

  Future<void> changeType(String type) async {
    if (type == selectedType) return;
    setState(() {
      selectedType = type;
      loading = true;
    });
    final result = await CategoryService.getCategoryMaps(type);
    if (!mounted) return;
    setState(() {
      categories = result;
      loading = false;
    });
  }

  Future<void> persistCategories() async {
    await CategoryService.saveCategoryMaps(selectedType, categories);
  }

  Future<void> showCategoryDialog({int? index}) async {
    final editing = index != null;
    final existing = editing ? categories[index] : null;
    final nameController = TextEditingController(
      text: existing?['name'] as String? ?? '',
    );
    int selectedIcon =
        existing?['icon'] as int? ?? availableIcons.first.codePoint;

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, dialogSetState) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: Text(appText(context, editing ? 'Edit Category' : 'Add Category', editing ? 'زمرے میں ترمیم کریں' : 'زمرہ شامل کریں')),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: nameController,
                    autofocus: true,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      labelText: appText(context, "Category Name", "Category Name"),
                      prefixIcon: const Icon(Icons.category_outlined),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(13),
                      ),
                    ),
                  ),
                  SizedBox(height: 18),
                  Text(appText(context, "Choose Icon", "آئیکن منتخب کریں"),
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: availableIcons.map((icon) {
                      final selected = icon.codePoint == selectedIcon;
                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => dialogSetState(
                          () => selectedIcon = icon.codePoint,
                        ),
                        child: Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: selected
                                ? categoryColor.withValues(alpha: 0.16)
                                : Theme.of(context).scaffoldBackgroundColor,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: selected
                                  ? categoryColor
                                  : Theme.of(context).colorScheme.outlineVariant,
                            ),
                          ),
                          child: Icon(
                            icon,
                            size: 21,
                            color: selected ? categoryColor : Theme.of(context).hintColor,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(appText(context, 'Cancel', 'منسوخ کریں')),
              ),
              FilledButton(
                onPressed: () {
                  final name = nameController.text.trim();
                  if (name.isEmpty) return;
                  Navigator.pop(dialogContext, {
                    'name': name,
                    'icon': selectedIcon,
                  });
                },
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.primary,
                ),
                child: Text(appText(context, editing ? 'Save' : 'Add', editing ? 'محفوظ کریں' : 'شامل کریں')),
              ),
            ],
          ),
        );
      },
    );

    nameController.dispose();
    if (result == null) return;

    final duplicate = categories.asMap().entries.any((entry) =>
        entry.key != index &&
        (entry.value['name'] as String).toLowerCase() ==
            (result['name'] as String).toLowerCase());
    if (duplicate) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appText(context, "This category already exists.", "یہ زمرہ پہلے سے موجود ہے۔"))),
      );
      return;
    }

    setState(() {
      if (editing) {
        result['is_active'] = categories[index]['is_active'] ?? 1;
        categories[index] = result;
      } else {
        result['is_active'] = 1;
        categories.add(result);
      }
    });
    await persistCategories();
  }

  Future<void> setCategoryActive(int index, bool isActive) async {
    setState(() => categories[index]['is_active'] = isActive ? 1 : 0);
    await persistCategories();
  }

  Future<void> deleteCategory(int index) async {
    final name = categories[index]['name'] as String;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(appText(context, 'Delete Category?', 'زمرہ حذف کریں؟')),
        content: Text(appText(context, 'Delete category confirmation', 'کیا آپ "$name" زمرہ حذف کرنا چاہتے ہیں؟').replaceAll('{name}', name)), 
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(appText(context, 'Cancel', 'منسوخ کریں')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
            child: Text(appText(context, "Delete", "حذف کریں")),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => categories.removeAt(index));
    await persistCategories();
  }

  Future<void> reorderCategories(int oldIndex, int newIndex) async {
    if (newIndex > oldIndex) newIndex--;
    setState(() {
      final item = categories.removeAt(oldIndex);
      categories.insert(newIndex, item);
    });
    await persistCategories();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        title: Text(
          appText(context, 'Categories', 'زمرے'),
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: appText(context, 'Add Category', 'زمرہ شامل کریں'),
            onPressed: () => showCategoryDialog(),
            icon: const Icon(Icons.add_rounded, size: 29),
          ),
          SizedBox(width: 6),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 12),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Expanded(child: _categoryTab('Income', Icons.trending_up_rounded)),
                  Expanded(child: _categoryTab('Expense', Icons.account_balance_wallet_outlined)),
                ],
              ),
            ),
          ),
          Expanded(
            child: loading
                ? Center(child: CircularProgressIndicator())
                : categories.isEmpty
                    ? Center(
                        child: Text(
                          appText(context, 'No categories yet. Tap + to add one.', 'ابھی کوئی زمرہ نہیں۔ شامل کرنے کے لیے + دبائیں۔'),
                          style: TextStyle(color: Theme.of(context).hintColor),
                        ),
                      )
                    : ReorderableListView.builder(
                        padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 0, AppPagePadding.defaultHorizontal, 16),
                        itemCount: categories.length,
                        onReorder: reorderCategories,
                        buildDefaultDragHandles: false,
                        itemBuilder: (context, index) {
                          final category = categories[index];
                          final iconCode = category['icon'] as int;
                          return Card(
                            key: ValueKey(
                              '${selectedType}_${category['name']}_$index',
                            ),
                            margin: EdgeInsets.only(
                              bottom: index == categories.length - 1 ? 4 : 9,
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(8, 13, 6, 13),
                              child: Row(
                                children: [
                                  ReorderableDragStartListener(
                                    index: index,
                                    child: SizedBox(
                                      width: 28,
                                      height: 42,
                                      child: Icon(
                                        Icons.drag_indicator_rounded,
                                        color: Theme.of(context).hintColor,
                                        size: 22,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(
                                      color: categoryColor.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(
                                      FinanceIconResolver.fromCodePoint(iconCode),
                                      color: categoryColor,
                                      size: 22,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text.rich(
                                      TextSpan(
                                        children: [
                                          TextSpan(
                                            text: category['name'] as String,
                                            style: TextStyle(fontWeight: FontWeight.w600),
                                          ),
                                          TextSpan(
                                            text: ' (' + ((category['is_active'] as int? ?? 1) == 1 ? 'Active' : 'Inactive') + ')',
                                          ),
                                        ],
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
                                    ),
                                  ),
                                  SizedBox(
                                    width: 36,
                                    height: 30,
                                    child: Transform.scale(
                                      scale: 0.72,
                                      child: Switch(
                                        value: (category['is_active'] as int? ?? 1) == 1,
                                        onChanged: (value) => setCategoryActive(index, value),
                                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    width: 36,
                                    height: 36,
                                    child: PopupMenuButton<String>(
                                      tooltip: appText(context, 'More options', 'More options'),
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(minWidth: 160),
                                      icon: const Icon(Icons.more_vert),
                                      itemBuilder: (context) => [
                                        PopupMenuItem<String>(
                                          value: 'edit',
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.edit_outlined, size: 20),
                                              SizedBox(width: 12),
                                              Text(appText(context, 'Edit', 'ترمیم کریں')),
                                            ],
                                          ),
                                        ),
                                        PopupMenuItem<String>(
                                          value: 'delete',
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.delete_outline, size: 20),
                                              SizedBox(width: 12),
                                              Text(appText(context, 'Delete', 'حذف کریں')),
                                            ],
                                          ),
                                        ),
                                      ],
                                      onSelected: (value) {
                                        if (value == 'edit') {
                                          showCategoryDialog(index: index);
                                        } else if (value == 'delete') {
                                          deleteCategory(index);
                                        }
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _categoryTab(String type, IconData icon) {
    final selected = selectedType == type;
    final color = type == 'Income'
        ? Theme.of(context).colorScheme.secondary
        : Theme.of(context).colorScheme.tertiary;
    return InkWell(
      borderRadius: BorderRadius.circular(13),
      onTap: () => changeType(type),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? color : Colors.transparent,
          borderRadius: BorderRadius.circular(13),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 20, color: selected ? Theme.of(context).colorScheme.onPrimary : Theme.of(context).colorScheme.onSurface),
            SizedBox(width: 8),
            Text(
              type,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: selected ? Theme.of(context).colorScheme.onPrimary : Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
