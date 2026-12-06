import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/services/agreement_clause_service.dart';

/// Manage the clause text associated with each agreement Reason.
class AgreementClausesScreen extends StatefulWidget {
  const AgreementClausesScreen({super.key});

  @override
  State<AgreementClausesScreen> createState() => _AgreementClausesScreenState();
}

class _AgreementClausesScreenState extends State<AgreementClausesScreen> {
  late Future<List<Map<String, Object?>>> _reasons;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  void _refresh() {
    _reasons = AgreementClauseService.instance.getReasonClauses();
  }

  Future<void> _edit(Map<String, Object?> item) async {
    final reason = item['title']?.toString() ?? '';
    final body = TextEditingController(text: item['body']?.toString() ?? '');
    final key = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(reason),
        content: SizedBox(
          width: 560,
          child: Form(
            key: key,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Edit the clauses used whenever this Reason is selected.'),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: body,
                    minLines: 10,
                    maxLines: 18,
                    decoration: const InputDecoration(
                      labelText: 'Agreement Clauses',
                      alignLabelWithHint: true,
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Agreement clauses are required.' : null,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Available placeholders: {{first_party}}, {{second_party}}, {{father_name}} (S/O), {{address}}, {{label_name}}, {{territory}}, {{term_years}}, {{agreement_date}}, {{track_details_table}}',
                    style: TextStyle(fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () {
            if (key.currentState!.validate()) Navigator.pop(ctx, true);
          }, child: const Text('Save')),
        ],
      ),
    );
    if (saved == true) {
      try {
        await AgreementClauseService.instance.saveReasonClauses(reason: reason, body: body.text);
        if (mounted) setState(_refresh);
      } catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
    body.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Agreement Clauses')),
    body: FutureBuilder<List<Map<String, Object?>>>(
    future: _reasons,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
      if (snapshot.hasError) return Center(child: Text('Unable to load agreement clauses: ${snapshot.error}'));
      final rows = snapshot.data ?? [];
      return ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        itemCount: rows.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final row = rows[index];
          final configured = (row['body']?.toString() ?? '').trim().isNotEmpty;
          return Card(child: ListTile(
            leading: CircleAvatar(child: Icon(configured ? Icons.description_outlined : Icons.post_add_outlined)),
            title: Text(row['title']?.toString() ?? ''),
            subtitle: Text(configured ? 'Clauses configured' : 'No clauses added yet'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _edit(row),
          ));
        },
      );
    },
  ));
}
