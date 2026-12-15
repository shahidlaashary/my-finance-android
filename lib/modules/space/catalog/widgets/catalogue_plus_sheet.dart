import 'package:flutter/material.dart';

class CataloguePlusAction {
  const CataloguePlusAction({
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

Future<void> showCataloguePlusSheet({
  required BuildContext context,
  required String title,
  required List<CataloguePlusAction> actions,
  int initialIndex = 0,
}) async {
  await showModalBottomSheet<void>(
    context: context,
      useRootNavigator: true,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => _CataloguePlusSheet(
      title: title,
      actions: actions,
      initialIndex: initialIndex,
    ),
  );
}

class _CataloguePlusSheet extends StatefulWidget {
  const _CataloguePlusSheet({
    required this.title,
    required this.actions,
    required this.initialIndex,
  });

  final String title;
  final List<CataloguePlusAction> actions;
  final int initialIndex;

  @override
  State<_CataloguePlusSheet> createState() => _CataloguePlusSheetState();
}

class _CataloguePlusSheetState extends State<_CataloguePlusSheet> {
  late int _selectedIndex;

  @override
  void initState() {
    super.initState();
    _selectedIndex = widget.initialIndex.clamp(0, widget.actions.length - 1).toInt();
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final keyboardHeight = MediaQuery.viewInsetsOf(context).bottom;
    final maxHeight = keyboardHeight > 0
        ? (screenHeight - keyboardHeight).clamp(0.0, screenHeight).toDouble() * .77
        : screenHeight * .70;
    final selected = widget.actions[_selectedIndex];

    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      padding: EdgeInsets.only(bottom: keyboardHeight),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Container(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            ),
            child: Column(
              children: [
                const SizedBox(height: 10),
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Theme.of(context).dividerColor,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 5, 12, 5),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          selected.title ?? widget.title,
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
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
            ),
          ),
        ),
      ),
    );
  }

  Widget _actionTab(BuildContext context, int index) {
    final action = widget.actions[index];
    final selected = index == _selectedIndex;
    final color = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: SizedBox(
        width: ((MediaQuery.sizeOf(context).width - 36 - (widget.actions.length * 4)) / widget.actions.length).clamp(52.0, 120.0),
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
