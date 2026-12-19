import 'package:flutter/material.dart';
import 'catalog_data_screen.dart';

/// Dedicated entry page for Artists records.
class ArtistsScreen extends StatelessWidget {
  const ArtistsScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const CatalogDataScreen(initialPage: 'Artists', showAppBar: true);
}
