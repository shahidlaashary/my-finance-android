import 'package:flutter/material.dart';

abstract interface class CatalogSectionHost {
  String get initialPage;
  bool get showAppBar;
  String? get initialAction;
  Map<String, Object?>? get initialSearchResult;
  ValueChanged<String>? get onPageChanged;
}
