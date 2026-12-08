import 'package:flutter/material.dart';
import '../design_system.dart';
import 'package:my_finance/modules/space/content_id/presentation/media_library/media_library_screen.dart';
import 'package:my_finance/modules/studio/presentation/recording_screen.dart';
import 'package:my_finance/modules/studio/presentation/ai_music/ai_music_screen.dart';
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _StudioDashboardScreenState();
}
class _StudioDashboardScreenState extends State<DashboardScreen> {
  static const _sections = <_StudioSection>[
    _StudioSection('Media Library', 'Import and browse managed audio and video files', Icons.perm_media_outlined),
    _StudioSection('AI Music', 'Create original songs, manage vocal profiles and protect final masters', Icons.auto_awesome_rounded),
    _StudioSection('Recording', 'Record clean audio directly into your Studio library', Icons.mic_none_rounded),
  ];
  @override
  void initState() {
    super.initState();
  }

  void _openSection(_StudioSection section) {
    if (section.title == 'Media Library') { Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MediaLibraryScreen())); return; }
    if (section.title == 'Recording') { Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RecordingScreen())); return; }
    if (section.title == 'AI Music') { Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AiMusicScreen())); return; }
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _StudioSectionPlaceholderScreen(section: section)));
  }
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DesignSystem.wrap(context, child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(18, 15, 18, 16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF10283C), Color(0xFF1F5667), Color(0xFF267B7A)]),
                boxShadow: [BoxShadow(color: const Color(0xFF174A5A).withValues(alpha: .18), blurRadius: 24, offset: const Offset(0, 9))],
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Container(width: 34, height: 34, decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(11)),
                    child: const Icon(Icons.graphic_eq_rounded, color: Color(0xFF8FE1D1), size: 20)),
                  const SizedBox(width: 10),
                  Text('Studio', style: Theme.of(context).textTheme.headlineMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w900, letterSpacing: -0.8)),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Recording format',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (dialogContext) => AlertDialog(
                        title: const Text('Recording format'),
                        content: const Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _RecordingFormatInfoRow(label: 'Format', value: 'WAV / PCM'),
                            _RecordingFormatInfoRow(label: 'Sample rate', value: '44.1 kHz'),
                            _RecordingFormatInfoRow(label: 'Channels', value: 'Stereo'),
                            _RecordingFormatInfoRow(label: 'Storage', value: 'Private Studio storage'),
                          ],
                        ),
                        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close'))],
                      ),
                    ),
                    icon: const Icon(Icons.info_outline_rounded, color: Colors.white70, size: 20),
                  ),
                ]),
                const SizedBox(height: 4),
                SizedBox(height: 40, child: Align(alignment: Alignment.topLeft, child: Text('A dedicated space for your media, discovery and creative tools.', maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.white.withValues(alpha: .82))))),
 ...[
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: Text('Workspace tools', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900))),
              Text('${_sections.length} tools', style: Theme.of(context).textTheme.labelMedium?.copyWith(color: colors.onSurfaceVariant)),
            ]),
            const SizedBox(height: 11),
            GridView.builder(
              shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), itemCount: _sections.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 10, mainAxisSpacing: 10, mainAxisExtent: 100),
              itemBuilder: (context, index) => _StudioSectionCard(section: _sections[index], onTap: () => _openSection(_sections[index])),
            ),
          ],
    ));
  }
}
class _StudioSection {
  const _StudioSection(this.title, this.description, this.icon, {this.placeholder = false});
  final String title, description;
  final IconData icon;
  final bool placeholder;
  Color accent(ColorScheme colors) => colors.primary;
}
class _StudioSectionCard extends StatelessWidget {
  const _StudioSectionCard({required this.section, required this.onTap});
  final _StudioSection section;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context); final colors = theme.colorScheme; final accent = section.accent(colors);
    return Material(color: colors.surfaceContainerLow, borderRadius: BorderRadius.circular(15),
      child: InkWell(borderRadius: BorderRadius.circular(18), onTap: onTap,
        child: Container(padding: const EdgeInsets.fromLTRB(11, 8, 10, 8),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: accent.withValues(alpha: .25)),
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [accent.withValues(alpha: .105), colors.surfaceContainerLow])),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(width: 32, height: 32, decoration: BoxDecoration(color: accent.withValues(alpha: .14), borderRadius: BorderRadius.circular(11)), alignment: Alignment.center, child: Icon(section.icon, size: 19, color: accent)),
              const Spacer(),
              Icon(Icons.arrow_outward_rounded, size: 17, color: colors.onSurfaceVariant.withValues(alpha: .75)),
            ]),
            const Spacer(),
            Text(section.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.25)),
            const SizedBox(height: 4),
            Text(section.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant, height: 1.25, fontSize: 11.5)),
          ]),
        ),
      ),
    );
  }
}
class _StudioSectionPlaceholderScreen extends StatelessWidget {
  const _StudioSectionPlaceholderScreen({required this.section});
  final _StudioSection section;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(appBar: AppBar(title: Text(section.title)),
      body: Center(child: Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(section.icon, size: 52, color: colors.primary), const SizedBox(height: 16),
        Text(section.title, style: Theme.of(context).textTheme.titleLarge), const SizedBox(height: 8),
        Text(section.placeholder ? 'Recording is reserved as a placeholder for a future phase.' : 'This Studio system will be implemented in its dedicated development phase.', textAlign: TextAlign.center, style: TextStyle(color: colors.onSurfaceVariant)),
      ]))),
    );
  }
}

class _RecordingFormatInfoRow extends StatelessWidget {
  const _RecordingFormatInfoRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        Expanded(child: Text(label, style: Theme.of(context).textTheme.bodyMedium)),
        const SizedBox(width: 16),
        Text(value, style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
      ],
    ),
  );
}
