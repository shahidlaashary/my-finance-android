import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_form_sheet.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/app/theme/app_theme.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/core/files/attachment_service.dart';
import 'package:my_finance/core/currency/currency_catalog.dart';
import 'package:my_finance/modules/finance/models/loans_model.dart';
import 'package:my_finance/modules/parties/services/party_service.dart';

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

class _ManagePartiesState extends State<ManageParties> {
  List<Map<String, dynamic>> _parties = [];
  Map<String, double> _receivableByCurrency = {};
  Map<String, double> _payableByCurrency = {};
  int _partiesWithBalance = 0;
  bool _loading = true;
  bool _searchVisible = false;
  bool _showArchived = false;
  String _search = '';

  @override
  void initState() {
    super.initState();
    AppRefreshController.revision.addListener(_onAppDataChanged);
    _loadParties();
  }

  void _onAppDataChanged() { if (mounted) _loadParties(); }

  @override
  void dispose() {
    AppRefreshController.revision.removeListener(_onAppDataChanged);
    super.dispose();
  }

  Future<void> _loadParties() async {
    final parties = await PartyService.getParties(includeArchived: true);
    final receivable = <String, double>{};
    final payable = <String, double>{};
    var partiesWithBalance = 0;
    for (final party in parties) {
      if ((party['is_archived'] as num?)?.toInt() == 1) continue;
      final summary = await PartyService.getPartySummary((party['id'] as num).toInt());
      final balances = (summary['balances'] as List<dynamic>?) ?? [];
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
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(13)),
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
    final individuals = activeParties.where((p) => (p['party_type']?.toString() ?? 'Individual').toLowerCase() != 'business').length;
    final businesses = activeParties.length - individuals;
    return Container(
      margin: const EdgeInsets.only(top: 12, bottom: 4),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: AppTheme.sectionCardGradient(context),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: Theme.of(context).colorScheme.primary.withValues(alpha: .17), blurRadius: 16, offset: const Offset(0, 6))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 38, height: 38,
            decoration: BoxDecoration(color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: .16), borderRadius: BorderRadius.circular(12)),
            child: Icon(Icons.groups_2_rounded, color: Theme.of(context).colorScheme.onPrimary, size: 21)),
          const SizedBox(width: 10),
          Expanded(child: Text(appText(context, 'Parties Overview', 'پارٹیوں کا جائزہ'), style: TextStyle(color: Theme.of(context).colorScheme.onPrimary, fontSize: 15, fontWeight: FontWeight.w800))),
          Text('${activeParties.length} Active • $archivedCount Archived', style: TextStyle(color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: .9), fontSize: 11, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 13),
        Row(children: [
          Expanded(child: _overviewCount('Individuals', individuals, Icons.person_outline_rounded)),
          const SizedBox(width: 8),
          Expanded(child: _overviewCount('Businesses', businesses, Icons.business_outlined)),
          const SizedBox(width: 8),
          Expanded(child: _overviewCount('With Balance', _partiesWithBalance, Icons.account_balance_wallet_outlined)),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          _overviewAmount('RECEIVABLE', _receivableByCurrency, Theme.of(context).colorScheme.tertiary, Theme.of(context).colorScheme.tertiaryContainer),
          const SizedBox(width: 8),
          _overviewAmount('PAYABLE', _payableByCurrency, Theme.of(context).colorScheme.secondary, Theme.of(context).colorScheme.secondaryContainer),
        ]),
      ]),
    );
  }

  Widget _overviewCount(String label, int value, IconData icon) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
    decoration: BoxDecoration(color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: .13), borderRadius: BorderRadius.circular(12)),
    child: Row(children: [
      Icon(icon, color: Theme.of(context).colorScheme.onPrimary, size: 15),
      const SizedBox(width: 5),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('$value', style: TextStyle(color: Theme.of(context).colorScheme.onPrimary, fontSize: 14, fontWeight: FontWeight.w900)),
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: TextStyle(color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: .85), fontSize: 9, fontWeight: FontWeight.w600)),
      ])),
    ]),
  );

  String _money(num value) =>
      widget.hideBalances ? '••••••' : value.toStringAsFixed(2);

  Future<void> _editParty([Map<String, dynamic>? party]) async {
    final name = TextEditingController(text: party?['name']?.toString() ?? '');
    final phone = TextEditingController(text: party?['phone']?.toString() ?? '');
    final email = TextEditingController(text: party?['email']?.toString() ?? '');
    final cnic = TextEditingController(text: party?['cnic']?.toString() ?? '');
    final country = TextEditingController(text: party?['country']?.toString() ?? '');
    final city = TextEditingController(text: party?['city']?.toString() ?? '');
    final postalCode = TextEditingController(text: party?['postal_code']?.toString() ?? '');
    final openingBalance = TextEditingController(text: (party?['opening_balance'] ?? 0).toString());
    final notes = TextEditingController(text: party?['notes']?.toString() ?? '');
    final baseCurrency = await PartyService.getBaseCurrency();
    String currency = (party?['currency']?.toString() ?? baseCurrency).toUpperCase();
    String partyType = party?['party_type']?.toString() ?? 'Individual';
    String profilePath = party?['profile_image_path']?.toString() ?? '';
    XFile? pickedPhoto;
    XFile? selectedNoteImage;
    final List<PlatformFile> selectedNotePdfs = [];
    final existingPartyAttachments = party == null ? <dynamic>[] : await AttachmentService.getAttachments(ownerType: AttachmentOwnerTypes.party, ownerId: (party['id'] as num).toInt());
    final formKey = GlobalKey<FormState>();
    final picker = ImagePicker();

    InputDecoration inputDecoration(String label, IconData icon) => InputDecoration(
      labelText: label, prefixIcon: Icon(icon, size: 15), isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 7, vertical: 8),
      prefixIconConstraints: const BoxConstraints(minWidth: 24, minHeight: 40),
      isCollapsed: false,
      filled: true,
      fillColor: Theme.of(context).colorScheme.surfaceContainerLow,
      constraints: const BoxConstraints(minHeight: 42),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 1.4)),
    );
    Widget field(TextEditingController c, String label, IconData icon, {TextInputType? type, int lines = 1, String? Function(String?)? validator}) => TextFormField(
      controller: c, keyboardType: type, maxLines: lines, validator: validator,
      decoration: inputDecoration(label, icon),
    );
    Widget section(String label, IconData icon) => Padding(
      padding: const EdgeInsets.only(top: 11, bottom: 6),
      child: Row(children: [
        Icon(icon, color: Theme.of(context).colorScheme.primary, size: 17),
        const SizedBox(width: 7),
        Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurface)),
      ]),
    );
    Widget pair(Widget a, Widget b) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: a), const SizedBox(width: 7), Expanded(child: b),
    ]);

    final saved = await AppFormSheet.show<bool>(
      context: context, isScrollControlled: true, useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      manageKeyboardInsets: true,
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
                  AppFormSheetHeader(
                    title: party == null ? appText(context, 'Add New Party', 'نئی پارٹی شامل کریں') : appText(context, 'Edit Party', 'پارٹی میں ترمیم کریں'),
                    onClose: () => Navigator.pop(sheetContext, false),

                  ),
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
                                onPressed: () => showModalBottomSheet<void>(
                                  context: context, showDragHandle: true,
                                  builder: (photoContext) => SafeArea(child: Wrap(children: [
                                    ListTile(leading: Icon(Icons.photo_library_outlined), title: Text(appText(context, 'Choose from Gallery', 'گیلری سے منتخب کریں')), onTap: () { Navigator.pop(photoContext); choosePhoto(ImageSource.gallery); }),
                                    ListTile(leading: Icon(Icons.camera_alt_outlined), title: Text(appText(context, 'Take Photo', 'تصویر لیں')), onTap: () { Navigator.pop(photoContext); choosePhoto(ImageSource.camera); }),
                                    if (photoExists) ListTile(leading: Icon(Icons.delete_outline, color: Theme.of(context).colorScheme.error), title: Text(appText(context, 'Remove Photo', 'تصویر ہٹائیں')), onTap: () { Navigator.pop(photoContext); setSheetState(() { pickedPhoto = null; profilePath = ''; }); }),
                                  ])),
                                ),
                              ),
                            ),
                          ]),
                          const SizedBox(height: 3),
                          Text(appText(context, 'Party Profile Photo', 'پارٹی کی پروفائل تصویر'), style: TextStyle(fontSize: 10, color: Theme.of(context).hintColor)),
                        ])),
                        section('Basic Information', Icons.person_outline_rounded),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 4,
                              child: DropdownButtonFormField<String>(
                                value: partyType == 'Business' ? 'Business' : 'Individual',
                                isExpanded: true,
                                decoration: inputDecoration('Party Type', Icons.category_outlined),
                                items: [
                                  DropdownMenuItem(value: 'Individual', child: Text(appText(context, 'Individual', 'انفرادی'), overflow: TextOverflow.ellipsis)),
                                  DropdownMenuItem(value: 'Business', child: Text(appText(context, 'Business', 'کاروبار'), overflow: TextOverflow.ellipsis)),
                                ],
                                onChanged: (value) { if (value != null) setSheetState(() => partyType = value); },
                              ),
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              flex: 6,
                              child: field(name, 'Party Name *', Icons.badge_outlined, validator: (v) => v == null || v.trim().isEmpty ? 'Party name is required' : null),
                            ),
                          ],
                        ),
                        const SizedBox(height: 7),
                        pair(field(phone, 'Phone Number', Icons.phone_outlined, type: TextInputType.phone), field(email, 'Email Address', Icons.email_outlined, type: TextInputType.emailAddress)),
                        const SizedBox(height: 10),
                        section('Address Information', Icons.location_on_outlined),
                        pair(field(country, 'Country', Icons.public_outlined), field(city, 'City', Icons.location_city_outlined)),
                        const SizedBox(height: 10),
                        field(postalCode, 'Postal Code', Icons.markunread_mailbox_outlined),
                        section('Financial Settings', Icons.account_balance_wallet_outlined),
                        DropdownButtonFormField<String>(
                          value: CurrencyCatalog.supported.contains(currency) ? currency : 'PKR',
                          isExpanded: true,
                          decoration: inputDecoration('Currency *', Icons.currency_exchange_rounded),
                          items: CurrencyCatalog.supported.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
                          onChanged: (v) { if (v != null) setSheetState(() => currency = v); },
                        ),
                        const SizedBox(height: 10),
                        field(openingBalance, 'Opening Balance', Icons.account_balance_outlined, type: const TextInputType.numberWithOptions(decimal: true)),
                        section('Additional Information', Icons.notes_rounded),
                        TextFormField(
                          controller: notes,
                          maxLines: 2,
                          decoration: inputDecoration('Notes', Icons.sticky_note_2_outlined).copyWith(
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
                            suffixIconConstraints: const BoxConstraints(minWidth: 38, minHeight: 40),
                          ),
                        ),
                        if (existingPartyAttachments.isNotEmpty || selectedNoteImage != null || selectedNotePdfs.isNotEmpty)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerLow, borderRadius: BorderRadius.circular(10)),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ...existingPartyAttachments.map((item) => Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 3),
                                  child: Row(children: [
                                    Icon(Icons.attach_file, size: 15),
                                    const SizedBox(width: 6),
                                    Expanded(child: Text(item.fileName, maxLines: 1, overflow: TextOverflow.ellipsis)),
                                    Text(appText(context, 'Saved', 'محفوظ ہو گیا'), style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.primary)),
                                  ]),
                                )),
                                if (selectedNoteImage != null) Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 3),
                                  child: Row(children: [
                                    const Icon(Icons.image_outlined, size: 15),
                                    const SizedBox(width: 6),
                                    Expanded(child: Text(selectedNoteImage!.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
                                    IconButton(visualDensity: VisualDensity.compact, constraints: const BoxConstraints.tightFor(width: 28, height: 28), padding: EdgeInsets.zero,
                                      onPressed: () => setSheetState(() => selectedNoteImage = null),
                                      icon: const Icon(Icons.close_rounded, size: 16)),
                                  ]),
                                ),
                                ...selectedNotePdfs.asMap().entries.map((entry) => Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 3),
                                  child: Row(children: [
                                    Icon(Icons.insert_drive_file_outlined, size: 15),
                                    const SizedBox(width: 6),
                                    Expanded(child: Text(entry.value.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      constraints: const BoxConstraints.tightFor(width: 28, height: 28),
                                      padding: EdgeInsets.zero,
                                      onPressed: () => setSheetState(() => selectedNotePdfs.removeAt(entry.key)),
                                      icon: Icon(Icons.close_rounded, size: 16),
                                    ),
                                  ]),
                                )),
                              ],
                            ),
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
            email: email.text, partyType: partyType, country: country.text, city: city.text, postalCode: postalCode.text,
            openingBalance: opening, cnic: cnic.text,
            businessName: '', taxNumber: '',
            notes: notes.text, profileImagePath: storedPhoto);
        } else {
          partyId = (party['id'] as num).toInt();
          await PartyService.updateParty(id: partyId, name: name.text, phone: phone.text,
            currency: currency, email: email.text, partyType: partyType, country: country.text,
            city: city.text, postalCode: postalCode.text, openingBalance: opening, cnic: cnic.text,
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
    for (final c in [name, phone, email, cnic, country, city, postalCode, openingBalance, notes]) {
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

  Future<void> _openLedger(Map<String, dynamic> party) async {
    final id = (party['id'] as num).toInt();
    final loans = await PartyService.getLoansForParty(id);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * 0.72,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 0, AppPagePadding.defaultHorizontal, 8),
                child: Row(children: [
                  Expanded(
                    child: Text(
                      '${party['name']} • Ledger',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    icon: Icon(Icons.close),
                  ),
                ]),
              ),
              Expanded(
                child: loans.isEmpty
                    ? Center(child: Text(appText(context, 'No loan history for this party.', 'اس پارٹی کے قرض کی کوئی تاریخ موجود نہیں۔')))
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 16),
                        itemCount: loans.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 2),
                        itemBuilder: (_, index) {
                          final loan = loans[index];
                          final isGiven = loan.loanType == 'given';
                          final color = isGiven ? Theme.of(context).colorScheme.tertiary : Theme.of(context).colorScheme.secondary;
                          final icon = isGiven ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded;
                          return Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () {
                                Navigator.pop(sheetContext);
                                Navigator.pop(context);
                                widget.onLoanTap(loan);
                              },
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.onPrimary,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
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
                                              color: Theme.of(context).colorScheme.onSurface,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            'Outstanding: ${loan.currency.toUpperCase()} ${_money(loan.remainingAmount)}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(fontSize: 11.5, color: Theme.of(context).hintColor),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            loan.lendingDate,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(fontSize: 10.5, color: Theme.of(context).hintColor),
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
            ],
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
          if (!_loading)
            Padding(
              padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 10, AppPagePadding.defaultHorizontal, 4),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(color: Theme.of(context).colorScheme.onPrimary, borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Theme.of(context).colorScheme.outlineVariant)),
                child: Row(children: [
                  Expanded(child: _partyTabButton('Active', _parties.where((p) => (p['is_archived'] as num?)?.toInt() != 1).length, !_showArchived,
                    () => setState(() => _showArchived = false))),
                  const SizedBox(width: 4),
                  Expanded(child: _partyTabButton('Archived', _parties.where((p) => (p['is_archived'] as num?)?.toInt() == 1).length, _showArchived,
                    () => setState(() => _showArchived = true))),
                ]),
              ),
            ),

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
                            const SizedBox(height: 10),
                            Text(_search.isNotEmpty ? appText(context, 'No matching parties found.', 'کوئی مماثل پارٹی نہیں ملی۔') : (_showArchived ? appText(context, 'No archived parties.', 'کوئی آرکائیو شدہ پارٹی نہیں۔') : appText(context, 'No active parties added yet.', 'ابھی کوئی فعال پارٹی شامل نہیں کی گئی۔')),
                                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 100),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final party = filtered[index];
                          return FutureBuilder<Map<String, dynamic>>(
                            future: PartyService.getPartySummary((party['id'] as num).toInt()),
                            builder: (context, snapshot) {
                              final balances = (snapshot.data?['balances'] as List<dynamic>?) ?? [];
                              final phone = (party['phone'] ?? '').toString().trim();
                              final email = (party['email'] ?? '').toString().trim();
                              final city = (party['city'] ?? '').toString().trim();
                              final country = (party['country'] ?? '').toString().trim();
                              final currency = (party['currency']?.toString() ?? 'PKR').toUpperCase();
                              final partyType = (party['party_type']?.toString() ?? 'Individual');
                              final business = (party['business_name'] ?? '').toString().trim();
                              final photo = party['profile_image_path']?.toString() ?? '';
                              final hasPhoto = photo.isNotEmpty && File(photo).existsSync();
                              final opening = (party['opening_balance'] as num?)?.toDouble() ?? 0;
                              return Container(
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.onPrimary,
                                  borderRadius: BorderRadius.circular(19),
                                  border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                                  boxShadow: [
                                    BoxShadow(color: Colors.black.withValues(alpha: .055),
                                      blurRadius: 14, offset: const Offset(0, 5)),
                                  ],
                                ),
                                child: Material(
                                  color: Colors.transparent,
                                  borderRadius: BorderRadius.circular(19),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(19),
                                    onTap: () => _openLedger(party),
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
                                                    Row(children: [
                                                      Flexible(child: Text(business.isNotEmpty ? business : partyType,
                                                        maxLines: 1, overflow: TextOverflow.ellipsis,
                                                        style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.onSurfaceVariant, fontWeight: FontWeight.w500))),
                                                      const SizedBox(width: 6),
                                                      Container(width: 3, height: 3, decoration: BoxDecoration(color: Theme.of(context).colorScheme.outlineVariant, shape: BoxShape.circle)),
                                                      const SizedBox(width: 6),
                                                      Text(currency, style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w800)),
                                                    ]),
                                                  ],
                                                ),
                                              ),
                                              PopupMenuButton<String>(
                                                padding: EdgeInsets.zero,
                                                onSelected: (value) {
                                                  if (value == 'edit') _editParty(party);
                                                  if (value == 'archive') _togglePartyArchive(party, archive: true);
                                                  if (value == 'restore') _togglePartyArchive(party, archive: false);
                                                  if (value == 'delete') _deleteParty(party);
                                                },
                                                itemBuilder: (_) => [
                                                  const PopupMenuItem(value: 'edit', child: ListTile(dense: true, leading: Icon(Icons.edit_outlined), title: Text('Edit'))),
                                                  if (_showArchived)
                                                    PopupMenuItem(value: 'restore', child: ListTile(dense: true, leading: Icon(Icons.unarchive_outlined, color: Theme.of(context).colorScheme.primary), title: Text('Restore to Active')))
                                                  else
                                                    const PopupMenuItem(value: 'archive', child: ListTile(dense: true, leading: Icon(Icons.archive_outlined), title: Text('Archive'))),
                                                  PopupMenuItem(value: 'delete', child: ListTile(dense: true, leading: Icon(Icons.delete_outline, color: Theme.of(context).colorScheme.error), title: Text('Delete'))),
                                                ],
                                              ),
                                            ],
                                          ),
                                          if (phone.isNotEmpty || email.isNotEmpty || city.isNotEmpty || country.isNotEmpty) ...[
                                            const SizedBox(height: 11),
                                            Wrap(
                                              spacing: 13, runSpacing: 6,
                                              children: [
                                                if (phone.isNotEmpty) _partyInfo(Icons.phone_outlined, phone),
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
                                              borderRadius: BorderRadius.circular(13),
                                            ),
                                            child: balances.isEmpty
                                                ? Row(children: [
                                                    Icon(Icons.receipt_long_outlined, size: 16, color: Theme.of(context).colorScheme.onSurfaceVariant),
                                                    SizedBox(width: 7),
                                                    Text('No loan history yet', style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant, fontWeight: FontWeight.w600)),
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
                                                        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(9)),
                                                        child: Text(item['currency'].toString() + ' ' + label + '  ' + _money(amount.toDouble()),
                                                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: color)),
                                                      );
                                                    }).toList(),
                                                  ),
                                          ),
                                          if (opening > 0) ...[
                                            const SizedBox(height: 9),
                                            _partyMeta('Opening balance', currency + ' ' + _money(opening)),
                                          ],
                                          const SizedBox(height: 7),
                                          Row(children: [
                                            Icon(Icons.menu_book_outlined, size: 13, color: Theme.of(context).colorScheme.onSurfaceVariant),
                                            const SizedBox(width: 5),
                                            Text('Tap to view ledger', style: TextStyle(fontSize: 9, color: Theme.of(context).colorScheme.onSurfaceVariant, fontWeight: FontWeight.w600)),
                                            const Spacer(),
                                            Text('PARTY', style: TextStyle(fontSize: 9, letterSpacing: 1.0, color: Theme.of(context).colorScheme.outline, fontWeight: FontWeight.w800)),
                                            const SizedBox(width: 7),
                                          ]),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _partyTabButton(String label, int count, bool selected, VoidCallback onTap) => InkWell(
    borderRadius: BorderRadius.circular(11),
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
      decoration: BoxDecoration(
        color: selected ? Theme.of(context).colorScheme.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800,
          color: selected ? Colors.white : Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: selected ? Colors.white.withValues(alpha: .18) : Theme.of(context).colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text('$count', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800,
            color: selected ? Colors.white : Theme.of(context).colorScheme.onSurfaceVariant)),
        ),
      ]),
    ),
  );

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
      borderRadius: BorderRadius.circular(9),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: TextStyle(fontSize: 9, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      const SizedBox(height: 2),
      Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.onSurface, fontWeight: FontWeight.w800)),
    ]),
  );

}
