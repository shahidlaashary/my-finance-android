import 'package:flutter/material.dart';
import 'catalog_data_screen.dart';

/// Dedicated entry page for Stores / Platforms records.
class StoresPlatformsScreen extends StatelessWidget {
  const StoresPlatformsScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const CatalogDataScreen(initialPage: 'Stores / Platforms', showAppBar: true);
}
