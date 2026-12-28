import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:my_finance/core/preferences/language_settings_service.dart';
import 'package:my_finance/features/settings/services/font_library_service.dart';
import 'package:image/image.dart' as img;
import 'package:my_finance/core/files/attachment_service.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import 'package:my_finance/modules/space/catalog/services/catalog_service.dart';
import 'package:my_finance/modules/space/work/widgets/e_stamp_vendor_editor.dart';
import 'package:my_finance/modules/space/work/services/agreement_template_service.dart';
import 'package:my_finance/modules/space/work/services/agreement_template_document_service.dart';
import 'package:my_finance/modules/space/work/screens/template_editor_screen.dart' show AgreementTemplateEmbedBuilder;
import 'package:my_finance/modules/space/work/services/agreement_pdf_service.dart';
import 'package:my_finance/modules/space/work/services/agreement_territory_service.dart';
import 'package:my_finance/modules/space/work/services/agreement_mode_service.dart';
import 'package:my_finance/modules/space/work/services/vendor_stamp_service.dart';

String _agreementUiText(String english, String urdu) =>
    LanguageSettingsService.instance.locale.value.languageCode == 'ur'
        ? urdu
        : english;

/// Shared Add/Edit Agreement bottom sheet used by both Workspace and Work.
Future<void> showAgreementFormSheet(
  BuildContext context, {
  Map<String, Object?>? record,
}) async {
  await AppBottomSheet.show<void>(
      context: context,
      useSharedSurface: true,
    builder: (_) => AgreementFormScreen(record: record),
    showDragHandle: true,
    maxHeightFactor: .80,
    cornerRadius: 24,
  );
}

/// Workspace agreement list and create/edit entry point for General and E-Stamp documents.
/// Opens saved agreement previews and their related document workflows.
class AgreementsScreen extends StatefulWidget {
  const AgreementsScreen({super.key});

  @override
  State<AgreementsScreen> createState() => AgreementsScreenState();
}

class AgreementsScreenState extends State<AgreementsScreen> {
  Future<List<Map<String, Object?>>>? _records;
  String _statusFilter = 'All';
  String _formatFilter = 'All';

  @override
  void initState() {
    super.initState();
    AppRefreshController.revision.addListener(_onAppDataChanged);
    refreshAgreements();
  }

  void _onAppDataChanged() {
    if (mounted) refreshAgreements();
  }

  @override
  void dispose() {
    AppRefreshController.revision.removeListener(_onAppDataChanged);
    super.dispose();
  }

  void refreshAgreements() {
    _records = MySpaceService.instance.getAgreements();
    if (mounted) setState(() {});
  }

  Future<void> _openForm([Map<String, Object?>? record]) async {
    await showAgreementFormSheet(context, record: record);
    if (!mounted) return;
    refreshAgreements();
  }


  String _agreementModeForRow(Map<String, Object?> row) {
    final vendorName = row['vendor_name']?.toString().trim() ?? '';
    return vendorName.isNotEmpty ? 'E-Stamp' : 'General';
  }

  Widget _compactAgreementFilterDropdown({
    required String label,
    required String value,
    required IconData icon,
    required List<String> options,
    required ValueChanged<String> onChanged,
  }) {
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) => PopupMenuButton<String>(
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
          final optionIcon = switch (option) {
            'Active' => Icons.check_circle_outline_rounded,
            'Expired' => Icons.event_busy_outlined,
            'Terminated' => Icons.block_outlined,
            'E-Stamp' => Icons.verified_outlined,
            'General' => Icons.description_outlined,
            _ => Icons.grid_view_rounded,
          };
          return PopupMenuItem<String>(
            value: option,
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Icon(optionIcon, size: 17,
                  color: selected ? colors.primary : colors.onSurfaceVariant),
                const SizedBox(width: 9),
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
          height: 27,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.outlineVariant.withValues(alpha: .8)),
          ),
          child: Row(
            children: [
              Icon(icon, size: 13, color: colors.primary),
              const SizedBox(width: 3),
              Expanded(
                child: Text('${label == 'STATUS' ? _agreementUiText(appText(context, "Status", "Status"), 'حیثیت') : _agreementUiText(appText(context, "Format", "Format"), 'فارمیٹ')}: $value',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700,
                    color: colors.onSurface),
                ),
              ),
              Icon(Icons.keyboard_arrow_down_rounded, size: 14, color: colors.primary),
            ],
          ),
        ),
      ),
    );
  }

  Widget _agreementSummaryCard(String label, int value, IconData icon, Color color) {
    final colors = Theme.of(context).colorScheme;
    return Expanded(
      child: Container(
        height: 58,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.outlineVariant.withValues(alpha: .65)),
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
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$value', style: const TextStyle(fontSize: 17, height: 1.05,
                    fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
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

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, Object?>>>(
    future: _records,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) return Center(child: Text('${_agreementUiText('Unable to load Agreements', 'معاہدے لوڈ نہیں ہو سکے')}: ${snapshot.error}'));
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
                Text(_agreementUiText(appText(context, "Agreements", "Agreements"), 'معاہدے'), textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(_agreementUiText(appText(context, "Manage your agreements.", "Manage your agreements."), 'اپنے معاہدوں کا انتظام کریں۔'),
                  maxLines: 1, softWrap: false, textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
                const SizedBox(height: 11),
                FilledButton.icon(
                  onPressed: () => _openForm(),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(_agreementUiText(appText(context, "Add Agreement", "Add Agreement"), 'معاہدہ شامل کریں')),
                ),
              ],
            ),
          ),
        );
      }

      final activeCount = rows.where((row) => row['status']?.toString() == 'Active').length;
      final filteredRows = rows.where((row) {
        final status = row['status']?.toString() ?? '';
        final format = _agreementModeForRow(row);
        return (_statusFilter == 'All' || status == _statusFilter) &&
            (_formatFilter == 'All' || format == _formatFilter);
      }).toList();

      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _agreementSummaryCard(
                  _agreementUiText(appText(context, "Total Agreements", "Total Agreements"), 'کل معاہدے'),
                  rows.length,
                  Icons.handshake_outlined,
                  Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                _agreementSummaryCard(
                  _agreementUiText(appText(context, "Active Agreements", "Active Agreements"), 'فعال معاہدے'),
                  activeCount,
                  Icons.check_circle_outline_rounded,
                  Theme.of(context).colorScheme.tertiary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 58,
                    child: Column(
                      children: [
                        Expanded(
                          child: _compactAgreementFilterDropdown(
                            label: 'STATUS',
                            value: _statusFilter,
                            icon: Icons.filter_list_rounded,
                            options: const ['All', 'Active', 'Expired', 'Terminated'],
                            onChanged: (value) => setState(() => _statusFilter = value),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Expanded(
                          child: _compactAgreementFilterDropdown(
                            label: 'FORMAT',
                            value: _formatFilter,
                            icon: Icons.description_outlined,
                            options: const ['All', 'E-Stamp', 'General'],
                            onChanged: (value) => setState(() => _formatFilter = value),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: filteredRows.isEmpty
                ? Center(
                    child: Text(
                      _agreementUiText(appText(context, "No agreements match these filters.", "No agreements match these filters."), 'ان فلٹرز کے مطابق کوئی معاہدہ موجود نہیں۔'),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 12, AppPagePadding.defaultHorizontal, 20),
                    itemCount: filteredRows.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final row = filteredRows[index];
                      final applicantName = row['party_one']?.toString().trim() ?? '';
                      final reasonTitle = row['category']?.toString().trim() ?? '';
                      final cardTitle = [
                        applicantName,
                        reasonTitle,
                      ].where((value) => value.isNotEmpty).join(' • ');
                      final agreementMode = _agreementModeForRow(row);
                      final agreementStatus =
                          _localizedAgreementStatus(row['status']?.toString()) ?? '';
                      final secondParty = row['party_two']?.toString().trim() ?? '';
                      final description = row['description']?.toString().trim() ?? '';
                      final rawAgreementDate =
                          row['agreement_date']?.toString().trim() ?? '';
                      final parsedAgreementDate = DateTime.tryParse(rawAgreementDate);
                      final agreementDateLabel = parsedAgreementDate == null
                          ? rawAgreementDate
                          : '${parsedAgreementDate.day.toString().padLeft(2, '0')} ${_agreementMonthName(parsedAgreementDate.month)} ${parsedAgreementDate.year}';
                      final detailRows = [
                        [agreementMode, agreementStatus]
                            .where((value) => value.isNotEmpty)
                            .join(' • '),
                        [secondParty, description, agreementDateLabel]
                            .where((value) => value.isNotEmpty)
                            .join(' • '),
                      ].where((value) => value.isNotEmpty).toList();
                      return Card(child: ListTile(
                        contentPadding: const EdgeInsets.only(left: 16, right: 8),
                        leading: CircleAvatar(
                          backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                          child: Icon(Icons.handshake_outlined, color: Theme.of(context).colorScheme.onPrimaryContainer)),
                        title: Text(cardTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: detailRows.isEmpty
                            ? Text(row['description']?.toString() ?? '',
                                maxLines: 1, overflow: TextOverflow.ellipsis)
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: detailRows.map((value) => Text(
                                  value,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall,
                                )).toList(),
                              ),
                        onTap: () => _showDetails(context, row),
                        trailing: PopupMenuButton<String>(
                          useRootNavigator: true,
                          position: PopupMenuPosition.under,
                          child: const Icon(Icons.more_vert_rounded),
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
                                title: Text(_agreementUiText(appText(context, "Delete agreement?", "Delete agreement?"), 'معاہدہ حذف کریں؟')),
                                content: Text(_agreementUiText('“${row['title']}” will be permanently removed.', '“${row['title']}” مستقل طور پر حذف ہو جائے گا۔')),
                                actions: [
                                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(_agreementUiText(appText(context, "Cancel", "Cancel"), 'منسوخ کریں'))),
                                  FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(_agreementUiText(appText(context, "Delete", "Delete"), 'حذف کریں'))),
                                ],
                              ));
                              if (yes == true) {
                                await MySpaceService.instance.deleteAgreement(row['id'] as int);
                                refreshAgreements();
                              }
                            }
                          },
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: 'edit',
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                Icon(Icons.edit_outlined, size: 18),
                                SizedBox(width: 10),
                                Text(_agreementUiText(appText(context, "Edit", "Edit"), 'ترمیم کریں')),
                              ]),
                            ),
                            PopupMenuItem(
                              value: 'share',
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                Icon(Icons.share_outlined, size: 18),
                                SizedBox(width: 10),
                                Text(_agreementUiText(appText(context, "Share PDF", "Share PDF"), 'PDF شیئر کریں')),
                              ]),
                            ),
                            if (row['status']?.toString() == 'Terminated')
                              PopupMenuItem(
                                value: 'reinstate',
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  Icon(Icons.restore_rounded, size: 18),
                                  SizedBox(width: 10),
                                  Text(_agreementUiText(appText(context, "Reinstate", "Reinstate"), 'بحال کریں')),
                                ]),
                              )
                            else
                              PopupMenuItem(
                                value: 'terminate',
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  Icon(Icons.block_outlined, size: 18),
                                  SizedBox(width: 10),
                                  Text(_agreementUiText(appText(context, "Terminate", "Terminate"), 'ختم کریں')),
                                ]),
                              ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                Icon(Icons.delete_outline_rounded, size: 18),
                                SizedBox(width: 10),
                                Text(_agreementUiText(appText(context, "Delete", "Delete"), 'حذف کریں')),
                              ]),
                            ),
                            ],
                        ),
                      ));
                    },
                  ),
          ),
        ],
      );
    },
  );

  String _agreementMonthName(int month) => [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ][month - 1];

  String? _localizedAgreementStatus(String? status) {
    if (status == null) return null;
    switch (status) {
      case 'Active': return _agreementUiText(appText(context, "Active", "Active"), 'فعال');
      case 'Expired': return _agreementUiText(appText(context, "Expired", "Expired"), 'میعاد ختم');
      case 'Terminated': return _agreementUiText(appText(context, "Terminated", "Terminated"), 'ختم شدہ');
      default: return status;
    }
  }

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
            title: Text(_agreementUiText(appText(context, "Terminate Agreement", "Terminate Agreement"), 'معاہدہ ختم کریں')),
            content: SizedBox(
              width: 420,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(
                  _agreementUiText('“${row['title']}” will be marked as Terminated. This will not delete the agreement.', '“${row['title']}” کو ختم شدہ نشان زد کیا جائے گا۔ معاہدہ حذف نہیں ہوگا.'),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: dateController,
                  readOnly: true,
                  decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(
                    labelText: _agreementUiText(appText(context, "Termination Date", "Termination Date"), 'خاتمے کی تاریخ'),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)),
                    isDense: true,
                    suffixIcon: Icon(Icons.calendar_month_outlined),
                  )),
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
                  decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(
                    labelText: _agreementUiText(appText(context, "Termination Reason", "Termination Reason"), 'خاتمے کی وجہ'),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)),
                  )),
                  items: const [
                    'Mutual Agreement',
                    'Contract Breach',
                    'Payment Issues',
                    'Rights Reversion',
                    'Early Termination',
                    'Other',
                  ].map((reason) => DropdownMenuItem(
                    value: reason,
                    child: Text(_agreementUiText(reason, const {
                      'Mutual Agreement': 'باہمی رضامندی',
                      'Contract Breach': 'معاہدے کی خلاف ورزی',
                      'Payment Issues': 'ادائیگی کے مسائل',
                      'Rights Reversion': 'حقوق کی واپسی',
                      'Early Termination': 'قبل از وقت خاتمہ',
                      'Other': 'دیگر',
                    }[reason]!)),
                  )).toList(),
                  onChanged: (value) => setDialogState(() => selectedReason = value),
                ),
              ]),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(dialogContext, false),
                child: Text(_agreementUiText(appText(context, "Cancel", "Cancel"), 'منسوخ کریں')),
              ),
              FilledButton.icon(
                onPressed: saving || dateController.text.trim().isEmpty || selectedReason == null
                    ? null
                    : () => Navigator.pop(dialogContext, true),
                icon: const Icon(Icons.block_outlined),
                label: Text(_agreementUiText(appText(context, "Terminate Agreement", "Terminate Agreement"), 'معاہدہ ختم کریں')),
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
        title: Text(_agreementUiText(appText(context, "Reinstate Agreement?", "Reinstate Agreement?"), 'معاہدہ بحال کریں؟')),
        content: Text(_agreementUiText('“${row['title']}” will be restored from Terminated status. Its active status will be recalculated using its Agreement Date and expiry dates.', '“${row['title']}” کو ختم شدہ حیثیت سے بحال کیا جائے گا۔ فعال حیثیت معاہدے کی تاریخ اور اختتامی تاریخوں کے مطابق دوبارہ طے ہوگی۔')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(_agreementUiText(appText(context, "Cancel", "Cancel"), 'منسوخ کریں'))),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.restore_rounded),
            label: Text(_agreementUiText(appText(context, "Reinstate", "Reinstate"), 'بحال کریں')),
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
    AppBottomSheet.show<void>(
      context: context,
      useRootNavigator: true,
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
              padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 10, AppPagePadding.defaultHorizontal, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _agreementUiText(appText(context, "Agreement Preview", "Agreement Preview"), 'معاہدے کا پیش منظر'),
                      style: Theme.of(sheetContext).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: _agreementUiText(appText(context, "Close", "Close"), 'بند کریں'),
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

/// Owns the General/E-Stamp form state across both agreement stages.
/// Release-linked E-Stamp track details are stored as a snapshot on the agreement.
class _AgreementFormScreenState extends State<AgreementFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title, _category, _partyOne, _partyTwo, _end, _description, _notes;
  late String _status;
  bool _saving = false;
  bool _previewing = false;
  String? _selectedReleaseId;
  bool _applyingReleaseSelection = false;
  bool _stageTwo = false;
  int? _recordId;
  int? _selectedTemplateId;
  String _pageSize = 'Legal';
  String _language = 'English';
  static const List<String> _agreementLanguages = ['English', 'Urdu'];
  static const List<String> _pageSizes = ['A3', 'A4', 'A5', 'Legal', 'Letter', 'Custom Size'];
  static const List<String> _firstPartyRoleOptions = ['Owner / Rights Holder', 'Authorized Representative'];
  static const List<String> _secondPartyRoleOptions = ['Exclusive Rights Licensee', 'Authorized Representative'];
  List<String> _agreementDescriptions = [];
  bool _enableDescriptionOnForm = true;
  int _stampDescriptionDropdownRevision = 0;
  static const List<String> _stampAgentOptions = ['Self', 'Signatory'];
  List<String> _reasonOptions = [];
  String _firstPartySign = '';
  String _secondPartySign = '';
  bool _isTerminated = false;
  String _agreementMode = '';
  bool _agreementClausesVisible = true;
  bool _canScrollClausesToolbarLeft = false;
  bool _canScrollClausesToolbarRight = false;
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
  bool get _isEStampFormat => _agreementMode == 'E-Stamp';
  bool _EnableVendorStamp = false;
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
    AppRefreshController.revision.addListener(_onAppDataChanged);
    _clausesToolbarScrollController.addListener(_updateClausesToolbarScrollState);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _updateClausesToolbarScrollState();
    });
    final r = widget.record ?? {};
    _recordId = (r['id'] as num?)?.toInt();
    _selectedReleaseId = r['release_id']?.toString().trim().isNotEmpty == true
        ? r['release_id'].toString().trim()
        : null;
    _selectedTemplateId = (r['template_id'] as num?)?.toInt();
    _stageTwo = (r['agreement_stage'] as num?)?.toInt() == 2;
    _title = TextEditingController(text: r['title']?.toString() ?? '');
    _category = TextEditingController(text: r['category']?.toString() ?? '');
    final savedPageSize = r['page_size']?.toString() ?? '';
    _pageSize = _pageSizes.contains(savedPageSize) ? savedPageSize : 'Legal';
    final savedLanguage = r['language']?.toString() ?? 'English';
    _language = _agreementLanguages.contains(savedLanguage) ? savedLanguage : 'English';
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
    _EnableVendorStamp = vendorStampMeta['enabled'] == true;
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
      .trim());
    _status = r['status']?.toString() ?? 'Draft';
    _firstPartySign = r['first_party_sign']?.toString() ?? '';
    _secondPartySign = r['second_party_sign']?.toString() ?? '';
    
    _isTerminated = r['status']?.toString() == 'Terminated';
    final savedFormat = r['template_title_snapshot']?.toString() ?? '';
    _agreementMode = savedFormat == 'E-Stamp' || savedFormat == 'General' ? savedFormat : '';
    if (_agreementMode.isNotEmpty) {
      _loadVendorStampOptions();
      _loadAgreementClausesVisibility();
    }
    final savedCustomValues = agreementMeta['custom_field_values'] ?? stampMeta['custom_field_values'];
    if (savedCustomValues is Map) {
      for (final entry in savedCustomValues.entries) {
        _customFieldControllers[entry.key.toString()] =
            TextEditingController(text: entry.value?.toString() ?? '');
      }
    }
    if (_agreementMode.isNotEmpty) _loadCustomFormatFields();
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
    if (_agreementMode.isNotEmpty) {
      _loadReasonClauses();
    }
    _refreshStampVendorOptions();
    if (_isEStampFormat) _loadVendorStampOptions();

    // Refresh linked Release track metadata whenever an existing Agreement is reopened.
    if (_recordId != null && _selectedReleaseId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _selectedReleaseId != null) {
          _populateEStampTracksFromRelease(_selectedReleaseId!);
        }
      });
    }
  }

  void _onAppDataChanged() {
    if (!mounted) return;
    _refreshStampVendorOptions(preserveSelection: true);
    _refreshReasonOptions(preserveSelection: true);
    if (_isEStampFormat) _loadVendorStampOptions();
  }

  void _updateClausesToolbarScrollState() {
    if (!mounted || !_clausesToolbarScrollController.hasClients) return;
    final position = _clausesToolbarScrollController.position;
    if (!position.hasContentDimensions) return;
    final canScrollLeft = position.pixels > 1;
    final canScrollRight = position.pixels < position.maxScrollExtent - 1;
    if (canScrollLeft == _canScrollClausesToolbarLeft &&
        canScrollRight == _canScrollClausesToolbarRight) {
      return;
    }
    setState(() {
      _canScrollClausesToolbarLeft = canScrollLeft;
      _canScrollClausesToolbarRight = canScrollRight;
    });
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

  Future<void> _loadVendorStampOptions({Map<String, Object?>? modeConfig}) async {
    if (!_isEStampFormat) {
      if (mounted) setState(() {
        _vendorStampVisible = false;
        _vendorStampOptions = [];
        _selectedVendorStampId = null;
        _vendorStampSnapshot = null;
        _EnableVendorStamp = false;
      });
      return;
    }
    final vendorCityId = _stampVendorCityId;
    final stamps = vendorCityId == null
        ? <Map<String, Object?>>[]
        : await VendorStampService.instance.getVendorStamps(vendorId: vendorCityId);
    if (!mounted) return;
    final config = modeConfig ?? (_agreementMode.isEmpty
        ? <String, Object?>{}
        : await AgreementModeService.instance.getMode(_agreementMode));
    if (!mounted) return;
    setState(() {
      _vendorStampVisible = (config['visible'] ??
          config['vendorStampVisible'] ??
          config['vendorStampEnabled'] ??
          true) == true;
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
      _EnableVendorStamp = _vendorStampVisible &&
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
        SnackBar(content: Text(appText(context, 'This stamp belongs to a different E-Stamp vendor.', 'یہ اسٹیمپ کسی دوسرے ای اسٹیمپ وینڈر کا ہے۔'))),
      );
      return;
    }
    setState(() {
      _selectedVendorStampId = id;
      _vendorStampSnapshot = Map<String, Object?>.from(stamp);
      _EnableVendorStamp = true;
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
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(appText(context, 'Close', 'بند کریں')))],
    ));
  }

  Future<void> _loadCustomFormatFields() async {
    final format = _agreementMode;
    if (format != 'General' && format != 'E-Stamp') return;
    final config = await AgreementModeService.instance.getMode(format);
    final fields = (config['fields'] as List? ?? [])
        .whereType<Map>()
        .where((field) => field['custom'] == true)
        .map((field) => Map<String, Object?>.from(field))
        .toList();
    for (final field in fields) {
      final key = field['key'].toString();
      _customFieldControllers.putIfAbsent(key, () => TextEditingController());
    }
    if (!mounted || _agreementMode != format) return;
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

  Future<void> _refreshReasonOptions({bool preserveSelection = false}) async {
    final language = _language;
    final titles = await AgreementTemplateService.instance.getReasonTitles(language: language);
    if (!mounted || _language != language) return;
    final selected = _reason.text.trim();
    if (preserveSelection && selected.isNotEmpty && !titles.contains(selected)) {
      // A background refresh updates available choices without replacing a
      // reason currently selected or typed into the open agreement form.
      titles.add(selected);
    } else if (_recordId != null && selected.isNotEmpty && !titles.contains(selected)) {
      // Keep a deleted/renamed Reason visible only while editing its existing agreement.
      titles.add(selected);
    }
    if (!preserveSelection && (selected.isEmpty || !titles.contains(selected))) {
      _reason.text = titles.contains('Music Rights Agreement')
          ? 'Music Rights Agreement'
          : (titles.isNotEmpty ? titles.first : '');
      _category.text = _reason.text;
      if (!_isEStampFormat && _title.text.trim().isEmpty) _title.text = _reason.text;
    }
    setState(() => _reasonOptions = titles);
    if (!preserveSelection && _reason.text.trim() != selected && _agreementMode.isNotEmpty) {
      await _loadReasonClauses();
    }
  }

  Future<void> _loadReasonClauses() async {
    final selectedReason = _reason.text.trim();
    final language = _language;
    if (selectedReason.isEmpty) {
      _selectedTemplateId = null;
      _clauseBodySnapshot = '';
      _loadClausesIntoEditor('');
      if (mounted) setState(() {});
      return;
    }
    final templateRecord = await AgreementTemplateService.instance
        .getTemplateRecordForReason(selectedReason, language: language);
    var clauses = templateRecord?['body']?.toString() ??
        await AgreementTemplateService.instance.getTemplateForReason(selectedReason, language: language);
    var richSnapshot = templateRecord?['body']?.toString() ??
        await AgreementTemplateService.instance.getRichTemplateForReason(selectedReason, language: language);
    final selectedTemplateId = (templateRecord?['id'] as num?)?.toInt();
    if (clauses.trim().isEmpty && widget.record?['category']?.toString() == selectedReason) {
      // If its template was deleted, keep the clause snapshot already attached to this saved agreement.
      clauses = widget.record?['template_body_snapshot']?.toString() ??
          widget.record?['agreement_clauses']?.toString() ?? '';
      richSnapshot = clauses;
    }
    if (!mounted || _reason.text.trim() != selectedReason || _language != language) return;
    _selectedTemplateId = selectedTemplateId;
    _loadClausesIntoEditor(richSnapshot);
    setState(() {});
  }

  Widget _buildReasonDropdown() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: _withCompactDropdownWidth((menuWidth) => CompactDropdownButtonFormField<String>(
      value: _reasonOptions.contains(_reason.text) ? _reason.text : null,
      decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Reason", "Reason"), border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)), isDense: true)),
      items: _reasonOptions.map((reason) => DropdownMenuItem<String>(
        value: reason, child: Text(reason, overflow: TextOverflow.ellipsis),
      )).toList(),
      onChanged: _saving ? null : (reason) {
        final previousReason = _reason.text;
        setState(() {
          _reason.text = reason ?? '';
          _category.text = _reason.text;
          _clauseBodySnapshot = '';
          if (!_isEStampFormat &&
              (_title.text.trim().isEmpty || _title.text.trim() == previousReason)) {
            _title.text = _reason.text;
          }
        });
        _loadReasonClauses();
      },
    )),
  );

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

  /// Rebuilds the agreement's track snapshot from the selected Release.
  /// Contributor IDs are resolved to creator names before the old row controllers
  /// are disposed, so the Stage 2 table reflects the latest saved release credits.
  Future<void> _populateEStampTracksFromRelease(String releaseId) async {
    final tracks = await CatalogService().releaseTracks(releaseId);
    final contributorIds = tracks
        .expand((track) => [
              track['lyricist_id']?.toString().trim() ?? '',
              track['composer_id']?.toString().trim() ?? '',
            ])
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();

    final creatorNames = <String, String>{};
    if (contributorIds.isNotEmpty) {
      final db = await MySpaceService.instance.database;
      final placeholders = List.filled(contributorIds.length, '?').join(', ');
      final creators = await db.query(
        'creators',
        columns: ['id', 'display_name'],
        where: 'id IN ($placeholders)',
        whereArgs: contributorIds,
      );
      for (final creator in creators) {
        final id = creator['id']?.toString() ?? '';
        final name = creator['display_name']?.toString() ?? '';
        if (id.isNotEmpty) creatorNames[id] = name;
      }
    }

    for (final row in _eStampTrackRows) {
      for (final controller in row.values) {
        controller.dispose();
      }
    }
    _eStampTrackRows.clear();

    for (final track in tracks) {
      final lyricistId =
          track['lyricist_id']?.toString().trim() ?? '';
      final composerId =
          track['composer_id']?.toString().trim() ?? '';
      _eStampTrackRows.add({
        'track_title': TextEditingController(
          text: track['title']?.toString() ?? '',
        ),
        'artist': TextEditingController(
          text: _stampApplicant.text.trim().isNotEmpty
              ? _stampApplicant.text.trim()
              : _partyOne.text.trim(),
        ),
        'lyricist': TextEditingController(
          text: creatorNames[lyricistId] ?? '',
        ),
        'composer': TextEditingController(
          text: creatorNames[composerId] ?? '',
        ),
      });
    }

    if (_eStampTrackRows.isEmpty) _addEStampTrackRow(notify: false);
    if (mounted) setState(() {});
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
      Padding(
        padding: EdgeInsets.only(bottom: 8),
        child: Text(appText(context, "Track Details", "Track Details"), style: TextStyle(fontWeight: FontWeight.w600)),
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
                    tooltip: appText(context, "Remove track", "Remove track"),
                    visualDensity: VisualDensity.compact,
                    onPressed: _saving ? null : () => _removeEStampTrackRow(index),
                    icon: const Icon(Icons.delete_outline),
                  ),
              ]),
              TextFormField(controller: row['track_title'], decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Track Title", "Track Title"), border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)), isDense: true))),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: TextFormField(controller: row['artist'], decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Artist", "Artist"), border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)), isDense: true)))),
                const SizedBox(width: 8),
                Expanded(child: TextFormField(controller: row['lyricist'], decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Lyricist", "Lyricist"), border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)), isDense: true)))),
              ]),
              const SizedBox(height: 8),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: TextFormField(
                    controller: row['composer'],
                    decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Composer", "Composer"), border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)), isDense: true)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 56,
                    child: OutlinedButton.icon(
                      onPressed: _saving ? null : () => _addEStampTrackRow(),
                      icon: const Icon(Icons.add),
                      label: Text(appText(context, 'Add Track', 'ٹریک شامل کریں')),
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
    AppRefreshController.revision.removeListener(_onAppDataChanged);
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
      '${row['vendor_name']} | ${row['province_code']}-${row['city_code']}-$serial | ${row['court_office_shop'] ?? 'District Courts'}, ${row['city']}';

  void _refreshStampVendorOptions({bool preserveSelection = false}) {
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
      if (_recordId != null || widget.record?['id'] != null) return;
      Map<String, Object?>? selected;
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
      final selectedId = selected['id'] as int;
      if (preserveSelection &&
          _stampVendorCityId == selectedId &&
          _stampVendor.text.trim().isNotEmpty) {
        return;
      }
      _stampVendorCityId = selectedId;
      _stampVendor.text = _stampVendorInformation(
        selected, _stampSerial ?? selected['serial'] as int);
      _syncStampIdPrefix(selected);
      setState(() {});
      _loadVendorStampOptions();
    });
  }

  String _stampCityCode(String city) {
    final words = city.trim().split(RegExp(r'\s+')).where((value) => value.isNotEmpty).toList();
    if (words.length > 1) {
      return words.take(3).map((value) => value[0]).join().toUpperCase();
    }
    return words.isEmpty
        ? ''
        : words.first.substring(0, words.first.length < 3 ? words.first.length : 3).toUpperCase();
  }

  Future<void> _editStampVendorCity({Map<String, Object?>? existing}) async {
    final result = await showEStampVendorEditor(
      context: context,
      existing: existing,
      provinceCodes: _stampProvinceCodes,
      cityCodeFor: _stampCityCode,
      buildProvinceField: (province, onChanged) =>
          CompactDropdownButtonFormField<String>(
        value: province,
        decoration: eStampVendorInputDecoration(
          context,
          appText(context, "Province / Territory", "Province / Territory"),
        ),
        items: _stampProvinceCodes.keys
            .map((value) => DropdownMenuItem(value: value, child: Text(value)))
            .toList(),
        onChanged: onChanged,
      ),
    );
    if (result == true && mounted) {
      _refreshStampVendorOptions();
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
              Expanded(child: Text(appText(context, 'Manage Vendors', 'وینڈرز کا انتظام'))),
              IconButton(
                tooltip: appText(context, "Add Vendor", "Add Vendor"),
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
                      tooltip: appText(context, "Vendor actions", "Vendor actions"),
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
                              title: Text(appText(context, 'Delete vendor?', 'وینڈر حذف کریں؟')),
                              content: Text('Delete ${row['vendor_name']} and its associated city details from the vendor list?'),
                              actions: [
                                TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(appText(context, 'Cancel', 'منسوخ کریں'))),
                                FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(appText(context, 'Delete', 'حذف کریں'))),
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
                                  title: Text(appText(context, 'Vendor is in use', 'وینڈر استعمال میں ہے')),
                                  content: Text(error.message),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(ctx),
                                      child: Text('OK'),
                                    ),
                                  ],
                                ),
                              );
                            }
                          }
                        }
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem<String>(
                          value: 'edit',
                          child: Row(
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
                            children: [
                              Icon(Icons.delete_outline, size: 20),
                              SizedBox(width: 12),
                              Text(appText(context, 'Delete', 'حذف کریں')),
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
    final service = AgreementModeService.instance;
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
          title: Text(appText(context, 'Add Description', 'تفصیل شامل کریں')),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(
              labelText: appText(context, "Description", "Description"),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)),
            )),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(appText(context, 'Cancel', 'منسوخ کریں'))),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              child: Text(appText(context, 'Add', 'شامل کریں')),
            ),
          ],
        ),
      );
      if (value == null || value.trim().isEmpty || !mounted) return;
      await AgreementModeService.instance.addDescription(value);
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

  /// Selects a Release while keeping its artist name in the Applicant field.
  /// The release title remains a picker-only label; its ID links the agreement
  /// and its tracks/credits are copied into the Stage 2 snapshot.
  Future<void> _selectAgreementRelease(TextEditingController target) async {
    final db = await MySpaceService.instance.database;
    final releases = await db.rawQuery('''
      SELECT r.id, r.title, c.display_name AS artist_name
      FROM releases r
      INNER JOIN creators c ON c.id = r.main_artist_id
      ORDER BY r.title COLLATE NOCASE
    ''');
    if (!mounted) return;
    final searchController = TextEditingController();
    try {
      final selected = await AppBottomSheet.show<Map<String, Object?>>(
        context: context, isScrollControlled: true, useSafeArea: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (sheetContext) => StatefulBuilder(
          builder: (context, setSheetState) {
            final query = searchController.text.trim().toLowerCase();
            final filtered = releases.where((release) =>
              (release['title']?.toString() ?? '').toLowerCase().contains(query) ||
              (release['artist_name']?.toString() ?? '').toLowerCase().contains(query)
            ).toList();
            return Padding(
              padding: EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 12, AppPagePadding.defaultHorizontal,
                MediaQuery.viewInsetsOf(context).bottom + 16),
              child: SizedBox(
                height: MediaQuery.sizeOf(context).height * .65,
                child: Column(children: [
                  Row(children: [
                    Expanded(child: Text('Select Release',
                      style: Theme.of(context).textTheme.titleMedium)),
                    IconButton(tooltip: appText(context, 'Close', 'Close'),
                      onPressed: () => Navigator.pop(sheetContext),
                      icon: const Icon(Icons.close)),
                  ]),
                  TextField(
                    controller: searchController,
                    onChanged: (_) => setSheetState(() {}),
                    decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(
                      hintText: appText(context, 'Search release or artist...', 'Search release or artist...'),
                      prefixIcon: const Icon(Icons.search),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      isDense: true,
                    )),
                  ),
                  const SizedBox(height: 10),
                  Expanded(child: filtered.isEmpty
                    ? const Center(child: Text('No releases found'))
                    : ListView.separated(
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final release = filtered[index];
                          final id = release['id']?.toString() ?? '';
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                            title: Text(release['title']?.toString() ?? '',
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(release['artist_name']?.toString() ?? '',
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                            trailing: id == _selectedReleaseId
                              ? Icon(Icons.check, color: Theme.of(context).colorScheme.primary)
                              : const Icon(Icons.chevron_right),
                            onTap: () => Navigator.pop(
                              sheetContext, Map<String, Object?>.from(release)),
                          );
                        },
                      )),
                ]),
              ),
            );
          },
        ),
      );
      if (selected == null || !mounted) return;
      final releaseId = selected['id']?.toString().trim() ?? '';
      final releaseTitle = selected['title']?.toString().trim() ?? '';
      final artistName = selected['artist_name']?.toString().trim() ?? '';
      if (releaseId.isEmpty || releaseTitle.isEmpty || artistName.isEmpty) return;
      _applyingReleaseSelection = true;
      _selectedReleaseId = releaseId;
      target.text = artistName;
      _applyingReleaseSelection = false;
      await _populateEStampTracksFromRelease(releaseId);
      if (!mounted) return;
      setState(() {});
    } finally {
      searchController.dispose();
    }
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    int lines = 1,
    bool required = false,
    bool releaseSearch = false,
  }) =>
    Padding(padding: const EdgeInsets.only(bottom: 12), child: TextFormField(
      controller: controller, maxLines: lines,
      onChanged: (_) {
        if (releaseSearch && !_applyingReleaseSelection) _selectedReleaseId = null;
        if (mounted) setState(() {});
      },
      decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(
        labelText: label, border: const OutlineInputBorder(), isDense: true,
        suffixIcon: releaseSearch
            ? IconButton(
                tooltip: appText(context, 'Select Release', 'Select Release'),
                onPressed: _saving ? null : () => _selectAgreementRelease(controller),
                icon: const Icon(Icons.search),
              )
            : label == 'Notes' ? PopupMenuButton<String>(
                tooltip: appText(context, "Attach files", "Attach files"), icon: const Icon(Icons.attach_file_rounded),
                onSelected: (value) {
                  if (value == 'files') _pickFiles();
                  if (value == 'camera') _takePhoto();
                  if (value == 'gallery') _pickGallery();
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'files', child: Text(appText(context, 'Browse Files', 'فائلیں براؤز کریں'))),
                  PopupMenuItem(value: 'camera', child: Text(appText(context, 'Scan / Camera', 'اسکین / کیمرہ'))),
                  PopupMenuItem(value: 'gallery', child: Text(appText(context, 'Gallery', 'گیلری'))),
                ],
              )
            : null,
      ), multiline: true),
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
            title: Text(appText(context, "Select Territories", "Select Territories")),
            content: SizedBox(
              width: 420,
              height: 460,
              child: Column(children: [
                TextField(
                  controller: searchController,
                  decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(
                    hintText: appText(context, "Search continents or countries", "Search continents or countries"),
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () { searchController.clear(); setDialogState(() {}); },
                    ),
                    border: const OutlineInputBorder(),
                    isDense: true,
                  )),
                  onChanged: (_) => setDialogState(() {}),
                ),
                const SizedBox(height: 8),
                Expanded(child: ListView(
                  children: [
                    if (worldwideMatches)
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(appText(context, "Worldwide", "Worldwide"), style: TextStyle(fontWeight: FontWeight.w600)),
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
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(appText(context, 'Cancel', 'منسوخ کریں'))),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, selected),
                child: Text(appText(context, "Apply", "Apply")),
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
      title: Text(appText(context, "Terminate Agreement?", "Terminate Agreement?")),
      content: Text(appText(context, "This agreement will be marked Terminated. Record the termination date and an optional reason.", "This agreement will be marked Terminated. Record the termination date and an optional reason.")),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(appText(context, 'Cancel', 'منسوخ کریں'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(appText(context, 'Terminate', 'ختم کریں'))),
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


  Future<void> _loadAgreementClausesVisibility({
    Map<String, Object?>? modeConfig,
  }) async {
    if (_agreementMode != 'General' && _agreementMode != 'E-Stamp') {
      if (mounted) setState(() => _agreementClausesVisible = true);
      return;
    }
    final config = modeConfig ??
        await AgreementModeService.instance.getMode(_agreementMode);
    final configuredFields = config['fields'];
    final clauseFields = configuredFields is List
        ? configuredFields.whereType<Map>().where(
            (field) => field['key']?.toString() == 'agreement_clauses',
          )
        : const <Map>[];
    final isVisible = clauseFields.isEmpty || clauseFields.first['visible'] != false;
    if (mounted) setState(() => _agreementClausesVisible = isVisible);
  }

  Future<String?> _missingRequiredFormatField() async {
    if (_agreementMode != 'General' && _agreementMode != 'E-Stamp') return null;
    final config = await AgreementModeService.instance.getMode(_agreementMode);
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

  Future<void> _chooseAgreementEditorFont() async {
    final fonts = await FontLibraryService.loadForCategory('Template Editor');
    if (!mounted) return;
    if (fonts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appText(context, "No fonts available. Check Font Manager.", "No fonts available. Check Font Manager."))),
      );
      return;
    }
    final selected = await AppBottomSheet.show<ManagedFontOption>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: Text(appText(context, "Font Library", "Font Library"), style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            ...fonts.map((font) => ListTile(
              title: Text(font.name, style: TextStyle(fontFamily: font.family)),
              subtitle: Text(font.path.startsWith('assets/') ? 'Built-in font' : 'Imported font'),
              onTap: () => Navigator.pop(sheetContext, font),
            )),
          ],
        ),
      ),
    );
    if (selected == null || !mounted) return;
    _clausesEditor.formatSelection(
      quill.Attribute.fromKeyValue('font', selected.family),
    );
    _clausesFocus.requestFocus();
  }

  Widget _buildAgreementFormattingToolbar() {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 5),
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
                tooltip: appText(context, "Scroll toolbar left", "Scroll toolbar left"),
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                padding: EdgeInsets.zero,
                onPressed: _canScrollClausesToolbarLeft
                    ? () => _scrollClausesToolbar(-1)
                    : null,
                icon: const Icon(Icons.chevron_left_rounded, size: 22),
              ),
            ),
            Expanded(
              child: NotificationListener<ScrollMetricsNotification>(
                onNotification: (_) {
                  _updateClausesToolbarScrollState();
                  return false;
                },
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
                        Size(30, 30),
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
                        Size(30, 30),
                      ),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ),
              ),
              // Keep the four alignment controls at their original spacing.
              selectAlignmentButtons: quill.QuillToolbarSelectAlignmentButtonOptions(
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
            customButtons: [
              quill.QuillToolbarCustomButtonOptions(
                tooltip: appText(context, "Font Library", "Font Library"),
                icon: const Icon(Icons.font_download_outlined),
                onPressed: _chooseAgreementEditorFont,
              ),
            ],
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
          ),
            SizedBox(
              width: 32,
              child: IconButton(
                tooltip: appText(context, "Scroll toolbar right", "Scroll toolbar right"),
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                padding: EdgeInsets.zero,
                onPressed: _canScrollClausesToolbarRight
                    ? () => _scrollClausesToolbar(1)
                    : null,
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
        ? await AgreementModeService.instance.getMode('E-Stamp')
        : <String, Object?>{};
    final vendorStampRequired = stampConfig['vendorStampRequired'] == true;
    if (_isEStampFormat && _enableDescriptionOnForm &&
        stampConfig['descriptionRequired'] == true &&
        _stampDescription.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appText(context, "Description is required.", "Description is required."))),
      );
      return;
    }
    if (_isEStampFormat && _vendorStampVisible && vendorStampRequired &&
        _vendorStampSnapshot == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(appText(context, "Vendor Stamp is required. Please select a stamp from My Stamps.", "Vendor Stamp is required. Please select a stamp from My Stamps."))));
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
              '${selectedVendor['vendor_code']}-${selectedVendor['province_code']}-${selectedVendor['city_code']}-$_stampSerial';
          _syncStampIdPrefix(selectedVendor);
        }
      }

      Object? savedVendorSnapshotValue(String key, Object? fallback) {
        final saved = widget.record?[key];
        if (saved != null && saved.toString().trim().isNotEmpty) return saved;
        return fallback;
      }

      final vendorSnapshot = <String, Object?>{
        'vendor_name': _isEStampFormat
            ? savedVendorSnapshotValue('vendor_name', selectedVendor?['vendor_name'] ?? '')
            : '',
        'vendor_province': _isEStampFormat
            ? savedVendorSnapshotValue('vendor_province', selectedVendor?['province'] ?? '')
            : '',
        'vendor_province_code': _isEStampFormat
            ? savedVendorSnapshotValue('vendor_province_code', selectedVendor?['province_code'] ?? '')
            : '',
        'vendor_city': _isEStampFormat
            ? savedVendorSnapshotValue('vendor_city', selectedVendor?['city'] ?? '')
            : '',
        'vendor_city_code': _isEStampFormat
            ? savedVendorSnapshotValue('vendor_city_code', selectedVendor?['city_code'] ?? '')
            : '',
        'court_office_shop': _isEStampFormat
            ? savedVendorSnapshotValue('court_office_shop', selectedVendor?['court_office_shop'] ?? '')
            : '',
        'vendor_serial': _isEStampFormat
            ? savedVendorSnapshotValue('vendor_serial', _stampSerial)
            : null,
        'vendor_city_id': _isEStampFormat
            ? savedVendorSnapshotValue('vendor_city_id', _stampVendorCityId)
            : null,
      };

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
        if (_isEStampFormat && _EnableVendorStamp && _vendorStampSnapshot != null) {
          final snapshot = <String, Object?>{..._vendorStampSnapshot!, 'enabled': true};
          notes = '$notes\n[[VENDOR_STAMP_DATA:${base64Encode(utf8.encode(jsonEncode(snapshot)))}]]'.trim();
        }
        return notes;
      }

      Future<int> persistAgreement() => MySpaceService.instance.saveAgreement({
        'id': _recordId ?? widget.record?['id'],
        'title': _isEStampFormat
            ? (_selectedReleaseId != null
                ? [
                    _reason.text.trim(),
                    _stampApplicant.text.trim(),
                  ].where((value) => value.isNotEmpty).join(' • ')
                : _stampApplicant.text.trim())
            : (_title.text.trim().isEmpty ? _reason.text : _title.text),
        'category': _reason.text,
        // Keep the shared Stage 1 Applicant / First Party value in the canonical
        // party_one column from the first save; Stage 2 may then edit it.
        'party_one': _stageTwo ? _partyOne.text : _stampApplicant.text,
        'release_id': _selectedReleaseId,
        'cnic': _stampCnic.text.trim(),
        'party_two': _partyTwo.text, 'status': _effectiveStatus,
        'end_date': _end.text,
        'description': _isEStampFormat ? _stampDescription.text.trim() : '',
        'first_party_sign': _firstPartySign, 'second_party_sign': _secondPartySign,
        'first_party_signed': _firstPartySignedController.text, 'second_party_signed': _secondPartySignedController.text,
        'agreement_date': _agreementDate.text, 'termination_date': _terminationDate.text,
        'termination_reason': _terminationReason.text, 'template_id': _selectedTemplateId,
        'page_size': _pageSize, 'language': _language, 'template_title_snapshot': _agreementMode,
        'template_body_snapshot': _clauseBodySnapshot,
        'agreement_stage': _stageTwo ? 2 : 1, 'agreement_clauses': _agreementClauses.text,
        'signature_label': _signatureLabel.text, 'label_name': _labelName.text,
        'address': _address.text, 'territory': _territory.text, 'term_years': _termYears.text,
        'track_details': _eStampTrackDetailsJson(), 'first_party_role': _firstPartyRole.text,
        'second_party_role': _secondPartyRole.text, 'witness_name': _witnessName.text,
        'custom_field_values': _customFieldValues, 'notes': buildAgreementNotes(),
        ...vendorSnapshot,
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
                '${selectedVendor['vendor_code']}-${selectedVendor['province_code']}-${selectedVendor['city_code']}-$_stampSerial';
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
        decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(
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
        )),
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
            '${selectedVendor['vendor_code']}-${selectedVendor['province_code']}-${selectedVendor['city_code']}-$_stampSerial';
        _syncStampIdPrefix(selectedVendor);
      }
      var previewNotes = _notes.text.trim();
      if (_isEStampFormat && _EnableVendorStamp && _vendorStampSnapshot != null) {
        final stampSnapshot = <String, Object?>{
          ..._vendorStampSnapshot!,
          'enabled': true,
        };
        previewNotes = '$previewNotes\n[[VENDOR_STAMP_DATA:${base64Encode(utf8.encode(jsonEncode(stampSnapshot)))}]]'.trim();
      }
      final data = <String, Object?>{
        'title': _isEStampFormat ? 'E-Stamp' : _title.text,
        'template_title_snapshot': _agreementMode,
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
        'first_party_signed': _firstPartySignedController.text,
        'second_party_signed': _secondPartySignedController.text,
        'agreement_date': _agreementDate.text,
        'termination_date': _terminationDate.text,
        'termination_reason': _terminationReason.text,
        'template_id': _selectedTemplateId,
        'page_size': _pageSize,
        'language': _language,
        'template_title_snapshot': _agreementMode,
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

  Widget _agreementModeCard({
    required String format,
    required IconData icon,
    required String description,
  }) {
    final selected = _agreementMode == format;
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: selected ? colors.primaryContainer : colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _saving ? null : () => _selectAgreementMode(format),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? colors.primary : colors.outlineVariant,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 19,
                color: selected ? colors.onPrimaryContainer : colors.onSurfaceVariant,
              ),
              const SizedBox(height: 2),
              Text(
                format,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: selected ? colors.onPrimaryContainer : colors.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _selectAgreementMode(String format) async {
    final modeConfig = await AgreementModeService.instance.getMode(format);
    if (!mounted) return;
    setState(() {
      if (_recordId == null && widget.record?['id'] == null) {
        _selectedVendorStampId = null;
        _vendorStampSnapshot = null;
        _EnableVendorStamp = false;
      }
      _agreementMode = format;
      final clauseFields = modeConfig['fields'];
      final configuredClauseFields = clauseFields is List
          ? clauseFields.whereType<Map>().where(
              (field) => field['key']?.toString() == 'agreement_clauses',
            )
          : const <Map>[];
      _agreementClausesVisible = configuredClauseFields.isEmpty ||
          configuredClauseFields.first['visible'] != false;
      if (_recordId == null && widget.record?['id'] == null) {
        final configuredPageSize = modeConfig['pageSize']?.toString();
        if (_pageSizes.contains(configuredPageSize)) {
          _pageSize = configuredPageSize!;
        }
      }
      _stampId = format == 'E-Stamp' ? _stampId : '';
      _customFormatFields.clear();
      _loadCustomFormatFields();
    });
    _loadVendorStampOptions(modeConfig: modeConfig);
    _loadReasonClauses();
  }

  @override
  Widget build(BuildContext context) {
    const terms = ['2', '5', '10', '15', '20'];
    final selectedTerm = terms.contains(_termYears.text) ? _termYears.text : '10';

    return Column(
      children: [
        AppBottomSheet.header(
          title: _stageTwo
              ? 'Agreement Details'
              : _isEStampFormat ? 'E-Stamp Details' : 'General Details',
          onClose: _saving ? null : () => Navigator.pop(context),
          leading: _stageTwo
              ? IconButton(
                  tooltip: _isEStampFormat ? 'Back to E-Stamp Details' : 'Back to General Details',
                  icon: const Icon(Icons.arrow_back_rounded),
                  onPressed: () => setState(() => _stageTwo = false),
                )
              : null,
          titleStyle: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontSize: 19,
            fontWeight: FontWeight.w800,
          ),
          padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 0, AppPagePadding.defaultHorizontal, 0),
        ),
        Expanded(
          child: Form(key: _formKey, child: ListView(padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 12, AppPagePadding.defaultHorizontal, 16), children: [
        if (!_stageTwo) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _agreementModeCard(
                        format: 'E-Stamp',
                        icon: Icons.local_post_office_outlined,
                        description: 'E-stamp agreement',
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _agreementModeCard(
                        format: 'General',
                        icon: Icons.description_outlined,
                        description: 'General agreement',
                      ),
                    ),
                  ],
                ),
                if (_agreementMode.isNotEmpty) ...[
                  const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _withCompactDropdownWidth((menuWidth) => CompactDropdownButtonFormField<String>(
                        openBelow: true,
                        value: _pageSizes.contains(_pageSize) ? _pageSize : 'Legal',
                        decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Page Size", "Page Size"), border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)), isDense: true)),
                        items: _pageSizes.map((size) => DropdownMenuItem<String>(
                          value: size, child: Text(size),
                        )).toList(),
                        onChanged: _saving ? null : (size) {
                          if (size != null) setState(() => _pageSize = size);
                        },
                      )),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _withCompactDropdownWidth((menuWidth) => CompactDropdownButtonFormField<String>(
                        openBelow: true,
                        value: _agreementLanguages.contains(_language) ? _language : 'English',
                        decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Language", "Language"), border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)), isDense: true)),
                        items: _agreementLanguages.map((language) => DropdownMenuItem<String>(
                          value: language, child: Text(language, overflow: TextOverflow.ellipsis),
                        )).toList(),
                        onChanged: _saving ? null : (language) async {
                          if (language == null || language == _language) return;
                          setState(() {
                            _language = language;
                            _reason.clear();
                            _category.clear();
                            _selectedTemplateId = null;
                            if (!_isEStampFormat) _title.clear();
                          });
                          await _refreshReasonOptions();
                          await _loadReasonClauses();
                        },
                      )),
                    ),
                  ],
                ),
                ],
              ],
            ),
          ),
        ],
        if (_agreementMode.isEmpty && !_stageTwo)
          Padding(padding: const EdgeInsets.symmetric(vertical: 28), child: Column(children: [
            Icon(Icons.description_outlined, size: 42, color: Theme.of(context).colorScheme.onSurfaceVariant),
            const SizedBox(height: 10),
            Text(appText(context, "Select a Format to open its form.", "Select a Format to open its form."), textAlign: TextAlign.center),
          ]))
        else ...[
        if (_isEStampFormat && !_stageTwo)
          EStampAgreementForm(children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: _withCompactDropdownWidth((menuWidth) => CompactDropdownButtonFormField<String>(
                  value: ['Low Denomination', 'Medium Denomination', 'High Denomination'].contains(_stampType.text)
                      ? _stampType.text
                      : 'Low Denomination',
                  decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Type", "Type"), border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)), isDense: true)),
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
                decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Amount", "Amount"), border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)), isDense: true)),
              )),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (_enableDescriptionOnForm) ...[
                Expanded(child: _withCompactDropdownWidth((menuWidth) => CompactDropdownButtonFormField<String>(
                  key: ValueKey('stamp-description-$_stampDescriptionDropdownRevision-${_stampDescription.text}'),
                  value: _agreementDescriptions.contains(_stampDescription.text)
                      ? _stampDescription.text
                      : (_agreementDescriptions.isNotEmpty ? _agreementDescriptions.first : null),
                  decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Description", "Description"), border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)), isDense: true)),
                  items: [
                    ..._agreementDescriptions.map((value) =>
                      DropdownMenuItem<String>(value: value, child: Text(value))),
                    DropdownMenuItem<String>(
                      value: '__add_e_stamp_description__',
                      child: Text(appText(context, "+ Add Another", "+ Add Another")),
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
              ],
              Expanded(child: _withCompactDropdownWidth((menuWidth) => CompactDropdownButtonFormField<String>(
                value: _stampAgentOptions.contains(_stampAgent.text) ? _stampAgent.text : 'Self',
                decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Agent", "Agent"), border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)), isDense: true)),
                items: _stampAgentOptions.map((value) => DropdownMenuItem<String>(value: value, child: Text(value))).toList(),
                onChanged: _saving ? null : (value) => setState(() => _stampAgent.text = value ?? 'Self'),
              ))),
            ]),
          ),
          _field(_stampApplicant, 'Applicant', required: true, releaseSearch: true),
          Padding(padding: const EdgeInsets.only(bottom: 12), child: TextFormField(controller: _stampCnic, keyboardType: TextInputType.number, inputFormatters: [_PakistaniCnicInputFormatter()], decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "CNIC / ID Number", "CNIC / ID Number"), hintText: appText(context, "12345-1234567-1", "12345-1234567-1"), border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)), isDense: true)))),
          _field(_stampFather, 'S/O'),
          _field(_address, 'Address', lines: 2),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: TextFormField(
                controller: _stampIssueDate, readOnly: true,
                onTap: _saving ? null : _pickStampIssueDate,
                decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(
                  labelText: appText(context, "Issue Date", "Issue Date"), border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)), isDense: true,
                  suffixIcon: Icon(Icons.calendar_today_outlined),
                )),
              )),
              const SizedBox(width: 10),
              Expanded(child: TextFormField(
                controller: _stampValidity,
                onChanged: (_) { if (mounted) setState(() {}); },
                decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Delisted On/Validity", "Delisted On/Validity"), border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)), isDense: true)),
              )),
            ]),
          ),
        if (_agreementMode.isNotEmpty) _buildReasonDropdown(),
          Padding(padding: const EdgeInsets.only(bottom: 12), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: FutureBuilder<List<Map<String, Object?>>>(
              future: _stampVendorOptions,
              builder: (context, snapshot) {
                final vendors = snapshot.data ?? [];
                final selectedExists = vendors.any((row) => row['id'] == _stampVendorCityId);
                return LayoutBuilder(builder: (context, constraints) => CompactDropdownButtonFormField<int>(
                  value: selectedExists ? _stampVendorCityId : null,
                  decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Vendor Information", "Vendor Information"), border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)), isDense: true)),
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
                            _stampVendor.text = _stampVendorInformation(selected, selected['serial'] as int);
                            _syncStampIdPrefix(selected);
                            _selectedVendorStampId = null;
                            _vendorStampSnapshot = null;
                            _EnableVendorStamp = false;
                          });
                          _loadVendorStampOptions();
                        },
                ));
              },
            )),
            IconButton(
              tooltip: appText(context, "Manage Vendors & Cities", "Manage Vendors & Cities"),
              onPressed: _saving ? null : _manageStampVendors,
              icon: const Icon(Icons.manage_accounts_outlined),
            ),
          ])),
          if (_vendorStampVisible)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: CompactDropdownButtonFormField<int>(
                      value: _vendorStampOptions.any((item) => item['id'] == _selectedVendorStampId)
                          ? _selectedVendorStampId : null,
                      isExpanded: true,
                      decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(
                        labelText: appText(context, "Select Vendor Stamp", "Select Vendor Stamp"),
                        floatingLabelBehavior: FloatingLabelBehavior.always,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)),
                        isDense: true,
                      )),
                      hint: Text(appText(context, "Choose from Vendor Stamps", "Choose from Vendor Stamps")),
                      items: _vendorStampOptions.map((item) => DropdownMenuItem<int>(
                        value: item['id'] as int,
                        child: Text(item['name']?.toString() ?? 'Stamp',
                          overflow: TextOverflow.ellipsis),
                      )).toList(),
                      onChanged: _saving ? null : _selectVendorStamp,
                    ),
                  ),
                  IconButton(
                    tooltip: appText(context, "View Selected Stamp", "View Selected Stamp"),
                    onPressed: _saving || _vendorStampSnapshot == null
                        ? null
                        : _viewSelectedVendorStamp,
                    icon: const Icon(Icons.visibility_outlined),
                  ),
                ],
              ),
            ),
        ]) else if (!_stageTwo)
          GeneralAgreementForm(children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: _field(_stampApplicant, 'First Party', required: true, releaseSearch: true),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 1,
                  child: _withCompactDropdownWidth((menuWidth) => CompactDropdownButtonFormField<String>(
                    value: _stampAgentOptions.contains(_stampAgent.text)
                        ? _stampAgent.text
                        : 'Self',
                    decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(
                      labelText: appText(context, "Agent", "Agent"),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)),
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 14),
                    )),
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
        ]) else ...[
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _field(_partyOne, 'First Party', required: _isEStampFormat, releaseSearch: true),
              if (_stageTwo) ...[
                CompactDropdownButtonFormField<String>(
                  value: _firstPartyRoleOptions.contains(_firstPartyRole.text) ? _firstPartyRole.text : _firstPartyRoleOptions.first,
                  isExpanded: true,
                  decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "First Party Role", "First Party Role"), border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)), isDense: true)),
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
                  Text(appText(context, "Signature captured.", "Signature captured."), style: TextStyle(fontSize: 12)),
                const SizedBox(height: 8),
                _dateField(_firstPartySignedController, 'First Party Signed', optional: true),
              ],
            ])),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _field(_partyTwo, 'Second Party'),
              if (_stageTwo) ...[
                CompactDropdownButtonFormField<String>(
                  value: _secondPartyRoleOptions.contains(_secondPartyRole.text) ? _secondPartyRole.text : _secondPartyRoleOptions.first,
                  isExpanded: true,
                  decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Second Party Role", "Second Party Role"), border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)), isDense: true)),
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
                  Text(appText(context, "Signature captured.", "Signature captured."), style: TextStyle(fontSize: 12)),
                const SizedBox(height: 8),
                _dateField(_secondPartySignedController, 'Second Party Signed', optional: true),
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
                  decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(
                    labelText: appText(context, "Territory", "Territory"),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)),
                    isDense: true,
                    suffixIcon: Icon(Icons.arrow_drop_down),
                  )),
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
                decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Agreement Term", "Agreement Term"), border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)), isDense: true), multiline: true),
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

        if (_agreementClausesVisible) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _buildAgreementFormattingToolbar(),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: InputDecorator(
              decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(
                labelText: appText(context, "Agreement Clauses", "Agreement Clauses"),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)),
                alignLabelWithHint: true,
              )),
              child: SizedBox(
                height: 250,
                width: double.infinity,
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
        ],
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
        ),
      ],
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
      appBar: SpaceAppBar(title: Text(appText(context, 'Agreement Preview', 'معاہدے کا پیش نظارہ'))),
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
  List<ManagedFontOption> _managedSignatureFonts = [];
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
      _managedSignatureFonts = await FontLibraryService.loadForCategory('Signatures');
      if (mounted) setState(() {
        _fontsLoaded = true;
        _visibleFonts = _signatureFontCount < 6 ? _signatureFontCount : 6;
      });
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

  int get _signatureFontCount => _handwritingFonts.length + _managedSignatureFonts.length;

  String _signatureFontFamily(int index) => index < _handwritingFonts.length
      ? 'AgreementSignatureFont$index'
      : _managedSignatureFonts[index - _handwritingFonts.length].family;

  String _signatureFontName(int index) => index < _handwritingFonts.length
      ? _handwritingFonts[index]
      : _managedSignatureFonts[index - _handwritingFonts.length].name;

  TextStyle _typedStyle() => TextStyle(
    fontFamily: _signatureFontFamily(_selectedFont),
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
      decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, "Signature name", "Signature name"), border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)), isDense: true)),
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
    Align(alignment: Alignment.centerLeft, child: Text(appText(context, "Handwritten fonts", "Handwritten fonts"), style: TextStyle(fontWeight: FontWeight.w600))),
    if (!_fontsLoaded)
      SizedBox(
        height: 204,
        child: Center(
          child: _fontLoadError == null
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 8),
                    Text(appText(context, "Loading built-in fonts…", "Loading built-in fonts…")),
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
                        fontFamily: _signatureFontFamily(index),
                        fontSize: 22,
                        color: _typeColor,
                        fontWeight: _typeBold ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  ),
                ),
                Text(_signatureFontName(index), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 9)),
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
    Text(appText(context, "Sign inside the box using your finger or stylus.", "Sign inside the box using your finger or stylus.")),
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
      IconButton(tooltip: appText(context, "Undo", "Undo"), onPressed: _strokes.isEmpty ? null : () => setState(() => _redo.add(_strokes.removeLast())), icon: const Icon(Icons.undo)),      IconButton(tooltip: appText(context, "Redo", "Redo"), onPressed: _redo.isEmpty ? null : () => setState(() => _strokes.add(_redo.removeLast())), icon: const Icon(Icons.redo)),
      IconButton(tooltip: appText(context, "Eraser", "Eraser"), onPressed: () => setState(() => _eraser = !_eraser), icon: const Icon(Icons.auto_fix_normal)),
      IconButton(tooltip: appText(context, "Clear", "Clear"), onPressed: () => setState(_strokes.clear), icon: const Icon(Icons.delete_outline)),
      IconButton(tooltip: appText(context, "Black", "Black"), onPressed: () => setState(() { _ink = Colors.black; _eraser = false; }), icon: const Icon(Icons.circle, color: Colors.black, size: 17)),
      IconButton(tooltip: appText(context, "Blue", "Blue"), onPressed: () => setState(() { _ink = Colors.blue; _eraser = false; }), icon: const Icon(Icons.circle, color: Colors.blue, size: 17)),
    ]),
    Row(children: [
      Text(appText(context, "Pen size", "Pen size")),
      Expanded(child: Slider(value: _width, min: 1, max: 6, onChanged: (v) => setState(() => _width = v))),
    ]),
  ]);

  Widget _capturePanel() => Column(mainAxisSize: MainAxisSize.min, children: [
    Text(appText(context, "Capture a signature on paper. Use dark ink and plain paper for best results.", "Capture a signature on paper. Use dark ink and plain paper for best results.")),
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
            label: Text(appText(context, "Upload Image", "Upload Image"),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ],
    ),
    if (_busy) Padding(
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
    title: Text(appText(context, "Signature", "Signature")),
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
          if (_mode == 1 && _visibleFonts < _signatureFontCount)
            Expanded(
              child: OutlinedButton(
                onPressed: () => setState(() => _visibleFonts = (_visibleFonts + 6).clamp(0, _signatureFontCount).toInt()),
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 38), padding: const EdgeInsets.symmetric(horizontal: 3)),
                child: FittedBox(fit: BoxFit.scaleDown, child: Text(appText(context, "View More", "View More"))),
              ),
            ),
          if (_mode == 1 && _visibleFonts < _signatureFontCount)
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
                child: FittedBox(fit: BoxFit.scaleDown, child: Text(appText(context, "Use Signature", "Use Signature"))),
              ),
            ),
          if (_mode == 0 || (_mode == 1 && _fontsLoaded && _typeController.text.trim().isNotEmpty) || (_mode == 2 && _captured != null))
            const SizedBox(width: 5),
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.pop(context),
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 38), padding: const EdgeInsets.symmetric(horizontal: 3)),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(appText(context, 'Cancel', 'منسوخ کریں'))),
            ),
          ),
        ],
      ),
    ],
  );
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
    this.decoration = const AppBottomSheet.fieldDecoration(context, InputDecoration()),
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

/// Dedicated E-Stamp Stage 1 form body. Shared agreement state and Stage 2
/// remain coordinated by AgreementFormScreen.
class EStampAgreementForm extends StatelessWidget {
  const EStampAgreementForm({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      );
}

/// Dedicated General Stage 1 form body. It uses the same shared sheet shell
/// while keeping its fields separate from the E-Stamp form.
class GeneralAgreementForm extends StatelessWidget {
  const GeneralAgreementForm({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      );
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
