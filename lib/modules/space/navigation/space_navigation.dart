import 'package:flutter/material.dart';

void pushSpacePage(BuildContext context, Widget screen) {
  if (!context.mounted) return;
  Navigator.of(context, rootNavigator: true).push<void>(
    MaterialPageRoute<void>(builder: (_) => screen),
  );
}
