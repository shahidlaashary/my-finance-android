import 'package:my_finance/modules/space/industry_partners/services/industry_partners_service.dart';

/// Collects industry-partner lookup lists for the Workspace partner screens.
/// Related lists are loaded together so the screen receives one consistent data snapshot.
class IndustryPartnersData {
  const IndustryPartnersData({required this.service});

  final IndustryPartnersService service;

  Future<Map<String, Object?>> load() async {
    final values = await Future.wait<dynamic>([
      service.labels(),
      service.companies(),
      service.publishers(),
      service.distributors(),
    ]);
    return {
      'labels': values[0] as List<Map<String, Object?>>,
      'companies': values[1] as List<Map<String, Object?>>,
      'publishers': values[2] as List<Map<String, Object?>>,
      'distributors': values[3] as List<Map<String, Object?>>,
    };
  }
}
