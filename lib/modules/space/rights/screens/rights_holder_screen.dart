import 'package:flutter/material.dart';
import '../../catalog/screens/rights_management_hub_screen.dart';

/// Dedicated entry page for Rights Holder records.
class RightsHolderScreen extends StatelessWidget {
  const RightsHolderScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      RightsManagementScreen.page('Rights Holder');
}
