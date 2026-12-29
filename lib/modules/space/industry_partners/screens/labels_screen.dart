import 'package:flutter/material.dart' hide BottomSheet;
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/space/industry_partners/screens/industry_partner_section_state.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/space/screens/space_section_host.dart';
import 'package:my_finance/modules/space/industry_partners/widgets/industry_partner_list.dart';
import 'package:my_finance/modules/space/industry_partners/actions/industry_partner_form_actions.dart';
import 'package:my_finance/modules/space/industry_partners/actions/industry_partner_record_actions.dart';

extension LabelDetails on IndustryPartnersSectionState {
  Future<void> showLabel(Map<String, Object?> row) async {
    final linkedReleases = await industryPartnersService.releasesForLabel(row['id'].toString());
    if (!mounted) return;
    BottomSheet.show<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            BottomSheet.header(
              title: row['name']?.toString() ?? appText(context, 'Label', 'لیبل'),
              onClose: () => Navigator.pop(sheet),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 24),
                children: [
              ...< (String, String)>[
                ('Company', 'company_name'),
                ('Contact Person', 'contact_person'),
                ('Email', 'email'),
                ('Phone', 'phone'),
                ('Website', 'website'),
                ('Notes', 'notes'),
              ].where((field) =>
                (row[field.$2]?.toString().trim() ?? '').isNotEmpty
              ).map((field) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(appText(sheet, field.$1, field.$1),
                      style: Theme.of(sheet).textTheme.labelMedium?.copyWith(
                        color: Theme.of(sheet).colorScheme.onSurfaceVariant,
                      )),
                    const SizedBox(height: 3),
                    SelectableText(row[field.$2].toString(),
                      style: Theme.of(sheet).textTheme.bodyLarge),
                  ],
                ),
              )),
              if (linkedReleases.isNotEmpty) ...[
                const Divider(height: 24),
                Text(appText(sheet, 'Linked Releases', 'منسلک ریلیزز'), style: Theme.of(sheet).textTheme.titleMedium),
                ...linkedReleases.map((release) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(child: Text(release['release_number'].toString())),
                  title: Text(release['title'].toString()),
                  subtitle: Text('${release['release_type']} • ${release['track_count']} tracks'),
                  onTap: () { Navigator.pop(sheet); showLinkedRelease(release); },
                )),
              ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

extension LabelsRead on IndustryPartnersSectionState {
  void showLinkedRelease(Map<String, Object?> release) {
    BottomSheet.show<void>(
      context: context,
      useRootNavigator: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BottomSheet.header(
              title: release['title']?.toString() ?? appText(context, 'Release', 'ریلیز'),
              onClose: () => Navigator.pop(sheet),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              Text('${appText(context, 'Release number', 'ریلیز نمبر')}: ${release['release_number'] ?? '—'}'),
              Text('${appText(context, 'Type', 'قسم')}: ${release['release_type'] ?? '—'}'),
                  Text('${appText(context, 'Tracks', 'ٹریکس')}: ${release['track_count'] ?? '0'}'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget labelsPage() => catalogList(
        visibleRows(labels, 'Labels'),
        (row) => namedEntityListTile(
          row: row, kind: 'Label', title: row['name'].toString(),
          subtitle: '${appText(context, 'Company', 'کمپنی')}: ${row['company_name'] ?? '—'}',
          icon: Icons.label_outline, onTap: () => showLabel(row),
          onEdit: () => openIndustryPartnerForm('Label', existing: row),
          onDelete: () => deleteLabelsRecord(row),
        ),
        appText(context, 'No labels yet', 'ابھی کوئی لیبل موجود نہیں'), appText(context, 'Add record labels for your releases.', 'اپنی ریلیزز کے لیے ریکارڈ لیبل شامل کریں۔'),
        Icons.label_outline, tabName: 'Labels', listLayout: true,
      );
}

/// Industry Partners section for record labels and their parent companies.
class LabelsScreen extends StatefulWidget implements SpaceSectionHost {
  const LabelsScreen({super.key, this.initialAction, this.initialSearchResult});
  final String? initialAction;
  final Map<String, Object?>? initialSearchResult;
  @override
  String get initialPage => 'Labels';
  @override
  bool get showAppBar => true;
  @override
  ValueChanged<String>? get onPageChanged => null;
  @override
  State<LabelsScreen> createState() => _LabelsScreenState();
}
class _LabelsScreenState extends IndustryPartnersSectionState<LabelsScreen> with IndustryPartnerFormActions<LabelsScreen> {
  @override
  Widget? industryPartnerPage(String page) => labelsPage();

  @override
  Future<void> openIndustryPartnerSearchResult(String kind, Map<String, Object?> row) async {
    if (kind == 'Label') await showLabel(row);
  }
}
