import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/space/screens/space_section_host.dart';
import 'package:my_finance/modules/space/catalog/screens/catalog_screen.dart';
import 'package:my_finance/modules/space/catalog/widgets/catalog_list.dart';
import 'package:my_finance/modules/space/services/workspace_data_notifier.dart';

extension TracksRead on CatalogSectionState {
  Future<void> deleteTrackRecord(Map<String, Object?> track) async {
    final id = track['id']?.toString() ?? '';
    if (id.trim().isEmpty) throw ArgumentError('Release Track ID is required.');
    await service.deleteCatalogRecord('Track', id);
  }

  Future<void> editReleaseTrack(Map<String, Object?> track) async {
    final title = TextEditingController(text: track['title']?.toString() ?? '');
    final isrc = TextEditingController(text: track['isrc']?.toString() ?? '');
    final notes = TextEditingController(text: track['notes']?.toString() ?? '');
    final formKey = GlobalKey<FormState>();
    try {
      final saved = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(appText(context, 'Edit Track', 'ٹریک میں ترمیم کریں')),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: title,
                    autofocus: true,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(labelText: appText(context, 'Track Title', 'ٹریک کا عنوان')),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Track title is required.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: isrc,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(labelText: appText(context, 'ISRC', 'ISRC')),
                    validator: (value) {
                      final code = value?.trim() ?? '';
                      if (code.isNotEmpty &&
                          !RegExp(r'^[A-Za-z]{2}[A-Za-z0-9]{3}[0-9]{7}$')
                              .hasMatch(code)) {
                        return 'Enter a valid 12-character ISRC.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: notes,
                    minLines: 2,
                    maxLines: 4,
                    decoration: InputDecoration(labelText: appText(context, 'Notes', 'نوٹس')),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(appText(context, 'Cancel', 'منسوخ کریں')),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.pop(dialogContext, true);
                }
              },
              child: Text(appText(context, 'Save', 'محفوظ کریں')),
            ),
          ],
        ),
      );
      if (saved != true || !mounted) return;
      await service.updateReleaseTrack(
        id: track['id']?.toString() ?? '',
        title: title.text,
        isrc: isrc.text,
        notes: notes.text,
      );
      WorkspaceDataNotifier.notifyChanged();
      await refreshRecords();
      if (mounted) showMessage('Track updated in its existing Release.');
    } catch (error) {
      if (mounted) showMessage('Could not update track. $error');
    } finally {
      title.dispose();
      isrc.dispose();
      notes.dispose();
    }
  }

  Widget tracksPage() => catalogList(
    visibleRows(releaseTracks, 'Tracks'),
    (track) => Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        dense: true,
        leading: const CircleAvatar(
          child: Icon(Icons.audiotrack_outlined),
        ),
        title: Text(track['title']?.toString() ?? appText(context, 'Untitled track', 'بلا عنوان ٹریک')),
        subtitle: Text(
          '${track['release_title'] ?? 'Release'} • ISRC: ${track['isrc'] ?? 'Not assigned'}',
        ),
        trailing: PopupMenuButton<String>(
          tooltip: appText(context, 'Track actions', 'ٹریک کے اختیارات'),
          onSelected: (action) {
            if (action == 'edit') {
              editReleaseTrack(track);
            } else if (action == 'delete') {
              deleteCatalogRecord('Track', track);
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(value: 'edit', child: Text(appText(context, 'Edit', 'ترمیم کریں'))),
            PopupMenuItem(value: 'delete', child: Text(appText(context, 'Delete', 'حذف کریں'))),
          ],
        ),
      ),
    ),
    'No tracks yet',
    'Tracks added within Releases will appear here.',
    Icons.audiotrack_outlined,
    tabName: 'Tracks',
    listLayout: true,
  );
}

/// Lists tracks belonging to catalog releases and edits their details in place.
/// Lists tracks belonging to Catalog releases and edits their track-level metadata.
class TracksScreen extends StatefulWidget implements SpaceSectionHost {
  const TracksScreen({super.key, this.initialAction, this.initialSearchResult});

  final String? initialAction;
  final Map<String, Object?>? initialSearchResult;

  @override
  String get initialPage => 'Tracks';

  @override
  bool get showAppBar => true;

  @override
  ValueChanged<String>? get onPageChanged => null;

  @override
  State<TracksScreen> createState() => _TracksScreenState();
}

class _TracksScreenState extends CatalogSectionState<TracksScreen> {}
