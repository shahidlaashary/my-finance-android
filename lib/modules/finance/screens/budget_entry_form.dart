import 'package:flutter/material.dart' hide BottomSheet;
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:my_finance/shared/widgets/local_attachment_preview_grid.dart';
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:intl/intl.dart';
import 'package:my_finance/modules/finance/models/budgets_model.dart';
import 'package:my_finance/modules/finance/services/budgets_service.dart';
import 'package:my_finance/modules/finance/services/category_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'package:my_finance/core/files/attachment_service.dart';

/// Budget create form hosted inside the shared app bottom sheet.
class BudgetEntryForm extends StatefulWidget {
  const BudgetEntryForm({super.key});
  @override
  State<BudgetEntryForm> createState() => _BudgetEntryFormState();
}

class _BudgetEntryFormState extends State<BudgetEntryForm> {
  final _key = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _amount = TextEditingController();
  final _notes = TextEditingController();
  final ImagePicker _imagePicker = ImagePicker();
  final List<XFile> _selectedNoteImages = [];
  final List<PlatformFile> _selectedNotePdfs = [];
  List<String> _currencies = ['PKR'];
  List<String> _categories = [];
  String? _category;
  String _currency = 'PKR';
  String _period = 'Monthly';
  DateTime _start = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _end = DateTime(DateTime.now().year, DateTime.now().month + 1, 0);
  bool _loading = true, _saving = false;

  @override
  void initState() { super.initState(); AppRefreshController.revision.addListener(_onAppDataChanged); _load(); }
  void _onAppDataChanged() { if (mounted) _load(preserveSelections: true); }
  @override
  void dispose() { AppRefreshController.revision.removeListener(_onAppDataChanged); _name.dispose(); _amount.dispose(); _notes.dispose(); super.dispose(); }

  Future<void> _load({bool preserveSelections = false}) async {
    final previousCategory = _category;
    final previousCurrency = _currency;
    try {
      final wallets = await WalletService.getWallets(includeArchived: true);
      final categories = await CategoryService.getCategories('expense');
      if (!mounted) return;
      final currencies = wallets.map((w) => (w['currency'] ?? 'PKR').toString()).toSet().toList();
      setState(() {
        _currencies = currencies.isEmpty ? ['PKR'] : currencies;
        _currency = preserveSelections && _currencies.contains(previousCurrency) ? previousCurrency : _currencies.first;
        _categories = categories.map((c) => c.name).toList();
        _category = preserveSelections && _categories.contains(previousCategory) ? previousCategory : (_categories.contains(_category) ? _category : null);
        _loading = false;
      });
    } catch (e) { if (mounted && !preserveSelections) { setState(() => _loading = false); _message('Error loading budget options: $e'); } }
  }

  void _message(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  InputDecoration _dec(String label, IconData icon, {bool multiline = false}) => BottomSheet.fieldDecoration(context, InputDecoration(
    labelText: label, prefixIcon: Icon(icon, size: 19),
  ), multiline: multiline);

  Future<void> _pickDate(bool start) async {
    final picked = await showDatePicker(
      context: context, initialDate: start ? _start : _end,
      firstDate: start ? DateTime(2000) : _start, lastDate: DateTime(2100),
    );
    if (picked != null && mounted) setState(() {
      if (start) { _start = picked; if (_end.isBefore(_start)) _end = _start; }
      else { _end = picked; }
    });
  }

  Future<void> _pickBudgetAttachment(String type) async {
    try {
      if (type == 'camera' || type == 'gallery') {
        if (type == 'gallery') {
          final images = await _imagePicker.pickMultiImage(imageQuality: 85);
          if (images.isNotEmpty && mounted) {
            setState(() => _selectedNoteImages.addAll(images));
          }
        } else {
          final image = await _imagePicker.pickImage(
            source: ImageSource.camera,
            imageQuality: 85,
          );
          if (image != null && mounted) {
            setState(() => _selectedNoteImages.add(image));
          }
        }
        return;
      }

      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
        allowMultiple: true,
      );
      if (result != null && mounted) {
        setState(() => _selectedNotePdfs.addAll(
          result.files.where((file) => file.path != null),
        ));
      }
    } catch (e) {
      if (!mounted) return;
      _message('Attachment could not be selected: $e');
    }
  }

  Future<void> _save() async {
    if (!_key.currentState!.validate() || _end.isBefore(_start)) {
      if (_end.isBefore(_start)) _message('End date cannot be before start date.');
      return;
    }
    setState(() => _saving = true);
    try {
      final id = await BudgetsService.addBudget(BudgetsModel(
        name: _name.text.trim(), category: _category,
        limitAmount: double.parse(_amount.text), period: _period,
        startDate: _start, endDate: _end, currency: _currency,
        notes: _notes.text.trim(), createdAt: DateTime.now(),
      ));
      var failedAttachments = 0;
      final selectedAttachments = <({String path, String name})>[
        ..._selectedNoteImages.map((image) => (path: image.path, name: image.name)),
        ..._selectedNotePdfs.where((pdf) => pdf.path != null).map(
          (pdf) => (path: pdf.path!, name: pdf.name),
        ),
      ];
      for (final attachment in selectedAttachments) {
        try {
          await AttachmentService.addAttachment(
            ownerType: 'budget',
            ownerId: id,
            sourcePath: attachment.path,
            originalFileName: attachment.name,
          );
        } catch (_) {
          failedAttachments++;
        }
      }
      if (!mounted) return;
      if (failedAttachments > 0) {
        _message('$failedAttachments attachment(s) could not be saved.');
      }
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) { _message('Error: $e'); setState(() => _saving = false); }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return Form(key: _key, child: SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 4, AppPagePadding.defaultHorizontal, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        BottomSheet.validatedTextFormField(context: context,controller: _name, decoration: _dec('Budget Name', Icons.pie_chart_outline),
          validator: (v) => v == null || v.trim().isEmpty ? 'Enter budget name' : null),
        const SizedBox(height: BottomSheet.fieldVerticalGap),
        Row(children: [
          Expanded(child: BottomSheet.validatedTextFormField(context: context,controller: _amount, keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: _dec('Budget Limit', Icons.currency_exchange),
            validator: (v) { final n = double.tryParse(v ?? ''); return n == null || !n.isFinite || n <= 0 ? 'Enter a valid budget amount' : null; })),
          const SizedBox(width: BottomSheet.fieldHorizontalGap),
          Expanded(child: BottomSheet.validatedDropdownFormField<String>(
            context: context, value: _currency, isExpanded: true,
            decoration: _dec('Currency', Icons.payments_outlined),
            items: _currencies.map((v) => DropdownMenuItem(value: v, child: Text(appText(context, v, v)))).toList(),
            onChanged: (v) { if (v != null) setState(() => _currency = v); })),
        ]),
        const SizedBox(height: BottomSheet.fieldVerticalGap),
        Row(children: [
          Expanded(child: BottomSheet.validatedDropdownFormField<String?>(
            context: context, value: _category, isExpanded: true,
            decoration: _dec('Category', Icons.category_outlined),
            items: [DropdownMenuItem<String?>(value: null, child: Text(appText(context, 'All Categories', 'تمام زمرے'))),
              ..._categories.map((c) => DropdownMenuItem<String?>(value: c, child: Text(c, overflow: TextOverflow.ellipsis)))],
            onChanged: (v) => setState(() => _category = v))),
          const SizedBox(width: BottomSheet.fieldHorizontalGap),
          Expanded(child: BottomSheet.validatedDropdownFormField<String>(
            context: context, value: _period, isExpanded: true,
            decoration: _dec('Budget Period', Icons.calendar_view_month),
            items: ['Daily','Weekly','Monthly','Yearly','Custom'].map((v) => DropdownMenuItem(value: v, child: Text(appText(context, v, v)))).toList(),
            onChanged: (v) { if (v != null) setState(() => _period = v); })),
        ]),
        const SizedBox(height: BottomSheet.fieldVerticalGap),
        Row(children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _pickDate(true),
              child: InputDecorator(
                decoration: _dec('Start Date', Icons.calendar_month).copyWith(
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                ),
                isEmpty: false,
                child: Text(
                  DateFormat('dd MMM yyyy').format(_start),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
          const SizedBox(width: BottomSheet.fieldHorizontalGap),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _pickDate(false),
              child: InputDecorator(
                decoration: _dec('End Date', Icons.event).copyWith(
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                ),
                isEmpty: false,
                child: Text(
                  DateFormat('dd MMM yyyy').format(_end),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
        ]),
        const SizedBox(height: BottomSheet.fieldVerticalGap),
        TextFormField(
          controller: _notes,
          maxLines: 2,
          decoration: _dec('Notes (optional)', Icons.notes_outlined, multiline: true).copyWith(
            suffixIcon: PopupMenuButton<String>(
              tooltip: appText(context, 'Add attachment', 'منسلک فائل شامل کریں'),
              icon: Icon(Icons.attach_file_rounded, color: Theme.of(context).colorScheme.primary),
              onSelected: _pickBudgetAttachment,
              itemBuilder: (context) => [
                PopupMenuItem(value: 'camera', child: Text(appText(context, 'Camera', 'کیمرہ'))),
                PopupMenuItem(value: 'gallery', child: Text(appText(context, 'Gallery', 'گیلری'))),
                PopupMenuItem(value: 'pdf', child: Text(appText(context, 'Add PDFs', 'PDF فائلیں شامل کریں'))),
              ],
            ),
          ),
        ),
        LocalAttachmentPreviewGrid(
          images: _selectedNoteImages,
          pdfs: _selectedNotePdfs,
          onRemoveImage: (index) => setState(() => _selectedNoteImages.removeAt(index)),
          onRemovePdf: (index) => setState(() => _selectedNotePdfs.removeAt(index)),
        ),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: OutlinedButton(
              onPressed: _saving ? null : () => Navigator.pop(context, false),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              child: Text(appText(context, 'Cancel', 'منسوخ کریں')),
            ),
          ),
          const SizedBox(width: BottomSheet.fieldHorizontalGap),
          Expanded(
            child: FilledButton(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              child: _saving
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(appText(context, 'Create Budget', 'بجٹ بنائیں')),
            ),
          ),
        ]),
      ]),
    ));
  }
}
