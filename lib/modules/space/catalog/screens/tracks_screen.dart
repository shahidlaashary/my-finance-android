import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:my_finance/core/widgets/app_form_sheet.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../widgets/catalog_plus_sheet.dart';
import '../widgets/catalog_forms.dart';
import '../widgets/royalty_forms.dart';
import 'package:my_finance/modules/space/content_id/domain/entities/media_file.dart';
import 'package:my_finance/modules/space/rights/services/rights_management_service.dart';
import '../services/catalog_service.dart';
import '../services/catalog_management_data.dart';
import '../services/industry_partners_data.dart';
import '../services/royalty_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'distribution_management_screen.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import '../services/composition_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'catalog_screen.dart';
import 'catalog_list.dart';
import 'partners_screen.dart';
import 'catalog_form_actions.dart';
import 'artists_screen.dart';
import 'stores_platforms_screen.dart';
import 'releases_screen.dart';
import 'compositions_screen.dart';
import 'tracks_screen.dart';
import 'contributors_screen.dart';
import 'royalties_screen.dart';
import 'labels_screen.dart';
import 'companies_screen.dart';
import 'publishers_screen.dart';
import 'distributors_screen.dart';
import 'catalog_data_screen.dart';

extension CatalogTrackActions on CatalogDataScreenState {
Future<void> addTrackFromTracksScreen() async {
    if (releases.isEmpty) {
      showMessage('Add a Release before adding a Track.');
      return;
    }
    final releaseId = await chooseOne('Select Release', releases, 'id', 'title');
    if (releaseId == null || releaseId.isEmpty || !mounted) return;
    final matching = releases.where((row) => row['id']?.toString() == releaseId);
    if (matching.isEmpty) return;
    await openTrackForm(matching.first);
  }

Future<void> openTrackForm(
    Map<String, Object?> release, {
    Map<String, Object?>? existing,
  }) async {
    final editing = existing != null;
    final titleController = TextEditingController(
      text: existing?['title']?.toString() ?? '',
    );
    final isrcController = TextEditingController(
      text: existing?['isrc']?.toString() ?? '',
    );
    final notesController = TextEditingController(
      text: existing?['notes']?.toString() ?? '',
    );
    String? mediaFileId = existing?['media_file_id']?.toString();
    String? composerArtistId = existing?['composer_artist_id']?.toString();
    String? lyricistArtistId = existing?['lyricist_artist_id']?.toString();
    String? featureArtistId = existing?['feature_artist_id']?.toString();
    String? compilationArtistId = existing?['artist_id']?.toString();
    var artistSource = existing?['artist_source']?.toString() == 'other'
        ? 'other'
        : 'release';
    var aiGenerated = (existing?['ai_generated'] as num?)?.toInt() == 1;
    var saving = false;
    final formKey = GlobalKey<FormState>();

    await AppFormSheet.show<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Colors.transparent,
      maxHeightFactor: .98,
      manageKeyboardInsets: true,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, setSheetState) => Column(
          children: [
            AppFormSheetHeader(
              title: editing ? 'Edit Track' : 'Add Track',
              onClose: () => Navigator.pop(sheet),
              padding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
              titleStyle: Theme.of(sheet).textTheme.titleLarge,
            ),
            const Divider(height: 1),
            Expanded(
              child: Form(
                key: formKey,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                  children: [
                    InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Release',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      child: Text(release['title']?.toString() ?? 'Release'),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: titleController,
                      autofocus: true,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Track title',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) => (value?.trim().isEmpty ?? true)
                          ? 'Track title is required.'
                          : null,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: isrcController,
                      textCapitalization: TextCapitalization.characters,
                      decoration: InputDecoration(
                        labelText: 'ISRC',
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          tooltip: 'Generate ISRC',
                          icon: const Icon(Icons.auto_awesome),
                          onPressed: () async {
                            try {
                              final code = await service.nextReleaseTrackIsrc();
                              if (sheet.mounted) {
                                setSheetState(() => isrcController.text = code);
                              }
                            } catch (error) {
                              if (sheet.mounted) {
                                showMessage('Could not generate ISRC: $error');
                              }
                            }
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String?>(
                      initialValue: mediaFileId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Audio File',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('No audio linked'),
                        ),
                        ...audioFiles.map((file) => DropdownMenuItem<String?>(
                          value: file['id']?.toString(),
                          child: Text(
                            file['original_name']?.toString() ?? 'Audio file',
                            overflow: TextOverflow.ellipsis,
                          ),
                        )),
                      ],
                      onChanged: (value) => setSheetState(() => mediaFileId = value),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('AI Content'),
                      value: aiGenerated,
                      onChanged: (value) => setSheetState(() => aiGenerated = value),
                    ),
                    if (release['release_type']?.toString() == 'compilation') ...[
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        initialValue: artistSource,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Track Artist',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(value: 'release', child: Text('Release Artist')),
                          DropdownMenuItem(value: 'other', child: Text('Other Artist')),
                        ],
                        onChanged: (value) => setSheetState(() {
                          artistSource = value ?? 'release';
                          if (artistSource == 'release') compilationArtistId = null;
                        }),
                      ),
                      if (artistSource == 'other') ...[
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String?>(
                          initialValue: compilationArtistId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Other Artist',
                            border: OutlineInputBorder(),
                          ),
                          items: [
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('Select artist'),
                            ),
                            ...artists.map((artist) => DropdownMenuItem<String?>(
                              value: artist['id']?.toString(),
                              child: Text(artist['display_name']?.toString() ?? ''),
                            )),
                          ],
                          onChanged: (value) => setSheetState(() => compilationArtistId = value),
                        ),
                      ],
                    ],
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String?>(
                      initialValue: composerArtistId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Composer',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<String?>(value: null, child: Text('Not selected')),
                        ...artists.map((artist) => DropdownMenuItem<String?>(
                          value: artist['id']?.toString(),
                          child: Text(artist['display_name']?.toString() ?? ''),
                        )),
                      ],
                      onChanged: (value) => setSheetState(() => composerArtistId = value),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String?>(
                      initialValue: lyricistArtistId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Lyricist',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<String?>(value: null, child: Text('Not selected')),
                        ...artists.map((artist) => DropdownMenuItem<String?>(
                          value: artist['id']?.toString(),
                          child: Text(artist['display_name']?.toString() ?? ''),
                        )),
                      ],
                      onChanged: (value) => setSheetState(() => lyricistArtistId = value),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String?>(
                      initialValue: featureArtistId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Feature Artist',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<String?>(value: null, child: Text('Not selected')),
                        ...artists.map((artist) => DropdownMenuItem<String?>(
                          value: artist['id']?.toString(),
                          child: Text(artist['display_name']?.toString() ?? ''),
                        )),
                      ],
                      onChanged: (value) => setSheetState(() => featureArtistId = value),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: notesController,
                      minLines: 2,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        labelText: 'Notes',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: saving ? null : () async {
                    if (!formKey.currentState!.validate()) return;
                    setSheetState(() => saving = true);
                    try {
                      if (editing) {
                        await service.updateReleaseTrack(
                          id: existing!['id'].toString(),
                          title: titleController.text.trim(),
                          isrc: isrcController.text.trim(),
                          mediaFileId: mediaFileId,
                          notes: notesController.text.trim(),
                          aiGenerated: aiGenerated,
                          artistSource: artistSource,
                          artistId: compilationArtistId,
                          composerArtistId: composerArtistId,
                          lyricistArtistId: lyricistArtistId,
                          featureArtistId: featureArtistId,
                          updateCredits: true,
                        );
                      } else {
                        await service.createReleaseTrack(
                          title: titleController.text.trim(),
                          releaseId: release['id'].toString(),
                          isrc: isrcController.text.trim(),
                          mediaFileId: mediaFileId,
                          aiGenerated: aiGenerated,
                          artistSource: artistSource,
                          artistId: compilationArtistId,
                          composerArtistId: composerArtistId,
                          lyricistArtistId: lyricistArtistId,
                          featureArtistId: featureArtistId,
                          notes: notesController.text.trim(),
                        );
                      }
                      if (sheet.mounted) Navigator.pop(sheet);
                      await refreshRecords();
                      if (mounted) {
                        showMessage(editing
                            ? 'Track updated successfully.'
                            : 'Track added successfully.');
                      }
                    } catch (error) {
                      if (sheet.mounted) {
                        setSheetState(() => saving = false);
                        showMessage('Could not add Track: $error');
                      }
                    }
                  },
                  icon: saving
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.save_outlined),
                  label: Text(saving
                      ? 'Saving…'
                      : editing ? 'Update Track' : 'Save Track'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    titleController.dispose();
    isrcController.dispose();
    notesController.dispose();
  }

  Future<void> deleteTrackRecord(Map<String, Object?> row) async {
    await service.deleteCatalogRecord('Track', row['id'].toString());
  }
}


extension TracksRead on CatalogDataScreenState {
  Widget tracksPage() => catalogList(visibleRows(releaseTracks, 'Tracks'), (track) { final matchingReleases = releases.where((row) => row['id']?.toString() == track['release_id']?.toString()).toList(); final release = matchingReleases.isEmpty ? null : matchingReleases.first; return Card(margin: EdgeInsets.zero, clipBehavior: Clip.antiAlias, child: ListTile(dense: true, leading: const CircleAvatar(child: Icon(Icons.audiotrack_outlined)), title: Text(track['title']?.toString() ?? 'Untitled track'), subtitle: Text('${track['release_title'] ?? 'Release'} • ISRC: ${track['isrc'] ?? 'Not assigned'}'), trailing: const Icon(Icons.edit_outlined, size: 19), onTap: release == null ? null : () => openTrackForm(release, existing: track))); }, 'No tracks yet', 'Manage each track independently, including its ISRC, audio file and credits.', Icons.audiotrack_outlined, tabName: 'Tracks', listLayout: true);
}

/// Dedicated entry page for Tracks records.

class TracksScreen extends StatelessWidget {
  const TracksScreen({super.key, this.initialAction, this.initialSearchResult});

  final String? initialAction;
  final Map<String, Object?>? initialSearchResult;

  @override
  Widget build(BuildContext context) =>
      CatalogDataScreen(
        initialPage: 'Tracks',
        showAppBar: true,
        initialAction: initialAction,
        initialSearchResult: initialSearchResult,
      );
}
