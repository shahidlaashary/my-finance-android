import 'package:flutter/material.dart';
import 'catalog_data_screen.dart';

/// Dedicated entry page for Compositions records.
class CompositionsScreen extends StatelessWidget {
  const CompositionsScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const CatalogDataScreen(initialPage: 'Compositions', showAppBar: true);
}
