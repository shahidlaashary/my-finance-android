import 'package:flutter/material.dart';
import 'package:my_finance/features/search/screens/global_search_screen.dart';
import 'package:my_finance/app/screens/app_modules.dart';
import 'package:my_finance/app/screens/app_settings_screen.dart';
import 'package:my_finance/core/preferences/general_preferences.dart';
import 'package:my_finance/modules/parties/screens/manage_parties_screen.dart';

/// Har main section ke liye mushtarka navigation actions banata hai.
List<Widget> buildSharedAppBarActions(BuildContext context) {
  Widget compactAction({required String tooltip, required VoidCallback onPressed, required Widget icon}) => IconButton(tooltip: tooltip, constraints: const BoxConstraints(minWidth: 40, minHeight: 40), padding: EdgeInsets.zero, visualDensity: const VisualDensity(horizontal: -2, vertical: 0), onPressed: onPressed, icon: icon);

  return [
    compactAction(
      tooltip: 'Global Search',
      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const GlobalSearchScreen())),
      icon: const Icon(Icons.search_rounded),
    ),
    compactAction(
      tooltip: 'Parties',
      onPressed: () async {
        final hideBalances = await GeneralPreferences.instance.hideBalances;
        if (!context.mounted) return;
        await Navigator.push(context, MaterialPageRoute(builder: (_) => ManageParties(hideBalances: hideBalances, onLoanTap: (_) {})));
      },
      icon: const Icon(Icons.people_alt_outlined),
    ),
    compactAction(
      tooltip: 'App Modules',
      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AppModules())),
      icon: const _AppModulesIcon(),
    ),
    compactAction(
      tooltip: 'Settings',
      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AppSettingsScreen())),
      icon: const Icon(Icons.settings_outlined),
    ),
  ];
}

/// App-bar actions retained for the original main navigation sections.
List<Widget> buildMainSectionAppBarActions(BuildContext context) {
  return [
    IconButton(
      tooltip: 'Global Search',
      onPressed: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const GlobalSearchScreen()),
      ),
      icon: const Icon(Icons.search_rounded),
    ),
    IconButton(
      tooltip: 'App Modules',
      onPressed: () => Navigator.pushNamed(context, '/app-modules'),
      icon: const _AppModulesIcon(),
    ),
  ];
}


/// Lucide-style App Modules navigation icon.
class _AppModulesIcon extends StatelessWidget {
  const _AppModulesIcon();

  @override
  Widget build(BuildContext context) {
    final color = IconTheme.of(context).color ??
        Theme.of(context).colorScheme.onSurface;
    return CustomPaint(
      size: const Size(24, 24),
      painter: _AppModulesIconPainter(color),
    );
  }
}

class _AppModulesIconPainter extends CustomPainter {
  const _AppModulesIconPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final topRightOne = Path()
      ..moveTo(14, 3)
      ..cubicTo(14.552, 3, 15, 3.448, 15, 4)
      ..lineTo(15, 9)
      ..cubicTo(15, 9.552, 14.552, 10, 14, 10);
    final topRightTwo = Path()
      ..moveTo(19, 3)
      ..cubicTo(19.552, 3, 20, 3.448, 20, 4)
      ..lineTo(20, 9)
      ..cubicTo(20, 9.552, 19.552, 10, 19, 10);
    final lowerLeft = Path()
      ..moveTo(7, 15)
      ..lineTo(10, 18)
      ..moveTo(7, 21)
      ..lineTo(10, 18)
      ..lineTo(5, 18)
      ..cubicTo(3.895, 18, 3, 17.105, 3, 16)
      ..lineTo(3, 14);

    canvas.drawPath(topRightOne, paint);
    canvas.drawPath(topRightTwo, paint);
    canvas.drawPath(lowerLeft, paint);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(14, 14, 7, 7),
        const Radius.circular(1),
      ),
      paint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(3, 3, 7, 7),
        const Radius.circular(1),
      ),
      paint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AppModulesIconPainter oldDelegate) =>
      oldDelegate.color != color;
}
