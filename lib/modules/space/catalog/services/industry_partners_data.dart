import 'package:my_finance/modules/space/catalog/services/catalog_service.dart';

class IndustryPartnersData {
  const IndustryPartnersData({required this.catalog});

  final CatalogService catalog;

  Future<Map<String, Object?>> load() async {
    final values = await Future.wait<dynamic>([
      catalog.labels(),
      catalog.companies(),
      catalog.publishers(),
      catalog.distributors(),
    ]);
    return {
      'labels': values[0] as List<Map<String, Object?>>,
      'companies': values[1] as List<Map<String, Object?>>,
      'publishers': values[2] as List<Map<String, Object?>>,
      'distributors': values[3] as List<Map<String, Object?>>,
    };
  }
}
