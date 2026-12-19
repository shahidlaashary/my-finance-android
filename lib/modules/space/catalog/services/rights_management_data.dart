import 'package:my_finance/modules/space/catalog/services/catalog_service.dart';
import 'package:my_finance/modules/space/catalog/services/rights_management_service.dart';

class RightsManagementData {
  const RightsManagementData({
    required this.catalog,
    required this.rights,
  });

  final CatalogService catalog;
  final RightsManagementService rights;

  Future<Map<String, Object?>> load() async {
    await catalog.ensureDefaultTerritories();
    final values = await Future.wait<dynamic>([
      rights.holders(),
      rights.ownerships(),
      rights.licenses(),
      rights.claims(),
      catalog.territories(),
    ]);
    return {
      'rightsHolders': values[0] as List<Map<String, Object?>>,
      'ownerships': values[1] as List<Map<String, Object?>>,
      'licenses': values[2] as List<Map<String, Object?>>,
      'claims': values[3] as List<Map<String, Object?>>,
      'territories': values[4] as List<Map<String, Object?>>,
    };
  }
}
