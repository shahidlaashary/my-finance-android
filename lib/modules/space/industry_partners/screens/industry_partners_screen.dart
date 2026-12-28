import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/industry_partners/screens/companies_screen.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/space/industry_partners/screens/distributors_screen.dart';
import 'package:my_finance/modules/space/industry_partners/screens/labels_screen.dart';
import 'package:my_finance/modules/space/industry_partners/screens/publishers_screen.dart';
import 'package:my_finance/modules/space/navigation/space_navigation.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import 'package:my_finance/modules/space/widgets/space_management_card.dart';

/// Groups the four music-industry partner types under one management screen.
class IndustryPartnersScreen extends StatelessWidget {
  const IndustryPartnersScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: SpaceAppBar(title: Text(appText(context, 'Industry Partners', 'صنعتی شراکت دار'))),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 24),
          children: [
            SpaceManagementCard(
              icon: Icons.business_outlined,
              title: appText(context, 'Companies', 'Companies'),
              subtitle: appText(context, 'Manage your own companies', 'اپنی کمپنیوں کا انتظام کریں'),
              onTap: () => pushSpacePage(context, const CompaniesScreen()),
            ),
            const SizedBox(height: 9),
            SpaceManagementCard(
              icon: Icons.queue_music_outlined,
              title: appText(context, 'Distributors', 'Distributors'),
              subtitle: appText(context, 'Manage external distribution partners', 'بیرونی ڈسٹری بیوشن شراکت داروں کا انتظام کریں'),
              onTap: () => pushSpacePage(context, const DistributorsScreen()),
            ),
            const SizedBox(height: 9),
            SpaceManagementCard(
              icon: Icons.library_music_outlined,
              title: appText(context, 'Labels', 'Labels'),
              subtitle: appText(context, 'Manage labels linked to your companies', 'اپنی کمپنیوں سے منسلک لیبلز کا انتظام کریں'),
              onTap: () => pushSpacePage(context, const LabelsScreen()),
            ),
            const SizedBox(height: 9),
            SpaceManagementCard(
              icon: Icons.account_balance_outlined,
              title: appText(context, 'Publishers', 'Publishers'),
              subtitle: appText(context, 'Manage independent publishing companies', 'آزاد پبلشنگ کمپنیوں کا انتظام کریں'),
              onTap: () => pushSpacePage(context, const PublishersScreen()),
            ),
          ],
        ),
      );
}
