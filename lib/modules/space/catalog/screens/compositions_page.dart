import 'catalog_data_screen.dart';

class CompositionsScreen extends StatelessWidget {
  const CompositionsScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const CatalogDataScreen(initialPage: 'Compositions', showAppBar: true);
}
