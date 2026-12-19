import 'catalog_data_screen.dart';

class DistributorsScreen extends StatelessWidget {
  const DistributorsScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const CatalogDataScreen(initialPage: 'Distributors', showAppBar: true);
}
