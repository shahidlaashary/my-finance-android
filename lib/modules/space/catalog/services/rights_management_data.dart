import 'package:my_finance/modules/space/catalog/services/catalogue_service.dart';
import 'package:my_finance/modules/space/catalog/services/rights_management_service.dart';

class RightsManagementData {
  const RightsManagementData({
    required this.catalogue,
    required this.rights,
  });

  final CatalogueService catalogue;
  final RightsManagementService rights;

  Future<Map<String, Object?>> load() async {
    await catalogue.ensureDefaultTerritories();
    final values = await Future.wait<dynamic>([
      rights.holders(),
      rights.ownerships(),
      rights.licenses(),
      rights.claims(),
      catalogue.territories(),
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
