import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';

class ManageVendorsScreen extends StatefulWidget {
  const ManageVendorsScreen({super.key});

  @override
  State<ManageVendorsScreen> createState() => _ManageVendorsScreenState();
}

class _ManageVendorsScreenState extends State<ManageVendorsScreen> {
  static const Map<String, String> _provinceCodes = {
    'Azad Jammu & Kashmir': 'AJK',
    'Balochistan': 'BL',
    'Gilgit-Baltistan': 'GB',
    'Islamabad Capital Territory': 'ICT',
    'Khyber Pakhtunkhwa': 'KPK',
    'Punjab': 'PB',
    'Saraikistan': 'SRK',
    'Sindh': 'SD',
  };

  List<Map<String, Object?>> _rows = [];
  bool _loading = true;
  bool _searching = false;
  String _searchQuery = '';

  List<Map<String, Object?>> get _filteredRows {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return _rows;
    return _rows.where((row) => [
      row['city'],
      row['province'],
      row['province_code'],
      row['city_code'],
      row['vendor_name'],
    ].any((value) => value?.toString().toLowerCase().contains(query) ?? false)).toList();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await MySpaceService.instance.getEStampVendorCities();
    if (!mounted) return;
    setState(() {
      _rows = rows;
      _loading = false;
    });
  }

  String _cityCode(String city) {
    final words = city.trim().split(RegExp(r'\s+')).where((v) => v.isNotEmpty).toList();
    if (words.length > 1) return words.take(3).map((v) => v[0]).join().toUpperCase();
    return words.isEmpty ? '' : words.first.substring(0, words.first.length < 3 ? words.first.length : 3).toUpperCase();
  }

  Future<void> _edit({Map<String, Object?>? existing}) async {
    final city = TextEditingController(text: existing?['city']?.toString() ?? '');
    final cityCode = TextEditingController(
      text: existing?['city_code']?.toString() ?? _cityCode(existing?['city']?.toString() ?? ''),
    );
    final vendor = TextEditingController(text: existing?['vendor_name']?.toString() ?? '');
    var province = existing?['province']?.toString() ?? 'Punjab';
    final formKey = GlobalKey<FormState>();
    try {
      final saved = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: Text(existing == null ? 'Add Vendor' : 'Edit Vendor'),
            content: SizedBox(
              width: 420,
              child: Form(
                key: formKey,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextFormField(
                    controller: vendor,
                    decoration: const InputDecoration(labelText: 'Vendor Person Name', border: OutlineInputBorder(), isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), constraints: const BoxConstraints.tightFor(height: 48)),
                    validator: (v) => v == null || v.trim().isEmpty ? 'Vendor name is required' : null,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: city,
                          onChanged: (_) => setDialogState(() => cityCode.text = _cityCode(city.text)),
                          decoration: const InputDecoration(labelText: 'City', border: OutlineInputBorder(), isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), constraints: const BoxConstraints.tightFor(height: 48)),
                          validator: (v) => v == null || v.trim().isEmpty ? 'City is required' : null,
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 104,
                        child: TextFormField(
                          controller: cityCode,
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(labelText: 'City Code', border: OutlineInputBorder(), isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), constraints: const BoxConstraints.tightFor(height: 48)),
                          validator: (v) => v == null || v.trim().isEmpty ? 'City code is required' : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  CompactDropdownButtonFormField<String>(
                    value: _provinceCodes.containsKey(province) ? province : 'Punjab',
                    decoration: const InputDecoration(
                      labelText: 'Province / Territory',
                      border: OutlineInputBorder(),
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      constraints: BoxConstraints.tightFor(height: 48),
                    ),
                    items: _provinceCodes.keys
                        .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                        .toList(),
                    onChanged: (v) =>
                        setDialogState(() => province = v ?? 'Punjab'),
                  ),
                ]),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
              FilledButton(
                onPressed: () async {
                  if (!formKey.currentState!.validate()) return;
                  final values = {
                    'vendorName': vendor.text.trim(),
                    'city': city.text.trim(),
                    'cityCode': cityCode.text.trim().toUpperCase(),
                    'province': province,
                    'provinceCode': _provinceCodes[province]!,
                  };
                  try {
                    if (existing == null) {
                      await MySpaceService.instance.addEStampVendorCity(
                        vendorName: values['vendorName']!,
                        city: values['city']!,
                        cityCode: values['cityCode']!,
                        province: values['province']!,
                        provinceCode: values['provinceCode']!,
                      );
                    } else {
                      await MySpaceService.instance.updateEStampVendorCity(
                        id: existing['id'] as int,
                        vendorName: values['vendorName']!,
                        city: values['city']!,
                        cityCode: values['cityCode']!,
                        province: values['province']!,
                        provinceCode: values['provinceCode']!,
                      );
                    }
                    if (dialogContext.mounted) Navigator.pop(dialogContext, true);
                  } catch (error) {
                    if (!dialogContext.mounted) return;
                    final message = error is FormatException ? error.message.toString() : error.toString();
                    await showDialog<void>(
                      context: dialogContext,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Unable to save vendor'),
                        content: Text(message),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('OK'),
                          ),
                        ],
                      ),
                    );
                  }
                },
                child: const Text('Save'),
              ),
            ],
          ),
        ),
      );
      if (saved == true) await _load();
    } finally {
      city.dispose();
      cityCode.dispose();
      vendor.dispose();
    }
  }

  Future<void> _setVendorActive(Map<String, Object?> row, bool isActive) async {
    await MySpaceService.instance.setEStampVendorActive(
      id: row['id'] as int,
      isActive: isActive,
    );
    await _load();
  }

  Future<void> _delete(Map<String, Object?> row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete vendor?'),
        content: Text('Delete ${row['vendor_name']} and its associated city details from the vendor list?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await MySpaceService.instance.deleteEStampVendorCity(row['id'] as int);
        await _load();
      } on StateError catch (error) {
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Vendor is in use'),
            content: Text(error.message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: _searching
              ? TextField(
                  autofocus: true,
                  decoration: const InputDecoration(
                    hintText: 'Search vendors',
                    border: InputBorder.none,
                  ),
                  onChanged: (value) => setState(() => _searchQuery = value),
                )
              : const Text('Manage Vendors'),
          actions: [
            IconButton(
              tooltip: _searching ? 'Close search' : 'Search vendors',
              icon: Icon(_searching ? Icons.close : Icons.search),
              onPressed: () => setState(() {
                _searching = !_searching;
                if (!_searching) _searchQuery = '';
              }),
            ),
            IconButton(
              tooltip: 'Add Vendor',
              icon: const Icon(Icons.add),
              onPressed: () => _edit(),
            ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _rows.isEmpty
                ? const Center(child: Text('No vendors added yet'))
                : _filteredRows.isEmpty
                    ? const Center(child: Text('No matching vendors'))
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                        itemCount: _filteredRows.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 9),
                        itemBuilder: (context, index) {
                          final row = _filteredRows[index];
                          final colors = Theme.of(context).colorScheme;
                          return Card(
                            margin: EdgeInsets.zero,
                            clipBehavior: Clip.antiAlias,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(14, 13, 10, 13),
                              child: Row(
                                children: [
                                  Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(
                                      color: colors.primaryContainer,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(Icons.storefront_outlined, color: colors.primary),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text.rich(
                                          TextSpan(
                                            children: [
                                              TextSpan(
                                                text: row['vendor_name']?.toString() ?? '',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              TextSpan(
                                                text: ' (${(row['is_active'] as int? ?? 1) == 1 ? 'Active' : 'Inactive'})',
                                              ),
                                            ],
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${row['province_code']}-${row['city_code']} • ${row['city']}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      SizedBox(
                                        width: 36,
                                        height: 30,
                                        child: Transform.scale(
                                          scale: 0.72,
                                          child: Switch(
                                            value: (row['is_active'] as int? ?? 1) == 1,
                                            onChanged: (value) => _setVendorActive(row, value),
                                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                          ),
                                        ),
                                      ),
                                      SizedBox(
                                        width: 36,
                                        height: 36,
                                        child: CompactAnchoredPopupMenuButton<String>(
                                          tooltip: 'More options',
                                          icon: const Icon(Icons.more_vert),
                                          items: [
                                            const DropdownMenuItem<String>(
                                              value: 'edit',
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(Icons.edit_outlined, size: 20),
                                                  SizedBox(width: 12),
                                                  Text('Edit'),
                                                ],
                                              ),
                                            ),
                                            const DropdownMenuItem<String>(
                                              value: 'delete',
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(Icons.delete_outline, size: 20),
                                                  SizedBox(width: 12),
                                                  Text('Delete'),
                                                ],
                                              ),
                                            ),
                                          ],
                                          onSelected: (value) {
                                            if (value == 'edit') {
                                              _edit(existing: row);
                                            } else if (value == 'delete') {
                                              _delete(row);
                                            }
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
      );
}

/// Agreement dropdown that keeps the established custom menu layout while
/// inheriting the same native Material dropdown typography as Stage 2.
class CompactDropdownButtonFormField<T> extends StatelessWidget {
  const CompactDropdownButtonFormField({
    super.key,
    required this.items,
    required this.onChanged,
    this.value,
    this.decoration = const InputDecoration(),
    this.hint,
  });

  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final T? value;
  final InputDecoration decoration;
  final Widget? hint;

  Future<void> _openMenu({
    required BuildContext context,
    required Rect fieldRect,
    required double overlayHeight,
    required double maxMenuHeight,
    required bool openAbove,
    required double menuHeight,
    required double menuWidth,
    required ColorScheme colors,
    required TextStyle nativeTextStyle,
  }) async {
    if (items.isEmpty || onChanged == null) return;
    final selectedValue = await Navigator.of(context).push<T>(
      _AnchoredDropdownMenuRoute<T>(
        items: items,
        selectedValue: value,
        fieldRect: fieldRect,
        overlayHeight: overlayHeight,
        maxMenuHeight: maxMenuHeight,
        menuHeight: menuHeight,
        menuWidth: menuWidth,
        openAbove: openAbove,
        colors: colors,
        textStyle: nativeTextStyle,
        barrierLabel: MaterialLocalizations.of(context).menuDismissLabel,
      ),
    );
    if (selectedValue != null) onChanged?.call(selectedValue);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        DropdownMenuItem<T>? selected;
        for (final item in items) {
          if (item.value == value) {
            selected = item;
            break;
          }
        }

        const itemHeight = 42.0;
        const menuVerticalPadding = 8.0;
        const screenHeightFraction = .65;
        const screenEdgeGap = 8.0;
        final navigator = Navigator.of(context);
        final overlayBox =
            navigator.overlay?.context.findRenderObject() as RenderBox?;
        final fieldBox = context.findRenderObject() as RenderBox?;
        final overlayHeight =
            overlayBox?.size.height ?? MediaQuery.sizeOf(context).height;

        var fieldRect = Rect.fromLTWH(
          0,
          0,
          constraints.maxWidth,
          48,
        );
        if (fieldBox != null &&
            overlayBox != null &&
            fieldBox.hasSize &&
            overlayBox.hasSize) {
          final topLeft =
              fieldBox.localToGlobal(Offset.zero, ancestor: overlayBox);
          fieldRect = topLeft & fieldBox.size;
        }

        final availableAbove = (fieldRect.top - screenEdgeGap)
            .clamp(0.0, overlayHeight)
            .toDouble();
        final availableBelow = (overlayHeight -
                fieldRect.bottom -
                screenEdgeGap)
            .clamp(0.0, overlayHeight)
            .toDouble();
        final desiredMenuHeight = math.min(
          items.length * itemHeight + menuVerticalPadding,
          overlayHeight * screenHeightFraction,
        );

        // Keep lower-screen fields opening upward even when there is
        // technically enough room below. Upper-screen fields open downward;
        // if space is constrained, prefer the side with more room.
        final isInLowerScreenHalf = fieldRect.center.dy >= overlayHeight / 2;
        final openAbove = availableAbove > 0 &&
            (isInLowerScreenHalf ||
                (availableBelow < desiredMenuHeight &&
                    availableAbove > availableBelow));
        final availableOnChosenSide =
            openAbove ? availableAbove : availableBelow;
        final maxMenuHeight = math.min(
          overlayHeight * screenHeightFraction,
          math.max(0.0, availableOnChosenSide),
        );
        final menuHeight = math.min(desiredMenuHeight, maxMenuHeight);
        final colors = Theme.of(context).colorScheme;
        final nativeTextStyle =
            Theme.of(context).textTheme.titleMedium ?? const TextStyle();

        return Semantics(
          button: true,
          enabled: onChanged != null,
          child: InkWell(
            onTap: onChanged == null
                ? null
                : () => _openMenu(
                      context: context,
                      fieldRect: fieldRect,
                      overlayHeight: overlayHeight,
                      maxMenuHeight: maxMenuHeight,
                      openAbove: openAbove,
                      menuHeight: menuHeight,
                      menuWidth: fieldRect.width,
                      colors: colors,
                      nativeTextStyle: nativeTextStyle,
                    ),
            child: InputDecorator(
              decoration: decoration.copyWith(
                enabled: onChanged != null,
                suffixIcon: const Icon(Icons.arrow_drop_down),
              ),
              isEmpty: selected == null,
              child: DefaultTextStyle.merge(
                // Same native Material text style as Stage 2.
                style: nativeTextStyle,
                child: selected?.child ?? hint ?? const SizedBox.shrink(),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Compact anchored overflow menu using the same placement and animation
/// behavior as Agreement dropdowns.
class CompactAnchoredPopupMenuButton<T> extends StatelessWidget {
  const CompactAnchoredPopupMenuButton({
    super.key,
    required this.items,
    required this.onSelected,
    required this.icon,
    this.tooltip,
  });

  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T> onSelected;
  final Widget icon;
  final String? tooltip;

  Future<void> _openMenu(BuildContext context, Rect fieldRect) async {
    if (items.isEmpty) return;
    const itemHeight = 42.0;
    const menuVerticalPadding = 8.0;
    const screenEdgeGap = 8.0;
    const menuWidth = 160.0;

    final navigator = Navigator.of(context);
    final overlayBox =
        navigator.overlay?.context.findRenderObject() as RenderBox?;
    final overlayHeight =
        overlayBox?.size.height ?? MediaQuery.sizeOf(context).height;
    final availableAbove = (fieldRect.top - screenEdgeGap)
        .clamp(0.0, overlayHeight)
        .toDouble();
    final availableBelow = (overlayHeight - fieldRect.bottom - screenEdgeGap)
        .clamp(0.0, overlayHeight)
        .toDouble();
    final desiredMenuHeight = math.min(
      items.length * itemHeight + menuVerticalPadding,
      overlayHeight * .65,
    );

    // Match Agreement: lower-screen anchors open upward.
    final isInLowerScreenHalf = fieldRect.center.dy >= overlayHeight / 2;
    final openAbove = availableAbove > 0 &&
        (isInLowerScreenHalf ||
            (availableBelow < desiredMenuHeight &&
                availableAbove > availableBelow));
    final availableOnChosenSide =
        openAbove ? availableAbove : availableBelow;
    final maxMenuHeight = math.min(
      overlayHeight * .65,
      math.max(0.0, availableOnChosenSide),
    );
    final menuHeight = math.min(desiredMenuHeight, maxMenuHeight);
    final colors = Theme.of(context).colorScheme;
    final textStyle =
        Theme.of(context).textTheme.titleMedium ?? const TextStyle();

    await navigator.push<T>(
      _AnchoredDropdownMenuRoute<T>(
        items: items,
        selectedValue: null,
        fieldRect: fieldRect,
        overlayHeight: overlayHeight,
        maxMenuHeight: maxMenuHeight,
        menuHeight: menuHeight,
        menuWidth: menuWidth,
        openAbove: openAbove,
        colors: colors,
        textStyle: textStyle,
        barrierLabel: MaterialLocalizations.of(context).menuDismissLabel,
        alignRight: true,
      ),
    ).then((value) {
      if (value != null) onSelected(value);
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final overlayBox =
            Navigator.of(context).overlay?.context.findRenderObject() as RenderBox?;
        final fieldBox = context.findRenderObject() as RenderBox?;
        var fieldRect = Rect.fromLTWH(0, 0, constraints.maxWidth, 36);
        if (fieldBox != null &&
            overlayBox != null &&
            fieldBox.hasSize &&
            overlayBox.hasSize) {
          final topLeft =
              fieldBox.localToGlobal(Offset.zero, ancestor: overlayBox);
          fieldRect = topLeft & fieldBox.size;
        }

        return Tooltip(
          message: tooltip ?? '',
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => _openMenu(context, fieldRect),
            child: SizedBox(
              width: 36,
              height: 36,
              child: Center(child: icon),
            ),
          ),
        );
      },
    );
  }
}

/// Popup route with an anchored size transition. When the menu opens above
/// its field, the bottom edge stays anchored beside the field and the menu
/// expands upward instead of growing down from its top edge.
class _AnchoredDropdownMenuRoute<T> extends PopupRoute<T> {
  _AnchoredDropdownMenuRoute({
    required this.items,
    required this.selectedValue,
    required this.fieldRect,
    required this.overlayHeight,
    required this.maxMenuHeight,
    required this.menuHeight,
    required this.menuWidth,
    required this.openAbove,
    required this.colors,
    required this.textStyle,
    required this.barrierLabel,
    this.alignRight = false,
  });

  final List<DropdownMenuItem<T>> items;
  final T? selectedValue;
  final Rect fieldRect;
  final double overlayHeight;
  final double maxMenuHeight;
  final double menuHeight;
  final double menuWidth;
  final bool openAbove;
  final ColorScheme colors;
  final TextStyle textStyle;
  final bool alignRight;

  @override
  final String barrierLabel;

  @override
  bool get barrierDismissible => true;

  @override
  Color? get barrierColor => null;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 220);

  @override
  Duration get reverseTransitionDuration =>
      const Duration(milliseconds: 160);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    const screenEdgeGap = 8.0;
    // fieldRect is measured in Navigator-overlay coordinates, so use that
    // same overlay's width when clamping the popup horizontally. MediaQuery
    // width can differ from the overlay width and cause a small sideways shift.
    final overlayBox =
        Navigator.of(context).overlay?.context.findRenderObject() as RenderBox?;
    final overlayWidth =
        overlayBox?.size.width ?? MediaQuery.sizeOf(context).width;
    final requestedLeft =
        alignRight ? fieldRect.right - menuWidth : fieldRect.left;
    final left = requestedLeft
        .clamp(0.0, math.max(0.0, overlayWidth - menuWidth))
        .toDouble();
    final top = (openAbove
            ? math.max(0.0, fieldRect.top - menuHeight - screenEdgeGap)
            : fieldRect.bottom)
        .toDouble();
    final routeAnimation = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );

    final menu = Material(
      color: colors.surface,
      elevation: 8,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: .8)),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: menuWidth,
          maxWidth: menuWidth,
          maxHeight: maxMenuHeight,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: items.map((item) {
              final isSelected = item.value == selectedValue;
              return InkWell(
                onTap: item.enabled
                    ? () => Navigator.of(context).pop<T>(item.value)
                    : null,
                child: SizedBox(
                  height: 42,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: DefaultTextStyle.merge(
                        // No forced font size or weight: inherit native theme.
                        style: textStyle.copyWith(
                          color: isSelected
                              ? colors.primary
                              : colors.onSurface,
                        ),
                        child: item.child,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );

    return Stack(
      children: [
        Positioned(
          left: left,
          top: top,
          width: menuWidth,
          child: FadeTransition(
            opacity: routeAnimation,
            child: SizeTransition(
              sizeFactor: routeAnimation,
              axis: Axis.vertical,
              // Positive alignment anchors the bottom edge for upward growth.
              axisAlignment: openAbove ? 1.0 : -1.0,
              child: menu,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => child;
}
