import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';

import 'audio_match_screen.dart';
import 'composition_match_screen.dart';
import 'media_comparison_screen.dart';
import 'reference_library_screen.dart';
import 'media_library/media_library_screen.dart';
import 'visual_match_screen.dart';
import 'management_screen.dart';

/// Content ID hub for media libraries, reference data and matching workflows.
class ContentIdScreen extends StatefulWidget {
  const ContentIdScreen({super.key, this.initialSection, this.embedded = false, this.onOpenPage});
  final String? initialSection;
  final bool embedded;
  final ValueChanged<Widget>? onOpenPage;
  @override
  State<ContentIdScreen> createState() => _ContentIdScreenState();
}

class _ContentIdScreenState extends State<ContentIdScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final section = widget.initialSection?.trim();
      if (section == 'Audio Match' || section == 'Composition Match' || section == 'Visual Match' || section == 'Media Comparison' || section == 'Compare') {
        _open(section == 'Compare' ? 'Media Comparison' : section!);
      } else if (section == 'Reference Library') {
        _push(const ReferenceLibraryScreen());
      }
    });
  }

  void _push(Widget screen) {
    final onOpenPage = widget.onOpenPage;
    if (onOpenPage != null) {
      onOpenPage(screen);
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  void _open(String option) {
    switch (option) {
      case 'Media Library': _push(const MediaLibraryScreen()); break;
      case 'Audio Match': _push(const AudioMatchScreen(section: 'Audio Match')); break;
      case 'Composition Match': _push(const CompositionMatchScreen()); break;
      case 'Visual Match': _push(const VisualMatchScreen()); break;
      default: _push(const MediaComparisonScreen());
    }
  }

  Widget _toolCard({required String title, required String description, required IconData icon, required VoidCallback onTap}) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(children: [
            Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: colors.primary, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(description, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
              ],
            )),
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right_rounded),
          ]),
        ),
      ),
    );
  }

  Widget _body() => ListView(padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 12, AppPagePadding.defaultHorizontal, 20), children: [
    _toolCard(title: appText(context, 'Media Library', 'Media Library'), description: appText(context, 'Import and manage media files for fingerprinting.', 'Import and manage media files for fingerprinting.'), icon: Icons.perm_media_outlined, onTap: () => _open('Media Library')),
    const SizedBox(height: 9),
    _toolCard(title: appText(context, 'Audio Match', 'Audio Match'), description: appText(context, 'Generate audio fingerprints and search for matching audio in your library.', 'Generate audio fingerprints and search for matching audio in your library.'), icon: Icons.graphic_eq_rounded, onTap: () => _open('Audio Match')),
    const SizedBox(height: 9),
    _toolCard(title: appText(context, 'Composition Match', 'Composition Match'), description: appText(context, 'Find potential composition matches across recordings.', 'Find potential composition matches across recordings.'), icon: Icons.music_note_rounded, onTap: () => _open('Composition Match')),
    const SizedBox(height: 9),
    _toolCard(title: appText(context, 'Visual Match', 'Visual Match'), description: appText(context, 'Generate persistent video fingerprints and scan your imported video library.', 'Generate persistent video fingerprints and scan your imported video library.'), icon: Icons.video_camera_back_outlined, onTap: () => _open('Visual Match')),
    const SizedBox(height: 9),
    _toolCard(title: appText(context, 'Media Comparison', 'Media Comparison'), description: appText(context, 'Compare two Audio, Video or Image files. Only comparison history is saved.', 'Compare two Audio, Video or Image files. Only comparison history is saved.'), icon: Icons.compare_arrows_rounded, onTap: () => _open('Media Comparison')),
    const SizedBox(height: 9),
    _toolCard(title: appText(context, 'Reference Library', 'Reference Library'), description: appText(context, 'Browse and manage generated audio and visual fingerprints.', 'Browse and manage generated audio and visual fingerprints.'), icon: Icons.inventory_2_outlined, onTap: () => _push(const ReferenceLibraryScreen())),
    const SizedBox(height: 9),
    _toolCard(title: appText(context, 'Content ID Manager', 'Content ID Manager'), description: appText(context, 'Manage processing, comparisons and reports.', 'Manage processing, comparisons and reports.'), icon: Icons.manage_accounts_outlined, onTap: () => _push(const ManagementScreen())),
  ]);

  @override
  Widget build(BuildContext context) {
    if (widget.embedded) {
      return Material(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: _body(),
      );
    }
    return Scaffold(
      appBar: SpaceAppBar(
        title: Text(appText(context, 'Content ID', 'Content ID')),
        actions: [
          IconButton(
            tooltip: appText(context, 'Management', 'Management'),
            onPressed: () => _push(const ManagementScreen()),
            icon: const Icon(Icons.manage_accounts_outlined),
          ),
        ],
      ),
      body: _body(),
    );
  }
}
