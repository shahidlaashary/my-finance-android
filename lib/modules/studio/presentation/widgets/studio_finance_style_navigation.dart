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
  const StudioPlusAction({required this.label, required this.icon, required this.onTap});
  final String label;
  final IconData icon;
  final VoidCallback onTap;
}

Future<void> showStudioPlusSheet({
  required BuildContext context,
  required String title,
  required List<StudioPlusAction> actions,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(sheetContext).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Center(child: Container(width: 38, height: 4,
              decoration: BoxDecoration(color: Theme.of(sheetContext).dividerColor,
                borderRadius: BorderRadius.circular(10)))),
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 10, 0, 12),
              child: Row(children: [
                Expanded(child: Text(title, style: Theme.of(sheetContext).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800))),
                IconButton(onPressed: () => Navigator.pop(sheetContext),
                  icon: const Icon(Icons.close_rounded), visualDensity: VisualDensity.compact),
              ]),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (var i = 0; i < actions.length; i++) ...[
                  if (i > 0) const SizedBox(width: 4),
                  SizedBox(
                    width: 58,
                    child: InkWell(
                      onTap: () {
                        final action = actions[i];
                        Navigator.pop(sheetContext);
                        WidgetsBinding.instance.addPostFrameCallback((_) => action.onTap());
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        height: 48,
                        padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 2),
                        decoration: BoxDecoration(
                          color: Theme.of(sheetContext).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Theme.of(sheetContext).colorScheme.outlineVariant),
                        ),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(actions[i].icon, size: 21, color: Theme.of(sheetContext).hintColor),
                          const SizedBox(height: 1),
                          Text(actions[i].label, maxLines: 1, softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800,
                              color: Theme.of(sheetContext).hintColor)),
                        ]),
                      ),
                    ),
                  ),
                ],
              ]),
            ),
          ]),
        ),
      ),
    ),
  );
}
