import 'package:flutter/material.dart';

import 'audio_match_screen.dart';
import 'media_comparison_screen.dart';
import 'reference_library_screen.dart';
import 'media_library/media_library_screen.dart';
import 'visual_match_screen.dart';
import 'management_screen.dart';
import 'reports_screen.dart';

class ContentIdScreen extends StatefulWidget {
  const ContentIdScreen({super.key, this.initialSection, this.embedded = false});
  final String? initialSection;
  final bool embedded;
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
      if (section == 'Audio Match' || section == 'Visual Match' || section == 'Media Comparison' || section == 'Compare') {
        _open(section == 'Compare' ? 'Media Comparison' : section!);
      } else if (section == 'Reference Library') {
        _push(const ReferenceLibraryScreen());
      }
    });
  }

  void _push(Widget screen) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

  void _open(String option) {
    switch (option) {
      case 'Media Library': _push(const MediaLibraryScreen()); break;
      case 'Audio Match': _push(const AudioMatchScreen(section: 'Audio Match')); break;
      case 'Visual Match': _push(const VisualMatchScreen()); break;
      default: _push(const MediaComparisonScreen());
    }
  }

  Widget _toolCard({required String title, required String description, required IconData icon, required Color accent, required VoidCallback onTap}) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      color: colors.surfaceContainerLow,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Container(width: 44, height: 44, decoration: BoxDecoration(color: accent.withValues(alpha: .13), borderRadius: BorderRadius.circular(13)), child: Icon(icon, color: accent)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(description, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
            ])),
            const Icon(Icons.chevron_right_rounded),
          ]),
        ),
      ),
    );
  }

  Widget _actions() => Row(
    mainAxisAlignment: MainAxisAlignment.end,
    children: [
      IconButton(tooltip: 'Reports', onPressed: () => _push(const ReportsScreen()), icon: const Icon(Icons.analytics_outlined)),
      IconButton(tooltip: 'Management', onPressed: () => _push(const ManagementScreen()), icon: const Icon(Icons.manage_accounts_outlined)),
      IconButton(tooltip: 'Reference Library', onPressed: () => _push(const ReferenceLibraryScreen()), icon: const Icon(Icons.inventory_2_outlined)),
    ],
  );

  Widget _body() => ListView(padding: const EdgeInsets.fromLTRB(14, 4, 14, 20), children: [
    _toolCard(title: 'Media Library', description: 'Import, browse and manage audio, video and image files for fingerprinting and comparison.', icon: Icons.perm_media_outlined, accent: const Color(0xFF3E7B9C), onTap: () => _open('Media Library')),
    const SizedBox(height: 8),
    _toolCard(title: 'Audio Match', description: 'Generate audio fingerprints and search for matching audio in your library.', icon: Icons.graphic_eq_rounded, accent: const Color(0xFF8758B7), onTap: () => _open('Audio Match')),
    const SizedBox(height: 8),
    _toolCard(title: 'Visual Match', description: 'Generate persistent video fingerprints and scan your imported video library.', icon: Icons.video_camera_back_outlined, accent: const Color(0xFF21867D), onTap: () => _open('Visual Match')),
    const SizedBox(height: 8),
    _toolCard(title: 'Media Comparison', description: 'Compare two Audio, Video or Image files. Only comparison history is saved.', icon: Icons.compare_arrows_rounded, accent: Theme.of(context).colorScheme.primary, onTap: () => _open('Media Comparison')),
  ]);

  @override
  Widget build(BuildContext context) {
    if (widget.embedded) {
      return Column(children: [
        _actions(),
        Expanded(child: _body()),
      ]);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Content ID'), actions: [
        IconButton(tooltip: 'Reports', onPressed: () => _push(const ReportsScreen()), icon: const Icon(Icons.analytics_outlined)),
        IconButton(tooltip: 'Management', onPressed: () => _push(const ManagementScreen()), icon: const Icon(Icons.manage_accounts_outlined)),
        IconButton(tooltip: 'Reference Library', onPressed: () => _push(const ReferenceLibraryScreen()), icon: const Icon(Icons.inventory_2_outlined)),
      ]),
      body: _body(),
    );
  }
}
