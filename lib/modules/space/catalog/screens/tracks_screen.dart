import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/screens/space_section_host.dart';
import 'package:my_finance/modules/space/catalog/screens/catalog_screen.dart';
import 'package:my_finance/modules/space/catalog/widgets/catalog_list.dart';

extension TracksRead on CatalogSectionState {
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
        title: Text(track['title']?.toString() ?? 'Untitled track'),
        subtitle: Text(
          '${track['release_title'] ?? 'Release'} • ISRC: ${track['isrc'] ?? 'Not assigned'}',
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

/// Dedicated read-only list of tracks belonging to catalog releases.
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
