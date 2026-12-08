import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/services/agreement_clause_service.dart';

/// Manage every agreement clause. Each clause title is its Agreement Reason.
class AgreementClausesScreen extends StatefulWidget {
  const AgreementClausesScreen({super.key});

  @override
  State<AgreementClausesScreen> createState() => _AgreementClausesScreenState();
}

class _AgreementClausesScreenState extends State<AgreementClausesScreen> {
  late Future<List<Map<String, Object?>>> _templates;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  void _refresh() {
    _templates = AgreementClauseService.instance.getReasonTemplates();
  }

  Future<void> _edit(Map<String, Object?>? item, {bool editTitle = true}) async {
    final title = TextEditingController(text: item?['title']?.toString() ?? '');
    final body = TextEditingController(text: item?['body']?.toString() ?? '');
    final formKey = GlobalKey<FormState>();
    final isNew = item == null;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(isNew ? 'Add Agreement Clause' : editTitle ? 'Edit Agreement Clause' : title.text),
        content: SizedBox(
          width: 560,
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    controller: title,
                    readOnly: !editTitle,
                    decoration: const InputDecoration(
                      labelText: 'Clause / Reason',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Template title is required.' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: body,
                    minLines: 10,
                    maxLines: 18,
                    decoration: const InputDecoration(
                      labelText: 'Clause Content',
                      alignLabelWithHint: true,
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Template content is required.' : null,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Available placeholders: {{first_party}}, {{second_party}}, {{father_name}} (S/O), {{address}}, {{label_name}}, {{territory}}, {{term_years}}, {{agreement_date}}, {{track_details_table}}',
                    style: TextStyle(fontSize: 11),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'The clause title will automatically appear in the Agreement Reason list.',
                    style: TextStyle(fontSize: 12, color: Theme.of(dialogContext).colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) Navigator.pop(dialogContext, true);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (saved == true) {
      try {
        await AgreementClauseService.instance.saveTemplate(
          id: item?['id'] as int?,
          title: title.text,
          body: body.text,
        );
        if (mounted) {
          setState(_refresh);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(isNew ? 'Agreement clause added.' : 'Agreement clause updated.')),
          );
        }
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
        }
      }
    }
    title.dispose();
    body.dispose();
  }

  void _preview(Map<String, Object?> item) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _AgreementClausePreviewPage(
          title: item['title']?.toString() ?? 'Agreement Clause',
          body: item['body']?.toString() ?? '',
        ),
      ),
    );
  }

  Future<void> _delete(Map<String, Object?> item) async {
    final title = item['title']?.toString() ?? 'this template';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Agreement Clause?'),
        content: Text('“$title” will be removed from Agreement Clauses and the Reason list.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(dialogContext).colorScheme.error),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await AgreementClauseService.instance.deleteTemplate(item['id'] as int);
      if (mounted) {
        setState(_refresh);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Agreement clause deleted.')),
        );
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Agreement Clauses'),
      actions: [
        IconButton(
          tooltip: 'Add Agreement Clause',
          icon: const Icon(Icons.add),
          onPressed: () => _edit(null),
        ),
      ],
    ),
    body: FutureBuilder<List<Map<String, Object?>>>(
      future: _templates,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Unable to load agreement clauses: ${snapshot.error}'));
        }
        final rows = snapshot.data ?? [];
        if (rows.isEmpty) {
          return const Center(child: Text('No agreement clauses. Tap + to add one.'));
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          itemCount: rows.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final row = rows[index];
            final configured = (row['body']?.toString() ?? '').trim().isNotEmpty;
            return Card(
              child: ListTile(
                contentPadding: const EdgeInsets.only(left: 16, right: 4),
                leading: CircleAvatar(
                  child: Icon(configured ? Icons.description_outlined : Icons.post_add_outlined),
                ),
                title: Text(row['title']?.toString() ?? ''),
                subtitle: Text(configured ? 'Template configured' : 'No clause content added'),
                onTap: () => _preview(row),
                trailing: PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  tooltip: 'Template options',
                  onSelected: (value) {
                    if (value == 'edit') _edit(row);
                    if (value == 'delete') _delete(row);
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: ListTile(
                      dense: true, contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.edit_outlined), title: Text('Edit'),
                    )),
                    PopupMenuItem(value: 'delete', child: ListTile(
                      dense: true, contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.delete_outline), title: Text('Delete'),
                    )),
                  ],
                ),
              ),
            );
          },
        );
      },
    ),
  );
}

class _AgreementClausePreviewPage extends StatelessWidget {
  const _AgreementClausePreviewPage({
    required this.title,
    required this.body,
  });

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Center(
        child: Container(
            constraints: const BoxConstraints(maxWidth: 760),
            width: double.infinity,
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Theme.of(context).dividerColor),
              boxShadow: [
                BoxShadow(
                  color: Theme.of(context).shadowColor.withOpacity(0.08),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 24),
                const Divider(),
                const SizedBox(height: 24),
                SelectableText(
                  body.isEmpty ? 'No clause content added.' : body,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.6),
                ),
              ],
            ),
        ),
      ),
    ),
  );
}
