import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import 'package:my_finance/modules/space/widgets/space_management_card.dart';
import 'companies_screen.dart';
import 'distributors_screen.dart';
import 'labels_screen.dart';
import 'publishers_screen.dart';

/// Groups the four music-industry partner types under one management screen.
class IndustryPartnersScreen extends StatelessWidget {
  const IndustryPartnersScreen({super.key});

  Future<void> _open(BuildContext context, Widget screen) async {
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(builder: (_) => screen),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: SpaceAppBar(title: const Text('Industry Partners')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            SpaceManagementCard(
              icon: Icons.business_outlined,
              title: 'Companies',
              subtitle: 'Manage your own companies',
              onTap: () => _open(context, const CompaniesScreen()),
            ),
            const SizedBox(height: 9),
            SpaceManagementCard(
              icon: Icons.queue_music_outlined,
              title: 'Distributors',
              subtitle: 'Manage external distribution partners',
              onTap: () => _open(context, const DistributorsScreen()),
            ),
            const SizedBox(height: 9),
            SpaceManagementCard(
              icon: Icons.library_music_outlined,
              title: 'Labels',
              subtitle: 'Manage labels linked to your companies',
              onTap: () => _open(context, const LabelsScreen()),
            ),
            const SizedBox(height: 9),
            SpaceManagementCard(
              icon: Icons.account_balance_outlined,
              title: 'Publishers',
              subtitle: 'Manage independent publishing companies',
              onTap: () => _open(context, const PublishersScreen()),
            ),
          ],
        ),
      );
}
