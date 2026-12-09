import 'package:flutter/material.dart';
import '../design_system.dart';
import 'package:my_finance/modules/studio/presentation/ai_music/ai_music_screen.dart';
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _StudioDashboardScreenState();
}
class _StudioDashboardScreenState extends State<DashboardScreen> {
  static const _sections = <_StudioSection>[
    _StudioSection('AI Music', 'Create original songs, manage vocal profiles and protect final masters', Icons.auto_awesome_rounded),
  ];
  @override
  void initState() {
    super.initState();
  }

  void _openSection(_StudioSection section) {
    if (section.title == 'AI Music') { Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AiMusicScreen())); return; }
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _StudioSectionPlaceholderScreen(section: section)));
  }
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DesignSystem.wrap(context, child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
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

