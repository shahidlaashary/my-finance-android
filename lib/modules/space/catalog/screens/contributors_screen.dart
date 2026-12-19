import 'package:flutter/material.dart';
import 'catalog_data_screen.dart';

/// Dedicated entry page for Contributors records.
class ContributorsScreen extends StatelessWidget {
  const ContributorsScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const CatalogDataScreen(initialPage: 'Contributors', showAppBar: true);
}
