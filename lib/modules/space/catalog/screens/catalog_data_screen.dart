import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/catalog/screens/catalog_section_state.dart';

export 'catalog_screen.dart';
export 'package:my_finance/modules/space/catalog/widgets/catalog_list.dart';
export 'package:my_finance/modules/space/catalog/actions/catalog_form_actions.dart';
export 'artists_screen.dart';
export 'stores_platforms_screen.dart';
export 'releases_screen.dart';
export 'compositions_screen.dart';
export 'tracks_screen.dart';
export 'contributors_screen.dart';
export 'royalties_screen.dart';
export 'package:my_finance/modules/space/industry_partners/screens/labels_screen.dart';
export 'package:my_finance/modules/space/industry_partners/screens/companies_screen.dart';
export 'package:my_finance/modules/space/industry_partners/screens/publishers_screen.dart';
export 'package:my_finance/modules/space/industry_partners/screens/distributors_screen.dart';

class CatalogDataScreen extends StatefulWidget implements CatalogSectionHost {
  const CatalogDataScreen({
    super.key,
    this.onPageChanged,
    this.initialPage = 'Artists',
    this.showAppBar = true,
    this.initialAction,
    this.initialSearchResult,
  });

  @override
  final ValueChanged<String>? onPageChanged;
  @override
  final String initialPage;
  @override
  final bool showAppBar;
  @override
  final String? initialAction;
  @override
  final Map<String, Object?>? initialSearchResult;

  @override
  State<CatalogDataScreen> createState() => CatalogDataScreenState();
}

class CatalogDataScreenState extends CatalogSectionState<CatalogDataScreen> {}
