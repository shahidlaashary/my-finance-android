import 'catalog_data_screen.dart';

class RoyaltiesScreen extends StatelessWidget {
  const RoyaltiesScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const CatalogDataScreen(initialPage: 'Royalties', showAppBar: true);
}
