import 'package:flutter/material.dart';
import '../../catalog/screens/rights_management_hub_screen.dart';

/// Dedicated entry page for License records.
class LicenseScreen extends StatelessWidget {
  const LicenseScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      RightsManagementScreen.page('License');
}
