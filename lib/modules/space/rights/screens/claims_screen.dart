import 'package:flutter/material.dart';
import '../../catalog/screens/rights_management_hub_screen.dart';

/// Dedicated entry page for Claim records.
class ClaimsScreen extends StatelessWidget {
  const ClaimsScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      RightsManagementScreen.page('Claim');
}
