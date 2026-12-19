import 'package:flutter/material.dart';
import 'catalog_data_screen.dart';

/// Dedicated entry page for Territories records.
class TerritoriesScreen extends StatelessWidget {
  const TerritoriesScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const CatalogDataScreen(initialPage: 'Territories', showAppBar: true);
}
