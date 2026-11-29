import 'package:flutter/material.dart';

class StudioCatalogueNavItem {
  const StudioCatalogueNavItem({required this.label, required this.icon});
  final String label;
  final IconData icon;
}

class StudioCatalogueNavigation extends StatelessWidget {
  const StudioCatalogueNavigation({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    required this.onPlus,
  });

  final List<StudioCatalogueNavItem> items;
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
