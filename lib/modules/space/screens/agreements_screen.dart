import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:camera/camera.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image/image.dart' as img;
import 'package:google_mlkit_selfie_segmentation/google_mlkit_selfie_segmentation.dart';
import 'package:my_finance/core/files/attachment_service.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import 'package:my_finance/modules/space/services/agreement_template_service.dart';
import 'package:my_finance/modules/space/services/agreement_template_document_service.dart';
import 'package:my_finance/modules/space/screens/template_editor_screen.dart' show AgreementTemplateEmbedBuilder;
import 'package:my_finance/modules/space/services/agreement_pdf_service.dart';
import 'package:my_finance/modules/space/services/agreement_territory_service.dart';
import 'package:my_finance/modules/space/services/agreement_format_service.dart';
import 'package:my_finance/modules/space/services/vendor_stamp_service.dart';

/// My Space agreements create, edit aur review karne ki screen.
class AgreementsScreen extends StatefulWidget {
  const AgreementsScreen({super.key});

  @override
  State<AgreementsScreen> createState() => AgreementsScreenState();
}

class AgreementsScreenState extends State<AgreementsScreen> {
  Future<List<Map<String, Object?>>>? _records;

  @override
  void initState() {
    super.initState();
    refreshAgreements();
  }

  void refreshAgreements() {
    _records = MySpaceService.instance.getAgreements();
    if (mounted) setState(() {});
  }

  Future<void> _openForm([Map<String, Object?>? record]) async {
    await Navigator.push(context, MaterialPageRoute(
      builder: (_) => AgreementFormScreen(record: record),
    ));
    refreshAgreements();
  }


  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, Object?>>>(
    future: _records,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) return Center(child: Text('Unable to load Agreements: ${snapshot.error}'));
      final rows = snapshot.data ?? [];
      if (rows.isEmpty) {
        final colors = Theme.of(context).colorScheme;
        return Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Icon(Icons.handshake_outlined, size: 26, color: colors.onPrimaryContainer),
                ),
                const SizedBox(height: 9),
                Text('Agreements', textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text('Manage your agreements.',
                  maxLines: 1, softWrap: false, textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
                const SizedBox(height: 11),
                FilledButton.icon(
                  onPressed: () => _openForm(),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add Agreement'),
                ),
              ],
            ),
          ),
        );
      }
      return ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        itemCount: rows.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final row = rows[index];
          final cardTitle = (row['template_title_snapshot']?.toString().trim().isNotEmpty ?? false)
              ? row['template_title_snapshot'].toString()
              : (row['title']?.toString() ?? '');
          final reason = row['category']?.toString().trim() ?? '';
          final subtitle = [
            if (reason.isNotEmpty) 'Reason: $reason',
            row['party_one'],
            row['party_two'],
            row['status'],
          ].where((v) => v != null && v.toString().trim().isNotEmpty).join(' • ');
          return Card(child: ListTile(
            leading: CircleAvatar(
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
              child: Icon(Icons.handshake_outlined, color: Theme.of(context).colorScheme.onPrimaryContainer)),
            title: Text(cardTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(subtitle.isEmpty ? (row['description']?.toString() ?? '') : subtitle,
              maxLines: 2, overflow: TextOverflow.ellipsis),
            onTap: () => _showDetails(context, row),
            trailing: PopupMenuButton<String>(
              position: PopupMenuPosition.under,
              padding: EdgeInsets.zero,
              onSelected: (value) async {
                if (value == 'edit') {
                  await _openForm(row);
                } else if (value == 'share') {
                  await AgreementPdfService.instance.shareAgreement(row);
                } else if (value == 'terminate') {
                  await _terminateAgreement(row);
                } else if (value == 'reinstate') {
                  await _reinstateAgreement(row);
                } else if (value == 'delete') {
                  final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
                    title: const Text('Delete agreement?'),
                    content: Text('“${row['title']}” will be permanently removed.'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
                    ],
                  ));
                  if (yes == true) {
                    await MySpaceService.instance.deleteAgreement(row['id'] as int);
                    refreshAgreements();
                  }
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'edit',
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.edit_outlined, size: 18),
                    SizedBox(width: 10),
                    Text('Edit'),
                  ]),
                ),
                const PopupMenuItem(
                  value: 'share',
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.share_outlined, size: 18),
                    SizedBox(width: 10),
                    Text('Share PDF'),
                  ]),
                ),
                if (row['status']?.toString() == 'Terminated')
                  const PopupMenuItem(
                    value: 'reinstate',
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.restore_rounded, size: 18),
                      SizedBox(width: 10),
                      Text('Reinstate'),
                    ]),
                  )
                else
                  const PopupMenuItem(
                    value: 'terminate',
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.block_outlined, size: 18),
                      SizedBox(width: 10),
                      Text('Terminate'),
                    ]),
                  ),
                const PopupMenuItem(
                  value: 'delete',
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.delete_outline_rounded, size: 18),
                    SizedBox(width: 10),
                    Text('Delete'),
                  ]),
                ),
              ],
            ),
          ));
        },
      );
    },
  );

  Future<void> _terminateAgreement(Map<String, Object?> row) async {
    final dateController = TextEditingController(
      text: DateTime.now().toIso8601String().split('T').first,
    );
    String? selectedReason;
    var saving = false;
    try {
      final result = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: const Text('Terminate Agreement'),
            content: SizedBox(
              width: 420,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(
                  '“${row['title']}” will be marked as Terminated. This will not delete the agreement.',
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: dateController,
                  readOnly: true,
                  decoration: const InputDecoration(
                    labelText: 'Termination Date',
                    border: OutlineInputBorder(),
                    isDense: true,
                    suffixIcon: Icon(Icons.calendar_month_outlined),
                  ),
                  onTap: () async {
                    final initial = DateTime.tryParse(dateController.text) ?? DateTime.now();
                    final picked = await showDatePicker(
                      context: dialogContext,
                      initialDate: initial,
                      firstDate: DateTime(1950),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null) {
                      dateController.text = picked.toIso8601String().split('T').first;
                      setDialogState(() {});
                    }
                  },
                ),
                const SizedBox(height: 12),
                CompactDropdownButtonFormField<String>(
                  value: selectedReason,
                  decoration: const InputDecoration(
                    labelText: 'Termination Reason',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    'Mutual Agreement',
                    'Contract Breach',
                    'Payment Issues',
                    'Rights Reversion',
                    'Early Termination',
                    'Other',
                  ].map((reason) => DropdownMenuItem(
                    value: reason,
                    child: Text(reason),
                  )).toList(),
                  onChanged: (value) => setDialogState(() => selectedReason = value),
                ),
              ]),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              FilledButton.icon(
                onPressed: saving || dateController.text.trim().isEmpty || selectedReason == null
                    ? null
                    : () => Navigator.pop(dialogContext, true),
                icon: const Icon(Icons.block_outlined),
                label: const Text('Terminate Agreement'),
              ),
            ],
          ),
        ),
      );
      if (result != true || !mounted) return;
      await MySpaceService.instance.terminateAgreement(
        row['id'] as int,
        terminationDate: dateController.text.trim(),
        reason: selectedReason!,
      );
      refreshAgreements();
      if (mounted) {
      }
    } finally {
      dateController.dispose();
    }
  }

  Future<void> _reinstateAgreement(Map<String, Object?> row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reinstate Agreement?'),
        content: Text('“${row['title']}” will be restored from Terminated status. Its active status will be recalculated using its Agreement Date and expiry dates.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.restore_rounded),
            label: const Text('Reinstate'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await MySpaceService.instance.reinstateAgreement(row['id'] as int);
    refreshAgreements();
    if (mounted) {
    }
  }

  Future<void> openAgreementDetails(Map<String, Object?> row) async {
    if (!mounted) return;
    await _showDetails(context, row);
  }

  Future<void> _showDetails(BuildContext context, Map<String, Object?> row) async {
    final pageFormat = await AgreementPdfService.instance.resolvePageFormat(row);
    if (!context.mounted) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.92,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Agreement Preview',
                      style: Theme.of(sheetContext).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(sheetContext),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: PdfPreview(
                build: (pageFormat) => AgreementPdfService.instance.build(
                  row,
                  pageFormat: pageFormat,
                ),
                initialPageFormat: pageFormat,
                canChangePageFormat: false,
                allowPrinting: false,
                allowSharing: false,
                canDebug: false,
                pdfFileName: 'Agreement_Preview.pdf',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AgreementFormScreen extends StatefulWidget {
  const AgreementFormScreen({super.key, this.record});
  final Map<String, Object?>? record;

  @override
  State<AgreementFormScreen> createState() => _AgreementFormScreenState();
}

class _AgreementFormScreenState extends State<AgreementFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title, _category, _partyOne, _partyTwo, _end, _description, _notes;
  late String _status;
  bool _saving = false;
  bool _previewing = false;
  bool _stageTwo = false;
  int? _recordId;
  int? _selectedTemplateId;
  String _pageSize = 'Legal';
  static const List<String> _pageSizes = ['A3', 'A4', 'A5', 'Legal', 'Letter', 'Custom Size'];
  static const List<String> _firstPartyRoleOptions = ['Owner / Rights Holder', 'Authorized Representative'];
  static const List<String> _secondPartyRoleOptions = ['Exclusive Rights Licensee', 'Authorized Representative'];
  List<String> _agreementDescriptions = [];
  bool _enableDescriptionOnForm = true;
  int _stampDescriptionDropdownRevision = 0;
  static const List<String> _stampAgentOptions = ['Self', 'Signatory'];
  List<String> _reasonOptions = AgreementTemplateService.reasons.toList();
  String _firstPartySign = '';
  String _secondPartySign = '';
  String _firstPartyThumbprint = '';
  String _secondPartyThumbprint = '';
  String _firstPartySigned = '';
  String _secondPartySigned = '';
  bool _isTerminated = false;
  String _agreementFormat = '';
  String _clauseBodySnapshot = '';
  late final TextEditingController _labelName, _address, _territory, _termYears, _tracks, _firstPartyRole, _secondPartyRole, _agreementDate, _witnessName, _firstPartySignedController, _secondPartySignedController, _terminationDate, _terminationReason, _signatureLabel, _agreementClauses;
  late quill.QuillController _clausesEditor;
  final FocusNode _clausesFocus = FocusNode();
  final ScrollController _clausesToolbarScrollController = ScrollController();
  final List<Map<String, TextEditingController>> _eStampTrackRows = [];
  final List<Map<String, Object?>> _customFormatFields = [];
  final Map<String, TextEditingController> _customFieldControllers = {};
  String _lastSyncedStampApplicant = '';
  final List<Map<String, String>> _selectedAttachments = [];
  final ImagePicker _imagePicker = ImagePicker();
  String _stampId = '';
  String _stampBarcodeValue = '';
  late final TextEditingController _stampType, _stampAmount, _stampDescription, _stampApplicant, _stampCnic, _stampFather, _stampAgent, _stampIssueDate, _stampValidity, _stampAmountWords, _reason, _stampVendor;
  int? _stampVendorCityId;
  int? _stampSerial;
  late Future<List<Map<String, Object?>>> _stampVendorOptions;
  static const Map<String, String> _stampProvinceCodes = {
    'Punjab': 'PB', 'Sindh': 'SD', 'Khyber Pakhtunkhwa': 'KPK',
    'Balochistan': 'BL', 'Islamabad Capital Territory': 'ICT',
    'Gilgit-Baltistan': 'GB', 'Azad Jammu & Kashmir': 'AJK',
  };
  bool get _isEStampFormat => _agreementFormat == 'E-Stamp';
  bool _applyVendorStamp = false;
  bool _vendorStampVisible = false;
  int? _selectedVendorStampId;
  List<Map<String, Object?>> _vendorStampOptions = [];
  Map<String, Object?>? _vendorStampSnapshot;
  String _newStampId(Map<String, Object?> vendor) {
    final random = math.Random.secure();
    final suffix = List.generate(16, (_) => random.nextInt(16).toRadixString(16)).join().toUpperCase();
    return '${vendor['province_code']}-${vendor['city_code']}-$suffix';
  }

  static String _formatPakistaniCnic(String value) {
    final digits = value.replaceAll(RegExp(r'\D'), '');
    final limited = digits.substring(0, math.min(13, digits.length));
    if (limited.length <= 5) return limited;
    if (limited.length <= 12) return '${limited.substring(0, 5)}-${limited.substring(5)}';
    return '${limited.substring(0, 5)}-${limited.substring(5, 12)}-${limited.substring(12)}';
  }

  void _syncStampIdPrefix(Map<String, Object?> vendor) {
    final suffix = RegExp(r'([A-F0-9]{16})$').firstMatch(_stampId)?.group(1);
    final generated = suffix ?? _newStampId(vendor).split('-').skip(2).join('-');
    _stampId = '${vendor['province_code']}-${vendor['city_code']}-$generated';
  }

  @override
  void initState() {
    super.initState();
    final r = widget.record ?? {};
    _recordId = (r['id'] as num?)?.toInt();
    _selectedTemplateId = (r['template_id'] as num?)?.toInt();
    _stageTwo = (r['agreement_stage'] as num?)?.toInt() == 2;
    _title = TextEditingController(text: r['title']?.toString() ?? '');
    _category = TextEditingController(text: r['category']?.toString() ?? '');
    final savedPageSize = r['page_size']?.toString() ?? '';
    _pageSize = _pageSizes.contains(savedPageSize) ? savedPageSize : 'Legal';
    _partyOne = TextEditingController(text: r['party_one']?.toString() ?? '');
    _partyTwo = TextEditingController(text: r['party_two']?.toString() ?? '');
    _end = TextEditingController(text: r['end_date']?.toString() ?? '');
    _description = TextEditingController(text: r['description']?.toString() ?? '');
    final rawNotes = r['notes']?.toString() ?? '';
    final stampMatch = RegExp(r'\[\[ESTAMP_DATA:([^\]]+)\]\]').firstMatch(rawNotes);
    Map<String, dynamic> stampMeta = {};
    if (stampMatch != null) { try { stampMeta = Map<String, dynamic>.from(jsonDecode(utf8.decode(base64Decode(stampMatch.group(1)!)))); } catch (_) {} }
    final vendorStampMatch = RegExp(r'\[\[VENDOR_STAMP_DATA:([^\]]+)\]\]').firstMatch(rawNotes);
    Map<String, dynamic> vendorStampMeta = {};
    if (vendorStampMatch != null) { try { vendorStampMeta = Map<String, dynamic>.from(jsonDecode(utf8.decode(base64Decode(vendorStampMatch.group(1)!)))); } catch (_) {} }
    _applyVendorStamp = vendorStampMeta['enabled'] == true;
    _selectedVendorStampId = (vendorStampMeta['id'] as num?)?.toInt();
    _vendorStampSnapshot = vendorStampMeta.isEmpty ? null : Map<String, Object?>.from(vendorStampMeta);
    final agreementMetaMatch = RegExp(r'\[\[AGREEMENT_DATA:([^\]]+)\]\]').firstMatch(rawNotes);
    Map<String, dynamic> agreementMeta = {};
    if (agreementMetaMatch != null) { try { agreementMeta = Map<String, dynamic>.from(jsonDecode(utf8.decode(base64Decode(agreementMetaMatch.group(1)!)))); } catch (_) {} }
    _stampId = stampMeta['id']?.toString() ?? '';
    _stampBarcodeValue = stampMeta['barcode_value']?.toString() ?? '';
    _notes = TextEditingController(text: rawNotes
      .replaceAll(RegExp(r'\n?\[\[ESTAMP_DATA:[^\]]+\]\]'), '')
      .replaceAll(RegExp(r'\n?\[\[AGREEMENT_DATA:[^\]]+\]\]'), '')
      .replaceAll(RegExp(r'\n?\[\[VENDOR_STAMP_DATA:[^\]]+\]\]'), '')
      .replaceAll(RegExp(r'\n?\[\[PARTY_THUMBPRINTS:[^\]]+\]\]'), '').trim());
    _status = r['status']?.toString() ?? 'Draft';
    _firstPartySign = r['first_party_sign']?.toString() ?? '';
    _secondPartySign = r['second_party_sign']?.toString() ?? '';
    final thumbMatch = RegExp(r'\[\[PARTY_THUMBPRINTS:([^\]]+)\]\]').firstMatch(rawNotes);
    if (thumbMatch != null) {
      try {
        final thumbMeta = Map<String, dynamic>.from(jsonDecode(utf8.decode(base64Decode(thumbMatch.group(1)!))));
        _firstPartyThumbprint = thumbMeta['first_party']?.toString() ?? '';
        _secondPartyThumbprint = thumbMeta['second_party']?.toString() ?? '';
      } catch (_) {}
    }
    
    _isTerminated = r['status']?.toString() == 'Terminated';
    final savedFormat = r['template_title_snapshot']?.toString() ?? '';
    _agreementFormat = savedFormat == 'E-Stamp' || savedFormat == 'General' ? savedFormat : '';
    if (_agreementFormat.isNotEmpty) _loadVendorStampOptions();
    final savedCustomValues = agreementMeta['custom_field_values'] ?? stampMeta['custom_field_values'];
    if (savedCustomValues is Map) {
      for (final entry in savedCustomValues.entries) {
        _customFieldControllers[entry.key.toString()] =
            TextEditingController(text: entry.value?.toString() ?? '');
      }
    }
    if (_agreementFormat.isNotEmpty) _loadCustomFormatFields();
    _labelName = TextEditingController(text: r['label_name']?.toString() ?? '');
    _address = TextEditingController(text: r['address']?.toString() ?? '');
    _territory = TextEditingController(text: r['territory']?.toString() ?? 'Worldwide');
    _termYears = TextEditingController(text: r['term_years']?.toString() ?? '10');
    _tracks = TextEditingController(text: r['track_details']?.toString() ?? '');
    _firstPartyRole = TextEditingController(text: r['first_party_role']?.toString() ?? _firstPartyRoleOptions.first);
    _secondPartyRole = TextEditingController(text: r['second_party_role']?.toString() ?? _secondPartyRoleOptions.first);
    _agreementDate = TextEditingController(text: r['agreement_date']?.toString() ?? '');
    _witnessName = TextEditingController(text: r['witness_name']?.toString() ?? '');
    _firstPartySignedController = TextEditingController(text: r['first_party_signed']?.toString() ?? '');
    _secondPartySignedController = TextEditingController(text: r['second_party_signed']?.toString() ?? '');
    _signatureLabel = TextEditingController(text: r['signature_label']?.toString() ?? '');
    final initialClauseBody = r['template_body_snapshot']?.toString().trim().isNotEmpty == true
        ? r['template_body_snapshot'].toString()
        : r['agreement_clauses']?.toString() ?? '';
    _clauseBodySnapshot = initialClauseBody;
    _agreementClauses = TextEditingController(
      text: AgreementTemplateDocumentService.toPlainText(initialClauseBody),
    );
    _clausesEditor = quill.QuillController(
      document: AgreementTemplateDocumentService.decode(initialClauseBody),
      selection: const TextSelection.collapsed(offset: 0),
    );
    _clausesEditor.addListener(_onClausesChanged);
    _terminationDate = TextEditingController(text: r['termination_date']?.toString() ?? '');
    _terminationReason = TextEditingController(text: r['termination_reason']?.toString() ?? '');
    _stampType = TextEditingController(text: stampMeta['type']?.toString() ?? 'Low Denomination');
    _stampAmount = TextEditingController(text: stampMeta['amount']?.toString() ?? 'Rs 500/-');
    final savedStampDescription = stampMeta['description']?.toString() ?? 'Affidavit';
    _stampDescription = TextEditingController(text: savedStampDescription);
    _loadDescriptionSettings();
    _stampApplicant = TextEditingController(text: stampMeta['applicant']?.toString() ?? agreementMeta['applicant']?.toString() ?? r['party_one']?.toString() ?? '');
    _stampCnic = TextEditingController(text: _formatPakistaniCnic(r['cnic']?.toString() ?? stampMeta['cnic']?.toString() ?? agreementMeta['cnic']?.toString() ?? ''));
    _loadEStampTrackRows(_tracks.text);
    for (final row in _eStampTrackRows) {
      if (row['artist']!.text.trim().isEmpty) row['artist']!.text = _stampApplicant.text.trim();
    }
    _lastSyncedStampApplicant = _stampApplicant.text.trim();
    _stampApplicant.addListener(_syncApplicantToTrackArtists);
    if (_partyOne.text.trim().isEmpty) _partyOne.text = _stampApplicant.text;
    _stampFather = TextEditingController(text: stampMeta['s/o']?.toString() ?? agreementMeta['s/o']?.toString() ?? '');
    final savedStampAgent = stampMeta['agent']?.toString() ?? agreementMeta['agent']?.toString() ?? 'Self';
    final normalizedStampAgent = savedStampAgent == 'Authorized Representative'
        ? 'Signatory'
        : savedStampAgent;
    _stampAgent = TextEditingController(
      text: _stampAgentOptions.contains(normalizedStampAgent)
          ? normalizedStampAgent
          : 'Self',
    );
    _stampIssueDate = TextEditingController(text: stampMeta['issue_date']?.toString() ?? '');
    _stampValidity = TextEditingController(text: stampMeta['validity']?.toString() ?? '');
    _stampAmountWords = TextEditingController(text: stampMeta['amount_words']?.toString() ?? '');
    _stampAmount.addListener(_syncStampAmountWords);
    if (_stampAmountWords.text.trim().isEmpty) _syncStampAmountWords();
    final savedStampReason = _category.text.trim().isNotEmpty
        ? _category.text.trim()
        : 'Music Rights Agreement';
    _reason = TextEditingController(text: savedStampReason);
    _refreshReasonOptions();
    _stampVendor = TextEditingController(text: stampMeta['vendor']?.toString() ?? '');
    _stampVendorCityId = (stampMeta['vendor_city_id'] as num?)?.toInt();
    _stampSerial = (stampMeta['vendor_serial'] as num?)?.toInt();
    if (_stampBarcodeValue.isEmpty) {
      _stampBarcodeValue = RegExp(r'([A-Z0-9]+-[A-Z0-9]+-\d+)')
          .firstMatch(_stampVendor.text)?.group(1) ?? '';
    }
    if (!_isEStampFormat && _title.text.trim().isEmpty) _title.text = _reason.text;
    if (_agreementFormat.isNotEmpty) {
      _loadReasonClauses();
    }
    _refreshStampVendorOptions();
    if (_isEStampFormat) _loadVendorStampOptions();
  }

  void _scrollClausesToolbar(double direction) {
    if (!_clausesToolbarScrollController.hasClients) return;
    final position = _clausesToolbarScrollController.position;
    final target = (_clausesToolbarScrollController.offset + direction * 260)
        .clamp(0.0, position.maxScrollExtent).toDouble();
    _clausesToolbarScrollController.animateTo(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  Future<void> _loadVendorStampOptions({Map<String, Object?>? formatConfig}) async {
    if (!_isEStampFormat) {
      if (mounted) setState(() {
        _vendorStampVisible = false;
        _vendorStampOptions = [];
        _selectedVendorStampId = null;
        _vendorStampSnapshot = null;
        _applyVendorStamp = false;
      });
      return;
    }
    final vendorCityId = _stampVendorCityId;
    final stamps = vendorCityId == null
        ? <Map<String, Object?>>[]
        : await VendorStampService.instance.getVendorStamps(vendorId: vendorCityId);
    if (!mounted) return;
    final config = formatConfig ?? (_agreementFormat.isEmpty
        ? <String, Object?>{}
        : await AgreementFormatService.instance.getFormat(_agreementFormat));
    if (!mounted) return;
    setState(() {
      _vendorStampVisible = config['visible'] == true ||
          config['vendorStampVisible'] == true ||
          config['vendorStampEnabled'] == true;
      _vendorStampOptions = stamps;
      if (_vendorStampVisible && _selectedVendorStampId == null) {
        final vendorDefaults = config['defaultVendorStampByVendor'];
        final vendorDefault = vendorDefaults is Map ? vendorDefaults['$vendorCityId'] : null;
        final defaultId = (vendorDefault as num?)?.toInt();
        if (defaultId != null && stamps.any((item) => item['id'] == defaultId)) {
          _selectedVendorStampId = defaultId;
        }
      }
      if (_selectedVendorStampId != null && _vendorStampSnapshot == null) {
        final selected = stamps.where((item) => item['id'] == _selectedVendorStampId);
        if (selected.isNotEmpty) _vendorStampSnapshot = Map<String, Object?>.from(selected.first);
      }
      // Settings is the single master switch. A disabled feature must never
      // apply a vendor stamp, regardless of the saved agreement metadata.
      _applyVendorStamp = _vendorStampVisible &&
          _selectedVendorStampId != null &&
          stamps.any((item) => item['id'] == _selectedVendorStampId);
    });
  }

  Future<void> _selectVendorStamp(int? id) async {
    if (id == null) {
      setState(() { _selectedVendorStampId = null; _vendorStampSnapshot = null; });
      return;
    }
    final stamp = await VendorStampService.instance.getVendorStamp(id);
    if (!mounted || stamp == null) return;
    if (stamp['vendor_id'] != _stampVendorCityId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This stamp belongs to a different E-Stamp vendor.')),
      );
      return;
    }
    setState(() {
      _selectedVendorStampId = id;
      _vendorStampSnapshot = Map<String, Object?>.from(stamp);
      _applyVendorStamp = true;
    });
  }

  Future<void> _viewSelectedVendorStamp() async {
    final stamp = _vendorStampSnapshot;
    if (stamp == null) return;
    final imageData = stamp['image_data']?.toString() ?? '';
    final rawText = stamp['text_value']?.toString() ?? '';
    Map<String, dynamic> design = {};
    try {
      final decoded = jsonDecode(rawText);
      if (decoded is Map) design = Map<String, dynamic>.from(decoded);
    } catch (_) {}
    final centerText = design['center']?.toString() ?? rawText;
    final topText = design['topArc']?.toString() ?? '';
    final bottomText = design['bottomArc']?.toString() ?? '';
    final blocks = (design['textBlocks'] is List)
        ? (design['textBlocks'] as List).whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item)).toList()
        : <Map<String, dynamic>>[];
    final colorValue = stamp['ink_color']?.toString() ?? '#B3261E';
    Color ink;
    try { ink = Color(int.parse(colorValue.replaceFirst('#', '0xFF'))); }
    catch (_) { ink = Colors.red.shade800; }
    final scale = ((stamp['size_scale'] as num?)?.toDouble() ?? 1).clamp(.6, 1.6).toDouble();
    await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: Text(stamp['name']?.toString() ?? 'Stamp Preview'),
      content: SizedBox(width: 300, child: Center(child: Opacity(
        opacity: ((stamp['opacity'] as num?)?.toDouble() ?? 1).clamp(.1, 1).toDouble(),
        child: Transform.rotate(
          angle: ((stamp['rotation'] as num?)?.toDouble() ?? 0) * 3.14159 / 180,
          child: Container(
            width: (stamp['shape'] == 'Round' ? 140 : 210) * scale,
            height: (stamp['shape'] == 'Round' ? 140 : 86) * scale,
            decoration: BoxDecoration(
              shape: stamp['shape'] == 'Round' ? BoxShape.circle : BoxShape.rectangle,
              border: Border.all(color: ink, width: 3),
              borderRadius: stamp['shape'] == 'Round' ? null : BorderRadius.circular(8),
            ),
            child: Stack(fit: StackFit.expand, children: [
              if (imageData.isNotEmpty)
                Image.memory(base64Decode(imageData), fit: BoxFit.contain),
              Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (topText.isNotEmpty)
                      Text(topText, textAlign: TextAlign.center,
                        style: TextStyle(color: ink, fontWeight: FontWeight.bold, fontSize: 8)),
                    ...blocks.where((b) => (b['text']?.toString() ?? '').trim().isNotEmpty).map((b) {
                      final align = b['align'] == 'Left' ? TextAlign.left
                          : b['align'] == 'Right' ? TextAlign.right : TextAlign.center;
                      return SizedBox(width: double.infinity, child: Text(
                        b['text']?.toString() ?? '',
                        textAlign: align,
                        style: TextStyle(
                          color: ink,
                          fontSize: (b['fontSize'] as num?)?.toDouble() ?? 10,
                          fontWeight: b['bold'] == true ? FontWeight.bold : FontWeight.normal,
                          fontStyle: b['italic'] == true ? FontStyle.italic : FontStyle.normal,
                        ),
                      ));
                    }),
                    if (blocks.isEmpty && centerText.isNotEmpty)
                      Text(centerText, textAlign: TextAlign.center,
                        style: TextStyle(color: ink, fontWeight: FontWeight.bold)),
                    if (bottomText.isNotEmpty)
                      Text(bottomText, textAlign: TextAlign.center,
                        style: TextStyle(color: ink, fontWeight: FontWeight.bold, fontSize: 8)),
                  ],
                ),
              ),
            ]),
          ),
        ),
      ))),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
    ));
  }

  Future<void> _loadCustomFormatFields() async {
    final format = _agreementFormat;
    if (format != 'General' && format != 'E-Stamp') return;
    final config = await AgreementFormatService.instance.getFormat(format);
    final fields = (config['fields'] as List? ?? [])
        .whereType<Map>()
        .where((field) => field['custom'] == true)
        .map((field) => Map<String, Object?>.from(field))
        .toList();
    for (final field in fields) {
      final key = field['key'].toString();
      _customFieldControllers.putIfAbsent(key, () => TextEditingController());
    }
    if (!mounted || _agreementFormat != format) return;
    setState(() {
      _customFormatFields..clear()..addAll(fields);
    });
  }

  Map<String, String> get _customFieldValues => {
    for (final entry in _customFieldControllers.entries)
      entry.key: entry.value.text,
  };

  List<Widget> _customFieldsForStage(String stage) =>
      _customFormatFields.where((field) =>
        field['stage'] == stage && field['visible'] != false).map((field) {
          final key = field['key'].toString();
          return _field(
            _customFieldControllers[key]!,
            field['label']?.toString() ?? 'Custom Field',
            required: field['required'] == true,
          );
        }).toList();

  Future<void> _refreshReasonOptions() async {
    final titles = await AgreementTemplateService.instance.getReasonTitles();
    if (!mounted) return;
    final selected = _reason.text.trim();
    if (_recordId != null && selected.isNotEmpty && !titles.contains(selected)) {
      // Keep a deleted/renamed Reason visible only while editing its existing agreement.
      titles.add(selected);
    }
    if (selected.isEmpty || !titles.contains(selected)) {
      _reason.text = titles.contains('Music Rights Agreement')
          ? 'Music Rights Agreement'
          : (titles.isNotEmpty ? titles.first : AgreementTemplateService.defaultTitle);
      _category.text = _reason.text;
    }
    setState(() => _reasonOptions = titles);
    if (_reason.text.trim() != selected && _agreementFormat.isNotEmpty) {
      await _loadReasonClauses();
    }
  }

  Future<void> _loadReasonClauses() async {
    final selectedReason = _reason.text.trim();
    final templateRecord = await AgreementTemplateService.instance
        .getTemplateRecordForReason(selectedReason);
    var clauses = templateRecord?['body']?.toString() ??
        await AgreementTemplateService.instance.getTemplateForReason(selectedReason);
    var richSnapshot = templateRecord?['body']?.toString() ??
        await AgreementTemplateService.instance.getRichTemplateForReason(selectedReason);
    final selectedTemplateId = (templateRecord?['id'] as num?)?.toInt();
    if (clauses.trim().isEmpty && widget.record?['category']?.toString() == selectedReason) {
      // If its template was deleted, keep the clause snapshot already attached to this saved agreement.
      clauses = widget.record?['template_body_snapshot']?.toString() ??
          widget.record?['agreement_clauses']?.toString() ?? '';
      richSnapshot = clauses;
    }
    if (!mounted || _reason.text.trim() != selectedReason) return;
    _selectedTemplateId = selectedTemplateId;
    _loadClausesIntoEditor(richSnapshot);
    setState(() {});
  }

  void _syncApplicantToTrackArtists() {
    final applicant = _stampApplicant.text.trim();
    final previousApplicant = _lastSyncedStampApplicant;
    if (applicant == previousApplicant) return;

    for (final row in _eStampTrackRows) {
      final artist = row['artist']!;
      final currentArtist = artist.text.trim();
      if (currentArtist.isEmpty || currentArtist == previousApplicant) {
        artist.text = applicant;
      }
    }
    _lastSyncedStampApplicant = applicant;
  }

  void _loadEStampTrackRows(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        for (final item in decoded) {
          if (item is Map) {
            _eStampTrackRows.add({
              'track_title': TextEditingController(text: item['track_title']?.toString() ?? ''),
              'artist': TextEditingController(text: item['artist']?.toString() ?? ''),
              'lyricist': TextEditingController(text: item['lyricist']?.toString() ?? ''),
              'composer': TextEditingController(text: item['composer']?.toString() ?? ''),
            });
          }
        }
      }
    } catch (_) {
      // Older records stored one free-text track per line; retain each as a title.
      for (final line in raw.split('\n').map((value) => value.trim()).where((value) => value.isNotEmpty)) {
        _eStampTrackRows.add({
          'track_title': TextEditingController(text: line),
          'artist': TextEditingController(),
          'lyricist': TextEditingController(),
          'composer': TextEditingController(),
        });
      }
    }
    if (_eStampTrackRows.isEmpty) _addEStampTrackRow(notify: false);
  }

  void _addEStampTrackRow({bool notify = true}) {
    _eStampTrackRows.add({
      'track_title': TextEditingController(),
      'artist': TextEditingController(text: _stampApplicant.text.trim()),
      'lyricist': TextEditingController(),
      'composer': TextEditingController(),
    });
    if (notify && mounted) setState(() {});
  }

  void _removeEStampTrackRow(int index) {
    final row = _eStampTrackRows.removeAt(index);
    for (final controller in row.values) { controller.dispose(); }
    if (_eStampTrackRows.isEmpty) _addEStampTrackRow(notify: false);
    setState(() {});
  }

  String _eStampTrackDetailsJson() => jsonEncode(_eStampTrackRows.map((row) => {
    for (final entry in row.entries) entry.key: entry.value.text.trim(),
  }).where((row) => row.values.any((value) => value.isNotEmpty)).toList());

  Widget _buildEStampTrackEditor() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Padding(
        padding: EdgeInsets.only(bottom: 8),
        child: Text('Track Details', style: TextStyle(fontWeight: FontWeight.w600)),
      ),
      ..._eStampTrackRows.asMap().entries.map((entry) {
        final index = entry.key;
        final row = entry.value;
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              border: Border.all(color: Theme.of(context).dividerColor),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(children: [
              Row(children: [
                Expanded(child: Text('Track ${index + 1}', style: const TextStyle(fontWeight: FontWeight.w600))),
                if (_eStampTrackRows.length > 1)
                  IconButton(
                    tooltip: 'Remove track',
                    visualDensity: VisualDensity.compact,
                    onPressed: _saving ? null : () => _removeEStampTrackRow(index),
                    icon: const Icon(Icons.delete_outline),
                  ),
              ]),
              TextFormField(controller: row['track_title'], decoration: const InputDecoration(labelText: 'Track Title', border: OutlineInputBorder(), isDense: true)),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: TextFormField(controller: row['artist'], decoration: const InputDecoration(labelText: 'Artist', border: OutlineInputBorder(), isDense: true))),
                const SizedBox(width: 8),
                Expanded(child: TextFormField(controller: row['lyricist'], decoration: const InputDecoration(labelText: 'Lyricist', border: OutlineInputBorder(), isDense: true))),
              ]),
              const SizedBox(height: 8),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: TextFormField(
                    controller: row['composer'],
                    decoration: const InputDecoration(labelText: 'Composer', border: OutlineInputBorder(), isDense: true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 56,
                    child: OutlinedButton.icon(
                      onPressed: _saving ? null : () => _addEStampTrackRow(),
                      icon: const Icon(Icons.add),
                      label: const Text('Add Track'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 56),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                    ),
                  ),
                ),
              ]),
            ]),
          ),
        );
      }),
    ],
  );

  @override
  void dispose() {
    _clausesToolbarScrollController.dispose();
    _stampAmount.removeListener(_syncStampAmountWords);
    _stampApplicant.removeListener(_syncApplicantToTrackArtists);
    for (final row in _eStampTrackRows) { for (final controller in row.values) { controller.dispose(); } }
    for (final controller in _customFieldControllers.values) { controller.dispose(); }
    _clausesEditor.dispose();
    _clausesFocus.dispose();
    for (final c in [_title, _category, _partyOne, _partyTwo, _end, _description, _notes,
      _labelName, _address, _territory, _termYears, _tracks, _firstPartyRole, _secondPartyRole, _agreementDate, _witnessName, _firstPartySignedController, _secondPartySignedController, _terminationDate, _terminationReason, _signatureLabel, _agreementClauses, _stampType, _stampAmount, _stampDescription, _stampApplicant, _stampCnic, _stampFather, _stampAgent, _stampIssueDate, _stampValidity, _stampAmountWords, _reason, _stampVendor]) { c.dispose(); }
    super.dispose();
  }


  String _stampVendorInformation(Map<String, Object?> row, int serial) =>
      '${row['vendor_name']} | ${row['province_code']}-${row['city_code']}-$serial | District Courts, ${row['city']}';

  void _refreshStampVendorOptions() {
    _stampVendorOptions = MySpaceService.instance.getEStampVendorCities().then((allRows) {
      final previousVendor = _stampVendor.text.split('|').first.trim().toLowerCase();
      return allRows.where((row) {
        final isActive = (row['is_active'] as int? ?? 1) == 1;
        final isCurrentSelection = _stampVendorCityId != null &&
            row['id'] == _stampVendorCityId;
        final isSavedVendorBeingEdited = _recordId != null &&
            previousVendor.isNotEmpty &&
            row['vendor_name'].toString().toLowerCase() == previousVendor;
        return isActive || isCurrentSelection || isSavedVendorBeingEdited;
      }).toList();
    });
    _stampVendorOptions.then((rows) {
      if (!mounted || rows.isEmpty) return;
      // Issued Agreements keep their saved vendor metadata and identifier
      // prefix unchanged. Vendor edits only affect newly created Agreements.
      if (_recordId != null || widget.record?['id'] != null) return;      Map<String, Object?>? selected;
      if (_stampVendorCityId != null) {
        for (final row in rows) {
          if (row['id'] == _stampVendorCityId) { selected = row; break; }
        }
        if (selected == null) _stampSerial = null;
      }
      if (selected == null && _stampVendor.text.trim().isNotEmpty) {
        final oldVendor = _stampVendor.text.split('|').first.trim().toLowerCase();
        for (final row in rows) {
          if (row['vendor_name'].toString().toLowerCase() == oldVendor) {
            selected = row;
            break;
          }
        }
      }
      selected ??= rows.first;
      _stampVendorCityId = selected['id'] as int;
      _stampVendor.text = _stampVendorInformation(
        selected, _stampSerial ?? selected['next_serial'] as int);
      _syncStampIdPrefix(selected);
      setState(() {});
      _loadVendorStampOptions();
    });
  }

  String _stampCityCode(String city) {
    final words = city.trim().split(RegExp(r'\s+')).where((v) => v.isNotEmpty).toList();
    if (words.length > 1) return words.take(3).map((v) => v[0]).join().toUpperCase();
    return words.isEmpty ? '' : words.first.substring(0, words.first.length < 3 ? words.first.length : 3).toUpperCase();
  }

  Future<void> _editStampVendorCity({Map<String, Object?>? existing}) async {
    final cityController = TextEditingController(text: existing?['city']?.toString() ?? '');
    final cityCodeController = TextEditingController(
      text: existing?['city_code']?.toString() ?? _stampCityCode(existing?['city']?.toString() ?? ''),
    );
    final vendorController = TextEditingController(text: existing?['vendor_name']?.toString() ?? '');
    var province = existing?['province']?.toString() ?? 'Punjab';
    final formKey = GlobalKey<FormState>();
    try {
      final result = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: Text(existing == null ? 'Add Vendor' : 'Edit Vendor'),
            content: SizedBox(
              width: 420,
              child: Form(
                key: formKey,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextFormField(
                    controller: vendorController,
                    decoration: const InputDecoration(labelText: 'Vendor Person Name', border: OutlineInputBorder(), isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), constraints: const BoxConstraints.tightFor(height: 48)),
                    validator: (v) => v == null || v.trim().isEmpty ? 'Vendor name is required' : null,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: cityController,
                          onChanged: (_) => setDialogState(() { cityCodeController.text = _stampCityCode(cityController.text); }),
                          decoration: const InputDecoration(labelText: 'City', border: OutlineInputBorder(), isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), constraints: const BoxConstraints.tightFor(height: 48)),
                          validator: (v) => v == null || v.trim().isEmpty ? 'City is required' : null,
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 104,
                        child: TextFormField(
                          controller: cityCodeController,
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(labelText: 'City Code', border: OutlineInputBorder(), isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), constraints: const BoxConstraints.tightFor(height: 48)),
                          validator: (v) => v == null || v.trim().isEmpty ? 'City code is required' : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  CompactDropdownButtonFormField<String>(
                    value: _stampProvinceCodes.containsKey(province) ? province : 'Punjab',
                    decoration: const InputDecoration(labelText: 'Province / Territory', border: OutlineInputBorder(), isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), constraints: const BoxConstraints.tightFor(height: 48)),
                    items: _stampProvinceCodes.keys.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
                    onChanged: (v) => setDialogState(() => province = v ?? 'Punjab'),
                  ),
                ]),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
              FilledButton(
                onPressed: () async {
                  if (!formKey.currentState!.validate()) return;
                  try {
                    final provinceCode = _stampProvinceCodes[province]!;
                    final values = {
                      'vendorName': vendorController.text.trim(),
                      'city': cityController.text.trim(),                      'cityCode': cityCodeController.text.trim().toUpperCase(),                      'province': province,
                      'provinceCode': provinceCode,
                    };
                    if (existing == null) {
                      await MySpaceService.instance.addEStampVendorCity(
                        vendorName: values['vendorName']!, city: values['city']!,
                        cityCode: values['cityCode']!, province: values['province']!,
                        provinceCode: values['provinceCode']!);
                    } else {
                      await MySpaceService.instance.updateEStampVendorCity(
                        id: existing['id'] as int, vendorName: values['vendorName']!,
                        city: values['city']!, cityCode: values['cityCode']!,
                        province: values['province']!, provinceCode: values['provinceCode']!);
                    }
                    if (dialogContext.mounted) Navigator.pop(dialogContext, true);
                  } catch (error) {
                    if (!dialogContext.mounted) return;
                    final message = error is FormatException ? error.message.toString() : error.toString();
                    await showDialog<void>(
                      context: dialogContext,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Unable to save vendor'),
                        content: Text(message),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('OK'),
                          ),
                        ],
                      ),
                    );
                  }
                },
                child: const Text('Save'),
              ),
            ],
          ),
        ),
      );
      if (result == true && mounted) {
        _refreshStampVendorOptions();
      }
    } finally {
      cityController.dispose();
      cityCodeController.dispose();
      vendorController.dispose();
    }
  }

  Future<void> _manageStampVendors() async {
    var rows = await MySpaceService.instance.getEStampVendorCities();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          titlePadding: const EdgeInsets.fromLTRB(24, 8, 16, 0),
          contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          title: Row(
            children: [
              const Expanded(child: Text('Manage Vendors')),
              IconButton(
                tooltip: 'Add Vendor',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(width: 36, height: 36),
                onPressed: () async {
                  await _editStampVendorCity();
                  rows = await MySpaceService.instance.getEStampVendorCities();
                  setDialogState(() {});
                },
                icon: const Icon(Icons.add_circle_outline_rounded, size: 24),
              ),
            ],
          ),
          content: SizedBox(
            width: 480,
            height: 480,
            child: Column(children: [
              Expanded(child: ListView.separated(
                padding: const EdgeInsets.only(left: 0, right: 2),
                itemCount: rows.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final row = rows[index];
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      row['vendor_name'].toString(),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text('${row['province_code']}-${row['city_code']} • ${row['city']}'),
                    trailing: PopupMenuButton<String>(
                      tooltip: 'Vendor actions',
                      icon: const Icon(Icons.more_vert),
                      onSelected: (action) async {
                        if (action == 'edit') {
                          await _editStampVendorCity(existing: row);
                          rows = await MySpaceService.instance.getEStampVendorCities();
                          setDialogState(() {});
                        } else if (action == 'delete') {
                          final confirmed = await showDialog<bool>(
                            context: dialogContext,
                            builder: (ctx) => AlertDialog(
                              title: const Text('Delete vendor?'),
                              content: Text('Delete ${row['vendor_name']} and its associated city details from the vendor list?'),
                              actions: [
                                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                                FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
                              ],
                            ),
                          );
                          if (confirmed == true) {
                            try {
                              await MySpaceService.instance.deleteEStampVendorCity(row['id'] as int);
                              rows = await MySpaceService.instance.getEStampVendorCities();
                              setDialogState(() {});
                            } on StateError catch (error) {
                              if (!dialogContext.mounted) return;
                              await showDialog<void>(
                                context: dialogContext,
                                builder: (ctx) => AlertDialog(
                                  title: const Text('Vendor is in use'),
                                  content: Text(error.message),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(ctx),
                                      child: const Text('OK'),
                                    ),
                                  ],
                                ),
                              );
                            }
                          }
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem<String>(
                          value: 'edit',
                          child: Row(
                            children: [
                              Icon(Icons.edit_outlined, size: 20),
                              SizedBox(width: 12),
                              Text('Edit'),
                            ],
                          ),
                        ),
                        PopupMenuItem<String>(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(Icons.delete_outline, size: 20),
                              SizedBox(width: 12),
                              Text('Delete'),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              )),
            ]),
          ),
        ),
      ),
    );
    if (mounted) _refreshStampVendorOptions();
  }

  static const List<String> _stampOnes = [
    'Zero', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine',
    'Ten', 'Eleven', 'Twelve', 'Thirteen', 'Fourteen', 'Fifteen', 'Sixteen',
    'Seventeen', 'Eighteen', 'Nineteen',
  ];
  static const List<String> _stampTens = [
    '', '', 'Twenty', 'Thirty', 'Forty', 'Fifty', 'Sixty', 'Seventy', 'Eighty', 'Ninety',
  ];

  String _stampNumberWords(int value) {
    if (value < 20) return _stampOnes[value];
    if (value < 100) {
      final remainder = value % 10;
      return '${_stampTens[value ~/ 10]}${remainder == 0 ? '' : ' ${_stampOnes[remainder]}'}';
    }
    if (value < 1000) {
      final remainder = value % 100;
      return '${_stampOnes[value ~/ 100]} Hundred${remainder == 0 ? '' : ' ${_stampNumberWords(remainder)}'}';
    }
    for (final unit in <(int, String)>[
      (10000000, 'Crore'), (100000, 'Lakh'), (1000, 'Thousand'),
    ]) {
      if (value >= unit.$1) {
        final quotient = value ~/ unit.$1;
        final remainder = value % unit.$1;
        return '${_stampNumberWords(quotient)} ${unit.$2}${remainder == 0 ? '' : ' ${_stampNumberWords(remainder)}'}';
      }
    }
    return '';
  }

  void _syncStampAmountWords() {
    final match = RegExp(r'\d[\d,]*').firstMatch(_stampAmount.text);
    if (match == null) {
      _stampAmountWords.clear();
      return;
    }
    final amount = int.tryParse(match.group(0)!.replaceAll(',', ''));
    if (amount == null || amount < 0 || amount > 999999999) {
      _stampAmountWords.clear();
      return;
    }
    _stampAmountWords.text = '${_stampNumberWords(amount)} Rupees Only';
  }

  String _formatStampDate(DateTime value) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${value.day.toString().padLeft(2, '0')} ${months[value.month - 1]} ${value.year}';
  }

  String _formatStampDateTime(DateTime value) {
    final hour = value.hour % 12 == 0 ? 12 : value.hour % 12;
    final minute = value.minute.toString().padLeft(2, '0');
    final second = value.second.toString().padLeft(2, '0');
    final day = value.day.toString().padLeft(2, '0');
    final month = value.month.toString().padLeft(2, '0');
    final period = value.hour >= 12 ? 'PM' : 'AM';
    return '$day/$month/${value.year} ${hour.toString().padLeft(2, '0')}:$minute:$second $period';
  }

  Future<void> _pickStampIssueDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year, now.month, now.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    final selected = DateTime(picked.year, picked.month, picked.day, now.hour, now.minute, now.second);
    final validity = selected.add(const Duration(days: 7));
    setState(() {
      _stampIssueDate.text = _formatStampDateTime(selected);
      _stampValidity.text = _formatStampDateTime(validity);
    });
  }

  Widget _withCompactDropdownWidth(Widget Function(double width) builder) =>
      LayoutBuilder(builder: (context, constraints) => builder(constraints.maxWidth));

  Future<void> _loadDescriptionSettings() async {
    final service = AgreementFormatService.instance;
    final descriptions = await service.getDescriptions();
    final allowAdd = await service.getEnableDescriptionOnForm();
    final saved = _stampDescription.text.trim();
    if (widget.record != null && saved.isNotEmpty &&
        !descriptions.contains(saved)) {
      // Preserve the selected value while editing an agreement.
      descriptions.add(saved);
    }
    if (!mounted) return;
    setState(() {
      _agreementDescriptions = descriptions;
      _enableDescriptionOnForm = allowAdd;
      if (widget.record == null ||
          !_agreementDescriptions.contains(_stampDescription.text.trim())) {
        _stampDescription.text = descriptions.isNotEmpty ? descriptions.first : '';
      }
    });
  }

  Future<void> _addDescriptionFromForm() async {
    final controller = TextEditingController();
    try {
      final value = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Add Description'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Description',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              child: const Text('Add'),
            ),
          ],
        ),
      );
      if (value == null || value.trim().isEmpty || !mounted) return;
      await AgreementFormatService.instance.addDescription(value);
      await _loadDescriptionSettings();
      if (mounted) setState(() => _stampDescription.text = value.trim());
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())));
    } finally {
      controller.dispose();
    }
  }

  Future<void> _addAttachment(String path, String name) async {
    if (!_selectedAttachments.any((item) => item['path'] == path) && mounted) {
      setState(() => _selectedAttachments.add({'path': path, 'name': name}));
    }
  }

  Future<void> _pickFiles() async {
    final result = await FilePicker.platform.pickFiles(allowMultiple: true, type: FileType.any);
    if (result == null) return;
    for (final file in result.files) {
      if (file.path != null) await _addAttachment(file.path!, file.name);
    }
  }

  Future<void> _takePhoto() async {
    final photo = await _imagePicker.pickImage(source: ImageSource.camera, imageQuality: 90);
    if (photo != null) await _addAttachment(photo.path, photo.name);
  }

  Future<void> _pickGallery() async {
    final photos = await _imagePicker.pickMultiImage(imageQuality: 90);
    for (final photo in photos) { await _addAttachment(photo.path, photo.name); }
  }

  Widget _field(TextEditingController controller, String label, {int lines = 1, bool required = false}) =>
    Padding(padding: const EdgeInsets.only(bottom: 12), child: TextFormField(
      controller: controller, maxLines: lines,
      onChanged: (_) { if (mounted) setState(() {}); },
      decoration: InputDecoration(
        labelText: label, border: const OutlineInputBorder(), isDense: true,
        suffixIcon: label == 'Notes' ? PopupMenuButton<String>(
          tooltip: 'Attach files', icon: const Icon(Icons.attach_file_rounded),
          onSelected: (value) {
            if (value == 'files') _pickFiles();
            if (value == 'camera') _takePhoto();
            if (value == 'gallery') _pickGallery();
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'files', child: Text('Browse Files')),
            PopupMenuItem(value: 'camera', child: Text('Scan / Camera')),
            PopupMenuItem(value: 'gallery', child: Text('Gallery')),
          ],
        ) : null,
      ),
      validator: required ? (v) => v == null || v.trim().isEmpty ? 'Required' : null : null,
    ));

  Future<void> _selectTerritories() async {
    final selected = _territory.text.trim().isEmpty || _territory.text.trim() == 'Worldwide'
        ? <String>{'Worldwide'}
        : _territory.text.split(',').map((v) => v.trim()).where((v) => v.isNotEmpty).toSet();
    final searchController = TextEditingController();
    final continents = AgreementTerritoryService.regions.entries.take(6).toList();
    final result = await showDialog<Set<String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final query = searchController.text.trim().toLowerCase();
          final worldwideMatches = 'worldwide'.contains(query);
          final visibleContinents = continents.where((entry) =>
              entry.key.toLowerCase().contains(query) ||
              entry.value.any((country) => country.toLowerCase().contains(query))).toList();
          void toggle(String name, bool? value) {
            setDialogState(() {
              if (name == 'Worldwide' && value == true) {
                selected..clear()..add('Worldwide');
                return;
              }
              selected.remove('Worldwide');
              if (value == true) {
                selected.add(name);
              } else {
                selected.remove(name);
              }
              if (selected.isEmpty) selected.add('Worldwide');
            });
          }

          return AlertDialog(
            title: const Text('Select Territories'),
            content: SizedBox(
              width: 420,
              height: 460,
              child: Column(children: [
                TextField(
                  controller: searchController,
                  decoration: InputDecoration(
                    hintText: 'Search continents or countries',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () { searchController.clear(); setDialogState(() {}); },
                    ),
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (_) => setDialogState(() {}),
                ),
                const SizedBox(height: 8),
                Expanded(child: ListView(
                  children: [
                    if (worldwideMatches)
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Worldwide', style: TextStyle(fontWeight: FontWeight.w600)),
                        value: selected.contains('Worldwide'),
                        onChanged: (value) => toggle('Worldwide', value),
                      ),
                    ...visibleContinents.map((entry) {
                      final continent = entry.key;
                      final countries = entry.value.where((country) =>
                          query.isEmpty ||
                          continent.toLowerCase().contains(query) ||
                          country.toLowerCase().contains(query)).toList();
                      final allSelected = selected.contains(continent) ||
                          (entry.value.isNotEmpty && entry.value.every(selected.contains));
                      final someSelected = selected.contains(continent) ||
                          entry.value.any(selected.contains);
                      return ExpansionTile(
                        key: PageStorageKey<String>('territory-$continent'),
                        tilePadding: EdgeInsets.zero,
                        childrenPadding: const EdgeInsets.only(left: 12),
                        initiallyExpanded: query.isNotEmpty,
                        title: Text(continent, style: const TextStyle(fontWeight: FontWeight.w600)),
                        leading: Checkbox(
                          value: allSelected ? true : (someSelected ? null : false),
                          tristate: true,
                          onChanged: (value) {
                            setDialogState(() {
                              selected.remove('Worldwide');
                              if (value == true) {
                                selected.removeWhere(entry.value.contains);
                                selected.add(continent);
                              } else {
                                selected.remove(continent);
                                selected.removeWhere(entry.value.contains);
                              }
                              if (selected.isEmpty) selected.add('Worldwide');
                            });
                          },
                        ),
                        children: countries.map((country) => CheckboxListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(country),
                          value: selected.contains(continent) || selected.contains(country),
                          onChanged: (value) {
                            selected.remove(continent);
                            toggle(country, value);
                          },
                        )).toList(),
                      );
                    }),
                  ],
                )),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    selected.contains('Worldwide') ? 'Worldwide' : selected.length.toString() + ' selected',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, selected),
                child: const Text('Apply'),
              ),
            ],
          );
        },
      ),
    );
    searchController.dispose();
    if (result != null && mounted) {
      setState(() => _territory.text = AgreementTerritoryService.normalizeForPdf(result));
    }
  }

  Future<void> _captureSignature({required bool secondParty}) async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _AgreementSignatureDialog(partyName: secondParty ? _partyTwo.text : _partyOne.text),
    );
    if (result != null && mounted) setState(() {
      if (secondParty) {
        _secondPartySign = result;
      } else {
        _firstPartySign = result;
      }
    });
  }

  Future<void> _captureThumbprint({required bool secondParty}) async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _ThumbImpressionDialog(
        partyName: secondParty ? _partyTwo.text : _partyOne.text,
      ),
    );
    if (result == null || !mounted) return;
    try {
      final payload = Map<String, dynamic>.from(jsonDecode(result));
      final imageData = payload['image']?.toString() ?? '';
      setState(() {
        if (secondParty) {
          _secondPartyThumbprint = imageData;
        } else {
          _firstPartyThumbprint = imageData;
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Thumb impression capture ho gaya.')),
      );
    } catch (error) {
      debugPrint('Invalid fingerprint capture payload: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Thumb image process nahi ho saki. Dobara capture karein.')),
        );
      }
    }
  }

  DateTime? get _agreementDateValue => DateTime.tryParse(_agreementDate.text);
  DateTime? get _calculatedExpiryDate {
    final enteredExpiry = DateTime.tryParse(_end.text);
    if (enteredExpiry != null) return enteredExpiry;
    final agreementDate = _agreementDateValue;
    if (agreementDate == null) return null;
    final years = int.tryParse(_termYears.text) ?? 10;
    return DateTime(agreementDate.year + years, agreementDate.month, agreementDate.day);
  }
  String get _effectiveStatus {
    if (_isTerminated) return 'Terminated';
    final agreementDate = _agreementDateValue;
    if (agreementDate == null) return 'Draft';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final agreementDay = DateTime(agreementDate.year, agreementDate.month, agreementDate.day);
    if (today.isBefore(agreementDay)) return 'Draft';
    final expiry = _calculatedExpiryDate;
    if (expiry != null && !today.isBefore(expiry)) return 'Expired';
    return 'Active';
  }

  Future<void> _terminateAgreement() async {
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Terminate Agreement?'),
      content: const Text('This agreement will be marked Terminated. Record the termination date and an optional reason.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Terminate')),
      ],
    ));
    if (yes == true && mounted) setState(() {
      _isTerminated = true;
      if (_terminationDate.text.isEmpty) {
        final now = DateTime.now();
        _terminationDate.text = now.toIso8601String().split('T').first;
      }
    });
  }


  Future<String?> _missingRequiredFormatField() async {
    if (_agreementFormat != 'General' && _agreementFormat != 'E-Stamp') return null;
    final config = await AgreementFormatService.instance.getFormat(_agreementFormat);
    final values = <String, String>{
      'agreement_heading': _reason.text,
      'party_one': _stageTwo ? _partyOne.text : _stampApplicant.text,
      's/o': _stampFather.text,
      'address': _address.text,
      'category': _reason.text,
      'party_two': _partyTwo.text,
      'label_name': _labelName.text,
      'territory': _territory.text,
      'term_years': _termYears.text,
      'agreement_date': _agreementDate.text,
      'track_details': _eStampTrackDetailsJson(),
      'agreement_clauses': _agreementClauses.text,
      'first_party_role': _firstPartyRole.text,
      'second_party_role': _secondPartyRole.text,
      'first_party_sign': _firstPartySign,
      'second_party_sign': _secondPartySign,
      'first_party_signed': _firstPartySignedController.text,
      'second_party_signed': _secondPartySignedController.text,
      'witness_name': _witnessName.text,
      'id': _stampId,
      'type': _stampType.text,
      'amount': _stampAmount.text,
      'description': _stampDescription.text,
      'applicant': _stampApplicant.text,
      'cnic': _stampCnic.text,
      'agent': _stampAgent.text,
      'issue_date': _stampIssueDate.text,
      'validity': _stampValidity.text,
      'amount_words': _stampAmountWords.text,
      'reason': _reason.text,
      'vendor': _stampVendor.text,
      ..._customFieldValues,
    };
    final stage = _stageTwo ? 'Stage 2' : 'Stage 1';
    final fields = config['fields'];
    if (fields is! List) return null;
    for (final item in fields.whereType<Map>()) {
      if (item['stage'] != stage || item['visible'] == false || item['required'] != true) continue;
      final key = item['key']?.toString() ?? '';
      // Applicant has its own visible TextFormField validator. Let that
      // field show the inline red border and "Required" message instead of
      if (key == 'applicant') continue;
      if ((values[key] ?? '').trim().isEmpty) {
        return item['label']?.toString() ?? key;
      }
    }
    return null;
  }

  void _loadClausesIntoEditor(String richBody) {
    _clausesEditor.dispose();
    _clauseBodySnapshot = richBody;
    _agreementClauses.text = AgreementTemplateDocumentService.toPlainText(richBody);
    _clausesEditor = quill.QuillController(
      document: AgreementTemplateDocumentService.decode(richBody),
      selection: const TextSelection.collapsed(offset: 0),
    );
    _clausesEditor.addListener(_onClausesChanged);
  }

  void _onClausesChanged() {
    final delta = _clausesEditor.document.toDelta().toJson();
    _agreementClauses.text =
        AgreementTemplateDocumentService.toPlainTextFromDelta(delta);
    _clauseBodySnapshot = AgreementTemplateDocumentService.encode(
      _clausesEditor.document,
    );
  }

  Widget _buildAgreementFormattingToolbar() {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        border: Border.symmetric(
          horizontal: BorderSide(color: colors.outlineVariant),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) => Row(
          children: [
            SizedBox(
              width: 32,
              child: IconButton(
                tooltip: 'Scroll toolbar left',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                padding: EdgeInsets.zero,
                onPressed: () => _scrollClausesToolbar(-1),
                icon: const Icon(Icons.chevron_left_rounded, size: 22),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                controller: _clausesToolbarScrollController,
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  // Keep the complete formatting row on one line on phones.
                  width: constraints.maxWidth < 760 ? 760 : constraints.maxWidth - 64,
                  child: quill.QuillSimpleToolbar(
          controller: _clausesEditor,
          config: quill.QuillSimpleToolbarConfig(
            buttonOptions: quill.QuillSimpleToolbarButtonOptions(
              base: quill.QuillToolbarBaseButtonOptions(
                iconTheme: quill.QuillIconTheme(
                  iconButtonSelectedData: quill.IconButtonData(
                    color: colors.onPrimaryContainer,
                    style: ButtonStyle(
                      backgroundColor: WidgetStatePropertyAll<Color>(
                        colors.primaryContainer,
                      ),
                      padding: const WidgetStatePropertyAll<EdgeInsets>(
                        EdgeInsets.zero,
                      ),
                      minimumSize: const WidgetStatePropertyAll<Size>(
                        Size(32, 32),
                      ),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                  iconButtonUnselectedData: quill.IconButtonData(
                    color: colors.onSurface,
                    style: ButtonStyle(
                      padding: const WidgetStatePropertyAll<EdgeInsets>(
                        EdgeInsets.zero,
                      ),
                      minimumSize: const WidgetStatePropertyAll<Size>(
                        Size(32, 32),
                      ),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ),
              ),
            ),
            showFontFamily: true,
            showFontSize: true,
            showBoldButton: true,
            showItalicButton: true,
            showUnderLineButton: true,
            showSmallButton: false,
            showStrikeThrough: false,
            showInlineCode: false,
            showColorButton: false,
            showBackgroundColorButton: false,
            showClearFormat: true,
            showAlignmentButtons: true,
            showLeftAlignment: true,
            showCenterAlignment: true,
            showRightAlignment: true,
            showJustifyAlignment: true,
            showHeaderStyle: false,
            showListNumbers: true,
            showListBullets: true,
            showListCheck: false,
            showCodeBlock: false,
            showQuote: false,
            showIndent: false,
            showLink: false,
            showUndo: false,
            showRedo: false,
            showDirection: true,
            showSearchButton: false,
            showLineHeightButton: false,
            showSuperscript: false,
            showSubscript: false,
            multiRowsDisplay: false,
            toolbarIconAlignment: WrapAlignment.start,
            toolbarIconCrossAlignment: WrapCrossAlignment.center,
            showDividers: false,
            toolbarSectionSpacing: 0,
            toolbarRunSpacing: 0,
          ),
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 32,
              child: IconButton(
                tooltip: 'Scroll toolbar right',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                padding: EdgeInsets.zero,
                onPressed: () => _scrollClausesToolbar(1),
                icon: const Icon(Icons.chevron_right_rounded, size: 22),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final stampConfig = _isEStampFormat
        ? await AgreementFormatService.instance.getFormat('E-Stamp')
        : <String, Object?>{};
    final vendorStampRequired = stampConfig['vendorStampRequired'] == true;
    if (_isEStampFormat && _vendorStampVisible && vendorStampRequired &&
        _vendorStampSnapshot == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Vendor Stamp is required. Please select a stamp from My Stamps.')));
      return;
    }
    final missingFormatField = await _missingRequiredFormatField();
    if (missingFormatField != null) {
      _formKey.currentState?.validate();
      return;
    }
    if (_isTerminated && _terminationDate.text.trim().isEmpty) {
      _formKey.currentState?.validate();
      return;
    }
    setState(() => _saving = true);
    try {
      Map<String, Object?>? selectedVendor;
      if (_isEStampFormat) {
        final cityVendorId = _stampVendorCityId;
        if (cityVendorId == null) {
          throw const FormatException('Please select a Vendor Information city.');
        }
        final vendorRows = await MySpaceService.instance.getEStampVendorCities();
        selectedVendor = vendorRows.firstWhere((row) => row['id'] == cityVendorId);
        final isExistingAgreement = _recordId != null || widget.record?['id'] != null;
        if (!isExistingAgreement) {
          _stampSerial ??= await MySpaceService.instance.allocateEStampSerial(cityVendorId);
          _stampVendor.text = _stampVendorInformation(selectedVendor, _stampSerial!);
          _stampBarcodeValue =
              '${selectedVendor['province_code']}-${selectedVendor['city_code']}-$_stampSerial';
          _syncStampIdPrefix(selectedVendor);
        }
      }

      String buildAgreementNotes() {
        final base = _isEStampFormat
            ? '${_notes.text.trim()}\n[[ESTAMP_DATA:${base64Encode(utf8.encode(jsonEncode({
                'id': _stampId, 'barcode_value': _stampBarcodeValue,
                'type': _stampType.text, 'amount': _stampAmount.text, 'description': _stampDescription.text,
                'applicant': _stampApplicant.text, 's/o': _stampFather.text, 'agent': _stampAgent.text,
                'issue_date': _stampIssueDate.text, 'validity': _stampValidity.text, 'amount_words': _stampAmountWords.text,
                'vendor': _stampVendor.text,
                'vendor_city_id': _stampVendorCityId, 'vendor_serial': _stampSerial,
                'custom_field_values': _customFieldValues,
              })))}]]'.trim()
            : '${_notes.text.trim()}\n[[AGREEMENT_DATA:${base64Encode(utf8.encode(jsonEncode({
                'applicant': _stampApplicant.text, 's/o': _stampFather.text,
                'agent': _stampAgent.text,
                'custom_field_values': _customFieldValues,
              })))}]]'.trim();
        var notes = base;
        if (_isEStampFormat && _applyVendorStamp && _vendorStampSnapshot != null) {
          final snapshot = <String, Object?>{..._vendorStampSnapshot!, 'enabled': true};
          notes = '$notes\n[[VENDOR_STAMP_DATA:${base64Encode(utf8.encode(jsonEncode(snapshot)))}]]'.trim();
        }
        if (_firstPartyThumbprint.isNotEmpty || _secondPartyThumbprint.isNotEmpty) {
          final thumbprints = <String, Object?>{
            'first_party': _firstPartyThumbprint,
            'second_party': _secondPartyThumbprint,
          };
          notes = '$notes\n[[PARTY_THUMBPRINTS:${base64Encode(utf8.encode(jsonEncode(thumbprints)))}]]'.trim();
        }
        return notes;
      }

      Future<int> persistAgreement() => MySpaceService.instance.saveAgreement({
        'id': _recordId ?? widget.record?['id'],
        'title': _isEStampFormat ? 'E-Stamp' : (_title.text.trim().isEmpty ? _reason.text : _title.text),
        'category': _reason.text,
        // Keep the shared Stage 1 Applicant / First Party value in the canonical
        // party_one column from the first save; Stage 2 may then edit it.
        'party_one': _stageTwo ? _partyOne.text : _stampApplicant.text,
        'cnic': _stampCnic.text.trim(),
        'party_two': _partyTwo.text, 'status': _effectiveStatus,
        'end_date': _end.text, 'description': _description.text,
        'first_party_sign': _firstPartySign, 'second_party_sign': _secondPartySign,
        'first_party_signed': _firstPartySignedController.text, 'second_party_signed': _secondPartySignedController.text,
        'agreement_date': _agreementDate.text, 'termination_date': _terminationDate.text,
        'termination_reason': _terminationReason.text, 'template_id': _selectedTemplateId,
        'page_size': _pageSize, 'template_title_snapshot': _agreementFormat,
        'template_body_snapshot': _clauseBodySnapshot,
        'agreement_stage': _stageTwo ? 2 : 1, 'agreement_clauses': _agreementClauses.text,
        'signature_label': _signatureLabel.text, 'label_name': _labelName.text,
        'address': _address.text, 'territory': _territory.text, 'term_years': _termYears.text,
        'track_details': _eStampTrackDetailsJson(), 'first_party_role': _firstPartyRole.text,
        'second_party_role': _secondPartyRole.text, 'witness_name': _witnessName.text,
        'custom_field_values': _customFieldValues, 'notes': buildAgreementNotes(),
        'e_stamp_id': _isEStampFormat ? _stampId : null,
        'barcode_value': _isEStampFormat ? _stampBarcodeValue : null,
      });

      int? savedId;
      for (var attempt = 0; attempt < 8; attempt++) {
        try {
          savedId = await persistAgreement();
          break;
        } catch (error) {
          final message = error.toString().toLowerCase();
          final isBarcodeCollision =
              message.contains('unique constraint failed: estamp_identifiers.barcode_value');
          final isStampIdCollision =
              message.contains('unique constraint failed: estamp_identifiers.e_stamp_id');
          if (!_isEStampFormat || (!isBarcodeCollision && !isStampIdCollision) ||
              attempt == 7 || selectedVendor == null) {
            rethrow;
          }
          // Retry only actual identifier collisions, silently and against the
          // same selected vendor. The allocator skips already-registered values.
          if (isBarcodeCollision) {
            _stampSerial = await MySpaceService.instance.allocateEStampSerial(_stampVendorCityId!);
            _stampVendor.text = _stampVendorInformation(selectedVendor, _stampSerial!);
            _stampBarcodeValue =
                '${selectedVendor['province_code']}-${selectedVendor['city_code']}-$_stampSerial';
          } else {
            _stampId = _newStampId(selectedVendor);
          }
        }
      }
      final id = savedId;
      if (id == null) throw StateError('Unable to generate unique E-Stamp identifiers.');

      var failures = 0;
      for (final file in _selectedAttachments) {
        try {
          await AttachmentService.addAttachment(
            ownerType: AttachmentOwnerTypes.agreement, ownerId: id,
            sourcePath: file['path']!, originalFileName: file['name'],
          );
        } catch (_) { failures++; }
      }
      if (!mounted) return;
      if (!_stageTwo) {
        _partyOne.text = _stampApplicant.text.trim();
        _recordId = id;
        _stageTwo = true;
        _selectedAttachments.clear();
        setState(() {});
        return;
      }
      if (failures > 0) debugPrint('$failures agreement attachment(s) could not be added.');
      Navigator.pop(context, true);
    } catch (error) {
      debugPrint('Unable to save agreement: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickDate(TextEditingController controller) async {
    final now = DateTime.now();
    DateTime initial = DateTime.tryParse(controller.text) ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1950),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      controller.text = picked.toIso8601String().split('T').first;
      setState(() {});
    }
  }

  Widget _dateField(TextEditingController controller, String label, {bool optional = false, bool required = false}) =>
    Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        readOnly: true,
        onTap: () => _pickDate(controller),
        decoration: InputDecoration(
          labelText: label,
          hintText: optional ? 'Optional' : 'Select date',
          border: const OutlineInputBorder(),
          isDense: true,
          suffixIcon: Row(mainAxisSize: MainAxisSize.min, children: [
            if (optional && controller.text.isNotEmpty)
              IconButton(icon: const Icon(Icons.clear), onPressed: () => setState(controller.clear)),
            const Icon(Icons.calendar_month_outlined),
            const SizedBox(width: 10),
          ]),
        ),
        validator: required ? (value) => value == null || value.trim().isEmpty ? 'Required' : null : null,
      ),
    );

  Future<void> _previewAgreement() async {
    if (_previewing) return;
    setState(() => _previewing = true);
    try {
      // Allocate the real vendor serial on the first preview for a new
      // E-Stamp. Keep it in form state so Save persists this exact barcode
      // instead of allocating a different serial later.
      if (_isEStampFormat &&
          _recordId == null &&
          widget.record?['id'] == null &&
          _stampSerial == null) {
        final cityVendorId = _stampVendorCityId;
        if (cityVendorId == null) {
          throw const FormatException('Please select a Vendor Information city.');
        }
        final vendorRows = await MySpaceService.instance.getEStampVendorCities();
        final selectedVendor = vendorRows.firstWhere(
          (row) => row['id'] == cityVendorId,
        );
        _stampSerial = await MySpaceService.instance.allocateEStampSerial(cityVendorId);
        _stampVendor.text = _stampVendorInformation(selectedVendor, _stampSerial!);
        _stampBarcodeValue =
            '${selectedVendor['province_code']}-${selectedVendor['city_code']}-$_stampSerial';
        _syncStampIdPrefix(selectedVendor);
      }
      var previewNotes = _notes.text.trim();
      if (_isEStampFormat && _applyVendorStamp && _vendorStampSnapshot != null) {
        final stampSnapshot = <String, Object?>{
          ..._vendorStampSnapshot!,
          'enabled': true,
        };
        previewNotes = '$previewNotes\n[[VENDOR_STAMP_DATA:${base64Encode(utf8.encode(jsonEncode(stampSnapshot)))}]]'.trim();
      }
      if (_firstPartyThumbprint.isNotEmpty || _secondPartyThumbprint.isNotEmpty) {
        final thumbprints = <String, Object?>{
          'first_party': _firstPartyThumbprint,
          'second_party': _secondPartyThumbprint,
        };
        previewNotes = '$previewNotes\n[[PARTY_THUMBPRINTS:${base64Encode(utf8.encode(jsonEncode(thumbprints)))}]]'.trim();
      }
      final data = <String, Object?>{
        'title': _isEStampFormat ? 'E-Stamp' : _title.text,
        'template_title_snapshot': _agreementFormat,
        'agreement_heading': _reason.text,
        'category': _reason.text,
        'reason': _reason.text,
        'id': _stampId,
        'barcode_value': _stampBarcodeValue,
        'type': _stampType.text, 'amount': _stampAmount.text, 'description': _stampDescription.text,
        'applicant': _stampApplicant.text, 'cnic': _stampCnic.text, 's/o': _stampFather.text, 'agent': _stampAgent.text,
        'issue_date': _stampIssueDate.text, 'validity': _stampValidity.text,
        'amount_words': _stampAmountWords.text, 'vendor': _stampVendor.text,
        // Stage 1 Applicant (E-Stamp) / First Party (General) is the
        // canonical First Party value for previews; Stage 2 uses its editable field.
        'party_one': _stageTwo ? _partyOne.text : _stampApplicant.text,
        'party_two': _partyTwo.text,
        'status': _effectiveStatus,
        'end_date': _end.text,
        'description': _description.text,
        'notes': previewNotes,
        'first_party_sign': _firstPartySign,
        'second_party_sign': _secondPartySign,
        'first_party_signed': _firstPartySigned,
        'second_party_signed': _secondPartySigned,        'agreement_date': _agreementDate.text,
        'termination_date': _terminationDate.text,
        'termination_reason': _terminationReason.text,
        'template_id': _selectedTemplateId,
        'page_size': _pageSize,
        'template_title_snapshot': _agreementFormat,
        'template_body_snapshot': _clauseBodySnapshot,
        'agreement_stage': _isEStampFormat ? (_stageTwo ? 2 : 1) : 2,
        'agreement_clauses': _agreementClauses.text,
        'signature_label': _signatureLabel.text,
        'label_name': _labelName.text,
        'address': _address.text,
        'territory': _territory.text,
        'term_years': _termYears.text,
        'track_details': _eStampTrackDetailsJson(),
        'first_party_role': _firstPartyRole.text,
        'second_party_role': _secondPartyRole.text,
        'witness_name': _witnessName.text,
        'custom_field_values': _customFieldValues,
      };
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => AgreementDocumentPreviewScreen(agreement: data),
      ));
    } catch (error, stackTrace) {
      debugPrint('Agreement PDF preview failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      // Preview errors are logged without displaying a transient popup.
    } finally {
      if (mounted) setState(() => _previewing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const terms = ['2', '5', '10', '15', '20'];
    final selectedTerm = terms.contains(_termYears.text) ? _termYears.text : '10';

    return Scaffold(
      appBar: AppBar(
        leading: _stageTwo
            ? IconButton(
                tooltip: _isEStampFormat ? 'Back to E-Stamp Details' : 'Back to General Details',
                icon: const Icon(Icons.arrow_back),
                onPressed: () => setState(() => _stageTwo = false),
              )
            : null,
        title: Text(_stageTwo
            ? 'Agreement Details'
            : _isEStampFormat ? 'E-Stamp Details' : 'General Details'),
      ),
      body: Form(key: _formKey, child: ListView(padding: const EdgeInsets.all(16), children: [
        if (!_stageTwo)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _withCompactDropdownWidth((menuWidth) => CompactDropdownButtonFormField<String>(
                    openBelow: true,
                    value: const ['E-Stamp', 'General'].contains(_agreementFormat) ? _agreementFormat : null,
                    decoration: const InputDecoration(labelText: 'Format', border: OutlineInputBorder(), isDense: true, floatingLabelBehavior: FloatingLabelBehavior.always),
                    hint: const Text('Select format'),
                    items: const ['E-Stamp', 'General'].map((format) => DropdownMenuItem<String>(
                      value: format, child: Text(format, overflow: TextOverflow.ellipsis),
                    )).toList(),
                    onChanged: _saving ? null : (format) async {
                      if (format == null) return;
                      final formatConfig = await AgreementFormatService.instance.getFormat(format);
                      if (!mounted) return;
                      setState(() {
                        if (_recordId == null && widget.record?['id'] == null) {
                          _selectedVendorStampId = null;
                          _vendorStampSnapshot = null;
                          _applyVendorStamp = false;
                        }
                        _agreementFormat = format;
                        if (_recordId == null && widget.record?['id'] == null) {
                          final configuredPageSize = formatConfig['pageSize']?.toString();
                          if (_pageSizes.contains(configuredPageSize)) {
                            _pageSize = configuredPageSize!;
                          }
                        }
                        _stampId = format == 'E-Stamp' ? _stampId : '';
                        _customFormatFields.clear();
                        _loadCustomFormatFields();
                      });
                      _loadVendorStampOptions(formatConfig: formatConfig);
                      _loadReasonClauses();
                    },
                  )),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _withCompactDropdownWidth((menuWidth) => CompactDropdownButtonFormField<String>(
                    openBelow: true,
                    value: _pageSizes.contains(_pageSize) ? _pageSize : 'Legal',
                    decoration: const InputDecoration(labelText: 'Page Size', border: OutlineInputBorder(), isDense: true),
                    items: _pageSizes.map((size) => DropdownMenuItem<String>(
                      value: size, child: Text(size),
                    )).toList(),
                    onChanged: _saving ? null : (size) {
                      if (size != null) setState(() => _pageSize = size);
                    },
                  )),
                ),
              ],
            ),
          ),
        if (_agreementFormat.isEmpty && !_stageTwo)
          Padding(padding: const EdgeInsets.symmetric(vertical: 28), child: Column(children: [
            Icon(Icons.description_outlined, size: 42, color: Theme.of(context).colorScheme.onSurfaceVariant),
            const SizedBox(height: 10),
            const Text('Select a Format to open its form.', textAlign: TextAlign.center),
          ]))
        else ...[
        if (_isEStampFormat && !_stageTwo) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: _withCompactDropdownWidth((menuWidth) => CompactDropdownButtonFormField<String>(
                  value: const ['Low Denomination', 'Medium Denomination', 'High Denomination'].contains(_stampType.text)
                      ? _stampType.text
                      : 'Low Denomination',
                  decoration: const InputDecoration(labelText: 'Type', border: OutlineInputBorder(), isDense: true),
                  items: const ['Low Denomination', 'Medium Denomination', 'High Denomination']
                      .map((value) => DropdownMenuItem<String>(
                        value: value,
                        child: Text(value, overflow: TextOverflow.ellipsis),
                      ))
                      .toList(),
                  onChanged: _saving ? null : (value) {
                    if (value == null) return;
                    const amounts = {
                      'Low Denomination': 'Rs 500/-',
                      'Medium Denomination': 'Rs 1,000/-',
                      'High Denomination': 'Rs 2,500/-',
                    };
                    setState(() {
                      _stampType.text = value;
                      _stampAmount.text = amounts[value]!;
                    });
                  },
                )),
              ),
              const SizedBox(width: 10),
              Expanded(child: TextFormField(
                controller: _stampAmount,
                onChanged: (_) { if (mounted) setState(() {}); },
                decoration: const InputDecoration(labelText: 'Amount', border: OutlineInputBorder(), isDense: true),
              )),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: _withCompactDropdownWidth((menuWidth) => CompactDropdownButtonFormField<String>(                key: ValueKey('stamp-description-$_stampDescriptionDropdownRevision-${_stampDescription.text}'),
                value: _agreementDescriptions.contains(_stampDescription.text)
                    ? _stampDescription.text
                    : (_agreementDescriptions.isNotEmpty ? _agreementDescriptions.first : null),
                decoration: const InputDecoration(labelText: 'Description', border: OutlineInputBorder(), isDense: true),
                items: [
                  ..._agreementDescriptions.map((value) =>
                    DropdownMenuItem<String>(value: value, child: Text(value))),
                  if (_enableDescriptionOnForm)
                    const DropdownMenuItem<String>(
                      value: '__add_e_stamp_description__',
                      child: Text('+ Add Another'),
                    ),
                ],
                onChanged: _saving ? null : (value) {
                  if (value == '__add_e_stamp_description__') {
                    setState(() => _stampDescriptionDropdownRevision++);
                    _addDescriptionFromForm();
                  } else if (value != null) {
                    setState(() => _stampDescription.text = value);
                  }
                },
              ))),
              const SizedBox(width: 10),
              Expanded(child: _withCompactDropdownWidth((menuWidth) => CompactDropdownButtonFormField<String>(
                value: _stampAgentOptions.contains(_stampAgent.text) ? _stampAgent.text : 'Self',
                decoration: const InputDecoration(labelText: 'Agent', border: OutlineInputBorder(), isDense: true),
                items: _stampAgentOptions.map((value) => DropdownMenuItem<String>(value: value, child: Text(value))).toList(),
                onChanged: _saving ? null : (value) => setState(() => _stampAgent.text = value ?? 'Self'),
              ))),
            ]),
          ),
          _field(_stampApplicant, 'Applicant', required: true),
          Padding(padding: const EdgeInsets.only(bottom: 12), child: TextFormField(controller: _stampCnic, keyboardType: TextInputType.number, inputFormatters: [_PakistaniCnicInputFormatter()], decoration: const InputDecoration(labelText: 'CNIC / ID Number', hintText: '12345-1234567-1', border: OutlineInputBorder(), isDense: true))),
          _field(_stampFather, 'S/O'),
          _field(_address, 'Address', lines: 2),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: TextFormField(
                controller: _stampIssueDate, readOnly: true,
                onTap: _saving ? null : _pickStampIssueDate,
                decoration: const InputDecoration(
                  labelText: 'Issue Date', border: OutlineInputBorder(), isDense: true,
                  suffixIcon: Icon(Icons.calendar_today_outlined),
                ),
              )),
              const SizedBox(width: 10),
              Expanded(child: TextFormField(
                controller: _stampValidity,
                onChanged: (_) { if (mounted) setState(() {}); },
                decoration: const InputDecoration(labelText: 'Delisted On/Validity', border: OutlineInputBorder(), isDense: true),
              )),
            ]),
          ),
          Padding(padding: const EdgeInsets.only(bottom: 12), child: _withCompactDropdownWidth((menuWidth) => CompactDropdownButtonFormField<String>(
            value: _reasonOptions.contains(_reason.text) ? _reason.text : null,
            decoration: const InputDecoration(labelText: 'Reason', border: OutlineInputBorder(), isDense: true),
            items: _reasonOptions.map((reason) => DropdownMenuItem<String>(
              value: reason, child: Text(reason, overflow: TextOverflow.ellipsis),
            )).toList(),
            onChanged: _saving ? null : (reason) {
              setState(() {
                _reason.text = reason ?? '';
                _category.text = _reason.text;
              });
              _loadReasonClauses();
            },
          ))),
          Padding(padding: const EdgeInsets.only(bottom: 12), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: FutureBuilder<List<Map<String, Object?>>>(
              future: _stampVendorOptions,
              builder: (context, snapshot) {
                final vendors = snapshot.data ?? [];
                final selectedExists = vendors.any((row) => row['id'] == _stampVendorCityId);
                return LayoutBuilder(builder: (context, constraints) => CompactDropdownButtonFormField<int>(
                  value: selectedExists ? _stampVendorCityId : null,
                  decoration: const InputDecoration(labelText: 'Vendor Information', border: OutlineInputBorder(), isDense: true),
                  hint: Text(snapshot.connectionState == ConnectionState.waiting ? 'Loading vendors...' : 'Select vendor'),
                  items: vendors.map((row) => DropdownMenuItem<int>(
                    value: row['id'] as int,
                    child: Text('${row['vendor_name']} • ${row['city']}', overflow: TextOverflow.ellipsis),
                  )).toList(),
                  onChanged: (_saving || _recordId != null || widget.record?['id'] != null)
                      ? null
                      : (id) {
                          if (id == null) return;
                          final selected = vendors.firstWhere((row) => row['id'] == id);
                          setState(() {
                            _stampVendorCityId = id;
                            _stampSerial = null;
                            _stampVendor.text = _stampVendorInformation(selected, selected['next_serial'] as int);
                            _syncStampIdPrefix(selected);
                            _selectedVendorStampId = null;
                            _vendorStampSnapshot = null;
                            _applyVendorStamp = false;
                          });
                          _loadVendorStampOptions();
                        },
                ));
              },
            )),
            IconButton(
              tooltip: 'Manage Vendors & Cities',
              onPressed: _saving ? null : _manageStampVendors,
              icon: const Icon(Icons.manage_accounts_outlined),
            ),
          ])),
          if (_vendorStampVisible)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CompactDropdownButtonFormField<int>(
                    value: _vendorStampOptions.any((item) => item['id'] == _selectedVendorStampId)
                        ? _selectedVendorStampId : null,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Select Vendor Stamp',
                      floatingLabelBehavior: FloatingLabelBehavior.always,
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    hint: const Text('Choose from Vendor Stamps'),
                    items: _vendorStampOptions.map((item) => DropdownMenuItem<int>(
                      value: item['id'] as int,
                      child: Text(item['name']?.toString() ?? 'Stamp',
                        overflow: TextOverflow.ellipsis),
                    )).toList(),
                    onChanged: _saving ? null : _selectVendorStamp,
                  ),
                  if (_vendorStampSnapshot != null) ...[
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: _viewSelectedVendorStamp,
                        icon: const Icon(Icons.visibility_outlined, size: 18),
                        label: const Text('View Selected Stamp'),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${_vendorStampSnapshot!['stamp_type']} • ${_vendorStampSnapshot!['shape']}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ] else if (!_stageTwo) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: _field(_stampApplicant, 'First Party', required: true),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 1,
                  child: _withCompactDropdownWidth((menuWidth) => CompactDropdownButtonFormField<String>(
                    value: _stampAgentOptions.contains(_stampAgent.text)
                        ? _stampAgent.text
                        : 'Self',
                    decoration: const InputDecoration(
                      labelText: 'Agent',
                      border: OutlineInputBorder(),
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 14),
                    ),
                    items: _stampAgentOptions.map((value) =>
                      DropdownMenuItem<String>(
                        value: value,
                        child: Text(value, overflow: TextOverflow.ellipsis),
                      ),
                    ).toList(),
                    onChanged: _saving
                        ? null
                        : (value) => setState(() => _stampAgent.text = value ?? 'Self'),
                  )),
                ),
              ],
            ),
          ),
          _field(_stampFather, 'S/O'),
          _field(_address, 'Address', lines: 2),
          Padding(padding: const EdgeInsets.only(bottom: 12), child: _withCompactDropdownWidth((menuWidth) => CompactDropdownButtonFormField<String>(
            value: _reasonOptions.contains(_reason.text) ? _reason.text : null,
            decoration: const InputDecoration(labelText: 'Reason', border: OutlineInputBorder(), isDense: true),
            items: _reasonOptions.map((reason) => DropdownMenuItem<String>(
              value: reason, child: Text(reason, overflow: TextOverflow.ellipsis),
            )).toList(),
            onChanged: _saving ? null : (reason) {
              final previousReason = _reason.text;
              setState(() {
                _reason.text = reason ?? '';
                _category.text = _reason.text;
                _clauseBodySnapshot = '';
                if (_title.text.trim().isEmpty || _title.text.trim() == previousReason) {
                  _title.text = _reason.text;
                }
              });
              _loadReasonClauses();
            },
          ))),
        ] else ...[
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _field(_partyOne, 'First Party', required: _isEStampFormat),
              if (_stageTwo) ...[
                CompactDropdownButtonFormField<String>(
                  value: _firstPartyRoleOptions.contains(_firstPartyRole.text) ? _firstPartyRole.text : _firstPartyRoleOptions.first,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'First Party Role', border: OutlineInputBorder(), isDense: true),
                  items: _firstPartyRoleOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, overflow: TextOverflow.ellipsis))).toList(),
                  onChanged: _saving ? null : (v) => setState(() => _firstPartyRole.text = v ?? _firstPartyRoleOptions.first),
                ),
                const SizedBox(height: 8),

              ],
              if (_stageTwo) ...[
                OutlinedButton.icon(
                  onPressed: _saving ? null : () => _captureSignature(secondParty: false),
                  icon: const Icon(Icons.draw_outlined),
                  label: Text(_firstPartySign.isEmpty ? 'First Party Sign' : 'Update First Party Sign'),
                ),
                if (_firstPartySign.isNotEmpty)
                  const Text('Signature captured.', style: TextStyle(fontSize: 12)),
                const SizedBox(height: 8),
                _dateField(_firstPartySignedController, 'First Party Signed', optional: true),
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  onPressed: _saving ? null : () => _captureThumbprint(secondParty: false),
                  icon: const Icon(Icons.fingerprint_rounded),
                  label: _firstPartyThumbprint.isEmpty
                    ? const Column(mainAxisSize: MainAxisSize.min, children: [
                        Text('Thumb Impressions', maxLines: 1, softWrap: false),
                        Text('Optional', maxLines: 1, softWrap: false),
                      ])
                    : const Text('Update Thumb Impression', textAlign: TextAlign.center),
                ),
                if (_firstPartyThumbprint.isNotEmpty) ...[
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Image.memory(
                          base64Decode(_firstPartyThumbprint),
                          width: 58,
                          height: 58,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const SizedBox(
                            width: 58,
                            height: 58,
                            child: Icon(Icons.broken_image_outlined),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text('Thumb impression saved.', style: TextStyle(fontSize: 12)),
                      ),
                      IconButton(
                        tooltip: 'Remove thumb impression',
                        visualDensity: VisualDensity.compact,
                        onPressed: _saving ? null : () => setState(() {
                          _firstPartyThumbprint = '';
                        }),
                        icon: const Icon(Icons.delete_outline, size: 18),
                      ),
                    ],
                  ),
                ],
              ],
            ])),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _field(_partyTwo, 'Second Party'),
              if (_stageTwo) ...[
                CompactDropdownButtonFormField<String>(
                  value: _secondPartyRoleOptions.contains(_secondPartyRole.text) ? _secondPartyRole.text : _secondPartyRoleOptions.first,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Second Party Role', border: OutlineInputBorder(), isDense: true),
                  items: _secondPartyRoleOptions.map((v) => DropdownMenuItem(value: v, child: Text(v, overflow: TextOverflow.ellipsis))).toList(),
                  onChanged: _saving ? null : (v) => setState(() => _secondPartyRole.text = v ?? _secondPartyRoleOptions.first),
                ),
                const SizedBox(height: 8),

              ],
              if (_stageTwo) ...[
                OutlinedButton.icon(
                  onPressed: _saving ? null : () => _captureSignature(secondParty: true),
                  icon: const Icon(Icons.draw_outlined),
                  label: Text(_secondPartySign.isEmpty ? 'Second Party Sign' : 'Update Second Party Sign'),
                ),
                if (_secondPartySign.isNotEmpty)
                  const Text('Signature captured.', style: TextStyle(fontSize: 12)),
                const SizedBox(height: 8),
                _dateField(_secondPartySignedController, 'Second Party Signed', optional: true),
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  onPressed: _saving ? null : () => _captureThumbprint(secondParty: true),
                  icon: const Icon(Icons.fingerprint_rounded),
                  label: _secondPartyThumbprint.isEmpty
                    ? const Column(mainAxisSize: MainAxisSize.min, children: [
                        Text('Thumb Impressions', maxLines: 1, softWrap: false),
                        Text('Optional', maxLines: 1, softWrap: false),
                      ])
                    : const Text('Update Thumb Impression', textAlign: TextAlign.center),
                ),
                if (_secondPartyThumbprint.isNotEmpty) ...[
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Image.memory(
                          base64Decode(_secondPartyThumbprint),
                          width: 58,
                          height: 58,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const SizedBox(
                            width: 58,
                            height: 58,
                            child: Icon(Icons.broken_image_outlined),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text('Thumb impression saved.', style: TextStyle(fontSize: 12)),
                      ),
                      IconButton(
                        tooltip: 'Remove thumb impression',
                        visualDensity: VisualDensity.compact,
                        onPressed: _saving ? null : () => setState(() {
                          _secondPartyThumbprint = '';
                        }),
                        icon: const Icon(Icons.delete_outline, size: 18),
                      ),
                    ],
                  ),
                ],
              ],
            ])),
          ]),
        ),

        _field(_labelName, 'Label Name'),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: InkWell(
                onTap: _selectTerritories,
                borderRadius: BorderRadius.circular(4),
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Territory',
                    border: OutlineInputBorder(),
                    isDense: true,
                    suffixIcon: Icon(Icons.arrow_drop_down),
                  ),
                  child: Text(
                    _territory.text.trim().isEmpty ? 'Worldwide' : _territory.text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: CompactDropdownButtonFormField<String>(
                value: selectedTerm,
                decoration: const InputDecoration(labelText: 'Agreement Term', border: OutlineInputBorder(), isDense: true),
                items: terms.map((v) => DropdownMenuItem(value: v, child: Text('$v Years'))).toList(),
                onChanged: (v) => setState(() => _termYears.text = v ?? '10'),
              ),
            ),
          ]),
        ),
        _buildEStampTrackEditor(),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _dateField(_agreementDate, 'Agreement Date', required: true)),
            const SizedBox(width: 10),
            Expanded(child: _dateField(_end, 'End / Expiry Date', optional: true)),
          ]),
        ),
        if (_isTerminated) ...[
          _dateField(_terminationDate, 'Termination Date'),
          _field(_terminationReason, 'Termination Reason (optional)', lines: 2),
        ],
        _field(_witnessName, 'Witness Name (optional)'),

        _buildAgreementFormattingToolbar(),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: InputDecorator(
            decoration: const InputDecoration(
              labelText: 'Agreement Clauses',
              border: OutlineInputBorder(),
              alignLabelWithHint: true,
            ),
            child: Container(
              height: 250,
              width: double.infinity,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(4),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Theme(
                data: Theme.of(context).copyWith(
                  canvasColor: Theme.of(context).colorScheme.surfaceContainerLowest,
                ),
                child: quill.QuillEditor.basic(
                  controller: _clausesEditor,
                  focusNode: _clausesFocus,
                  config: quill.QuillEditorConfig(
                    placeholder: 'Agreement clauses',
                    padding: const EdgeInsets.fromLTRB(8, 6, 8, 16),
                    autoFocus: false,
                    expands: false,
                    scrollable: true,
                    embedBuilders: [
                      AgreementTemplateEmbedBuilder(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        _field(_notes, 'Notes', lines: 2),
        if (_selectedAttachments.isNotEmpty) ..._selectedAttachments.asMap().entries.map((entry) => ListTile(
          dense: true, contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.insert_drive_file_outlined),
          title: Text(entry.value['name']!, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: IconButton(icon: const Icon(Icons.close_rounded, size: 18),
            onPressed: () => setState(() => _selectedAttachments.removeAt(entry.key))),
        )),
        ],
        ..._customFieldsForStage(_stageTwo ? 'Stage 2' : 'Stage 1'),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: OutlinedButton.icon(
            onPressed: _previewing ? null : _previewAgreement,
            icon: _previewing
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.visibility_outlined),
            label: Text(_previewing ? 'Preparing...' : 'Preview'),
          )),
          const SizedBox(width: 12),
          Expanded(child: FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_outlined),
            label: Text(_saving ? 'Saving...' : (!_stageTwo ? 'Next' : 'Save')),
          )),
        ]),
        ],
      ])),
    );
  }
}

class AgreementDocumentPreviewScreen extends StatelessWidget {
  const AgreementDocumentPreviewScreen({super.key, required this.agreement});

  final Map<String, Object?> agreement;

  @override
  Widget build(BuildContext context) {
    final pageFormat = switch (agreement['page_size']) {
      'Legal' => PdfPageFormat.legal,
      'Letter' => PdfPageFormat.letter,
      _ => PdfPageFormat.a4,
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Agreement Preview')),
      body: PdfPreview(
        build: (pageFormat) => AgreementPdfService.instance.build(
          agreement,
          pageFormat: pageFormat,
        ),
        initialPageFormat: pageFormat,
        canChangePageFormat: false,
        allowPrinting: false,
        allowSharing: false,
        canDebug: false,
        pdfFileName: 'Agreement_Preview.pdf',
      ),
    );
  }
}

class _AgreementSignatureDialog extends StatefulWidget {
  const _AgreementSignatureDialog({required this.partyName});
  final String partyName;
  @override
  State<_AgreementSignatureDialog> createState() => _AgreementSignatureDialogState();
}

class _AgreementSignatureDialogState extends State<_AgreementSignatureDialog> {
  final _key = GlobalKey();
  final _picker = ImagePicker();
  final List<List<Offset>> _strokes = [];
  final List<List<Offset>> _redo = [];
  final Set<int> _erasedStrokeIndexes = {};
  final _typeController = TextEditingController();
  final _typeKey = GlobalKey();
  static const List<String> _handwritingFonts = [
    'Allura', 'Alex Brush', 'Caveat', 'Cedarville Cursive', 'Cookie', 'Courgette',
    'Dancing Script', 'Great Vibes', 'Kaushan Script', 'Marck Script', 'Monsieur La Doulaise', 'Mr Dafoe',
    'Pacifico', 'Parisienne', 'Petit Formal Script', 'Pinyon Script', 'Qwitcher Grypen', 'Rouge Script',
    'Sacramento', 'Satisfy', 'Tangerine', 'Yellowtail', 'Style Script', 'Momo Signature',
  ];
  static const List<String> _signatureFontKeys = [
    'allura', 'alexbrush', 'caveat', 'cedarvillecursive', 'cookie', 'courgette',
    'dancingscript', 'greatvibes', 'kaushanscript', 'marckscript', 'monsieurladoulaise', 'mrdafoe',
    'pacifico', 'parisienne', 'petitformalscript', 'pinyonscript', 'qwitchergrypen', 'rougescript',
    'sacramento', 'satisfy', 'tangerine', 'yellowtail', 'stylescript', 'momosignature',
  ];
  static const List<String> _signatureFontAssets = [
    'assets/fonts/signatures/allura.json',
    'assets/fonts/signatures/alexbrush.json',
    'assets/fonts/signatures/caveat.json',
    'assets/fonts/signatures/cedarvillecursive.json',
    'assets/fonts/signatures/cookie.json',
    'assets/fonts/signatures/courgette.json',
    'assets/fonts/signatures/dancingscript.json',
    'assets/fonts/signatures/greatvibes.json',
    'assets/fonts/signatures/kaushanscript.json',
    'assets/fonts/signatures/marckscript.json',
    'assets/fonts/signatures/monsieurladoulaise.json',
    'assets/fonts/signatures/mrdafoe.json',
    'assets/fonts/signatures/pacifico.json',
    'assets/fonts/signatures/parisienne.json',
    'assets/fonts/signatures/petitformalscript.json',
    'assets/fonts/signatures/pinyonscript.json',
    'assets/fonts/signatures/qwitchergrypen.json',
    'assets/fonts/signatures/rougescript.json',
    'assets/fonts/signatures/sacramento.json',
    'assets/fonts/signatures/satisfy.json',
    'assets/fonts/signatures/tangerine.json',
    'assets/fonts/signatures/yellowtail.json',
    'assets/fonts/signatures/stylescript.json',
    'assets/fonts/signatures/momosignature.json',
  ];
  Future<void>? _fontLoadFuture;
  bool _fontsLoaded = false;
  String? _fontLoadError;
  int _selectedFont = 0;
  int _visibleFonts = 6;
  double _typeSize = 44;
  bool _typeBold = false;
  bool _typeItalic = false;
  Color _typeColor = Colors.black;
  int _mode = 0;
  Color _ink = Colors.black;
  double _width = 2.4;
  bool _eraser = false;
  bool _pointerOutsideCanvas = false;
  bool _busy = false;
  String? _captured;

  @override
  void initState() {
    super.initState();
    _typeController.text = widget.partyName;
    _fontLoadFuture = _loadBundledFonts();
    SharedPreferences.getInstance().then(
      (prefs) => prefs.remove('agreement_saved_signatures_v1'),
    );
  }

  @override
  void dispose() { _typeController.dispose(); super.dispose(); }

  Future<void> _loadBundledFonts() async {
    try {
      for (var index = 0; index < _signatureFontKeys.length; index++) {
        final decoded = jsonDecode(await rootBundle.loadString(_signatureFontAssets[index]));
        if (decoded is! Map) throw const FormatException('Invalid bundled signature font data.');
        final encoded = decoded[_signatureFontKeys[index]];
        if (encoded is! String) {
          throw StateError('Missing bundled font: ${_signatureFontKeys[index]}');
        }
        final fontBytes = base64Decode(encoded.replaceAll(RegExp(r'\s'), ''));
        final loader = FontLoader('AgreementSignatureFont$index')
          ..addFont(Future<ByteData>.value(ByteData.sublistView(fontBytes)));
        await loader.load();
      }
      if (mounted) setState(() => _fontsLoaded = true);
    } catch (error) {
      if (mounted) setState(() => _fontLoadError = error.toString());
    }
  }

  Future<String?> _drawData() async {
    final boundary = _key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null || _strokes.isEmpty) return null;
    final image = await boundary.toImage(pixelRatio: 3);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data == null ? null : base64Encode(data.buffer.asUint8List());
  }

  TextStyle _typedStyle() => TextStyle(
    fontFamily: 'AgreementSignatureFont$_selectedFont',
    fontSize: _typeSize,
    fontWeight: _typeBold ? FontWeight.bold : FontWeight.normal,
    fontStyle: _typeItalic ? FontStyle.italic : FontStyle.normal,
    color: _typeColor,
  );

  Future<String?> _typeData() async {
    if (_typeController.text.trim().isEmpty) return null;
    await (_fontLoadFuture ??= _loadBundledFonts());
    if (!_fontsLoaded) return null;
    await WidgetsBinding.instance.endOfFrame;
    final boundary = _typeKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final image = await boundary.toImage(pixelRatio: 3);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data == null ? null : base64Encode(data.buffer.asUint8List());
  }

  Widget _typePanel() => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    TextField(
      controller: _typeController,
      onChanged: (_) => setState(() {}),
      decoration: const InputDecoration(labelText: 'Signature name', border: OutlineInputBorder(), isDense: true),
    ),
    const SizedBox(height: 10),
    RepaintBoundary(
      key: _typeKey,
      child: Container(
        height: 100,
        width: double.infinity,
        alignment: Alignment.center,
        color: Colors.transparent,
        child: _fontsLoaded
            ? Text(
                _typeController.text.trim().isEmpty ? 'Your Signature' : _typeController.text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _typedStyle(),
              )
            : const CircularProgressIndicator(),
      ),
    ),
    const SizedBox(height: 8),
    Row(
      children: [
        _signatureFormatButton(
          icon: Icons.format_bold_rounded,
          label: 'Bold',
          selected: _typeBold,
          onTap: () => setState(() => _typeBold = !_typeBold),
        ),
        const SizedBox(width: 4),
        _signatureFormatButton(
          icon: Icons.format_italic_rounded,
          label: 'Italic',
          selected: _typeItalic,
          onTap: () => setState(() => _typeItalic = !_typeItalic),
        ),
        const SizedBox(width: 5),
        const Icon(Icons.format_size_rounded, size: 17),
        Expanded(
          child: Slider(
            value: _typeSize,
            min: 24,
            max: 68,
            onChanged: (v) => setState(() => _typeSize = v),
          ),
        ),
        const SizedBox(width: 3),
        _signatureColorButton(Colors.black, 'Black'),
        const SizedBox(width: 4),
        _signatureColorButton(Colors.blue, 'Blue'),
      ],
    ),
    const Align(alignment: Alignment.centerLeft, child: Text('Handwritten fonts', style: TextStyle(fontWeight: FontWeight.w600))),
    if (!_fontsLoaded)
      SizedBox(
        height: 204,
        child: Center(
          child: _fontLoadError == null
              ? const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 8),
                    Text('Loading built-in fonts…'),
                  ],
                )
              : Text('Unable to load built-in fonts: $_fontLoadError', textAlign: TextAlign.center),
        ),
      )
    else
      SizedBox(
        height: 204,
        child: GridView.builder(
        itemCount: _visibleFonts,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          childAspectRatio: 2.9,
          crossAxisSpacing: 7,
          mainAxisSpacing: 6,
        ),
        itemBuilder: (context, index) => InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(() => _selectedFont = index),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: _selectedFont == index ? Theme.of(context).colorScheme.primary : Theme.of(context).dividerColor,
                width: _selectedFont == index ? 2 : 1,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Expanded(
                  child: Center(
                    child: Text(
                      _typeController.text.trim().isEmpty ? 'Signature' : _typeController.text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'AgreementSignatureFont$index',
                        fontSize: 22,
                        color: _typeColor,
                        fontWeight: _typeBold ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  ),
                ),
                Text(_handwritingFonts[index], maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 9)),
              ],
            ),
          ),
        ),
      ),
    ),
  ]);

  Future<void> _capture() async {
    final file = await _picker.pickImage(source: ImageSource.camera, imageQuality: 100);
    if (file == null) return;
    setState(() => _busy = true);
    try {
      final decoded = img.decodeImage(await file.readAsBytes());
      if (decoded == null) throw Exception('Could not read captured image.');
      final source = img.bakeOrientation(decoded);
      final bg = source.getPixel(0, 0);
      final br = bg.r.toDouble(), bgG = bg.g.toDouble(), bgB = bg.b.toDouble();
      var left = source.width, top = source.height, right = -1, bottom = -1;
      for (var y = 0; y < source.height; y++) {
        for (var x = 0; x < source.width; x++) {
          final p = source.getPixel(x, y);
          final distance = (p.r - br).abs() + (p.g - bgG).abs() + (p.b - bgB).abs();
          final dark = (p.r + p.g + p.b) / 3 < 155;
          if (distance > 55 && dark) {
            if (x < left) left = x;
            if (x > right) right = x;
            if (y < top) top = y;
            if (y > bottom) bottom = y;
          }
        }
      }
      if (right < left || bottom < top) throw Exception('Signature not detected. Retake with dark ink on plain paper.');
      final px = ((right - left) * 0.06).round().clamp(8, 80);
      final py = ((bottom - top) * 0.12).round().clamp(8, 80);
      left = (left - px).clamp(0, source.width - 1);
      right = (right + px).clamp(0, source.width - 1);
      top = (top - py).clamp(0, source.height - 1);
      bottom = (bottom + py).clamp(0, source.height - 1);
      final cropped = img.copyCrop(source, x: left, y: top, width: right-left+1, height: bottom-top+1);
      for (var y = 0; y < cropped.height; y++) {
        for (var x = 0; x < cropped.width; x++) {
          final p = cropped.getPixel(x, y);
          final lum = p.r * 0.299 + p.g * 0.587 + p.b * 0.114;
          final alpha = ((205 - lum) * 2.2).round().clamp(0, 255);
          cropped.setPixelRgba(x, y, 0, 0, 0, alpha);
        }
      }
      _captured = base64Encode(img.encodePng(cropped));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _uploadSignatureImage() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      allowMultiple: false,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.single;
    setState(() => _busy = true);
    try {
      final bytes = file.bytes ??
          (file.path != null ? await File(file.path!).readAsBytes() : null);
      if (bytes == null || bytes.isEmpty) {
        throw Exception('Could not read the selected image.');
      }
      final decoded = img.decodeImage(bytes);
      if (decoded == null) {
        throw Exception('Unsupported or invalid image. Choose a PNG, JPG or WebP image.');
      }
      final oriented = img.bakeOrientation(decoded);
      _captured = base64Encode(img.encodePng(oriented, level: 6));
      if (mounted) setState(() {});
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }


  Widget _drawPanel() => Column(mainAxisSize: MainAxisSize.min, children: [
    const Text('Sign inside the box using your finger or stylus.'),
    const SizedBox(height: 10),
    Container(
      height: 170, width: double.infinity,
      decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Colors.grey)),
      child: ClipRect(
        child: LayoutBuilder(
          builder: (context, constraints) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (d) {
              final point = d.localPosition;
              final inside = point.dx >= 0 && point.dy >= 0 &&
                  point.dx <= constraints.maxWidth && point.dy <= constraints.maxHeight;
              if (!inside) return;
              setState(() {
                _pointerOutsideCanvas = false;
                _strokes.add([point]);
                if (_eraser) _erasedStrokeIndexes.add(_strokes.length - 1);
                _redo.clear();
              });
            },
            onPanUpdate: (d) {
              final point = d.localPosition;
              final inside = point.dx >= 0 && point.dy >= 0 &&
                  point.dx <= constraints.maxWidth && point.dy <= constraints.maxHeight;
              if (!inside) {
                _pointerOutsideCanvas = true;
                return;
              }
              setState(() {
                if (_pointerOutsideCanvas || _strokes.isEmpty) {
                  _strokes.add([point]);
                  if (_eraser) _erasedStrokeIndexes.add(_strokes.length - 1);
                } else {
                  _strokes.last.add(point);
                }
                _pointerOutsideCanvas = false;
              });
            },
            onPanEnd: (_) => _pointerOutsideCanvas = false,
            onPanCancel: () => _pointerOutsideCanvas = false,
            child: RepaintBoundary(
              key: _key,
              child: CustomPaint(
                painter: _AgreementSignaturePainter(_strokes, color: _ink, strokeWidth: _width, erasedStrokeIndexes: _erasedStrokeIndexes),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    ),
    Wrap(spacing: 2, children: [
      IconButton(tooltip: 'Undo', onPressed: _strokes.isEmpty ? null : () => setState(() => _redo.add(_strokes.removeLast())), icon: const Icon(Icons.undo)),      IconButton(tooltip: 'Redo', onPressed: _redo.isEmpty ? null : () => setState(() => _strokes.add(_redo.removeLast())), icon: const Icon(Icons.redo)),
      IconButton(tooltip: 'Eraser', onPressed: () => setState(() => _eraser = !_eraser), icon: const Icon(Icons.auto_fix_normal)),
      IconButton(tooltip: 'Clear', onPressed: () => setState(_strokes.clear), icon: const Icon(Icons.delete_outline)),
      IconButton(tooltip: 'Black', onPressed: () => setState(() { _ink = Colors.black; _eraser = false; }), icon: const Icon(Icons.circle, color: Colors.black, size: 17)),
      IconButton(tooltip: 'Blue', onPressed: () => setState(() { _ink = Colors.blue; _eraser = false; }), icon: const Icon(Icons.circle, color: Colors.blue, size: 17)),
    ]),
    Row(children: [
      const Text('Pen size'),
      Expanded(child: Slider(value: _width, min: 1, max: 6, onChanged: (v) => setState(() => _width = v))),
    ]),
  ]);

  Widget _capturePanel() => Column(mainAxisSize: MainAxisSize.min, children: [
    const Text('Capture a signature on paper. Use dark ink and plain paper for best results.'),
    const SizedBox(height: 10),
    Container(
      height: 170, width: double.infinity, alignment: Alignment.center,
      decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Colors.grey)),
      child: _captured == null ? const Icon(Icons.draw_outlined, size: 48, color: Colors.black45) : Image.memory(base64Decode(_captured!), fit: BoxFit.contain),
    ),
    const SizedBox(height: 8),
    Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _busy ? null : _capture,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 42),
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
            icon: const Icon(Icons.camera_alt_outlined, size: 18),
            label: Text(
              _captured == null ? 'Capture' : 'Retake',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _busy ? null : _uploadSignatureImage,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 42),
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
            icon: const Icon(Icons.upload_file_outlined, size: 18),
            label: const Text(
              'Upload Image',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ],
    ),
    if (_busy) const Padding(
      padding: EdgeInsets.only(top: 8),
      child: SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    ),
  ]);

  Widget _signatureFormatButton({
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) => Tooltip(
    message: label,
    child: Material(
      color: selected
          ? Theme.of(context).colorScheme.primaryContainer
          : Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: SizedBox(
          width: 34,
          height: 36,
          child: Icon(
            icon,
            size: 19,
            color: selected
                ? Theme.of(context).colorScheme.onPrimaryContainer
                : Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ),
    ),
  );

  Widget _signatureColorButton(Color color, String label) => Tooltip(
    message: label,
    child: Material(
      color: _typeColor == color
          ? color.withValues(alpha: .16)
          : Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => setState(() => _typeColor = color),
        child: SizedBox(
          width: 34,
          height: 36,
          child: Center(
            child: Icon(Icons.circle, size: 17, color: color),
          ),
        ),
      ),
    ),
  );

  Widget _signatureModeChip(int mode, String label, IconData icon) => Expanded(
    child: Material(
      color: _mode == mode
          ? Theme.of(context).colorScheme.primaryContainer
          : Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => setState(() => _mode = mode),
        child: SizedBox(
          height: 36,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: _mode == mode
                  ? Theme.of(context).colorScheme.onPrimaryContainer
                  : Theme.of(context).colorScheme.onSurface),
              const SizedBox(width: 3),
              Flexible(
                child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, fontWeight: _mode == mode ? FontWeight.w700 : FontWeight.w500,
                    color: _mode == mode ? Theme.of(context).colorScheme.onPrimaryContainer : Theme.of(context).colorScheme.onSurface)),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Signature'),
    content: SizedBox(
      width: 440,
      height: MediaQuery.sizeOf(context).height * 0.62,
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
      Row(
        children: [
          _signatureModeChip(0, 'Draw', Icons.draw_outlined),
          const SizedBox(width: 4),
          _signatureModeChip(1, 'Type', Icons.text_fields),
          const SizedBox(width: 4),
          _signatureModeChip(2, 'Capture', Icons.camera_alt_outlined),
        ],
      ),
      const SizedBox(height: 12),
      if (_mode == 0) _drawPanel(),
      if (_mode == 1) _typePanel(),
      if (_mode == 2) _capturePanel(),
    ]))),
    actions: [
      Row(
        children: [
          if (_mode == 1 && _visibleFonts < _handwritingFonts.length)
            Expanded(
              child: OutlinedButton(
                onPressed: () => setState(() => _visibleFonts = (_visibleFonts + 6).clamp(0, _handwritingFonts.length).toInt()),
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 38), padding: const EdgeInsets.symmetric(horizontal: 3)),
                child: const FittedBox(fit: BoxFit.scaleDown, child: Text('View More')),
              ),
            ),
          if (_mode == 1 && _visibleFonts < _handwritingFonts.length)
            const SizedBox(width: 5),
          if (_mode == 0 || (_mode == 1 && _fontsLoaded && _typeController.text.trim().isNotEmpty) || (_mode == 2 && _captured != null))
            Expanded(
              child: OutlinedButton(
                onPressed: () async {
                  if (_mode == 0) {
                    final data = await _drawData();
                    if (data != null && mounted) Navigator.pop(context, data);
                  } else if (_mode == 1) {
                    final data = await _typeData();
                    if (data != null && mounted) Navigator.pop(context, data);
                  } else if (_mode == 2 && _captured != null) {
                    Navigator.pop(context, _captured);
                  }
                },
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 38), padding: const EdgeInsets.symmetric(horizontal: 3)),
                child: const FittedBox(fit: BoxFit.scaleDown, child: Text('Use Signature')),
              ),
            ),
          if (_mode == 0 || (_mode == 1 && _fontsLoaded && _typeController.text.trim().isNotEmpty) || (_mode == 2 && _captured != null))
            const SizedBox(width: 5),
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.pop(context),
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 38), padding: const EdgeInsets.symmetric(horizontal: 3)),
              child: const FittedBox(fit: BoxFit.scaleDown, child: Text('Cancel')),
            ),
          ),
        ],
      ),
    ],
  );
}

class _ThumbImpressionDialog extends StatefulWidget {
  const _ThumbImpressionDialog({required this.partyName});
  final String partyName;

  @override
  State<_ThumbImpressionDialog> createState() => _ThumbImpressionDialogState();
}

class _ThumbImpressionDialogState extends State<_ThumbImpressionDialog>
    with SingleTickerProviderStateMixin {
  // Keep live-frame analysis and still-photo cropping aligned with the
  // visible thumb guide painted in the 3:4 camera viewport.
  static const double _guideLeft = .215;
  static const double _guideTop = .1455;
  static const double _guideWidth = .57;
  static const double _guideHeight = .69;
  static const double _capturePaddingX = .045;
  static const double _capturePaddingY = .045;

  CameraController? _camera;
  late final AnimationController _scanController;
  bool _cameraReady = false;
  bool _capturing = false;
  bool _autoCaptureTriggered = false;
  int _clearStableFrames = 0;
  double? _previousFrameMean;
  double? _previousFrameSharpness;
  String? _cameraError;
  String _status = 'Align the thumb inside the guide';

  @override
  void initState() {
    super.initState();
    _scanController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1450),
    )..repeat();
    _startCamera();
  }

  Future<void> _startCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        throw CameraException('NoCamera', 'No camera is available on this device.');
      }
      final camera = cameras.firstWhere(
        (item) => item.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        camera,
        ResolutionPreset.veryHigh,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );
      _camera = controller;
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      // Focus and exposure are centred on the thumb guide. Devices that do
      // not support a particular control continue with their camera defaults.
      try {
        await controller.setFocusMode(FocusMode.auto);
        await controller.setFocusPoint(const Offset(.5, .5));
        await Future<void>.delayed(const Duration(milliseconds: 650));
      } on CameraException {
        // Focus controls vary by camera hardware.
      }
      try {
        await controller.setExposureMode(ExposureMode.auto);
        await controller.setExposurePoint(const Offset(.5, .5));
      } on CameraException {
        // Keep the device's automatic exposure if point metering is unsupported.
      }
      try {
        await controller.setFlashMode(FlashMode.torch);
      } on CameraException {
        if (mounted) {
          setState(() => _status = 'Flash unavailable — use bright, even lighting');
        }
      }
      if (mounted) {
        setState(() {
          _cameraReady = true;
          _status = 'Auto scan ready — align your thumb and hold it steady';
        });
        await controller.startImageStream(_evaluateAutoCaptureFrame);
      }
    } on CameraException catch (error) {
      if (mounted) setState(() => _cameraError = error.description ?? error.code);
    } catch (error) {
      if (mounted) setState(() => _cameraError = error.toString());
    }
  }

  // CameraImage buffers use the sensor's native orientation, while the
  // guide is drawn in the upright preview. Map the guide back into sensor
  // coordinates before measuring focus/brightness; otherwise portrait
  // devices can analyse a completely different part of the frame.
  int _deviceOrientationDegrees(DeviceOrientation orientation) {
    switch (orientation) {
      case DeviceOrientation.portraitUp:
        return 0;
      case DeviceOrientation.landscapeLeft:
        return 90;
      case DeviceOrientation.portraitDown:
        return 180;
      case DeviceOrientation.landscapeRight:
        return 270;
    }
  }

  List<int> _guideBoundsInFrame(CameraImage frame) {
    final camera = _camera;
    if (camera == null) {
      return <int>[0, 0, frame.width, frame.height];
    }
    final deviceDegrees =
        _deviceOrientationDegrees(camera.value.deviceOrientation);
    final rotation =
        (camera.description.sensorOrientation - deviceDegrees + 360) % 360;

    double mapX(double x, double y) {
      switch (rotation) {
        case 90:
          return y;
        case 180:
          return 1 - x;
        case 270:
          return 1 - y;
        default:
          return x;
      }
    }

    double mapY(double x, double y) {
      switch (rotation) {
        case 90:
          return 1 - x;
        case 180:
          return 1 - y;
        case 270:
          return x;
        default:
          return y;
      }
    }

    final points = <Offset>[
      Offset(_guideLeft, _guideTop),
      Offset(_guideLeft + _guideWidth, _guideTop),
      Offset(_guideLeft, _guideTop + _guideHeight),
      Offset(_guideLeft + _guideWidth, _guideTop + _guideHeight),
    ];
    final mapped = points
        .map((point) => Offset(
              mapX(point.dx, point.dy),
              mapY(point.dx, point.dy),
            ))
        .toList(growable: false);
    final left = mapped.map((point) => point.dx).reduce((a, b) => a < b ? a : b);
    final right = mapped.map((point) => point.dx).reduce((a, b) => a > b ? a : b);
    final top = mapped.map((point) => point.dy).reduce((a, b) => a < b ? a : b);
    final bottom = mapped.map((point) => point.dy).reduce((a, b) => a > b ? a : b);
    return <int>[
      (left * frame.width).floor().clamp(0, frame.width - 1).toInt(),
      (top * frame.height).floor().clamp(0, frame.height - 1).toInt(),
      (right * frame.width).ceil().clamp(1, frame.width).toInt(),
      (bottom * frame.height).ceil().clamp(1, frame.height).toInt(),
    ];
  }

  void _evaluateAutoCaptureFrame(CameraImage frame) {
    if (!mounted || _capturing || _autoCaptureTriggered || frame.planes.isEmpty) return;
    final plane = frame.planes.first;
    final bytes = plane.bytes;
    final width = frame.width;
    final height = frame.height;
    if (width < 32 || height < 32) return;

    final bounds = _guideBoundsInFrame(frame);
    final left = bounds[0];
    final top = bounds[1];
    final right = bounds[2];
    final bottom = bounds[3];
    final rowStride = plane.bytesPerRow;
    final pixelStride = plane.bytesPerPixel ?? 1;
    var sum = 0.0;
    var lapSum = 0.0;
    var lapSquares = 0.0;
    var darkPixels = 0;
    var clippedPixels = 0;
    var skinPixels = 0;
    var skinSamples = 0;
    var count = 0;
    final hasChromaPlanes = frame.planes.length >= 3;
    final uPlane = hasChromaPlanes ? frame.planes[1] : null;
    final vPlane = hasChromaPlanes ? frame.planes[2] : null;

    for (var y = top + 2; y < bottom - 2; y += 5) {
      for (var x = left + 2; x < right - 2; x += 5) {
        final index = y * rowStride + x * pixelStride;
        if (index + rowStride + pixelStride >= bytes.length) continue;
        final luma = bytes[index].toDouble();
        final lap = 4 * luma -
            bytes[index - pixelStride] -
            bytes[index + pixelStride] -
            bytes[index - rowStride] -
            bytes[index + rowStride];
        sum += luma;
        lapSum += lap;
        lapSquares += lap * lap;
        if (luma < 35) darkPixels++;
        if (luma > 245) clippedPixels++;

        // The Y plane alone can mistake a textured background for a thumb.
        // Use the camera's U/V chroma planes as an additional live finger
        // presence gate. This is a broad skin-colour cue, not identity data.
        if (uPlane != null && vPlane != null) {
          final uvX = x ~/ 2;
          final uvY = y ~/ 2;
          final uIndex = uvY * uPlane.bytesPerRow +
              uvX * (uPlane.bytesPerPixel ?? 1);
          final vIndex = uvY * vPlane.bytesPerRow +
              uvX * (vPlane.bytesPerPixel ?? 1);
          if (uIndex < uPlane.bytes.length && vIndex < vPlane.bytes.length) {
            final u = uPlane.bytes[uIndex].toDouble();
            final v = vPlane.bytes[vIndex].toDouble();
            final red = luma + 1.402 * (v - 128);
            final green = luma - .344136 * (u - 128) - .714136 * (v - 128);
            final blue = luma + 1.772 * (u - 128);
            final skinLike = v >= 125 && v <= 190 &&
                u >= 65 && u <= 145 &&
                red > 35 && green > 20 && blue > 10 &&
                red >= green * .82 && green >= blue * .72 &&
                red - blue > 8;
            if (skinLike) skinPixels++;
            skinSamples++;
          }
        }
        count++;
      }
    }
    if (count == 0) return;

    final mean = sum / count;
    final sharpness =
        (lapSquares / count) - (lapSum / count) * (lapSum / count);
    final darkRatio = darkPixels / count;
    final clippedRatio = clippedPixels / count;
    final skinRatio = skinSamples == 0 ? 1.0 : skinPixels / skinSamples;
    // A thumb can legitimately fill almost the entire guide. Do not reject
    // high skin coverage: that was preventing auto-capture when the thumb was
    // correctly placed close to the guide edges.
    final fingerPresent = skinSamples == 0 || skinRatio >= .08;
    final exposureUsable =
        mean >= 48 && mean <= 218 && darkRatio < .28 && clippedRatio < .06;
    final previousSharpness = _previousFrameSharpness;
    final stableBrightness = _previousFrameMean != null &&
        (mean - _previousFrameMean!).abs() < 4.0;
    final stableFocus = previousSharpness != null &&
        (sharpness - previousSharpness).abs() <
            math.max(5.0, previousSharpness * .35);
    _previousFrameMean = mean;
    _previousFrameSharpness = sharpness;

    // A small Laplacian score alone can accept a steady but blurred image.
    // Require usable exposure and repeatable edge detail across consecutive
    // frames before taking a still photo.
    if (fingerPresent && exposureUsable && sharpness >= 8 &&
        stableBrightness && stableFocus) {
      _clearStableFrames++;
    } else {
      _clearStableFrames = 0;
    }

    if (_clearStableFrames >= 5) {
      _autoCaptureTriggered = true;
      _captureThumb().then((data) {
        if (data != null && mounted) {
          Navigator.pop(context, data);
        } else if (mounted) {
          _autoCaptureTriggered = false;
          _clearStableFrames = 0;
          _previousFrameSharpness = null;
          setState(() => _status =
              'Image quality is low — hold steady and allow the camera to focus');
        }
      });
    } else if (mounted && !_capturing && _clearStableFrames == 0) {
      final message = !fingerPresent
          ? 'Place your thumb fully inside the guide'
          : !exposureUsable
              ? 'Adjust lighting — avoid shadows and bright glare'
              : sharpness < 14
                  ? 'Hold still and let the camera focus on the thumb ridges'
                  : 'Keep your thumb steady for a clear capture';
      if (_status != message) setState(() => _status = message);
    }
  }

  Future<void> _captureManually() async {
    if (!_cameraReady || _capturing || _autoCaptureTriggered) return;
    _autoCaptureTriggered = true;
    final data = await _captureThumb(manual: true);
    if (!mounted) return;
    if (data != null) {
      Navigator.pop(context, data);
      return;
    }
    _autoCaptureTriggered = false;
    _clearStableFrames = 0;
    _previousFrameMean = null;
    _previousFrameSharpness = null;
    setState(() {
      _status = 'Capture dobara try karein — thumb ko guide mein steady rakhein';
    });
  }

  Future<String?> _captureThumb({bool manual = false}) async {
    final camera = _camera;
    if (!_cameraReady || camera == null || !camera.value.isInitialized || _capturing) {
      return null;
    }
    var captureSucceeded = false;
    setState(() {
      _capturing = true;
      _status = 'Clear image detected — capturing and processing ridges...';
    });
    try {
      if (camera.value.isStreamingImages) {
        await camera.stopImageStream();
      }
      try {
        await camera.setFocusMode(FocusMode.auto);
        await camera.setFocusPoint(const Offset(.5, .5));
        await camera.setExposureMode(ExposureMode.auto);
        await camera.setExposurePoint(const Offset(.5, .5));
      } on CameraException {
        // Keep the camera's best supported automatic focus/exposure settings.
      }
      await Future<void>.delayed(const Duration(milliseconds: 900));
      if (camera.value.flashMode != FlashMode.torch) {
        await camera.setFlashMode(FlashMode.torch);
      }
      final photo = await camera.takePicture();
      final originalBytes = await photo.readAsBytes();
      try {
        await File(photo.path).delete();
      } on FileSystemException {
        // Some camera implementations remove their temporary file themselves.
      }

      final decoded = img.decodeImage(originalBytes);
      if (decoded == null) {
        throw const FormatException('The camera image could not be processed.');
      }
      final oriented = img.bakeOrientation(decoded);
      // Keep the guided area, then isolate the central thumb from the
      // surrounding scene. Segmentation runs on a small analysis copy to
      // avoid allocating full-resolution masks on mobile devices.
      // Apply the same normalized guide rectangle to the EXIF-corrected
      // still image, with a small border for thumb-boundary segmentation.
      final captureLeft = (_guideLeft - _capturePaddingX).clamp(0.0, 1.0);
      final captureTop = (_guideTop - _capturePaddingY).clamp(0.0, 1.0);
      final captureRight =
          (_guideLeft + _guideWidth + _capturePaddingX).clamp(0.0, 1.0);
      final captureBottom =
          (_guideTop + _guideHeight + _capturePaddingY).clamp(0.0, 1.0);
      final cropX = (oriented.width * captureLeft).round();
      final cropY = (oriented.height * captureTop).round();
      final cropWidth = (oriented.width * (captureRight - captureLeft))
          .round().clamp(1, oriented.width - cropX).toInt();
      final cropHeight = (oriented.height * (captureBottom - captureTop))
          .round().clamp(1, oriented.height - cropY).toInt();
      final thumbCrop = img.copyCrop(
        oriented,
        x: cropX,
        y: cropY,
        width: cropWidth,
        height: cropHeight,
      );

      final segmentedThumb = await _segmentThumbForeground(thumbCrop);
      // Never save the full guide/photo as a thumb impression. If the
      // foreground cannot be isolated confidently, reject this frame and let
      // the user reposition the thumb and capture again.
      if (segmentedThumb == null) {
        if (mounted) {
          setState(() => _status =
              'Thumb boundary clear nahi hai — thumb ko guide ke andar rakhein aur dobara capture karein');
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(
              content: Text(
                'Thumb background se alag nahi ho saka. Thumb ko guide ke andar rakhein aur dobara capture karein.',
              ),
            ),
          );
        }
        return null;
      }
      final imageToProcess = segmentedThumb;

      // Enhance ridge detail only inside the isolated thumb. Transparent
      // pixels outside the thumb remain transparent.
      final sharpness = _estimateRidgeSharpness(imageToProcess);
      if (sharpness < 7.0 && !manual) {
        if (mounted) {
          setState(() => _status = 'Image is soft — move slightly farther from the camera and hold steady');
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(content: Text('Thumb image is too soft. Move the thumb slightly farther from the lens, keep it still, and try again.')),
          );
        }
        return null;
      }

      final enhancedCrop = _enhanceFingerprintRidges(imageToProcess);

      if (!mounted) return null;
      // Store only the captured visual impression; no biometric template or matching data.
      final imageData = base64Encode(img.encodePng(enhancedCrop, level: 6));
      captureSucceeded = true;
      return jsonEncode({'image': imageData});
    } catch (error) {
      if (mounted) {
        setState(() => _status = 'Capture failed. Adjust your thumb and try again.');
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text('Unable to capture thumb: $error')),
        );
      }
      return null;
    } finally {
      if (mounted) {
        setState(() => _capturing = false);
      }
      // takePicture() requires the image stream to stop. If processing fails,
      // restart it so automatic scanning can recover instead of getting stuck.
      if (!captureSucceeded &&
          mounted &&
          camera.value.isInitialized &&
          !camera.value.isStreamingImages) {
        try {
          await camera.startImageStream(_evaluateAutoCaptureFrame);
        } on CameraException catch (error) {
          if (mounted) {
            setState(() => _status =
                'Camera scan restart nahi ho saka: ' + (error.description ?? error.code));
          }
        }
      }
    }
  }

  Future<img.Image?> _segmentThumbForeground(img.Image source) async {
    // Use Google's on-device ML Kit person segmentation instead of the
    // previous hand-written skin-colour/background heuristic. The existing
    // camera guide still defines the capture area; ML Kit supplies the mask.
    final analysisWidth = math.min(420, source.width).toInt();
    final analysisHeight = math.max(
      1,
      (source.height * analysisWidth / source.width).round(),
    ).toInt();
    final analysis = img.copyResize(
      source,
      width: analysisWidth,
      height: analysisHeight,
      interpolation: img.Interpolation.average,
    );
    final width = analysis.width;
    final height = analysis.height;
    if (width < 80 || height < 80) return null;

    final tempDirectory = await Directory.systemTemp.createTemp('thumb_mlkit_');
    final inputFile = File('${tempDirectory.path}/thumb_input.jpg');
    final segmenter = SelfieSegmenter(
      mode: SegmenterMode.single,
      enableRawSizeMask: true,
    );
    SegmentationMask? segmentation;
    try {
      await inputFile.writeAsBytes(img.encodeJpg(analysis, quality: 92), flush: true);
      segmentation = await segmenter.processImage(
        InputImage.fromFilePath(inputFile.path),
      );
    } finally {
      await segmenter.close();
      try {
        await tempDirectory.delete(recursive: true);
      } on FileSystemException {
        // Temporary ML input may already have been removed by the OS.
      }
    }
    if (segmentation == null ||
        segmentation.width <= 0 ||
        segmentation.height <= 0 ||
        segmentation.confidences.length !=
            segmentation.width * segmentation.height) {
      return null;
    }

    // Resample ML Kit's confidence mask to the analysis image dimensions.
    // Keep the component around the centre of the existing thumb guide only.
    final confidence = Float32List(width * height);
    final foreground = Uint8List(width * height);
    final sourceMask = segmentation.confidences;
    for (var y = 0; y < height; y++) {
      final maskY = ((y + .5) * segmentation.height / height)
          .floor().clamp(0, segmentation.height - 1).toInt();
      for (var x = 0; x < width; x++) {
        final maskX = ((x + .5) * segmentation.width / width)
            .floor().clamp(0, segmentation.width - 1).toInt();
        final value = sourceMask[maskY * segmentation.width + maskX]
            .clamp(0.0, 1.0).toDouble();
        final index = y * width + x;
        confidence[index] = value;
        if (value >= .50) foreground[index] = 1;
      }
    }

    // Close tiny gaps in the ML mask so the thumb remains one solid region.
    final dilated = Uint8List(width * height);
    for (var y = 1; y < height - 1; y++) {
      for (var x = 1; x < width - 1; x++) {
        var found = false;
        for (var oy = -1; oy <= 1 && !found; oy++) {
          for (var ox = -1; ox <= 1; ox++) {
            if (foreground[(y + oy) * width + x + ox] != 0) {
              found = true;
              break;
            }
          }
        }
        if (found) dilated[y * width + x] = 1;
      }
    }
    final closed = Uint8List(width * height);
    for (var y = 1; y < height - 1; y++) {
      for (var x = 1; x < width - 1; x++) {
        var all = true;
        for (var oy = -1; oy <= 1 && all; oy++) {
          for (var ox = -1; ox <= 1; ox++) {
            if (dilated[(y + oy) * width + x + ox] == 0) {
              all = false;
              break;
            }
          }
        }
        if (all) closed[y * width + x] = 1;
      }
    }

    final centerX = width ~/ 2;
    final centerY = height ~/ 2;
    var seed = -1;
    var bestDistance = 1 << 30;
    final searchX = (width * .18).round();
    final searchY = (height * .18).round();
    final seedTop = math.max(1, centerY - searchY).toInt();
    final seedBottom = math.min(height - 2, centerY + searchY).toInt();
    final seedLeft = math.max(1, centerX - searchX).toInt();
    final seedRight = math.min(width - 2, centerX + searchX).toInt();
    for (var y = seedTop; y <= seedBottom; y++) {
      for (var x = seedLeft; x <= seedRight; x++) {
        final index = y * width + x;
        if (closed[index] == 0) continue;
        final dx = x - centerX;
        final dy = y - centerY;
        final distance = dx * dx + dy * dy;
        if (distance < bestDistance) {
          bestDistance = distance;
          seed = index;
        }
      }
    }
    if (seed < 0) return null;

    final visited = Uint8List(width * height);
    final queue = Int32List(width * height);
    var read = 0;
    var write = 0;
    queue[write++] = seed;
    visited[seed] = 1;
    var minX = width;
    var minY = height;
    var maxX = 0;
    var maxY = 0;
    while (read < write) {
      final index = queue[read++];
      final x = index % width;
      final y = index ~/ width;
      minX = math.min(minX, x).toInt();
      minY = math.min(minY, y).toInt();
      maxX = math.max(maxX, x).toInt();
      maxY = math.max(maxY, y).toInt();
      final neighbors = <int>[
        if (x > 0) index - 1,
        if (x < width - 1) index + 1,
        if (y > 0) index - width,
        if (y < height - 1) index + width,
      ];
      for (final next in neighbors) {
        if (closed[next] != 0 && visited[next] == 0) {
          visited[next] = 1;
          queue[write++] = next;
        }
      }
    }

    final componentRatio = write / (width * height);
    final boxWidth = maxX - minX + 1;
    final boxHeight = maxY - minY + 1;
    final aspect = boxWidth / boxHeight;
    final fillRatio = write / (boxWidth * boxHeight);
    final seedOffset = math.sqrt(bestDistance) / math.min(width, height);
    if (componentRatio < .025 || componentRatio > .90 ||
        aspect < .35 || aspect > 2.8 ||
        fillRatio < .20 || seedOffset > .18) {
      return null;
    }

    final padX = math.max(2, (boxWidth * .045).round()).toInt();
    final padY = math.max(2, (boxHeight * .045).round()).toInt();
    minX = math.max(0, minX - padX).toInt();
    minY = math.max(0, minY - padY).toInt();
    maxX = math.min(width - 1, maxX + padX).toInt();
    maxY = math.min(height - 1, maxY + padY).toInt();

    final scaleX = source.width / width;
    final scaleY = source.height / height;
    final left = (minX * scaleX).floor().clamp(0, source.width - 1).toInt();
    final top = (minY * scaleY).floor().clamp(0, source.height - 1).toInt();
    final right = ((maxX + 1) * scaleX).ceil().clamp(left + 1, source.width).toInt();
    final bottom = ((maxY + 1) * scaleY).ceil().clamp(top + 1, source.height).toInt();
    final output = img.Image(
      width: right - left,
      height: bottom - top,
      numChannels: 4,
    );

    // Preserve the original captured colour and apply ML Kit's confidence as
    // a soft alpha edge. No synthetic ridge texture or colour replacement.
    for (var y = 0; y < output.height; y++) {
      final sourceY = top + y;
      final maskY = (sourceY / scaleY)
          .floor().clamp(0, height - 1).toInt();
      for (var x = 0; x < output.width; x++) {
        final sourceX = left + x;
        final maskX = (sourceX / scaleX)
            .floor().clamp(0, width - 1).toInt();
        final index = maskY * width + maskX;
        var alpha = 0;
        if (visited[index] != 0) {
          final score = confidence[index];
          alpha = score >= .78
              ? 255
              : ((score - .35) / .43 * 255).round().clamp(0, 255);
        }
        final pixel = source.getPixel(sourceX, sourceY);
        output.setPixelRgba(
          x, y,
          pixel.r.round().clamp(0, 255),
          pixel.g.round().clamp(0, 255),
          pixel.b.round().clamp(0, 255),
          alpha,
        );
      }
    }
    return output;
  }

  img.Image _enhanceFingerprintRidges(img.Image source) {
    final width = source.width;
    final height = source.height;
    final stride = width + 1;
    // Float32 storage keeps peak memory substantially lower on high-resolution
    // mobile camera frames than a pair of boxed Dart double lists.
    final integral = Float32List(stride * (height + 1));

    // Work on luminance so enhancement does not artificially colour the ridges.
    for (var y = 0; y < height; y++) {
      var rowSum = 0.0;
      for (var x = 0; x < width; x++) {
        final pixel = source.getPixel(x, y);
        final value = (pixel.r.toDouble() * .299) +
            (pixel.g.toDouble() * .587) +
            (pixel.b.toDouble() * .114);
        rowSum += value;
        integral[(y + 1) * stride + x + 1] =
            integral[y * stride + x + 1] + rowSum;
      }
    }

    // A  nine-pixel local window adapts to uneven illumination and skin tone.
    // Integral-image averaging keeps this practical on high-resolution photos.
    const radius = 4;
    final output = img.Image(width: width, height: height, numChannels: 4);
    for (var y = 0; y < height; y++) {
      final top = (y - radius).clamp(0, height - 1).toInt();
      final bottom = (y + radius).clamp(0, height - 1).toInt();
      for (var x = 0; x < width; x++) {
        final left = (x - radius).clamp(0, width - 1).toInt();
        final right = (x + radius).clamp(0, width - 1).toInt();
        final stride = width + 1;
        final localSum =
            integral[(bottom + 1) * stride + right + 1] -
            integral[top * stride + right + 1] -
            integral[(bottom + 1) * stride + left] +
            integral[top * stride + left];
        final area = (right - left + 1) * (bottom - top + 1);
        final localMean = localSum / area;
        final pixel = source.getPixel(x, y);
        final originalY = (pixel.r.toDouble() * .299) +
            (pixel.g.toDouble() * .587) +
            (pixel.b.toDouble() * .114);
        var detail = originalY - localMean;

        // Suppress tiny fluctuations (sensor noise), then amplify real local
        // ridge/valley transitions. Adaptive gain avoids harsh flat regions.
        if (detail.abs() < 2.2) detail = 0;
        final enhancedY = (originalY + detail * 1.85)
            .clamp(0.0, 255.0);

        final alpha = pixel.a.round().clamp(0, 255);
        if (alpha == 0) continue;

        // Retain the thumb's natural skin colour. Apply the ridge-detail
        // enhancement as a gentle luminance offset to each original channel,
        // with a small saturation lift so the result stays lifelike rather
        // than becoming a black-and-white silhouette.
        const saturation = 1.08;
        final red = (enhancedY + (pixel.r.toDouble() - originalY) * saturation)
            .round().clamp(0, 255);
        final green = (enhancedY + (pixel.g.toDouble() - originalY) * saturation)
            .round().clamp(0, 255);
        final blue = (enhancedY + (pixel.b.toDouble() - originalY) * saturation)
            .round().clamp(0, 255);
        output.setPixelRgba(x, y, red, green, blue, alpha);
      }
    }
    return output;
  }

  double _estimateRidgeSharpness(img.Image source) {
    // Assess only real thumb pixels. Transparent pixels introduced by
    // segmentation and clipped highlights must not dilute the focus score.
    // Preserve the crop aspect ratio instead of stretching every thumb to
    // a square, which can distort ridge spacing and the Laplacian response.
    if (source.width < 8 || source.height < 8) return 0;

    final sampleWidth = math.min(320, source.width).toInt();
    final sampleHeight = math.max(
      8,
      (source.height * sampleWidth / source.width).round(),
    ).toInt();
    final sample = img.copyResize(
      source,
      width: sampleWidth,
      height: sampleHeight,
      interpolation: img.Interpolation.average,
    );

    final width = sample.width;
    final height = sample.height;
    final luminance = Float32List(width * height);
    final usable = Uint8List(width * height);

    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final index = y * width + x;
        final pixel = sample.getPixel(x, y);
        if (pixel.a < 128) continue;

        final value = (pixel.r.toDouble() * .299) +
            (pixel.g.toDouble() * .587) +
            (pixel.b.toDouble() * .114);
        // Near-white clipped areas contain little recoverable ridge detail.
        if (value >= 250) continue;

        luminance[index] = value;
        usable[index] = 1;
      }
    }

    var sum = 0.0;
    var sumSquares = 0.0;
    var count = 0;

    for (var y = 1; y < height - 1; y++) {
      for (var x = 1; x < width - 1; x++) {
        final index = y * width + x;
        // A Laplacian sample is valid only when its full neighbourhood
        // belongs to the segmented thumb and is not clipped.
        if (usable[index] == 0 ||
            usable[index - 1] == 0 ||
            usable[index + 1] == 0 ||
            usable[index - width] == 0 ||
            usable[index + width] == 0) {
          continue;
        }

        final laplacian = (4 * luminance[index]) -
            luminance[index - 1] -
            luminance[index + 1] -
            luminance[index - width] -
            luminance[index + width];
        sum += laplacian;
        sumSquares += laplacian * laplacian;
        count++;
      }
    }

    // Reject tiny or mostly transparent crops instead of treating their
    // few remaining edges as a reliable focus measurement.
    var validPixels = 0;
    for (final value in usable) {
      if (value != 0) validPixels++;
    }
    final validRatio = validPixels / (width * height);
    if (count < 80 || validRatio < .12) return 0;

    final mean = sum / count;
    return (sumSquares / count) - (mean * mean);
  }
  @override
  void dispose() {
    _scanController.dispose();
    final camera = _camera;
    if (camera != null) {
      camera.setFlashMode(FlashMode.off).whenComplete(camera.dispose);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final camera = _camera;
    return Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: _capturing ? null : () => Navigator.pop(context),
                    color: Colors.white,
                    icon: const Icon(Icons.close),
                  ),
                  const Expanded(
                    child: Text(
                      'Capture Thumb Impression',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
                    ),
                  ),
                  const Icon(Icons.flash_on_rounded, color: Colors.amber, size: 25),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                widget.partyName.trim().isEmpty
                    ? 'Place your thumb in front of the camera'
                    : 'Capture for ${widget.partyName}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: Center(
                  child: AspectRatio(
                    aspectRatio: 3 / 4,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(22),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (_cameraReady && camera != null)
                            CameraPreview(camera)
                          else
                            const ColoredBox(
                              color: Color(0xFF101318),
                              child: Center(child: CircularProgressIndicator(color: Colors.greenAccent)),
                            ),
                          if (_cameraError != null)
                            ColoredBox(
                              color: Colors.black.withValues(alpha: .88),
                              child: Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Text(
                                    'Camera unavailable\n$_cameraError',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(color: Colors.white),
                                  ),
                                ),
                              ),
                            )
                          else
                            AnimatedBuilder(
                              animation: _scanController,
                              builder: (context, _) => CustomPaint(
                                painter: _ThumbCameraGuidePainter(
                                  scanProgress: _scanController.value,
                                  scanning: _capturing,
                                ),
                              ),
                            ),
                          if (_capturing)
                            const Positioned(
                              left: 0,
                              right: 0,
                              bottom: 22,
                              child: Text(
                                'PROCESSING RIDGES',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.w800, letterSpacing: 2),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 46,
                child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    _capturing ? Icons.fingerprint_rounded : Icons.center_focus_strong_rounded,
                    color: Colors.greenAccent,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      _status,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
                ],
              ),
              ),
              const SizedBox(height: 14),
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.auto_awesome_rounded, color: Colors.greenAccent, size: 18),
                  SizedBox(width: 7),
                  Text(
                    'AUTO CAPTURE ON',
                    style: TextStyle(color: Colors.greenAccent, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.4),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Keep the fingerprint side facing the camera. Clear and steady ridges will be captured automatically.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white54, fontSize: 11),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: !_cameraReady || _capturing || _autoCaptureTriggered
                      ? null
                      : _captureManually,
                  icon: const Icon(Icons.camera_alt_rounded),
                  label: const Text('Capture Now'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white70),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThumbCameraGuidePainter extends CustomPainter {
  const _ThumbCameraGuidePainter({
    required this.scanProgress,
    required this.scanning,
  });

  final double scanProgress;
  final bool scanning;

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    final guide = Rect.fromCenter(
      center: Offset(centerX, size.height * .49),
      width: size.width * .57,
      height: size.height * .69,
    );
    final thumbPath = Path()
      ..moveTo(guide.left + guide.width * .48, guide.top)
      ..cubicTo(guide.left + guide.width * .18, guide.top, guide.left, guide.top + guide.height * .18, guide.left, guide.top + guide.height * .40)
      ..lineTo(guide.left + guide.width * .05, guide.top + guide.height * .78)
      ..cubicTo(guide.left + guide.width * .08, guide.bottom, guide.left + guide.width * .30, guide.bottom, guide.center.dx, guide.bottom)
      ..cubicTo(guide.right - guide.width * .30, guide.bottom, guide.right - guide.width * .08, guide.bottom, guide.right - guide.width * .05, guide.top + guide.height * .78)
      ..lineTo(guide.right, guide.top + guide.height * .40)
      ..cubicTo(guide.right, guide.top + guide.height * .18, guide.right - guide.width * .18, guide.top, guide.left + guide.width * .48, guide.top)
      ..close();

    // Layered translucent shading, highlight and contour ridges create a
    // dimensional thumb model while keeping the live camera visible beneath.
    canvas.drawShadow(thumbPath, const Color(0xCC000000), 15, true);
    final bodyPaint = Paint()
      ..shader = ui.Gradient.linear(
        Offset(guide.left, guide.top),
        Offset(guide.right, guide.bottom),
        const [
          Color(0xA8E8C7B2),
          Color(0x8CA77D70),
          Color(0x9A684E48),
        ],
        const [0.0, .48, 1.0],
      );
    canvas.drawPath(thumbPath, bodyPaint);

    canvas.save();
    canvas.clipPath(thumbPath);
    final highlightPaint = Paint()
      ..shader = ui.Gradient.radial(
        Offset(guide.left + guide.width * .34, guide.top + guide.height * .25),
        guide.width * .72,
        const [Color(0x77FFFFFF), Color(0x00FFFFFF)],
      );
    canvas.drawRect(guide, highlightPaint);

    final ridgePaint = Paint()
      ..color = Colors.white.withValues(alpha: .28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 13; i++) {
      final t = i / 12;
      final y = guide.top + guide.height * (.30 + t * .48);
      final half = guide.width * (.13 + math.sin(t * math.pi) * .22);
      final ridge = Path()
        ..moveTo(centerX - half, y + guide.height * .035)
        ..cubicTo(
          centerX - half * .72, y - guide.height * .055,
          centerX + half * .72, y - guide.height * .055,
          centerX + half, y + guide.height * .035,
        );
      canvas.drawPath(ridge, ridgePaint);
    }

    final scanY = guide.top + guide.height * scanProgress;
    final glowPaint = Paint()
      ..color = Colors.greenAccent.withValues(alpha: scanning ? .95 : .58)
      ..strokeWidth = scanning ? 4 : 2.2
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    canvas.drawLine(Offset(guide.left - 8, scanY), Offset(guide.right + 8, scanY), glowPaint);
    final linePaint = Paint()
      ..color = Colors.greenAccent.withValues(alpha: .78)
      ..strokeWidth = 1.2;
    for (var i = -3; i <= 3; i++) {
      final y = scanY + i * 12;
      canvas.drawLine(Offset(guide.left, y), Offset(guide.right, y), linePaint);
    }
    canvas.restore();

    final outlinePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..color = scanning ? Colors.greenAccent : Colors.white.withValues(alpha: .9);
    canvas.drawPath(thumbPath, outlinePaint);

    final highlightEdge = Path()
      ..moveTo(guide.left + guide.width * .42, guide.top + guide.height * .045)
      ..cubicTo(
        guide.left + guide.width * .12, guide.top + guide.height * .10,
        guide.left + guide.width * .12, guide.top + guide.height * .34,
        guide.left + guide.width * .18, guide.top + guide.height * .52,
      );
    canvas.drawPath(
      highlightEdge,
      Paint()
        ..color = Colors.white.withValues(alpha: .46)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );

    final cornerPaint = Paint()
      ..color = Colors.white.withValues(alpha: .88)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    const corner = 22.0;
    const inset = 18.0;
    final corners = <Path>[
      Path()..moveTo(inset, inset + corner)..lineTo(inset, inset)..lineTo(inset + corner, inset),
      Path()..moveTo(size.width - inset - corner, inset)..lineTo(size.width - inset, inset)..lineTo(size.width - inset, inset + corner),
      Path()..moveTo(inset, size.height - inset - corner)..lineTo(inset, size.height - inset)..lineTo(inset + corner, size.height - inset),
      Path()..moveTo(size.width - inset - corner, size.height - inset)..lineTo(size.width - inset, size.height - inset)..lineTo(size.width - inset, size.height - inset - corner),
    ];
    for (final path in corners) {
      canvas.drawPath(path, cornerPaint);
    }

    final guideText = TextPainter(
      text: TextSpan(
        text: scanning ? 'SCANNING RIDGES' : 'ALIGN THUMB',
        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1.5),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    guideText.paint(canvas, Offset(centerX - guideText.width / 2, guide.bottom + 12));
  }

  @override
  bool shouldRepaint(covariant _ThumbCameraGuidePainter oldDelegate) =>
      oldDelegate.scanProgress != scanProgress || oldDelegate.scanning != scanning;
}

class _AgreementSignaturePainter extends CustomPainter {
  const _AgreementSignaturePainter(this.strokes, {required this.color, required this.strokeWidth, required this.erasedStrokeIndexes});
  final List<List<Offset>> strokes;
  final Color color;
  final double strokeWidth;
  final Set<int> erasedStrokeIndexes;
  @override
  void paint(Canvas canvas, Size size) {
    for (var strokeIndex = 0; strokeIndex < strokes.length; strokeIndex++) {
      final stroke = strokes[strokeIndex];
      if (stroke.isEmpty) continue;
      final paint = Paint()
        ..color = color
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke
        ..blendMode = erasedStrokeIndexes.contains(strokeIndex) ? BlendMode.clear : BlendMode.srcOver;
      if (stroke.length == 1) {
        canvas.drawPoints(ui.PointMode.points, stroke, paint..style = PaintingStyle.fill);
      } else {
        final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
        for (final point in stroke.skip(1)) { path.lineTo(point.dx, point.dy); }
        canvas.drawPath(path, paint);
      }
    }
  }
  @override
  bool shouldRepaint(covariant _AgreementSignaturePainter oldDelegate) => true;
}


/// Agreement dropdown that keeps the established custom menu layout while
/// inheriting the same native Material dropdown typography as Stage 2.
class CompactDropdownButtonFormField<T> extends StatelessWidget {
  CompactDropdownButtonFormField({
    super.key,
    required this.items,
    required this.onChanged,
    this.value,
    this.decoration = const InputDecoration(),
    this.hint,
    this.openBelow = false,
    this.isExpanded = false,
  });

  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final T? value;
  final InputDecoration decoration;
  final Widget? hint;
  /// Keeps designated first-row fields opening below when there is room.
  final bool openBelow;
  /// Lets the selected value use the full width of its field when requested.
  final bool isExpanded;
  final GlobalKey _fieldAnchorKey = GlobalKey();

  Future<void> _openMenu({
    required BuildContext context,
    required Rect fieldRect,
    required double overlayHeight,
    required double overlayWidth,
    required ColorScheme colors,
  }) async {
    if (items.isEmpty || onChanged == null) return;
    const itemHeight = 42.0;
    const menuVerticalPadding = 8.0;
    const screenHeightFraction = .65;
    const screenEdgeGap = 8.0;

    final availableAbove = (fieldRect.top - screenEdgeGap)
        .clamp(0.0, overlayHeight)
        .toDouble();
    final availableBelow = (overlayHeight - fieldRect.bottom - screenEdgeGap)
        .clamp(0.0, overlayHeight)
        .toDouble();
    final desiredMenuHeight = math.min(
      items.length * itemHeight + menuVerticalPadding,
      overlayHeight * screenHeightFraction,
    );

    // Upper fields prefer opening down; lower fields prefer opening up.
    // A center field chooses the side with more available room.
    final centerBand = overlayHeight * .10;
    final isCenterRegion =
        (fieldRect.center.dy - overlayHeight / 2).abs() <= centerBand;
    var openAbove = !openBelow &&
        (isCenterRegion
            ? availableAbove > availableBelow
            : fieldRect.center.dy > overlayHeight / 2);

    // If the preferred side cannot fit the requested menu height but the
    // opposite side has more room, switch sides instead of clipping a menu
    // unnecessarily. Explicit openBelow fields stay below whenever they
    // can show at least one complete row.
    final preferredSpace = openAbove ? availableAbove : availableBelow;
    final alternateSpace = openAbove ? availableBelow : availableAbove;
    final shouldUseAlternate = openBelow
        ? preferredSpace < itemHeight && alternateSpace > preferredSpace
        : preferredSpace < desiredMenuHeight &&
            alternateSpace > preferredSpace;
    if (shouldUseAlternate) openAbove = !openAbove;

    final availableOnChosenSide =
        openAbove ? availableAbove : availableBelow;
    final maxMenuHeight = math.min(
      overlayHeight * screenHeightFraction,
      math.max(0.0, availableOnChosenSide),
    );
    final menuHeight = math.min(desiredMenuHeight, maxMenuHeight);
    if (menuHeight <= 0) return;

    final selectedValue = await Navigator.of(context).push<T>(
      _AnchoredDropdownMenuRoute<T>(
        items: items,
        selectedValue: value,
        fieldRect: fieldRect,
        overlayHeight: overlayHeight,
        maxMenuHeight: maxMenuHeight,
        menuHeight: menuHeight,
        menuWidth: math.min(fieldRect.width, math.max(0.0, overlayWidth - 16)),
        openAbove: openAbove,
        colors: colors,
        barrierLabel: MaterialLocalizations.of(context).menuDismissLabel,
      ),
    );
    if (selectedValue != null) onChanged?.call(selectedValue);
  }

  @override
  Widget build(BuildContext context) {
    DropdownMenuItem<T>? selected;
    for (final item in items) {
      if (item.value == value) {
        selected = item;
        break;
      }
    }

    final colors = Theme.of(context).colorScheme;

    return Semantics(
      button: true,
      enabled: onChanged != null,
      child: InkWell(
        key: _fieldAnchorKey,
        onTap: onChanged == null
            ? null
            : () {
                final navigator = Navigator.of(context);
                final overlayBox = navigator.overlay?.context
                    .findRenderObject() as RenderBox?;
                final fieldBox = _fieldAnchorKey.currentContext
                    ?.findRenderObject() as RenderBox?;
                if (overlayBox == null ||
                    fieldBox == null ||
                    !overlayBox.hasSize ||
                    !fieldBox.hasSize) {
                  return;
                }
                final topLeft = fieldBox.localToGlobal(
                  Offset.zero,
                  ancestor: overlayBox,
                );
                final fieldRect = topLeft & fieldBox.size;
                _openMenu(
                  context: context,
                  fieldRect: fieldRect,
                  overlayHeight: overlayBox.size.height,
                  overlayWidth: overlayBox.size.width,
                  colors: colors,
                );
              },
        child: InputDecorator(
          decoration: decoration.copyWith(
            enabled: onChanged != null,
            suffixIcon: const Icon(Icons.arrow_drop_down),
          ),
          isEmpty: selected == null,
          // Let each field and its selected item inherit its own
          // existing theme typography without imposing titleMedium.
          child: isExpanded
              ? SizedBox(
                  width: double.infinity,
                  child: selected?.child ?? hint ?? const SizedBox.shrink(),
                )
              : selected?.child ?? hint ?? const SizedBox.shrink(),
        ),
      ),
    );
  }
}

/// Popup route with an anchored size transition. When the menu opens above
/// its field, the bottom edge stays anchored beside the field and the menu
/// expands upward instead of growing down from its top edge.
class _AnchoredDropdownMenuRoute<T> extends PopupRoute<T> {
  _AnchoredDropdownMenuRoute({
    required this.items,
    required this.selectedValue,
    required this.fieldRect,
    required this.overlayHeight,
    required this.maxMenuHeight,
    required this.menuHeight,
    required this.menuWidth,
    required this.openAbove,
    required this.colors,
    required this.barrierLabel,
  });

  final List<DropdownMenuItem<T>> items;
  final T? selectedValue;
  final Rect fieldRect;
  final double overlayHeight;
  final double maxMenuHeight;
  final double menuHeight;
  final double menuWidth;
  final bool openAbove;
  final ColorScheme colors;

  @override
  final String barrierLabel;

  @override
  bool get barrierDismissible => true;

  @override
  Color? get barrierColor => null;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 220);

  @override
  Duration get reverseTransitionDuration =>
      const Duration(milliseconds: 220);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    const screenEdgeGap = 8.0;
    // fieldRect is measured in Navigator-overlay coordinates, so use that
    // same overlay's width when clamping the popup horizontally. MediaQuery
    // width can differ from the overlay width and cause a small sideways shift.
    final overlayBox =
        Navigator.of(context).overlay?.context.findRenderObject() as RenderBox?;
    final overlayWidth =
        overlayBox?.size.width ?? MediaQuery.sizeOf(context).width;
    final effectiveMenuWidth =
        math.min(menuWidth, math.max(0.0, overlayWidth - screenEdgeGap * 2));
    final maxLeft = math.max(
      screenEdgeGap,
      overlayWidth - effectiveMenuWidth - screenEdgeGap,
    );
    final left = fieldRect.left.clamp(screenEdgeGap, maxLeft).toDouble();
    // No artificial gap: the menu's opening/closing edge touches its field.
    final top = (openAbove
            ? math.max(0.0, fieldRect.top - menuHeight)
            : fieldRect.bottom)
        .toDouble();
    final routeAnimation = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );

    final menu = Material(
      color: colors.surface,
      elevation: 8,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: .8)),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: effectiveMenuWidth,
          maxWidth: effectiveMenuWidth,
          maxHeight: maxMenuHeight,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: items.map((item) {
              final isSelected = item.value == selectedValue;
              return InkWell(
                onTap: item.enabled
                    ? () => Navigator.of(context).pop<T>(item.value)
                    : null,
                child: SizedBox(
                  height: 42,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: IconTheme.merge(
                        data: IconThemeData(
                          color: isSelected
                              ? colors.primary
                              : colors.onSurface,
                        ),
                        child: DefaultTextStyle.merge(
                          // Change only menu text color; preserve each item's
                          // inherited font family, size, weight and height.
                          style: TextStyle(
                            color: isSelected
                                ? colors.primary
                                : colors.onSurface,
                          ),
                          child: item.child,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );

    return Stack(
      children: [
        Positioned(
          left: left,
          top: top,
          width: effectiveMenuWidth,
          child: FadeTransition(
            opacity: routeAnimation,
            child: SizeTransition(
              sizeFactor: routeAnimation,
              axis: Axis.vertical,
              // Positive alignment anchors the bottom edge for upward growth.
              axisAlignment: openAbove ? 1.0 : -1.0,
              child: menu,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => child;
}

class _PakistaniCnicInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final limited = digits.substring(0, math.min(13, digits.length));
    final formatted = limited.length <= 5 ? limited : limited.length <= 12 ? '${limited.substring(0, 5)}-${limited.substring(5)}' : '${limited.substring(0, 5)}-${limited.substring(5, 12)}-${limited.substring(12)}';
    return TextEditingValue(text: formatted, selection: TextSelection.collapsed(offset: formatted.length));
  }
}
