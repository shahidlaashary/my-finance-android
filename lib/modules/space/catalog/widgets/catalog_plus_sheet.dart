import 'package:flutter/material.dart' hide BottomSheet;
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';

class CatalogPlusAction {
  const CatalogPlusAction({
    required this.label,
    required this.icon,
    required this.formBuilder,
    this.title,
  });

  final String label;
  final IconData icon;
  final WidgetBuilder formBuilder;
  final String? title;
}

Future<void> showCatalogPlusSheet({
  required BuildContext context,
  required String title,
  required List<CatalogPlusAction> actions,
  int initialIndex = 0,
}) async {
  await BottomSheet.show<void>(
      context: context,
      useSharedSurface: true,
    useRootNavigator: true,
    showDragHandle: true,
    builder: (sheetContext) => _CatalogPlusSheet(
      title: title,
      actions: actions,
      initialIndex: initialIndex,
    ),
  );
}

class _CatalogPlusSheet extends StatefulWidget {
  const _CatalogPlusSheet({
    required this.title,
    required this.actions,
    required this.initialIndex,
  });

  final String title;
  final List<CatalogPlusAction> actions;
  final int initialIndex;

  @override
  State<_CatalogPlusSheet> createState() => _CatalogPlusSheetState();
}

class _CatalogPlusSheetState extends State<_CatalogPlusSheet> {
  late int _selectedIndex;

  @override
  void initState() {
    super.initState();
    _selectedIndex = widget.initialIndex.clamp(0, widget.actions.length - 1).toInt();
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.actions[_selectedIndex];

    return Column(
      children: [
        BottomSheet.header(
          title: selected.title ?? widget.title,
          onClose: () => Navigator.pop(context),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 0),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < widget.actions.length; i++)
                  _actionTab(context, i),
              ],
            ),
          ),
        ),
        const SizedBox(height: 5),
        Expanded(
          child: KeyedSubtree(
            key: ValueKey(selected.label),
            child: selected.formBuilder(context),
          ),
        ),
      ],
    );
  }

  Widget _actionTab(BuildContext context, int index) {
    final action = widget.actions[index];
    final selected = index == _selectedIndex;
    final color = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: SizedBox(
        width: ((MediaQuery.sizeOf(context).width - 32 - (widget.actions.length * 4)) / widget.actions.length).clamp(52.0, 120.0),
        child: InkWell(
          onTap: () {
            setState(() => _selectedIndex = index);
          },
          borderRadius: BorderRadius.circular(12),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            height: 42,
            padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 1),
            decoration: BoxDecoration(
              color: selected
                  ? color.withValues(alpha: .11)
                  : Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected ? color : Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(action.icon, size: 19, color: selected ? color : Theme.of(context).hintColor),
                const SizedBox(height: 1),
                Text(
                  action.label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: selected ? color : Theme.of(context).hintColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
