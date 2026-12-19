import 'package:flutter/material.dart';
import 'catalog_data_screen.dart';

/// Dedicated entry page for Tracks records.
class TracksScreen extends StatelessWidget {
  const TracksScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const CatalogDataScreen(initialPage: 'Tracks', showAppBar: true);
}
