import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import 'package:my_finance/core/files/attachment_service.dart';
import 'package:my_finance/modules/space/documents/services/documents_service.dart';
import 'package:my_finance/shared/widgets/attachment_section.dart';

class _DocumentCategoryField {
  final String key;
  final String label;
  final IconData icon;
  const _DocumentCategoryField(this.key, this.label, this.icon);
}

const Map<String, List<_DocumentCategoryField>> _documentCategoryFields = {
  'Personal': [
    _DocumentCategoryField('full_name', 'Full Name', Icons.person_outline_rounded),
    _DocumentCategoryField('father_husband_name', 'Father / Husband Name', Icons.person_outline_rounded),
    _DocumentCategoryField('id_passport_license_number', 'ID / Passport / License', Icons.badge_outlined),
    _DocumentCategoryField('date_of_birth', 'Date of Birth', Icons.cake_outlined),
    _DocumentCategoryField('gender', 'Gender', Icons.wc_outlined),
    _DocumentCategoryField('nationality', 'Nationality', Icons.flag_outlined),
    _DocumentCategoryField('issuing_authority', 'Issuing Authority', Icons.account_balance_outlined),
  ],
  'Vehicle': [
    _DocumentCategoryField('registration_number', 'Registration Number', Icons.confirmation_number_outlined),
    _DocumentCategoryField('vehicle_make', 'Vehicle Make', Icons.directions_car_outlined),
    _DocumentCategoryField('vehicle_model', 'Model', Icons.car_repair_outlined),
    _DocumentCategoryField('chassis_number', 'Chassis Number', Icons.qr_code_rounded),
  ],
  'Education': [
    _DocumentCategoryField('institution', 'Institution', Icons.account_balance_outlined),
    _DocumentCategoryField('qualification', 'Qualification', Icons.school_outlined),
    _DocumentCategoryField('certificate_number', 'Certificate Number', Icons.numbers_rounded),
    _DocumentCategoryField('passing_year', 'Passing Year', Icons.event_outlined),
  ],
  'Property': [
    _DocumentCategoryField('property_address', 'Property Address', Icons.location_on_outlined),
    _DocumentCategoryField('plot_registry_number', 'Plot / Registry Number', Icons.home_work_outlined),
    _DocumentCategoryField('ownership_type', 'Ownership Type', Icons.key_outlined),
  ],
  'Financial': [
    _DocumentCategoryField('bank_institution', 'Bank / Institution', Icons.account_balance_outlined),
    _DocumentCategoryField('account_reference', 'Account Reference', Icons.account_box_outlined),
    _DocumentCategoryField('card_policy_number', 'Card / Policy Number', Icons.credit_card_outlined),
  ],
  'Bills & Receipts': [
    _DocumentCategoryField('provider', 'Provider', Icons.business_outlined),
    _DocumentCategoryField('bill_reference', 'Bill Reference', Icons.receipt_long_outlined),
    _DocumentCategoryField('amount', 'Amount', Icons.payments_outlined),
    _DocumentCategoryField('billing_period', 'Billing Period', Icons.date_range_outlined),
  ],
  'Business': [
    _DocumentCategoryField('business_name', 'Business Name', Icons.business_center_outlined),
    _DocumentCategoryField('registration_number', 'Registration Number', Icons.numbers_rounded),
    _DocumentCategoryField('tax_number', 'Tax Number', Icons.request_quote_outlined),
    _DocumentCategoryField('issuing_authority', 'Issuing Authority', Icons.account_balance_outlined),
  ],
  'Book': [
    _DocumentCategoryField('author', 'Author', Icons.person_outline_rounded),
    _DocumentCategoryField('publisher', 'Publisher', Icons.business_outlined),
    _DocumentCategoryField('isbn', 'ISBN', Icons.numbers_rounded),
    _DocumentCategoryField('edition', 'Edition', Icons.menu_book_outlined),
    _DocumentCategoryField('publication_year', 'Publication Year', Icons.event_outlined),
    _DocumentCategoryField('language', 'Language', Icons.language_rounded),
  ],
  'Other': [
    _DocumentCategoryField('issuing_authority', 'Issuing Authority', Icons.account_balance_outlined),
    _DocumentCategoryField('reference_number', 'Reference Number', Icons.numbers_rounded),
    _DocumentCategoryField('description', 'Description', Icons.notes_rounded),
  ],
};

/// Workspace documents aur un ke metadata aur attachments manage karne ki screen.
/// Workspace document register for files, metadata, expiry dates and reminders.
class SpaceDocumentsScreen extends StatefulWidget {
  const SpaceDocumentsScreen({super.key});

  @override
  State<SpaceDocumentsScreen> createState() => SpaceDocumentsScreenState();
}

class SpaceDocumentsScreenState extends State<SpaceDocumentsScreen> {
  static const List<String> _categories = [
    'Personal',
    'Vehicle',
    'Education',
    'Property',
    'Financial',
    'Bills & Receipts',
    'Business',
    'Book',
    'Other',
  ];

  final _service = DocumentsService.instance;
  List<SpaceDocumentModel> _documents = [];
  bool _loading = true;
  String _category = 'All';
  String _statusFilter = 'All';

  @override
  void initState() {
    super.initState();
    AppRefreshController.revision.addListener(_onAppDataChanged);
    _loadDocuments();
  }

  Future<void> showAddDocumentForm() => _showDocumentForm();

  void openDocumentFromSearch(SpaceDocumentModel document, {NavigatorState? navigator}) =>
      _openDetails(document, navigator: navigator);

  void _onAppDataChanged() {
    if (mounted) _loadDocuments();
  }

  @override
  void dispose() {
    AppRefreshController.revision.removeListener(_onAppDataChanged);
    super.dispose();
  }

  Future<void> _loadDocuments() async {
    try {
      final items = await _service.getDocuments(
        category: _category,
        filter: _statusFilter,
      );
      if (!mounted) return;
      setState(() {
        _documents = items;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      _message('Documents load nahi ho sake: $error');
    }
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  int get _expiringCount {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return _documents.where((document) {
      final expiry = document.expiryDate;
      if (expiry == null) return false;
      final days = DateTime(expiry.year, expiry.month, expiry.day)
          .difference(today).inDays;
      return days >= 0 && days <= document.reminderDays;
    }).length;
  }

  IconData _categoryIcon(String category) {
    switch (category) {
      case 'Personal': return Icons.badge_outlined;
      case 'Vehicle': return Icons.directions_car_outlined;
      case 'Education': return Icons.school_outlined;
      case 'Property': return Icons.home_work_outlined;
      case 'Financial': return Icons.account_balance_outlined;
      case 'Bills & Receipts': return Icons.receipt_long_outlined;
      case 'Business': return Icons.business_center_outlined;
      case 'Book': return Icons.menu_book_outlined;
      default: return Icons.folder_outlined;
    }
  }

  Color _expiryColor(SpaceDocumentModel document) {
    final expiry = document.expiryDate;
    if (expiry == null) return Theme.of(context).hintColor;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final days = DateTime(expiry.year, expiry.month, expiry.day)
        .difference(today).inDays;
    if (days < 0) return Theme.of(context).colorScheme.error;
    if (days <= document.reminderDays) return Theme.of(context).colorScheme.tertiary;
    return Theme.of(context).colorScheme.primary;
  }

  String _expiryLabel(SpaceDocumentModel document) {
    final expiry = document.expiryDate;
    if (expiry == null) return 'No expiry date';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final days = DateTime(expiry.year, expiry.month, expiry.day)
        .difference(today).inDays;
    if (days < 0) return 'Expired • ${DateFormat('dd MMM yyyy').format(expiry)}';
    if (days == 0) return 'Expires today';
    if (days <= document.reminderDays) return 'Expires in $days days';
    return 'Expiry • ${DateFormat('dd MMM yyyy').format(expiry)}';
  }

  Future<void> _showDocumentForm({SpaceDocumentModel? document}) async {
    await AppBottomSheet.show<void>(
      context: context,
      useSharedSurface: true,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      elevation: 0,
      manageKeyboardInsets: true,
      builder: (_) => _DocumentFormSheet(
        document: document,
        categories: _categories,
        service: _service,
        onSaved: _loadDocuments,
        onMessage: _message,
      ),
    );
  }

  Future<void> _toggleFavorite(SpaceDocumentModel document) async {
    await _service.toggleFavorite(document);
    await _loadDocuments();
  }

  Future<void> _deleteDocument(SpaceDocumentModel document) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(appText(context, 'Delete Document?', 'دستاویز حذف کریں؟')),
        content: Text(appText(context, 'Delete document and its attached files?', 'Delete document and its attached files?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(appText(context, 'Cancel', 'منسوخ کریں')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
            child: Text(appText(context, "Delete", "Delete")),
          ),
        ],
      ),
    );
    if (confirmed != true || document.id == null) return;
    try {
      await AttachmentService.deleteOwnerAttachments(
        ownerType: AttachmentOwnerTypes.document,
        ownerId: document.id!,
      );
      await _service.deleteDocument(document.id!);
      await _loadDocuments();
      _message('Document deleted.');
    } catch (error) {
      _message('Delete error: $error');
    }
  }

  void _openDetails(SpaceDocumentModel document, {NavigatorState? navigator}) {
    (navigator ?? Navigator.of(context)).push(
      MaterialPageRoute(
        builder: (_) => _DocumentDetailsScreen(
          document: document,
          onEdit: () async {
            if (!mounted) return;
            await _showDocumentForm(document: document);
          },
        ),
      ),
    ).then((_) => _loadDocuments());
  }

  IconData _filterOptionIcon(String option) {
    switch (option) {
      case 'Favorites': return Icons.star_outline_rounded;
      case 'Expiring Soon': return Icons.event_busy_outlined;
      case 'Expired': return Icons.event_available_outlined;
      case 'Personal': return Icons.badge_outlined;
      case 'Vehicle': return Icons.directions_car_outlined;
      case 'Education': return Icons.school_outlined;
      case 'Property': return Icons.home_work_outlined;
      case 'Financial': return Icons.account_balance_outlined;
      case 'Bills & Receipts': return Icons.receipt_long_outlined;
      case 'Business': return Icons.business_center_outlined;
      case 'Book': return Icons.menu_book_outlined;
      case 'Other': return Icons.folder_open_outlined;
      case 'All': return Icons.grid_view_rounded;
      default: return Icons.folder_outlined;
    }
  }

  Widget _compactFilterDropdown({
    required String label,
    required String value,
    required IconData icon,
    required List<String> options,
    required ValueChanged<String> onChanged,
    bool compact = false,
  }) {
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        return PopupMenuButton<String>(
          useRootNavigator: true,
          tooltip: label,
          position: PopupMenuPosition.under,
          offset: const Offset(0, 4),
          padding: EdgeInsets.zero,
          constraints: BoxConstraints.tightFor(width: constraints.maxWidth),
          color: colors.surface,
          elevation: 8,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
            side: BorderSide(color: colors.outlineVariant.withValues(alpha: .8)),
          ),
          onSelected: onChanged,
          itemBuilder: (menuContext) => options.map((option) {
            final selected = option == value;
            final optionIcon = _filterOptionIcon(option);
            return PopupMenuItem<String>(
              value: option,
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Icon(optionIcon, size: 17,
                    color: selected ? colors.primary : colors.onSurfaceVariant),
                  SizedBox(width: 9),
                  Expanded(
                    child: Text(option, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected ? colors.primary : colors.onSurface)),
                  ),
                  if (selected) Icon(Icons.check_rounded, size: 17, color: colors.primary),
                ],
              ),
            );
          }).toList(),
          child: Container(
            height: compact ? 27 : 48,
            padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 10),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.outlineVariant.withValues(alpha: .8)),
            ),
            child: Row(
              children: [
                Icon(icon, size: compact ? 13 : 17, color: colors.primary),
                SizedBox(width: compact ? 3 : 7),
                Expanded(
                  child: compact
                      ? Text(
                          '${label == 'STATUS' ? 'Status' : 'Category'}: $value',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: colors.onSurface,
                          ),
                        )
                      : Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(label, style: TextStyle(fontSize: 8,
                              letterSpacing: .65, fontWeight: FontWeight.w800,
                              color: Theme.of(context).hintColor)),
                            SizedBox(height: 1),
                            Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11.5,
                                fontWeight: FontWeight.w700, color: colors.onSurface)),
                          ],
                        ),
                ),
                Icon(Icons.keyboard_arrow_down_rounded,
                  size: compact ? 14 : 18, color: colors.primary),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _summaryCard(String label, int value, IconData icon, Color color) {
    return Expanded(
      child: Container(
        height: 58,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: .65),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 31,
              height: 31,
              decoration: BoxDecoration(
                color: color.withValues(alpha: .11),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon, color: color, size: 17),
            ),
            SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$value', style: TextStyle(fontSize: 17, height: 1.05,
                    fontWeight: FontWeight.w800)),
                  SizedBox(height: 2),
                  Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 9, height: 1.1,
                      color: Theme.of(context).hintColor)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _documentCard(SpaceDocumentModel document) {
    final colors = Theme.of(context).colorScheme;
    final expiryColor = _expiryColor(document);
    return Card(
      margin: const EdgeInsets.only(bottom: 9),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 13),
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _openDetails(document),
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
                      child: Icon(_categoryIcon(document.category), size: 22, color: colors.primary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(document.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text(document.category, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
                          const SizedBox(height: 2),
                          Text(_expiryLabel(document), maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: expiryColor, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            PopupMenuButton<String>(
              useRootNavigator: true,
              onSelected: (value) {
                  if (value == 'open') _openDetails(document);
                  if (value == 'edit') _showDocumentForm(document: document);
                  if (value == 'favorite') _toggleFavorite(document);
                  if (value == 'delete') _deleteDocument(document);
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'open', child: Text(appText(context, "View Details", "View Details"))),
                  PopupMenuItem(value: 'edit', child: Text(appText(context, 'Edit', 'ترمیم کریں'))),
                  PopupMenuItem(value: 'favorite', child: Text(document.isFavorite ? 'Remove Favorite' : 'Add to Favorites')),
                  PopupMenuItem(value: 'delete', child: Text(appText(context, "Delete", "Delete"))),
                ],
              child: Icon(
                document.isFavorite ? Icons.star_rounded : Icons.more_vert_rounded,
                color: document.isFavorite ? colors.tertiary : colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Column(
        children: [
          if (_documents.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _summaryCard('Documents', _documents.length, Icons.folder_copy_outlined, Theme.of(context).colorScheme.primary),
                SizedBox(width: 8),
                _summaryCard('Expiring Soon', _expiringCount, Icons.event_busy_outlined, Theme.of(context).colorScheme.tertiary),
                SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 58,
                    child: Column(
                      children: [
                        Expanded(
                          child: _compactFilterDropdown(
                            label: 'STATUS',
                            value: _statusFilter,
                            icon: Icons.filter_list_rounded,
                            options: const ['All', 'Favorites', 'Expiring Soon', 'Expired'],
                            compact: true,
                            onChanged: (value) {
                              setState(() => _statusFilter = value);
                              _loadDocuments();
                            },
                          ),
                        ),
                        SizedBox(height: 4),
                        Expanded(
                          child: _compactFilterDropdown(
                            label: 'CATEGORY',
                            value: _category,
                            icon: Icons.folder_outlined,
                            options: ['All', ..._categories],
                            compact: true,
                            onChanged: (value) {
                              setState(() => _category = value);
                              _loadDocuments();
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: 4),
          Expanded(
            child: _loading
                ? Center(child: CircularProgressIndicator())
                : _documents.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(15),
                                ),
                                child: Icon(Icons.description_outlined, size: 26,
                                  color: Theme.of(context).colorScheme.onPrimaryContainer),
                              ),
                              const SizedBox(height: 9),
                              Text(appText(context, 'Documents', 'Documents'), textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                              const SizedBox(height: 4),
                              Text(appText(context, 'Keep documents organized.', 'Keep documents organized.'),
                                maxLines: 1, softWrap: false, textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
                              const SizedBox(height: 11),
                              FilledButton.icon(
                                onPressed: showAddDocumentForm,
                                icon: const Icon(Icons.add_rounded, size: 18),
                                label: Text(appText(context, 'Add Document', 'Add Document')),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 12, AppPagePadding.defaultHorizontal, 100),
                        itemCount: _documents.length,
                        itemBuilder: (_, index) => _documentCard(_documents[index]),
                      ),
          ),
        ],
      ),
    );
  }
}


class _DocumentFormSheet extends StatefulWidget {
  const _DocumentFormSheet({
    required this.document,
    required this.categories,
    required this.service,
    required this.onSaved,
    required this.onMessage,
  });

  final SpaceDocumentModel? document;
  final List<String> categories;
  final DocumentsService service;
  final Future<void> Function() onSaved;
  final ValueChanged<String> onMessage;

  @override
  State<_DocumentFormSheet> createState() => _DocumentFormSheetState();
}

class _DocumentFormSheetState extends State<_DocumentFormSheet> {
  final formKey = GlobalKey<FormState>();
  late final TextEditingController titleController;
  late final TextEditingController numberController;
  late final TextEditingController notesController;
  late final Map<String, TextEditingController> categoryControllers;
  late String category;
  DateTime? issueDate;
  DateTime? expiryDate;
  late int reminderDays;
  final List<Map<String, String>> selectedFiles = [];
  final imagePicker = ImagePicker();

  @override
  void initState() {
    super.initState();
    final document = widget.document;
    titleController = TextEditingController(text: document?.title ?? '');
    numberController = TextEditingController(text: document?.documentNumber ?? '');
    notesController = TextEditingController(text: document?.notes ?? '');
    categoryControllers = {
      for (final entry in document?.categoryDetails.entries ?? const <MapEntry<String, String>>[])
        entry.key: TextEditingController(text: entry.value),
    };
    category = document?.category ?? widget.categories.first;
    issueDate = document?.issueDate;
    expiryDate = document?.expiryDate;
    reminderDays = document?.reminderDays ?? 30;
  }

  @override
  void dispose() {
    titleController.dispose();
    numberController.dispose();
    notesController.dispose();
    for (final controller in categoryControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  InputDecoration decoration(String label, IconData icon) => AppBottomSheet.fieldDecoration(context, InputDecoration(
    label: Padding(
      padding: const EdgeInsetsDirectional.only(start: 15),
      child: Text(label),
    ),
    prefixIcon: Transform.translate(
      offset: Offset(Directionality.of(context).name == 'rtl' ? -5 : 5, 0),
      child: Icon(icon, size: 19),
    ),
    prefixIconConstraints: const BoxConstraints(minWidth: 28, minHeight: 40),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 1.5),
    ),
    contentPadding: const EdgeInsetsDirectional.only(start: 5, end: 8, top: 13, bottom: 13),
    isDense: true,
  ));

  @override
  Widget build(BuildContext context) {
    final document = widget.document;
          Future<void> chooseFiles() async {
            try {
              final result = await FilePicker.platform.pickFiles(
                type: FileType.custom,
                allowedExtensions: [
                  'pdf', 'jpg', 'jpeg', 'png', 'webp', 'heic',
                  'doc', 'docx', 'xls', 'xlsx', 'txt', 'ppt', 'pptx',
                ],
                allowMultiple: true,
              );
              if (result == null) return;
              setState(() {
                for (final file in result.files) {
                  if (file.path != null &&
                      !selectedFiles.any((item) => item['path'] == file.path)) {
                    selectedFiles.add({'path': file.path!, 'name': file.name});
                  }
                }
              });
            } catch (error) {
              widget.onMessage('File select nahi ho saki: $error');
            }
          }

          Future<void> takePhoto() async {
            try {
              final photo = await imagePicker.pickImage(
                source: ImageSource.camera,
                imageQuality: 90,
              );
              if (photo == null) return;
              setState(() => selectedFiles.add({
                'path': photo.path,
                'name': photo.name,
              }));
            } catch (error) {
              widget.onMessage('Camera error: $error');
            }
          }

          Future<void> chooseGallery() async {
            try {
              final photos = await imagePicker.pickMultiImage(imageQuality: 90);
              if (photos.isEmpty) return;
              setState(() {
                for (final photo in photos) {
                  if (!selectedFiles.any((item) => item['path'] == photo.path)) {
                    selectedFiles.add({'path': photo.path, 'name': photo.name});
                  }
                }
              });
            } catch (error) {
              widget.onMessage('Gallery error: $error');
            }
          }

          Future<DateTime?> pickDate(DateTime? initial) async {
            return showDatePicker(
              context: context,
              initialDate: initial ?? DateTime.now(),
              firstDate: DateTime(1950),
              lastDate: DateTime(2100),
            );
          }

          Widget dateField(String label, DateTime? value, bool isExpiry) {
            return Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () async {
                  final picked = await pickDate(value);
                  if (picked != null) {
                    setState(() {
                      if (isExpiry) {
                        expiryDate = picked;
                      } else {
                        issueDate = picked;
                      }
                    });
                  }
                },
                child: InputDecorator(
                  decoration: decoration(label, Icons.calendar_month_outlined),
                  child: Text(
                    value == null ? 'Not set' : DateFormat('dd MMM yyyy').format(value),
                    style: TextStyle(
                      fontSize: 13,
                      color: value == null ? Theme.of(context).hintColor : Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
              ),
            );
          }


    return Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppBottomSheet.header(
                  title: document == null ? 'Add Document' : 'Edit Document',
                  onClose: () => Navigator.pop(context),
                ),
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 10, AppPagePadding.defaultHorizontal, 12),
                    child: SingleChildScrollView(
                      primary: false,
                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                flex: 40,
                                child: DropdownButtonFormField<String>(
                                  value: category,
                                  isExpanded: true,
                                  decoration: decoration('Category', Icons.category_outlined),
                                  items: widget.categories.map((value) => DropdownMenuItem(
                                    value: value,
                                    child: Text(value, overflow: TextOverflow.ellipsis),
                                  )).toList(),
                                  onChanged: (value) {
                                    if (value != null) {
                                      setState(() {
                                        category = value;
                                        for (final controller in categoryControllers.values) {
                                          controller.clear();
                                        }
                                      });
                                    }
                                  },
                                ),
                              ),
                              SizedBox(width: 8),
                              Expanded(
                                flex: 60,
                                child: TextFormField(
                                  controller: titleController,
                                  textCapitalization: TextCapitalization.sentences,
                                  decoration: decoration(category == 'Book' ? 'Book Name' : 'Document Name', Icons.description_outlined),
                                  validator: (value) => value == null || value.trim().isEmpty
                                      ? (category == 'Book' ? 'Enter book name' : 'Enter document name') : null,
                                ),
                              ),
                            ],
                          ),
                          if ((_documentCategoryFields[category] ?? []).isNotEmpty) ...[
                            SizedBox(height: 12),
                            ...List.generate(_documentCategoryFields[category]!.length, (index) {
                              final fields = _documentCategoryFields[category]!;
                              final field = fields[index];

                              TextFormField buildCategoryField(_DocumentCategoryField item) {
                                final controller = categoryControllers.putIfAbsent(
                                  item.key,
                                  () => TextEditingController(),
                                );
                                return TextFormField(
                                  controller: controller,
                                  textCapitalization: TextCapitalization.sentences,
                                  keyboardType: item.key == 'amount' ||
                                          item.key == 'passing_year' ||
                                          item.key == 'publication_year'
                                      ? TextInputType.number
                                      : TextInputType.text,
                                  decoration: decoration(item.label, item.icon),
                                );
                              }

                              if (field.key == 'date_of_birth' &&
                                  index + 1 < fields.length &&
                                  fields[index + 1].key == 'gender') {
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: Row(
                                    children: [
                                      Expanded(child: buildCategoryField(field)),
                                      SizedBox(width: 10),
                                      Expanded(child: buildCategoryField(fields[index + 1])),
                                    ],
                                  ),
                                );
                              }
                              if (field.key == 'gender' &&
                                  index > 0 &&
                                  fields[index - 1].key == 'date_of_birth') {
                                return const SizedBox.shrink();
                              }
                              if (field.key == 'nationality' &&
                                  index + 1 < fields.length &&
                                  fields[index + 1].key == 'issuing_authority') {
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: Row(
                                    children: [
                                      Expanded(child: buildCategoryField(field)),
                                      SizedBox(width: 10),
                                      Expanded(child: buildCategoryField(fields[index + 1])),
                                    ],
                                  ),
                                );
                              }
                              if (field.key == 'issuing_authority' &&
                                  index > 0 &&
                                  fields[index - 1].key == 'nationality') {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: buildCategoryField(field),
                              );
                            }),
                          ],
                          TextFormField(
                            controller: numberController,
                            decoration: decoration('Document Number (Optional)', Icons.numbers_rounded),
                          ),
                          SizedBox(height: 12),
                          Row(
                            children: [
                              dateField('Issue Date', issueDate, false),
                              SizedBox(width: 10),
                              dateField('Expiry Date', expiryDate, true),
                            ],
                          ),
                          SizedBox(height: 12),
                          DropdownButtonFormField<int>(
                            value: reminderDays,
                            isExpanded: true,
                            decoration: decoration('Expiry Alert Window', Icons.notifications_active_outlined),
                            items: [
                              DropdownMenuItem(value: 7, child: Text(appText(context, "7 days before", "7 days before"))),
                              DropdownMenuItem(value: 15, child: Text(appText(context, "15 days before", "15 days before"))),
                              DropdownMenuItem(value: 30, child: Text(appText(context, "30 days before", "30 days before"))),
                              DropdownMenuItem(value: 60, child: Text(appText(context, "60 days before", "60 days before"))),
                              DropdownMenuItem(value: 90, child: Text(appText(context, "90 days before", "90 days before"))),
                            ],
                            onChanged: (value) {
                              if (value != null) setState(() => reminderDays = value);
                            },
                          ),
                          SizedBox(height: 12),
                          TextFormField(
                            controller: notesController,
                            minLines: 2,
                            maxLines: 4,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: decoration('Notes (Optional)', Icons.notes_rounded).copyWith(
                              suffixIcon: PopupMenuButton<String>(
                                tooltip: appText(context, 'Attach files', 'Attach files'),
                                icon: const Icon(Icons.attach_file_rounded),
                                onSelected: (value) {
                                  if (value == 'files') chooseFiles();
                                  if (value == 'camera') takePhoto();
                                  if (value == 'gallery') chooseGallery();
                                },
                                itemBuilder: (_) => [
                                  PopupMenuItem(value: 'files', child: Text(appText(context, 'Browse Files', 'Browse Files'))),
                                  PopupMenuItem(value: 'camera', child: Text(appText(context, 'Scan / Camera', 'Scan / Camera'))),
                                  PopupMenuItem(value: 'gallery', child: Text(appText(context, 'Gallery', 'Gallery'))),
                                ],
                              ),
                            ),
                          ),
                          if (selectedFiles.isNotEmpty) ...[
                            SizedBox(height: 6),
                            ...selectedFiles.asMap().entries.map((entry) => ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.insert_drive_file_outlined, color: Theme.of(context).colorScheme.primary),
                              title: Text(entry.value['name']!, maxLines: 1, overflow: TextOverflow.ellipsis),
                              trailing: IconButton(
                                icon: Icon(Icons.close_rounded, size: 19),
                                onPressed: () => setState(() => selectedFiles.removeAt(entry.key)),
                              ),
                            )),
                          ],
                          SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: Text(appText(context, 'Cancel', 'منسوخ کریں')),
                                ),
                              ),
                              SizedBox(width: 10),
                              Expanded(
                                child: ElevatedButton.icon(
                                  icon: Icon(Icons.check_rounded),
                                  label: Text(document == null ? 'Save Document' : 'Update Document'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Theme.of(context).colorScheme.primary,
                                    foregroundColor: Theme.of(context).colorScheme.onPrimary,
                                    padding: const EdgeInsets.symmetric(vertical: 13),
                                  ),
                                  onPressed: () async {
                                    if (!formKey.currentState!.validate()) return;
                                    if (issueDate != null && expiryDate != null &&
                                        expiryDate!.isBefore(issueDate!)) {
                                      widget.onMessage('Expiry date cannot be before issue date.');
                                      return;
                                    }
                                    final now = DateTime.now();
                                    final model = SpaceDocumentModel(
                                      id: document?.id,
                                      title: titleController.text.trim(),
                                      category: category,
                                      documentNumber: numberController.text.trim(),
                                      issueDate: issueDate,
                                      expiryDate: expiryDate,
                                      reminderDays: reminderDays,
                                      notes: notesController.text.trim(),
                                      categoryDetails: {
                                        for (final field in _documentCategoryFields[category] ?? [])
                                          if ((categoryControllers[field.key]?.text.trim() ?? '').isNotEmpty)
                                            field.key: categoryControllers[field.key]!.text.trim(),
                                      },
                                      isFavorite: document?.isFavorite ?? false,
                                      createdAt: document?.createdAt ?? now,
                                      updatedAt: now,
                                    );
                                    try {
                                      int id;
                                      if (document == null) {
                                        id = await widget.service.addDocument(model);
                                      } else {
                                        await widget.service.updateDocument(model);
                                        id = document.id!;
                                      }
                                      var failedFiles = 0;
                                      for (final file in selectedFiles) {
                                        try {
                                          await AttachmentService.addAttachment(
                                            ownerType: AttachmentOwnerTypes.document,
                                            ownerId: id,
                                            sourcePath: file['path']!,
                                            originalFileName: file['name'],
                                          );
                                        } catch (_) {
                                          failedFiles++;
                                        }
                                      }
                                      if (!context.mounted) return;
                                      Navigator.pop(context);
                                      await widget.onSaved();
                                      widget.onMessage(failedFiles == 0
                                          ? (document == null ? 'Document saved successfully.' : 'Document updated successfully.')
                                          : 'Document saved, but $failedFiles file(s) could not be attached.');
                                    } catch (error) {
                                      widget.onMessage('Save error: $error');
                                    }
                                  },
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
}


class _DocumentDetailsScreen extends StatelessWidget {
  final SpaceDocumentModel document;
  final VoidCallback onEdit;

  const _DocumentDetailsScreen({required this.document, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('dd MMM yyyy');
    Widget detail(String label, String value, IconData icon) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19, color: Theme.of(context).colorScheme.primary),
          SizedBox(width: 10),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor)),
              SizedBox(height: 3),
              Text(value.isEmpty ? 'Not provided' : value, style: TextStyle(fontWeight: FontWeight.w600)),
            ],
          )),
        ],
      ),
    );

    return Scaffold(
      appBar: SpaceAppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        title: Text(appText(context, "Document Details", "Document Details"), style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [IconButton(onPressed: onEdit, icon: Icon(Icons.edit_outlined))],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 16, AppPagePadding.defaultHorizontal, 16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(document.title, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                  SizedBox(height: 5),
                  Text(document.category, style: TextStyle(color: Theme.of(context).hintColor)),
                  const Divider(height: 24),
                  for (final field in _documentCategoryFields[document.category] ?? [])
                    if ((document.categoryDetails[field.key] ?? '').isNotEmpty)
                      detail(field.label, document.categoryDetails[field.key]!, field.icon),
                  detail('Document Number', document.documentNumber, Icons.numbers_rounded),
                  detail('Issue Date', document.issueDate == null ? '' : dateFormat.format(document.issueDate!), Icons.calendar_month_outlined),
                  detail('Expiry Date', document.expiryDate == null ? '' : dateFormat.format(document.expiryDate!), Icons.event_outlined),
                  detail('Expiry Alert Window', '${document.reminderDays} days before expiry', Icons.notifications_active_outlined),
                  detail('Notes', document.notes, Icons.notes_rounded),
                ],
              ),
            ),
          ),
          if (document.id != null)
            AttachmentSection(
              ownerType: AttachmentOwnerTypes.document,
              ownerId: document.id!,
              allowAdd: false,
              showManagementMenu: true,
            ),
        ],
      ),
    );
  }
}

