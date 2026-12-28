import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';

/// Vendor serial settings are managed directly in the Add/Edit Vendor form.
class WorkspaceWorkControlsScreen extends StatelessWidget {
  const WorkspaceWorkControlsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: SpaceAppBar(title: Text(appText(context, 'Work Controls', 'Work Controls'))),
        body: SizedBox.shrink(),
      );
}
