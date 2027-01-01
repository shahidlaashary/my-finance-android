import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide BottomSheet;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:intl/intl.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/app/theme/app_theme.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/core/files/attachment_service.dart';
import 'package:my_finance/shared/widgets/local_attachment_preview_grid.dart';
import 'package:my_finance/shared/widgets/attachment_section.dart';
import 'package:my_finance/core/currency/currency_catalog.dart';
import 'package:my_finance/modules/finance/models/loans_model.dart';
import 'package:my_finance/modules/finance/services/party_service.dart';
import 'package:my_finance/modules/finance/services/loans_service.dart';

/// Parties ke contacts, details aur linked finance records manage karne ki screen.
class ManageParties extends StatefulWidget {
  final bool hideBalances;
  final ValueChanged<LoansModel> onLoanTap;

  const ManageParties({
    super.key,
    required this.hideBalances,
    required this.onLoanTap,
  });

  @override
  State<ManageParties> createState() => _ManagePartiesState();
}

class _ManagePartiesState extends State<ManageParties> with SingleTickerProviderStateMixin {
  List<Map<String, dynamic>> _parties = [];
  Map<int, Map<String, dynamic>> _partySummaries = {};
  Map<String, double> _receivableByCurrency = {};
  Map<String, double> _payableByCurrency = {};
  int _partiesWithBalance = 0;
  bool _loading = false;
  bool _searchVisible = false;
  bool _showArchived = false;
  String _search = '';
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    AppRefreshController.revision.addListener(_onAppDataChanged);
    _loadParties();
  }

  void _onAppDataChanged() { if (mounted) _loadParties(); }

  @override
  void dispose() {
    AppRefreshController.revision.removeListener(_onAppDataChanged);
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _loadParties() async {
    final results = await Future.wait<dynamic>([
      PartyService.getParties(includeArchived: true),
      PartyService.getPartySummaries(),
    ]);
    final parties = results[0] as List<Map<String, dynamic>>;
    final summaries =
        results[1] as Map<int, Map<String, dynamic>>;
    final receivable = <String, double>{};
    final payable = <String, double>{};
    var partiesWithBalance = 0;
    for (final party in parties) {
      if ((party['is_archived'] as num?)?.toInt() == 1) continue;
      final partyId = (party['id'] as num).toInt();
      final balances =
          (summaries[partyId]?['balances'] as List<dynamic>?) ?? [];
      var hasBalance = false;
      for (final item in balances) {
        final currency = item['currency']?.toString().toUpperCase() ?? 'PKR';
        final amount = (item['outstanding'] as num?)?.toDouble() ?? 0;
        if (amount <= 0) continue;
        hasBalance = true;
        final target = item['loan_type'] == 'given' ? receivable : payable;
        target[currency] = (target[currency] ?? 0) + amount;
      }
      if (hasBalance) partiesWithBalance++;
    }
    if (!mounted) return;
    setState(() {
      _parties = parties;
      _partySummaries = summaries;
      _receivableByCurrency = receivable;
      _payableByCurrency = payable;
      _partiesWithBalance = partiesWithBalance;
      _loading = false;
    });
  }

  Widget _overviewAmount(String label, Map<String, double> values, Color color, Color background) {
    final entries = values.entries.where((entry) => entry.value > 0).toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: color)),
          const SizedBox(height: 2),
          if (entries.isEmpty)
            Text('—', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: color))
          else
            ...entries.map((entry) => Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text('${entry.key} ${_money(entry.value)}',
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: color)),
            )),
        ]),
      ),
    );
  }

  Widget _partyOverviewCard() {
    final activeParties = _parties.where((p) => (p['is_archived'] as num?)?.toInt() != 1).toList();
    final archivedCount = _parties.length - activeParties.length;
    return Container(
      margin: const EdgeInsets.only(top: 12, bottom: 4),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: AppTheme.sectionCardGradient(context),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [BoxShadow(color: Theme.of(context).colorScheme.primary.withValues(alpha: .17), blurRadius: 16, offset: const Offset(0, 6))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 38, height: 38,
            decoration: BoxDecoration(color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: .16), borderRadius: BorderRadius.circular(12)),
            child: Icon(Icons.groups_2_rounded, color: Theme.of(context).colorScheme.onPrimary, size: 21)),
          const SizedBox(width: 10),
          Expanded(child: Text(appText(context, 'All Parties', 'تمام پارٹیاں'), style: TextStyle(color: Theme.of(context).colorScheme.onPrimary, fontSize: 15, fontWeight: FontWeight.w800))),
          Text('${activeParties.length} Active • $archivedCount Archived', style: TextStyle(color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: .9), fontSize: 11, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: BottomSheet.fieldVerticalGap),
        Row(children: [
          _overviewAmount('RECEIVABLE', _receivableByCurrency, Theme.of(context).colorScheme.tertiary, Theme.of(context).colorScheme.tertiaryContainer),
          const SizedBox(width: 8),
          _overviewAmount('PAYABLE', _payableByCurrency, Theme.of(context).colorScheme.secondary, Theme.of(context).colorScheme.secondaryContainer),
        ]),
      ]),
    );
  }


  String _money(num value) =>
      widget.hideBalances ? '••••••' : value.toStringAsFixed(2);

  Future<void> _editParty([Map<String, dynamic>? party]) async {
    final name = TextEditingController(text: party?['name']?.toString() ?? '');
    final phone = TextEditingController(text: party?['phone']?.toString() ?? '');
    final email = TextEditingController(text: party?['email']?.toString() ?? '');
    final cnic = TextEditingController(text: party?['cnic']?.toString() ?? '');
    final country = TextEditingController(text: party?['country']?.toString() ?? '');
    final city = TextEditingController(text: party?['city']?.toString() ?? '');
    final address = TextEditingController(text: party?['address']?.toString() ?? '');
    final openingBalance = TextEditingController(text: (party?['opening_balance'] ?? 0).toString());
    final notes = TextEditingController(text: party?['notes']?.toString() ?? '');
    final baseCurrency = await PartyService.getBaseCurrency();
    String currency = (party?['currency']?.toString() ?? baseCurrency).toUpperCase();
    String profilePath = party?['profile_image_path']?.toString() ?? '';
    XFile? pickedPhoto;    XFile? selectedNoteImage;
    final List<PlatformFile> selectedNotePdfs = [];
    final existingPartyAttachments = party == null ? <dynamic>[] : await AttachmentService.getAttachments(ownerType: AttachmentOwnerTypes.party, ownerId: (party['id'] as num).toInt());
    final formKey = GlobalKey<FormState>();
    final picker = ImagePicker();

    InputDecoration inputDecoration(String label, IconData icon, {bool multiline = false}) =>
        BottomSheet.fieldDecoration(
          context,
          InputDecoration(
            labelText: label,
            prefixIcon: Icon(icon, size: 15),
            filled: true,
            fillColor: Theme.of(context).colorScheme.surfaceContainerLow,
          ),
          multiline: multiline,
        );
    Widget field(TextEditingController c, String label, IconData icon, {TextInputType? type, int lines = 1, String? Function(String?)? validator}) => BottomSheet.validatedTextFormField(context: context,
      controller: c, keyboardType: type, maxLines: lines, validator: validator,
      decoration: inputDecoration(label, icon, multiline: lines > 1),
    );
    Widget pair(Widget a, Widget b) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: a), const SizedBox(width: BottomSheet.fieldHorizontalGap), Expanded(child: b),
    ]);

    final saved = await BottomSheet.show<bool>(
      context: context,
      title: party == null
          ? appText(context, 'Add Party', 'پارٹی شامل کریں')
          : appText(context, 'Edit Party', 'پارٹی میں ترمیم کریں'),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final photo = pickedPhoto?.path ?? profilePath;
          final photoExists = photo.isNotEmpty && File(photo).existsSync();
          Future<void> choosePhoto(ImageSource source) async {
            try {
              final selected = await picker.pickImage(source: source, imageQuality: 82, maxWidth: 900);
              if (selected != null) setSheetState(() => pickedPhoto = selected);
            } catch (e) {
              if (mounted) ScaffoldMessenger.of(this.context).showSnackBar(SnackBar(content: Text('${appText(context, 'Photo select error', 'تصویر منتخب کرنے میں خرابی')}: $e')));
            }
          }
          Future<void> chooseNoteImage(ImageSource source) async {
            try {
              final selected = await picker.pickImage(source: source, imageQuality: 85);
              if (selected != null) setSheetState(() => selectedNoteImage = selected);
            } catch (e) {
              if (mounted) ScaffoldMessenger.of(this.context).showSnackBar(SnackBar(content: Text('${appText(context, 'Image select failed', 'تصویر منتخب نہیں ہو سکی')}: $e')));
            }
          }
          Future<void> chooseNotePdfs() async {
            try {
              final result = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['pdf'], allowMultiple: true);
              if (result != null) {
                setSheetState(() => selectedNotePdfs.addAll(result.files.where((file) => file.path != null)));
              }
            } catch (e) {
              if (mounted) ScaffoldMessenger.of(this.context).showSnackBar(SnackBar(content: Text('${appText(context, 'PDF select failed', 'PDF منتخب نہیں ہو سکی')}: $e')));
            }
          }
          return Form(
                key: formKey,
                child: Column(children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 0, AppPagePadding.defaultHorizontal, 12),
                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Center(child: Column(children: [
                          Stack(alignment: Alignment.bottomRight, children: [
                            CircleAvatar(radius: 32, backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
                              backgroundImage: photoExists ? FileImage(File(photo)) : null,
                              child: photoExists ? null : Icon(Icons.person_outline_rounded, size: 32, color: Theme.of(context).colorScheme.primary)),
                            Container(
                              decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary, shape: BoxShape.circle),
                              child: IconButton(
                                visualDensity: VisualDensity.compact,
                                constraints: const BoxConstraints.tightFor(width: 28, height: 28),
                                icon: Icon(Icons.camera_alt_rounded, size: 14, color: Colors.white),
                                onPressed: () => BottomSheet.show<void>(
                                  context: context, builder: (photoContext) => SafeArea(child: Wrap(children: [
                                    ListTile(leading: Icon(Icons.photo_library_outlined), title: Text(appText(context, 'Choose from Gallery', 'گیلری سے منتخب کریں')), onTap: () { Navigator.pop(photoContext); choosePhoto(ImageSource.gallery); }),
                                    ListTile(leading: Icon(Icons.camera_alt_outlined), title: Text(appText(context, 'Take Photo', 'تصویر لیں')), onTap: () { Navigator.pop(photoContext); choosePhoto(ImageSource.camera); }),
                                    if (photoExists) ListTile(leading: Icon(Icons.delete_outline, color: Theme.of(context).colorScheme.error), title: Text(appText(context, 'Remove Photo', 'تصویر ہٹائیں')), onTap: () { Navigator.pop(photoContext); setSheetState(() { pickedPhoto = null; profilePath = ''; }); }),
                                  ])),
                                ),
                              ),
                            ),
                          ]),
                        ])),
                        field(name, 'Party Name *', Icons.badge_outlined, validator: (v) => v == null || v.trim().isEmpty ? 'Party name is required' : null),
                        const SizedBox(height: BottomSheet.fieldVerticalGap),
                        pair(field(phone, 'Phone / WhatsApp *', Icons.phone_outlined, type: TextInputType.phone, validator: (v) => v == null || v.trim().isEmpty ? 'Phone / WhatsApp is required' : null), field(email, 'Email Address', Icons.email_outlined, type: TextInputType.emailAddress)),
                        const SizedBox(height: BottomSheet.fieldVerticalGap),
                        pair(field(country, 'Country', Icons.public_outlined), field(city, 'City', Icons.location_city_outlined)),
                        const SizedBox(height: BottomSheet.fieldVerticalGap),
                        field(address, 'Address', Icons.location_on_outlined, lines: 2),
                        pair(
                          BottomSheet.validatedDropdownFormField<String>(
                            context: context,
                            value: CurrencyCatalog.supported.contains(currency) ? currency : 'PKR',
                            isExpanded: true,
                            decoration: inputDecoration('Currency *', Icons.currency_exchange_rounded),
                            items: CurrencyCatalog.supported.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
                            onChanged: (v) { if (v != null) setSheetState(() => currency = v); },
                          ),
                          field(openingBalance, 'Opening Balance', Icons.account_balance_outlined, type: const TextInputType.numberWithOptions(decimal: true)),
                        ),
                        TextFormField(
                          controller: notes,
                          maxLines: 2,
                          decoration: inputDecoration('Notes', Icons.sticky_note_2_outlined, multiline: true).copyWith(
                            suffixIcon: PopupMenuButton<String>(
                              tooltip: appText(context, 'Add attachment', 'منسلک فائل شامل کریں'),
                              icon: Icon(Icons.attach_file_rounded, color: Theme.of(context).colorScheme.primary),
                              onSelected: (value) {
                                if (value == 'camera') {
                                  chooseNoteImage(ImageSource.camera);
                                } else if (value == 'gallery') {
                                  chooseNoteImage(ImageSource.gallery);
                                } else if (value == 'pdf') {
                                  chooseNotePdfs();
                                }
                              },
                              itemBuilder: (context) => [
                                PopupMenuItem(value: 'camera', child: Text(appText(context, 'Camera', 'کیمرہ'))),
                                PopupMenuItem(value: 'gallery', child: Text(appText(context, 'Gallery', 'گیلری'))),
                                PopupMenuItem(value: 'pdf', child: Text(appText(context, 'Add PDFs', 'PDF فائلیں شامل کریں'))),
                              ],
                            ),
                          ),
                        ),
                        if (party != null && existingPartyAttachments.isNotEmpty)
                          AttachmentSection(
                            ownerType: AttachmentOwnerTypes.party,
                            ownerId: (party['id'] as num).toInt(),
                            allowAdd: false,
                            thumbnailGrid: true,
                            thumbnailCard: true,
                          ),
                        LocalAttachmentPreviewGrid(
                          images: selectedNoteImage == null ? const [] : [selectedNoteImage!],
                          pdfs: selectedNotePdfs,
                          onRemoveImage: (_) => setSheetState(() => selectedNoteImage = null),
                          onRemovePdf: (index) => setSheetState(() => selectedNotePdfs.removeAt(index)),
                        ),
                      ]),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 7, AppPagePadding.defaultHorizontal, 9 + MediaQuery.paddingOf(context).bottom),
                    child: SizedBox(width: double.infinity, child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.primary, padding: const EdgeInsets.symmetric(vertical: 10), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11))),
                      onPressed: () { if (formKey.currentState!.validate()) Navigator.pop(sheetContext, true); },
                      icon: Icon(Icons.check_rounded, size: 18),
                      label: Text(party == null ? appText(context, 'Save Party', 'پارٹی محفوظ کریں') : appText(context, 'Update Party', 'پارٹی اپ ڈیٹ کریں'), style: TextStyle(fontWeight: FontWeight.w700)),
                    )),
                  ),
                ]),
              );
        },
      ),
    );

    if (saved == true) {
      try {
        final opening = double.tryParse(openingBalance.text.trim()) ?? 0;
        if (!opening.isFinite || opening < 0) throw Exception('Opening balance must be a valid non-negative amount.');
        var storedPhoto = profilePath;
        if (pickedPhoto != null) {
          final docs = await getApplicationDocumentsDirectory();
          final folder = Directory(p.join(docs.path, 'party_profiles'));
          if (!await folder.exists()) await folder.create(recursive: true);
          final ext = p.extension(pickedPhoto!.path);
          final fileName = 'party_${party?['id'] ?? DateTime.now().microsecondsSinceEpoch}${ext.isEmpty ? '.jpg' : ext}';
          storedPhoto = (await File(pickedPhoto!.path).copy(p.join(folder.path, fileName))).path;
        }
        int partyId;
        if (party == null) {
          partyId = await PartyService.addParty(name: name.text, phone: phone.text, currency: currency,
            email: email.text, country: country.text, city: city.text, address: address.text,            openingBalance: opening, cnic: cnic.text,
            businessName: '', taxNumber: '',
            notes: notes.text, profileImagePath: storedPhoto);
        } else {
          partyId = (party['id'] as num).toInt();
          await PartyService.updateParty(id: partyId, name: name.text, phone: phone.text,
            currency: currency, email: email.text, country: country.text,
            city: city.text, address: address.text, openingBalance: opening, cnic: cnic.text,
            businessName: party['business_name']?.toString() ?? '',
            taxNumber: party['tax_number']?.toString() ?? '',
            notes: notes.text, profileImagePath: storedPhoto);
        }
        final noteAttachments = <({String path, String name})>[];
        if (selectedNoteImage?.path != null) {
          noteAttachments.add((path: selectedNoteImage!.path, name: selectedNoteImage!.name));
        }
        for (final pdf in selectedNotePdfs) {
          if (pdf.path != null) noteAttachments.add((path: pdf.path!, name: pdf.name));
        }
        for (final attachment in noteAttachments) {
          await AttachmentService.addAttachment(
            ownerType: AttachmentOwnerTypes.party,
            ownerId: partyId,
            sourcePath: attachment.path,
            originalFileName: attachment.name,
          );
        }
        await _loadParties();
      } catch (error) {
        if (mounted) {
          final message = error.toString();
          if (message.toLowerCase().contains('already exists under')) {
            await showDialog<void>(
              context: this.context,
              builder: (dialogContext) => AlertDialog(
                icon: const Icon(Icons.error_outline_rounded),
                title: Text(appText(context, 'Party Already Exists', 'یہ پارٹی پہلے سے موجود ہے')),
                content: Text(message.replaceFirst('Exception: ', '')),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: Text(appText(context, 'OK', 'ٹھیک ہے')),
                  ),
                ],
              ),
            );
          } else {
            ScaffoldMessenger.of(this.context).showSnackBar(
              SnackBar(content: Text('${appText(context, 'Could not save party', 'پارٹی محفوظ نہیں ہو سکی')}: $error')),
            );
          }
        }
      }
    }
    for (final c in [name, phone, email, cnic, country, city, address, openingBalance, notes]) {
      c.dispose();
    }
  }

  Future<void> _togglePartyArchive(Map<String, dynamic> party, {required bool archive}) async {
    try {
      await PartyService.setPartyArchived((party['id'] as num).toInt(), archived: archive);
      await _loadParties();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(archive ? appText(context, 'Party moved to Archived.', 'پارٹی آرکائیو میں منتقل کر دی گئی۔') : appText(context, 'Party restored to Active.', 'پارٹی دوبارہ فعال کر دی گئی۔'))),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
        );
      }
    }
  }

  Future<void> _deleteParty(Map<String, dynamic> party) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(appText(context, 'Delete Party?', 'پارٹی حذف کریں؟')),
        content: Text(
          'Delete "${party['name']}"? Parties linked to any loan cannot be deleted, so loan history remains safe.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(appText(context, 'Cancel', 'منسوخ کریں')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
            child: Text(appText(context, 'Delete', 'حذف کریں')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await PartyService.deleteParty((party['id'] as num).toInt());
      await _loadParties();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(appText(context, 'Party deleted', 'پارٹی حذف کر دی گئی'))),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
        );
      }
    }
  }

  Future<void> _sharePartyStatement(Map<String, dynamic> party) async {
    try {
      final partyId = (party['id'] as num).toInt();
      final loans = (await PartyService.getLoansForParty(partyId)).toList()
        ..sort((a, b) => (DateTime.tryParse(a.lendingDate) ?? DateTime(1970))
            .compareTo(DateTime.tryParse(b.lendingDate) ?? DateTime(1970)));
      if (!mounted) return;

      final partyName = party['name']?.toString().trim().isNotEmpty == true
          ? party['name'].toString().trim()
          : '—';
      final statementDay = DateTime.now();
      final statementDate = DateFormat('dd MMM yyyy').format(statementDay);
      final cutoff = DateTime(statementDay.year, statementDay.month,
          statementDay.day, 23, 59, 59, 999);
      DateTime parseDate(dynamic value) =>
          DateTime.tryParse(value?.toString() ?? '') ?? DateTime(1970);

      pw.Widget cell(String value, {bool header = false, bool right = false}) =>
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 8, horizontal: 5),
            child: pw.Align(
              alignment: right ? pw.Alignment.centerRight : pw.Alignment.centerLeft,
              child: pw.Text(value, style: pw.TextStyle(
                fontSize: header ? 8 : 9,
                fontWeight: header ? pw.FontWeight.bold : pw.FontWeight.normal,
                color: header
                    ? PdfColor.fromInt(0xFF526568)
                    : PdfColor.fromInt(0xFF263638),
              )),
            ),
          );

      final pdf = pw.Document();
      final sections = <pw.Widget>[];
      final overallReceivable = <String, double>{};
      final overallPayable = <String, double>{};
      for (var index = 0; index < loans.length; index++) {
        final loan = loans[index];
        final loanId = loan.id;
        if (loanId == null || loanId <= 0) continue;
        final currency = loan.currency.trim().isNotEmpty
            ? loan.currency.trim().toUpperCase()
            : 'PKR';
        final repayments = await LoansService.getRepayments(loanId);
        final adjustments = await LoansService.getLoanAdjustments(loanId);
        final adjustmentTotal = adjustments.fold<double>(0, (sum, item) {
          final amount = (item['amount'] as num?)?.toDouble() ?? 0;
          if (!amount.isFinite || amount < 0) {
            throw StateError('Loan statement contains an invalid adjustment amount.');
          }
          return sum + amount;
        });
        final originalAmount = loan.amount - adjustmentTotal;
        if (!loan.amount.isFinite || !loan.remainingAmount.isFinite ||
            !originalAmount.isFinite || originalAmount <= 0) {
          throw StateError('Loan statement amounts could not be reconciled.');
        }

        final loanDate = parseDate(loan.lendingDate);
        final entries = <Map<String, dynamic>>[];
        if (!loanDate.isAfter(cutoff)) {
          entries.add({
            'date': loanDate,
            'description': loan.loanType == 'given' ? 'Loan Given' : 'Loan Taken',
            'amount': originalAmount,
            'order': 0,
          });
        }
        for (final repayment in repayments) {
          final date = parseDate(repayment.repaymentDate);
          final amount = repayment.amount;
          if (!amount.isFinite || amount <= 0) {
            throw StateError('Loan statement contains an invalid repayment amount.');
          }
          if (!date.isAfter(cutoff)) {
            entries.add({
              'date': date,
              'description': loan.loanType == 'given'
                  ? 'Receive Repayment'
                  : 'Make Repayment',
              'amount': -amount,
              'order': repayment.id ?? 0,
            });
          }
        }
        for (final adjustment in adjustments) {
          final date = parseDate(adjustment['action_date']);
          final amount = (adjustment['amount'] as num?)?.toDouble() ?? 0;
          if (!amount.isFinite || amount < 0) {
            throw StateError('Loan statement contains an invalid adjustment amount.');
          }
          if (!date.isAfter(cutoff)) {
            entries.add({
              'date': date,
              'description': adjustment['action_type']?.toString().toLowerCase() == 'interest'
                  ? 'Interest'
                  : 'Increase',
              'amount': amount,
              'order': adjustment['id'] as int? ?? 0,
            });
          }
        }
        entries.sort((a, b) {
          final dateOrder = (a['date'] as DateTime).compareTo(b['date'] as DateTime);
          return dateOrder != 0
              ? dateOrder
              : (a['order'] as int).compareTo(b['order'] as int);
        });

        var balance = 0.0;
        final tableRows = <pw.TableRow>[
          pw.TableRow(children: [
            cell('DATE', header: true),
            cell('DESCRIPTION', header: true),
            cell('AMOUNT', header: true, right: true),
          ]),
        ];
        for (final entry in entries) {
          final amount = (entry['amount'] as num).toDouble();
          balance += amount;
          final sign = amount > 0 ? '+' : amount < 0 ? '−' : '';
          tableRows.add(pw.TableRow(children: [
            cell(DateFormat('dd MMM yyyy').format(entry['date'] as DateTime)),
            cell(entry['description'].toString()),
            cell('$sign$currency ${amount.abs().toStringAsFixed(2)}', right: true),
          ]));
        }
        if (!balance.isFinite || balance < -0.005) {
          throw StateError('Loan statement balance does not reconcile.');
        }
        final hasFutureActivity = loanDate.isAfter(cutoff) ||
            repayments.any((item) => parseDate(item.repaymentDate).isAfter(cutoff)) ||
            adjustments.any((item) => parseDate(item['action_date']).isAfter(cutoff));
        if (!hasFutureActivity && (balance - loan.remainingAmount).abs() > 0.01) {
          throw StateError('Loan statement total does not match the saved loan balance.');
        }
        if (balance < 0.005) balance = 0;
        final totals = loan.loanType == 'given' ? overallReceivable : overallPayable;
        totals.update(currency, (value) => value + balance, ifAbsent: () => balance);
        sections.addAll([
          if (index > 0) pw.SizedBox(height: 22),
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColor.fromInt(0xFFCBD4D4), width: 0.7),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('Loan ${index + 1} • ${loan.loanType == 'given' ? 'Loan Given' : 'Loan Taken'}',
                        style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold,
                          color: PdfColor.fromInt(0xFF263638))),
                      pw.SizedBox(height: 5),
                      pw.Text('Date: ${DateFormat('dd MMM yyyy').format(loanDate)}',
                        style: pw.TextStyle(fontSize: 9, color: PdfColor.fromInt(0xFF526568))),
                    ],
                  ),
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text('Opening Balance', style: pw.TextStyle(fontSize: 8,
                      color: PdfColor.fromInt(0xFF526568))),
                    pw.SizedBox(height: 4),
                    pw.Text('$currency 0.00', style: pw.TextStyle(fontSize: 10,
                      fontWeight: pw.FontWeight.bold, color: PdfColor.fromInt(0xFF174E46))),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 10),
          pw.Table(
            columnWidths: const {
              0: pw.FlexColumnWidth(1.2),
              1: pw.FlexColumnWidth(2.5),
              2: pw.FlexColumnWidth(1.5),
            },
            border: pw.TableBorder(
              top: pw.BorderSide(color: PdfColor.fromInt(0xFFCBD4D4), width: 0.7),
              bottom: pw.BorderSide(color: PdfColor.fromInt(0xFFCBD4D4), width: 0.7),
              horizontalInside: pw.BorderSide(color: PdfColor.fromInt(0xFFE2E8E8), width: 0.5),
            ),
            children: tableRows,
          ),
          pw.SizedBox(height: 12),
          pw.Container(
            padding: const pw.EdgeInsets.only(top: 9),
            decoration: pw.BoxDecoration(
              border: pw.Border(top: pw.BorderSide(color: PdfColor.fromInt(0xFFCBD4D4), width: 0.8))),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('Remaining Balance', style: pw.TextStyle(fontSize: 10,
                  fontWeight: pw.FontWeight.bold, color: PdfColor.fromInt(0xFF263638))),
                pw.Text('$currency ${balance.toStringAsFixed(2)}',
                  style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold,
                    color: PdfColor.fromInt(0xFF174E46))),
              ],
            ),
          ),
        ]);
      }

      final overallCurrencies = {
        ...overallReceivable.keys,
        ...overallPayable.keys,
      }.toList()..sort();

      pdf.addPage(pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(34),
        footer: (_) => pw.Container(
          margin: const pw.EdgeInsets.only(top: 12),
          padding: const pw.EdgeInsets.only(top: 6),
          decoration: pw.BoxDecoration(
            border: pw.Border(top: pw.BorderSide(color: PdfColor.fromInt(0xFFCBD4D4), width: 0.7)),
          ),
          child: pw.Align(
            alignment: pw.Alignment.center,
            child: pw.Text(
              'This is a system-generated party statement and does not require a signature.',
              style: pw.TextStyle(fontSize: 8, color: PdfColor.fromInt(0xFF718082)),
              textAlign: pw.TextAlign.center,
            ),
          ),
        ),
        build: (_) => [
          pw.Text('Party Statement', style: pw.TextStyle(
            fontSize: 18, fontWeight: pw.FontWeight.bold,
            color: PdfColor.fromInt(0xFF263638))),
          pw.SizedBox(height: 8),
          pw.Text('Name: $partyName', style: pw.TextStyle(
            fontSize: 11, fontWeight: pw.FontWeight.bold,
            color: PdfColor.fromInt(0xFF263638))),
          pw.SizedBox(height: 5),
          pw.Text('Statement Date: $statementDate',
            style: pw.TextStyle(fontSize: 9, color: PdfColor.fromInt(0xFF526568))),
          pw.SizedBox(height: 18),
          if (sections.isEmpty)
            pw.Text('No loan history is available for this party.',
              style: const pw.TextStyle(fontSize: 10))
          else ...[
            ...sections,
            pw.SizedBox(height: 24),
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColor.fromInt(0xFFCBD4D4), width: 0.8),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('Overall Outstanding',
                    style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold,
                      color: PdfColor.fromInt(0xFF263638))),
                  pw.SizedBox(height: 10),
                  ...overallCurrencies.map((currency) {
                    final receivable = overallReceivable[currency] ?? 0;
                    final payable = overallPayable[currency] ?? 0;
                    return pw.Padding(
                      padding: const pw.EdgeInsets.only(bottom: 8),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(currency, style: pw.TextStyle(fontSize: 9,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColor.fromInt(0xFF526568))),
                          pw.SizedBox(height: 4),
                          pw.Row(
                            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                            children: [
                              pw.Text('Receivable', style: const pw.TextStyle(fontSize: 9)),
                              pw.Text('$currency ${receivable.toStringAsFixed(2)}',
                                style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold,
                                  color: PdfColor.fromInt(0xFF174E46))),
                            ],
                          ),
                          pw.Row(
                            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                            children: [
                              pw.Text('Payable', style: const pw.TextStyle(fontSize: 9)),
                              pw.Text('$currency ${payable.toStringAsFixed(2)}',
                                style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold,
                                  color: PdfColor.fromInt(0xFF8A4545))),
                            ],
                          ),
                          pw.Divider(color: PdfColor.fromInt(0xFFE2E8E8)),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
        ],
      ));

      await Printing.sharePdf(
        bytes: await pdf.save(),
        filename: 'party_statement_$partyId.pdf',
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not share party statement: $error')),
      );
    }
  }

  Future<void> _openLedger(Map<String, dynamic> party) async {
    final id = (party['id'] as num).toInt();
    final loans = await PartyService.getLoansForParty(id);
    if (!mounted) return;
    await Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute(
        builder: (pageContext) => Scaffold(
          backgroundColor: Theme.of(pageContext).colorScheme.surfaceContainerLow,
          appBar: AppBar(
            title: Text('${party['name']} • Ledger'),
          ),
          body: SafeArea(
            top: false,
            child: loans.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppPagePadding.defaultHorizontal),
                      child: Text(appText(pageContext, 'No loan history for this party.', 'اس پارٹی کے قرض کی کوئی تاریخ موجود نہیں۔')),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 16),
                    itemCount: loans.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 2),
                    itemBuilder: (_, index) {
                      final loan = loans[index];
                      final isGiven = loan.loanType == 'given';
                      final color = isGiven ? Theme.of(pageContext).colorScheme.tertiary : Theme.of(pageContext).colorScheme.secondary;
                      final icon = isGiven ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded;
                      return Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () {
                            Navigator.of(pageContext).pop();
                            widget.onLoanTap(loan);
                          },
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                            decoration: BoxDecoration(
                              color: Theme.of(pageContext).colorScheme.surfaceContainer,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Theme.of(pageContext).colorScheme.outlineVariant),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.035),
                                  blurRadius: 12,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: color.withValues(alpha: 0.11),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(icon, color: color, size: 21),
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        isGiven ? 'Loan Given' : 'Loan Taken',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: Theme.of(pageContext).colorScheme.onSurface,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Outstanding: ${loan.currency.toUpperCase()} ${_money(loan.remainingAmount)}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 11.5, color: Theme.of(pageContext).hintColor),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        loan.lendingDate,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 10.5, color: Theme.of(pageContext).hintColor),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '${isGiven ? '+' : '-'} ${loan.currency.toUpperCase()} ${_money(loan.amount)}',
                                  maxLines: 1,
                                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: color),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.trim().toLowerCase();
    final tabParties = _parties.where((party) =>
      ((party['is_archived'] as num?)?.toInt() == 1) == _showArchived).toList();
    final filtered = tabParties.where((party) {
      if (query.isEmpty) return true;
      final searchable = [
        party['name'], party['phone'], party['email'], party['business_name'],
        party['city'], party['country'], party['cnic'], party['tax_number'],
      ].map((value) => value?.toString().toLowerCase() ?? '').join(' ');
      return searchable.contains(query);
    }).toList();

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
      appBar: AppBar(
        title: Text(appText(context, 'Manage Parties', 'پارٹیوں کا انتظام')),
        actions: [
          IconButton(
            tooltip: _searchVisible ? appText(context, 'Close search', 'تلاش بند کریں') : appText(context, 'Search parties', 'پارٹیاں تلاش کریں'),
            onPressed: () => setState(() {
              _searchVisible = !_searchVisible;
              if (!_searchVisible) _search = '';
            }),
            icon: Icon(_searchVisible ? Icons.close_rounded : Icons.search_rounded),
          ),
          IconButton(
            tooltip: appText(context, 'Add Party', 'پارٹی شامل کریں'),
            onPressed: () => _editParty(),
            icon: Icon(Icons.person_add_alt_1_rounded),
          ),
          const SizedBox(width: 4),
        ],
        bottom: TabBar(
          controller: _tabs,
          labelColor: Theme.of(context).colorScheme.primary,
          unselectedLabelColor: Theme.of(context).hintColor,
          indicatorColor: Theme.of(context).colorScheme.primary,
          onTap: (index) => setState(() => _showArchived = index == 1),
          tabs: [
            Tab(text: 'Active (${_parties.where((p) => (p['is_archived'] as num?)?.toInt() != 1).length})'),
            Tab(text: 'Archived (${_parties.where((p) => (p['is_archived'] as num?)?.toInt() == 1).length})'),
          ],
        ),
      ),
      body: Column(
        children: [
          if (_searchVisible)
            Padding(
              padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 10, AppPagePadding.defaultHorizontal, 8),
              child: TextField(
                autofocus: true,
                onChanged: (value) => setState(() => _search = value),
                decoration: InputDecoration(
                  hintText: appText(context, 'Search name, phone, email or city', 'نام، فون، ای میل یا شہر سے تلاش کریں'),
                  prefixIcon: Icon(Icons.search_rounded, color: Theme.of(context).colorScheme.primary),
                  suffixIcon: _search.isEmpty ? null : IconButton(
                    tooltip: 'Clear search',
                    onPressed: () => setState(() => _search = ''),
                    icon: Icon(Icons.close_rounded),
                  ),
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.surface,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 1.3)),
                ),
              ),
            ),
          if (!_loading && _parties.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: AppPagePadding.defaultHorizontal), child: _partyOverviewCard()),
          Expanded(
            child: _loading
                ? Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(_search.isEmpty ? Icons.people_outline_rounded : Icons.search_off_rounded,
                                size: 42, color: Theme.of(context).colorScheme.onSurfaceVariant),
                            const SizedBox(height: BottomSheet.fieldVerticalGap),
                            Text(_search.isNotEmpty ? appText(context, 'No matching parties found.', 'کوئی مماثل پارٹی نہیں ملی۔') : (_showArchived ? appText(context, 'No archived parties.', 'کوئی آرکائیو شدہ پارٹی نہیں۔') : appText(context, 'No active parties added yet.', 'ابھی کوئی فعال پارٹی شامل نہیں کی گئی۔')),
                                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontWeight: FontWeight.w600)),                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 100),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: BottomSheet.fieldVerticalGap),
                        itemBuilder: (context, index) {
                          final party = filtered[index];
                          final summary =
                              _partySummaries[(party['id'] as num).toInt()];
                          final balances =
                              (summary?['balances'] as List<dynamic>?) ?? [];
                              final phone = (party['phone'] ?? '').toString().trim();
                              final email = (party['email'] ?? '').toString().trim();
                              final city = (party['city'] ?? '').toString().trim();
                              final country = (party['country'] ?? '').toString().trim();
                              final currency = (party['currency']?.toString() ?? 'PKR').toUpperCase();
                              final business = (party['business_name'] ?? '').toString().trim();
                              final photo = party['profile_image_path']?.toString() ?? '';
                              final hasPhoto = photo.isNotEmpty && File(photo).existsSync();
                              final opening = (party['opening_balance'] as num?)?.toDouble() ?? 0;
                              return Container(
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.surfaceContainer,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                                  boxShadow: [
                                    BoxShadow(color: Colors.black.withValues(alpha: .055),
                                      blurRadius: 14, offset: const Offset(0, 5)),
                                  ],
                                ),
                                child: Material(
                                  color: Colors.transparent,
                                  borderRadius: BorderRadius.circular(12),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: null,
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(14, 13, 8, 13),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Container(
                                                padding: const EdgeInsets.all(2),
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  gradient: LinearGradient(colors: [Theme.of(context).colorScheme.primary, Theme.of(context).colorScheme.primaryContainer]),
                                                ),
                                                child: CircleAvatar(
                                                  radius: 23,
                                                  backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                                                  backgroundImage: hasPhoto ? FileImage(File(photo)) : null,
                                                  child: hasPhoto ? null : Icon(Icons.person_rounded, color: Theme.of(context).colorScheme.primary, size: 24),
                                                ),
                                              ),
                                              const SizedBox(width: 11),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Text(party['name']?.toString() ?? '',
                                                      maxLines: 1, overflow: TextOverflow.ellipsis,
                                                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurface)),
                                                    const SizedBox(height: 4),
                                                    Wrap(
                                                      spacing: 10,
                                                      runSpacing: 4,
                                                      crossAxisAlignment: WrapCrossAlignment.center,
                                                      children: [
                                                        if (phone.isNotEmpty) _partyInfo(Icons.phone_outlined, phone),
                                                        Text('Currency: $currency',
                                                          style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w800)),
                                                      ],
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              PopupMenuButton<String>(
                                                padding: EdgeInsets.zero,
                                                onSelected: (value) {
                                                  if (value == 'edit') _editParty(party);
                                                  if (value == 'statement') _sharePartyStatement(party);
                                                  if (value == 'archive') _togglePartyArchive(party, archive: true);
                                                  if (value == 'restore') _togglePartyArchive(party, archive: false);
                                                  if (value == 'delete') _deleteParty(party);
                                                },
                                                itemBuilder: (_) => [
                                                  const PopupMenuItem(value: 'statement', child: ListTile(dense: true, leading: Icon(Icons.picture_as_pdf_outlined), title: Text('Statement'))),
                                                  if (_showArchived)
                                                    PopupMenuItem(value: 'restore', child: ListTile(dense: true, leading: Icon(Icons.unarchive_outlined, color: Theme.of(context).colorScheme.primary), title: Text('Restore')))
                                                  else
                                                    const PopupMenuItem(value: 'archive', child: ListTile(dense: true, leading: Icon(Icons.archive_outlined), title: Text('Archive'))),
                                                  const PopupMenuItem(value: 'edit', child: ListTile(dense: true, leading: Icon(Icons.edit_outlined), title: Text('Edit'))),
                                                  PopupMenuItem(value: 'delete', child: ListTile(dense: true, leading: Icon(Icons.delete_outline, color: Theme.of(context).colorScheme.error), title: Text('Delete'))),
                                                ],
                                              ),
                                            ],
                                          ),
                                          if (email.isNotEmpty || city.isNotEmpty || country.isNotEmpty) ...[
                                            const SizedBox(height: 11),
                                            Wrap(
                                              spacing: 13, runSpacing: 6,
                                              children: [
                                                if (email.isNotEmpty) _partyInfo(Icons.mail_outline_rounded, email),
                                                if (city.isNotEmpty || country.isNotEmpty) _partyInfo(Icons.location_on_outlined, [city, country].where((v) => v.isNotEmpty).join(', ')),
                                              ],
                                            ),
                                          ],
                                          const SizedBox(height: 12),
                                          Container(
                                            width: double.infinity,
                                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
                                            decoration: BoxDecoration(
                                              color: Theme.of(context).colorScheme.surfaceContainerLow,
                                              borderRadius: BorderRadius.circular(12),
                                            ),
                                            child: Row(
                                              children: [
                                                Expanded(
                                                  child: balances.isEmpty
                                                      ? Row(children: [
                                                          Icon(Icons.receipt_long_outlined, size: 16, color: Theme.of(context).colorScheme.onSurfaceVariant),
                                                          const SizedBox(width: 7),
                                                          Flexible(child: Text('No loan history yet', style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant, fontWeight: FontWeight.w600))),
                                                        ])
                                                      : Wrap(
                                                          spacing: 7, runSpacing: 7,
                                                          children: balances.map((item) {
                                                            final isReceivable = item['loan_type'] == 'given';
                                                            final amount = (item['outstanding'] as num?) ?? 0;
                                                            final color = isReceivable ? Theme.of(context).colorScheme.tertiary : Theme.of(context).colorScheme.secondary;
                                                            final bg = isReceivable ? Theme.of(context).colorScheme.tertiaryContainer : Theme.of(context).colorScheme.secondaryContainer;
                                                            final label = isReceivable ? 'Receivable' : 'Payable';
                                                            return Container(
                                                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                                                              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
                                                              child: Text(item['currency'].toString() + ' ' + label + '  ' + _money(amount.toDouble()),
                                                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: color)),
                                                            );
                                                          }).toList(),
                                                        ),
                                                ),
                                                const SizedBox(width: 6),
                                                TextButton(
                                                  onPressed: () => _openLedger(party),
                                                  style: TextButton.styleFrom(
                                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                                    minimumSize: Size.zero,
                                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                                  ),
                                                  child: const Text('Ledger', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
                                                ),
                                              ],
                                            ),
                                          ),
                                          if (opening > 0) ...[
                                            const SizedBox(height: 9),
                                            _partyMeta('Opening balance', currency + ' ' + _money(opening)),
                                          ],
                                        ],
                                      ),
                                    ),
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

  Widget _partyInfo(IconData icon, String value) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
      const SizedBox(width: 4),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 190),
        child: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ),
    ],
  );

  Widget _partyMeta(String label, String value) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: TextStyle(fontSize: 9, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      const SizedBox(height: 2),
      Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.onSurface, fontWeight: FontWeight.w800)),
    ]),
  );

}