import 'package:flutter/material.dart';

class StudioNavItem {
  const StudioNavItem({required this.label, required this.icon});
  final String label;
  final IconData icon;
}

class StudioFinanceStyleNavigation extends StatelessWidget {
  const StudioFinanceStyleNavigation({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    required this.onPlus,
  });

  final List<StudioNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onPlus;

  @override
  Widget build(BuildContext context) {
    final leftCount = items.length ~/ 2;
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .055),
            blurRadius: 14,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 66,
          child: Row(children: [
            for (var i = 0; i < leftCount; i++)
              Expanded(child: _item(context, i)),
            Expanded(
              child: InkWell(
                onTap: onPlus,
                borderRadius: BorderRadius.circular(18),
                child: Center(
                  child: Container(
                    width: 43,
                    height: 43,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary,
                      borderRadius: BorderRadius.circular(15),
                      boxShadow: [
                        BoxShadow(
                          color: Theme.of(context).colorScheme.primary.withValues(alpha: .22),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Icon(Icons.add_rounded,
                      color: Theme.of(context).colorScheme.onPrimary, size: 29),
                  ),
                ),
              ),
            ),
            for (var i = leftCount; i < items.length; i++)
              Expanded(child: _item(context, i)),
          ]),
        ),
      ),
    );
  }

  Widget _item(BuildContext context, int index) {
    final selected = selectedIndex == index;
    final item = items[index];
    final color = selected
        ? Theme.of(context).colorScheme.primary
        : Theme.of(context).hintColor;
    return InkWell(
      onTap: () => onSelected(index),
      child: SizedBox(
        height: 66,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(item.icon, size: 22, color: color),
          const SizedBox(height: 2),
          SizedBox(
            height: 14,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(item.label, maxLines: 1, softWrap: false,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: color)),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class StudioPlusAction {
  const StudioPlusAction({
    required this.label,
    required this.icon,
    this.formBuilder,
    this.onTap,
  }) : assert(formBuilder != null || onTap != null);

  final String label;
  final IconData icon;
  final WidgetBuilder? formBuilder;

  /// Kept temporarily for existing callers while their forms are migrated.
  final VoidCallback? onTap;
}

Future<void> showStudioPlusSheet({
  required BuildContext context,
  required String title,
  required List<StudioPlusAction> actions,
  int initialIndex = 0,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => _StudioPlusActionSheet(
      title: title,
      actions: actions,
      initialIndex: initialIndex,
    ),
  );
}

class _StudioPlusActionSheet extends StatefulWidget {
  const _StudioPlusActionSheet({
    required this.title,
    required this.actions,
    required this.initialIndex,
  });

  final String title;
  final List<StudioPlusAction> actions;
  final int initialIndex;

  @override
  State<_StudioPlusActionSheet> createState() => _StudioPlusActionSheetState();
}

class _StudioPlusActionSheetState extends State<_StudioPlusActionSheet> {
  late int _selectedIndex;

  @override
  void initState() {
    super.initState();
    _selectedIndex = widget.initialIndex.clamp(0, widget.actions.length - 1);
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final keyboardHeight = MediaQuery.viewInsetsOf(context).bottom;
    final maxHeight = keyboardHeight > 0
        ? (screenHeight - keyboardHeight).clamp(0.0, screenHeight) * .95
        : screenHeight * .88;
    final selected = widget.actions[_selectedIndex];

    // Legacy actions are routed only during the migration of their form
    // implementations. New callers render the form directly in this sheet.
    if (selected.formBuilder == null) {
      return _buildLegacyAction(context, selected, maxHeight);
    }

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
                          widget.title,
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
                const SizedBox(height: 8),
                Expanded(
                  child: KeyedSubtree(
                    key: ValueKey(selected.label),
                    child: selected.formBuilder!(context),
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
      padding: const EdgeInsets.only(right: 2),
      child: SizedBox(
        width: 50,
        child: InkWell(
          onTap: () {
            if (action.formBuilder != null) {
              setState(() => _selectedIndex = index);
            } else {
              final callback = action.onTap;
              Navigator.pop(context);
              WidgetsBinding.instance.addPostFrameCallback((_) => callback?.call());
            }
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

  Widget _buildLegacyAction(BuildContext context, StudioPlusAction action, double maxHeight) {
    return SafeArea(
      top: false,
      child: Container(
        constraints: BoxConstraints(maxHeight: maxHeight),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(child: Container(width: 38, height: 4,
              decoration: BoxDecoration(color: Theme.of(context).dividerColor,
                borderRadius: BorderRadius.circular(10)))),
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 10, 0, 12),
              child: Row(children: [
                Expanded(child: Text(widget.title,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800))),
                IconButton(onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded), visualDensity: VisualDensity.compact),
              ]),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (var i = 0; i < widget.actions.length; i++) ...[
                  if (i > 0) const SizedBox(width: 4),
                  SizedBox(width: 58, child: InkWell(
                    onTap: () {
                      final callback = widget.actions[i].onTap;
                      Navigator.pop(context);
                      WidgetsBinding.instance.addPostFrameCallback((_) => callback?.call());
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Container(height: 48,
                      padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 2),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                      ),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(widget.actions[i].icon, size: 21, color: Theme.of(context).hintColor),
                        const SizedBox(height: 1),
                        Text(widget.actions[i].label, maxLines: 1, softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800,
                            color: Theme.of(context).hintColor)),
                      ]),
                    ),
                  )),
                ],
              ]),
            ),
          ],
        ),
      ),
    );
  }
}
