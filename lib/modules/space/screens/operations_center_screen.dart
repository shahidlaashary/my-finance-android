import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/space/catalog/screens/catalog_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/royalties_screen.dart';
import 'package:my_finance/modules/space/documents/screens/import_export_screen.dart';
import 'package:my_finance/modules/space/industry_partners/screens/industry_partners_screen.dart';
import 'package:my_finance/modules/space/navigation/space_navigation.dart';
import 'package:my_finance/modules/space/rights/screens/rights_screen.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import 'package:my_finance/modules/space/widgets/space_management_card.dart';
import 'package:my_finance/modules/space/work/screens/agreement_modes_screen.dart';
import 'package:my_finance/modules/space/work/screens/agreement_templates_screen.dart';
import 'package:my_finance/modules/space/work/screens/manage_vendors_screen.dart';

/// Main entry point for Workspace operational tools.
class OperationsCenterScreen extends StatelessWidget {
  const OperationsCenterScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: SpaceAppBar(
          title: Text(appText(context, 'Operations Center', 'آپریشنز سینٹر')),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 24),
          children: [
            SpaceManagementCard(
              icon: Icons.business_center_rounded,
              title: appText(context, 'Industry Partners', 'صنعتی شراکت دار'),
              subtitle: appText(context, 'Manage companies and labels', 'کمپنیوں اور لیبلز کا انتظام کریں'),
              onTap: () => pushSpacePage(context, const IndustryPartnersScreen()),
            ),
            const SizedBox(height: 9),
            SpaceManagementCard(
              icon: Icons.library_music_rounded,
              title: appText(context, 'Catalog', 'کیٹلاگ'),
              subtitle: appText(context, 'Manage catalog records and related details.', 'کیٹلاگ ریکارڈز اور متعلقہ تفصیلات منظم کریں۔'),
              onTap: () => pushSpacePage(context, const CatalogScreen()),
            ),
            const SizedBox(height: 9),
            SpaceManagementCard(
              icon: Icons.payments_outlined,
              title: appText(context, 'Royalties', 'رائلٹیز'),
              subtitle: appText(context, 'Manage royalty records and payments', 'رائلٹی ریکارڈز اور ادائیگیوں کا انتظام کریں'),
              onTap: () => pushSpacePage(context, const RoyaltiesScreen()),
            ),
            const SizedBox(height: 9),
            SpaceManagementCard(
              icon: Icons.gavel_rounded,
              title: appText(context, 'Rights', 'حقوق'),
              subtitle: appText(context, 'Manage rights and licences', 'حقوق اور لائسنسز کا انتظام کریں'),
              onTap: () => pushSpacePage(context, const RightsScreen()),
            ),
            const SizedBox(height: 9),
            SpaceManagementCard(
              icon: Icons.import_export_rounded,
              title: appText(context, 'Import & Export', 'درآمد اور برآمد'),
              subtitle: appText(context, 'Import or export your data.', 'اپنا ڈیٹا درآمد یا برآمد کریں۔'),
              onTap: () => pushSpacePage(context, const ImportExportScreen()),
            ),
            const SizedBox(height: 9),
            SpaceManagementCard(
              icon: Icons.handshake_rounded,
              title: appText(context, 'Work', 'کام'),
              subtitle: appText(context, 'Manage formats and templates', 'فارمیٹس اور ٹیمپلیٹس منظم کریں'),
              onTap: () => pushSpacePage(context, const WorkSectionScreen()),
            ),
          ],
        ),
      );
}

/// Work section entry point for agreement modes and reusable templates.
class WorkSectionScreen extends StatelessWidget {
  const WorkSectionScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: SpaceAppBar(title: Text(appText(context, 'Work', 'کام'))),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 24),
          children: [
            SpaceManagementCard(
              icon: Icons.description_outlined,
              title: appText(context, 'Agreement Modes', 'معاہدے کے طریقے'),
              subtitle: appText(context, 'Edit agreement modes', 'معاہدے کے طریقوں میں ترمیم کریں'),
              onTap: () => pushSpacePage(context, const AgreementModesScreen()),
            ),
            const SizedBox(height: 9),
            SpaceManagementCard(
              icon: Icons.library_books_outlined,
              title: appText(context, 'Agreement Templates', 'معاہدے کے ٹیمپلیٹس'),
              subtitle: appText(context, 'Manage agreement templates', 'معاہدے کے ٹیمپلیٹس منظم کریں'),
              onTap: () => pushSpacePage(context, const AgreementTemplatesScreen()),
            ),
            const SizedBox(height: 9),
            SpaceManagementCard(
              icon: Icons.storefront_outlined,
              title: appText(context, 'Manage Vendors', 'وینڈرز کا انتظام'),
              subtitle: appText(context, 'Manage E-Stamp vendors', 'ای اسٹیمپ وینڈرز کا انتظام کریں'),
              onTap: () => pushSpacePage(context, const ManageVendorsScreen()),
            ),
          ],
        ),
      );
}
