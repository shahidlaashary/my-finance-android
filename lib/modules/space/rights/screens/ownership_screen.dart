import 'package:flutter/material.dart';
import '../../catalog/screens/rights_management_hub_screen.dart';

/// Dedicated entry page for Ownership records.
class OwnershipScreen extends StatelessWidget {
  const OwnershipScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      RightsManagementScreen.page('Ownership');
}
