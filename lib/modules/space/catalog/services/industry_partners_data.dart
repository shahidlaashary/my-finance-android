import 'package:my_finance/modules/space/catalog/services/catalogue_service.dart';

class IndustryPartnersData {
  const IndustryPartnersData({required this.catalogue});

  final CatalogueService catalogue;

  Future<Map<String, Object?>> load() async {
    final values = await Future.wait<dynamic>([
      catalogue.labels(),
      catalogue.companies(),
      catalogue.publishers(),
      catalogue.distributors(),
    ]);
    return {
      'labels': values[0] as List<Map<String, Object?>>,
      'companies': values[1] as List<Map<String, Object?>>,
      'publishers': values[2] as List<Map<String, Object?>>,
      'distributors': values[3] as List<Map<String, Object?>>,
    };
  }
}
