import 'package:flutter/material.dart';
import 'catalog_data_screen.dart';

/// Dedicated entry page for Releases records.
class ReleasesScreen extends StatelessWidget {
  const ReleasesScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const CatalogDataScreen(initialPage: 'Releases', showAppBar: true);
}
