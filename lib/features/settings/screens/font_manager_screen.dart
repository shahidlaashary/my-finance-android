import 'package:flutter/material.dart';

/// Central entry point for managing fonts used across the app.
class FontManagerScreen extends StatefulWidget {
  const FontManagerScreen({super.key});

  @override
  State<FontManagerScreen> createState() => _FontManagerScreenState();
}

class _FontManagerScreenState extends State<FontManagerScreen> {
  int _selectedIndex = 0;

  static const _sections = [
    _FontManagerSection(
      title: 'Library',
      icon: Icons.font_download_outlined,
    ),
    _FontManagerSection(
      title: 'Categories',
      icon: Icons.category_outlined,
    ),
    _FontManagerSection(
      title: 'Settings',
      icon: Icons.settings_outlined,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Font Manager',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: IndexedStack(
        index: _selectedIndex,
        children: const [
          _FontLibraryTab(),
          _FontCategoriesTab(),
          _FontSettingsTab(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          setState(() => _selectedIndex = index);
        },
        destinations: _sections
            .map(
              (section) => NavigationDestination(
                icon: Icon(section.icon),
                label: section.title,
              ),
            )
            .toList(),
      ),
      backgroundColor: theme.scaffoldBackgroundColor,
    );
  }
}

class _FontManagerSection {
  final String title;
  final IconData icon;

  const _FontManagerSection({required this.title, required this.icon});
}

class _FontLibraryTab extends StatelessWidget {
  const _FontLibraryTab();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _FontManagerHeader(
          icon: Icons.font_download_outlined,
          title: 'Font Library',
          subtitle: 'View and manage the fonts available across My Finance.',
        ),
        const SizedBox(height: 18),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              children: [
                Icon(
                  Icons.library_books_outlined,
                  size: 42,
                  color: colorScheme.primary,
                ),
                const SizedBox(height: 12),
                Text(
                  'Your Font Library',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Imported and built-in fonts will appear here with their previews and details.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).hintColor,
                      ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _FontCategoriesTab extends StatelessWidget {
  const _FontCategoriesTab();

  static const _categories = [
    (
      'App Languages',
      'Fonts used for Urdu, Arabic, English and other app languages.',
      Icons.language_rounded,
    ),
    (
      'Template Editor',
      'Fonts available while composing agreement templates.',
      Icons.description_outlined,
    ),
    (
      'Signatures',
      'Fonts used for signature styles.',
      Icons.draw_outlined,
    ),
    (
      'PDF & Documents',
      'Fonts used when generating PDFs and documents.',
      Icons.picture_as_pdf_outlined,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const _FontManagerHeader(
          icon: Icons.category_outlined,
          title: 'Font Categories',
          subtitle: 'Browse fonts by the part of the app where they are used.',
        ),
        const SizedBox(height: 14),
        ..._categories.map(
          (category) => Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: Icon(
                category.$3,
                color: Theme.of(context).colorScheme.primary,
              ),
              title: Text(
                category.$1,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(category.$2),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('${category.$1} fonts will be shown here.'),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _FontSettingsTab extends StatelessWidget {
  const _FontSettingsTab();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: const [
        _FontManagerHeader(
          icon: Icons.settings_outlined,
          title: 'Font Manager Settings',
          subtitle: 'Manage preferences for the central font system.',
        ),
        SizedBox(height: 14),
        Card(
          child: ListTile(
            leading: Icon(Icons.offline_pin_outlined),
            title: Text('Offline Font Storage'),
            subtitle: Text(
              'The planned font library will keep imported font files on this device.',
            ),
          ),
        ),
        Card(
          child: ListTile(
            leading: Icon(Icons.tune_rounded),
            title: Text('Default Fonts'),
            subtitle: Text(
              'Default font preferences will be managed here.',
            ),
          ),
        ),
      ],
    );
  }
}

class _FontManagerHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _FontManagerHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: colorScheme.primary.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: colorScheme.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).hintColor,
                    ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
