import 'catalog_data_screen.dart';

class PublishersScreen extends StatelessWidget {
  const PublishersScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const CatalogDataScreen(initialPage: 'Publishers', showAppBar: true);
}
