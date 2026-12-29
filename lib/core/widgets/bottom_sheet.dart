import 'package:flutter/material.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';

/// Shared configuration for Flutter's native modal bottom sheets.
///
/// All modal bottom sheets use this single app-wide presentation, interaction,
/// sizing, keyboard and surface policy. Forms provide only their own content.
abstract final class BottomSheet {
  static final ValueNotifier<int> _activeSheetCount = ValueNotifier<int>(0);

  /// Shared geometry and decoration for every bottom-sheet form field.
  static const double sheetRadius = 24;
  static const double maxHeightFactor = .70;
  static const double keyboardMaxHeightFactor = .80;
  static const double fieldHeight = 48;
  static const double fieldVerticalGap = 10;
  static const double fieldHorizontalGap = 10;
  static const double fieldRadius = 6;
  static const EdgeInsets fieldContentPadding = EdgeInsets.symmetric(
    horizontal: 12,
    vertical: 8,
  );
  static const BoxConstraints fieldConstraints =
      BoxConstraints.tightFor(height: fieldHeight);
  static const BoxConstraints fieldMultilineConstraints =
      BoxConstraints(minHeight: fieldHeight);
  static const BoxConstraints fieldPrefixIconConstraints =
      BoxConstraints.tightFor(width: 40, height: fieldHeight);
  static const BoxConstraints fieldSuffixIconConstraints =
      BoxConstraints.tightFor(width: 40, height: fieldHeight);

  static OutlineInputBorder fieldBorder(Color color, {double width = 1}) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(fieldRadius),
        borderSide: BorderSide(color: color, width: width),
      );

  /// Applies the shared geometry and border styling to a field while
  /// retaining its label, hint, icons, fill and validation presentation.
  static InputDecoration fieldDecoration(
    BuildContext context,
    InputDecoration decoration, {
    bool multiline = false,
  }) {
    final colors = Theme.of(context).colorScheme;
    return decoration.copyWith(
      constraints: multiline ? fieldMultilineConstraints : fieldConstraints,
      isDense: true,
      contentPadding: fieldContentPadding,
      prefixIconConstraints: fieldPrefixIconConstraints,
      suffixIconConstraints: fieldSuffixIconConstraints,
      errorStyle: const TextStyle(height: 0, fontSize: 0),
      border: fieldBorder(colors.outline),
      enabledBorder: fieldBorder(colors.outline),
      focusedBorder: fieldBorder(colors.primary),
      disabledBorder: fieldBorder(colors.outline),
      errorBorder: fieldBorder(colors.error),
      focusedErrorBorder: fieldBorder(colors.error),
    );
  }

  /// Common Material input decoration defaults; field labels and affordances
  /// remain specific to each field.
  static InputDecorationThemeData fieldDecorationTheme(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return theme.inputDecorationTheme.copyWith(
      constraints: fieldConstraints,
      isDense: true,
      contentPadding: fieldContentPadding,
      prefixIconConstraints: fieldPrefixIconConstraints,
      suffixIconConstraints: fieldSuffixIconConstraints,
      errorStyle: const TextStyle(height: 0, fontSize: 0),
      border: fieldBorder(colors.outline),
      enabledBorder: fieldBorder(colors.outline),
      focusedBorder: fieldBorder(colors.primary),
      disabledBorder: fieldBorder(colors.outline),
      errorBorder: fieldBorder(colors.error),
      focusedErrorBorder: fieldBorder(colors.error),
    );
  }

  static Future<T?> show<T>({
    required BuildContext context,
    required WidgetBuilder builder,
    String? title,
    VoidCallback? onClose,
    Widget? leading,
    List<Widget>? headerActions,
    bool showDragHandle = false,
    Color? backgroundColor,
    Color? barrierColor,
    double? elevation,
    ShapeBorder? shape,
    Clip? clipBehavior,
    BoxConstraints? constraints,
    String? barrierLabel,
    bool useSharedSurface = true,
    bool isScrollControlled = true,
    bool useSafeArea = true,
    bool isDismissible = true,
    bool enableDrag = true,
    bool useRootNavigator = true,
  }) async {
    _activeSheetCount.value++;
    try {
      return await showModalBottomSheet<T>(
      context: context,
      // The app-wide policy is authoritative; legacy per-call arguments are
      // retained temporarily for source compatibility but cannot alter a sheet.
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      elevation: 3,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(sheetRadius)),
      ),
      clipBehavior: Clip.antiAlias,
      isDismissible: true,
      enableDrag: true,
      showDragHandle: false,
      builder: (sheetContext) {
        // Keep the underlying page's MediaQuery free of keyboard insets.
        // Restore the real insets only inside this modal sheet so its content
        // can resize and scroll independently of the background page.
        final media = MediaQuery.of(sheetContext);
        final actualViewInsets = _BottomSheetKeyboardData.of(sheetContext);
        final screenHeight = media.size.height;
        final keyboardHeight = actualViewInsets.bottom;
        final keyboardIsOpen = keyboardHeight > 0;
        final availableHeight = (screenHeight - keyboardHeight)
            .clamp(220.0, screenHeight)
            .toDouble();
        final maxHeight = keyboardIsOpen
            ? availableHeight * AppBottomSheet.keyboardMaxHeightFactor
            : screenHeight * AppBottomSheet.maxHeightFactor;

        Widget content = builder(sheetContext);
        if (title != null) {
          content = Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildHeader(
                title: title,
                onClose: onClose ?? () => Navigator.of(sheetContext).pop(),
                leading: leading,
                actions: headerActions,
                showDragHandle: showDragHandle,
              ),
              Flexible(fit: FlexFit.loose, child: content),
            ],
          );
        }
        content = Theme(
          data: Theme.of(sheetContext).copyWith(
            inputDecorationTheme: fieldDecorationTheme(sheetContext),
          ),
          child: content,
        );
        content = ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: content,
        );

        content = Container(
          decoration: BoxDecoration(
            color: Theme.of(sheetContext).colorScheme.surface,
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(sheetRadius),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: content,
        );

        return MediaQuery(
          data: media.copyWith(viewInsets: actualViewInsets),
          child: AnimatedPadding(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            padding: EdgeInsets.only(bottom: keyboardHeight),
            child: _BottomSheetKeyboardScrollScope(
              child: SafeArea(
                top: false,
                child: content,
              ),
            ),
          ),
        );
      },
      );
    } finally {
      _activeSheetCount.value =
          (_activeSheetCount.value - 1).clamp(0, 1000).toInt();
    }
  }


  /// Opens a shared tabbed sheet for module-provided forms.
  static Future<T?> tabbed<T>({
    required BuildContext context,
    required String title,
    required List<AppBottomSheetTab> tabs,
    int initialIndex = 0,
    bool scrollableTabs = false,
    bool equalTabWidths = true,
    bool useRootNavigator = true,
  }) {
    if (tabs.isEmpty) {
      throw ArgumentError.value(tabs, 'tabs', 'At least one tab is required.');
    }
    return show<T>(
      context: context,
      title: null,
      useSharedSurface: true,
      useRootNavigator: useRootNavigator,
      builder: (_) => _AppBottomSheetTabbedContent(
        title: title,
        tabs: tabs,
        initialIndex: initialIndex,
        scrollableTabs: scrollableTabs,
        equalTabWidths: equalTabWidths,
      ),
    );
  }

  /// Standard app-wide sheet header.
  /// Temporary compatibility facade; migrate call sites to the built-in title.
  @Deprecated('Pass title to BottomSheet.show instead.')
  static Widget header({
    Key? key,
    required String title,
    required VoidCallback? onClose,
    Widget? leading,
    List<Widget>? actions,
    String closeTooltip = 'Close',
    bool showDragHandle = false,
  }) => _buildHeader(
    key: key,
    title: title,
    onClose: onClose,
    leading: leading,
    actions: actions,
    closeTooltip: closeTooltip,
    showDragHandle: showDragHandle,
  );

  static Widget _buildHeader({
    Key? key,
    required String title,
    required VoidCallback? onClose,
    Widget? leading,
    List<Widget>? actions,
    String closeTooltip = 'Close',
    bool showDragHandle = false,
  }) {
    return Builder(
      builder: (context) {
        final theme = Theme.of(context);
        return Container(
          key: key,
          height: 48,
          padding: const EdgeInsets.fromLTRB(
            AppPagePadding.defaultHorizontal,
            0,
            8,
            0,
          ),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: theme.dividerColor, width: 1),
            ),
          ),
          child: Stack(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (leading != null) ...[leading, const SizedBox(width: 4)],
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  if (actions != null) ...actions,
                  IconButton(
                    tooltip: closeTooltip,
                    onPressed: onClose,
                    visualDensity: VisualDensity.compact,
                    constraints:
                        const BoxConstraints.tightFor(width: 30, height: 30),
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.close_rounded, size: 24),
                  ),
                ],
              ),
              if (showDragHandle)
                Positioned(
                  top: 6,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: Center(
                      child: Container(
                        width: 36,
                        height: 2,
                        decoration: BoxDecoration(
                          color: theme.dividerColor,
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}


/// Backward-compatible alias while existing call sites are migrated.
typedef AppBottomSheet = BottomSheet;

/// Keeps the page behind an open modal sheet from reacting to keyboard insets,
/// while forwarding the real keyboard insets to the sheet content itself.
class BottomSheetKeyboardScope extends StatelessWidget {
  const BottomSheetKeyboardScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return _BottomSheetKeyboardData(
      viewInsets: media.viewInsets,
      child: ValueListenableBuilder<int>(
        valueListenable: BottomSheet._activeSheetCount,
        child: child,
        builder: (context, activeCount, child) {
          if (activeCount == 0) return child!;
          return MediaQuery(
            data: media.copyWith(viewInsets: EdgeInsets.zero),
            child: child!,
          );
        },
      ),
    );
  }
}

class _BottomSheetKeyboardData extends InheritedWidget {
  const _BottomSheetKeyboardData({
    required this.viewInsets,
    required super.child,
  });

  final EdgeInsets viewInsets;

  static EdgeInsets of(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<_BottomSheetKeyboardData>()
            ?.viewInsets ??
        MediaQuery.of(context).viewInsets;
  }

  @override
  bool updateShouldNotify(_BottomSheetKeyboardData oldWidget) =>
      viewInsets != oldWidget.viewInsets;
}


/// Provides one scroll controller to every vertical scrollable inside a
/// shared sheet. When the keyboard opens, the shared controller moves the
/// form to its end so bottom actions (including Save) can remain reachable.
class _BottomSheetKeyboardScrollScope extends StatefulWidget {
  const _BottomSheetKeyboardScrollScope({required this.child});

  final Widget child;

  @override
  State<_BottomSheetKeyboardScrollScope> createState() =>
      _BottomSheetKeyboardScrollScopeState();
}

class _BottomSheetKeyboardScrollScopeState
    extends State<_BottomSheetKeyboardScrollScope> {
  final ScrollController _controller = ScrollController();
  bool _keyboardWasOpen = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final keyboardIsOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final keyboardJustOpened = !_keyboardWasOpen && keyboardIsOpen;
    _keyboardWasOpen = keyboardIsOpen;
    if (!keyboardJustOpened) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_controller.hasClients) return;
      for (final position in _controller.positions.toList()) {
        if (!position.hasContentDimensions) continue;
        final target = position.maxScrollExtent;
        if (target <= position.pixels) continue;
        position.animateTo(
          target,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification is ScrollUpdateNotification &&
              notification.dragDetails != null &&
              MediaQuery.viewInsetsOf(context).bottom > 0) {
            FocusManager.instance.primaryFocus?.unfocus();
          }
          return false;
        },
        child: PrimaryScrollController(
          controller: _controller,
          child: widget.child,
        ),
      );
}

/// Scrollable bottom-sheet form content that brings its final actions into view
/// when the keyboard opens. The modal route remains responsible for moving the
/// sheet above the keyboard; this widget only adjusts the form scroll offset.
class AppBottomSheetScrollView extends StatefulWidget {
  const AppBottomSheetScrollView({
    super.key,
    required this.child,
    this.padding,
    this.physics,
    this.primary = false,
    this.keyboardDismissBehavior = ScrollViewKeyboardDismissBehavior.manual,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final ScrollPhysics? physics;
  final bool primary;
  final ScrollViewKeyboardDismissBehavior keyboardDismissBehavior;

  @override
  State<AppBottomSheetScrollView> createState() =>
      _AppBottomSheetScrollViewState();
}

class _AppBottomSheetScrollViewState extends State<AppBottomSheetScrollView> {
  final ScrollController _controller = ScrollController();
  bool? _keyboardWasOpen;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final keyboardIsOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final keyboardJustOpened = _keyboardWasOpen == false && keyboardIsOpen;
    _keyboardWasOpen = keyboardIsOpen;
    if (keyboardJustOpened) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_controller.hasClients) return;
        final position = _controller.position;
        if (position.maxScrollExtent <= position.minScrollExtent) return;
        _controller.animateTo(
          position.maxScrollExtent,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOut,
        );
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      controller: _controller,
      primary: widget.primary,
      padding: widget.padding,
      physics: widget.physics,
      keyboardDismissBehavior: widget.keyboardDismissBehavior,
      child: widget.child,
    );
  }
}


/// A tab and its form content for [BottomSheet.tabbed].
class AppBottomSheetTab {
  const AppBottomSheetTab({
    required this.label,
    required this.icon,
    required this.builder,
    this.title,
    this.color,
  });

  final String label;
  final IconData icon;
  final WidgetBuilder builder;
  final String? title;
  final Color? color;
}

class _AppBottomSheetTabbedContent extends StatefulWidget {
  const _AppBottomSheetTabbedContent({
    required this.title,
    required this.tabs,
    required this.initialIndex,
    required this.scrollableTabs,
    required this.equalTabWidths,
  });

  final String title;
  final List<AppBottomSheetTab> tabs;
  final int initialIndex;
  final bool scrollableTabs;
  final bool equalTabWidths;

  @override
  State<_AppBottomSheetTabbedContent> createState() =>
      _AppBottomSheetTabbedContentState();
}

class _AppBottomSheetTabbedContentState
    extends State<_AppBottomSheetTabbedContent> {
  late int selectedIndex;

  @override
  void initState() {
    super.initState();
    selectedIndex = widget.initialIndex.clamp(0, widget.tabs.length - 1).toInt();
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.tabs[selectedIndex];
    return Column(
      children: [
        BottomSheet._buildHeader(
          title: selected.title ?? widget.title,
          onClose: () => Navigator.pop(context),
          showDragHandle: true,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppPagePadding.defaultHorizontal, 8,
            AppPagePadding.defaultHorizontal, 0,
          ),
          child: widget.scrollableTabs
              ? SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (var i = 0; i < widget.tabs.length; i++)
                        _buildTab(context, i, selectedIndex == i),
                    ],
                  ),
                )
              : Row(
                  children: [
                    for (var i = 0; i < widget.tabs.length; i++)
                      Expanded(
                        child: _buildTab(context, i, selectedIndex == i,
                          equalWidth: widget.equalTabWidths),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: KeyedSubtree(
            key: ValueKey(selected.label),
            child: selected.builder(context),
          ),
        ),
      ],
    );
  }

  Widget _buildTab(
    BuildContext context,
    int index,
    bool selected, {
    bool equalWidth = false,
  }) {
    final tab = widget.tabs[index];
    final color = tab.color ?? Theme.of(context).colorScheme.primary;
    final button = InkWell(
      onTap: () => setState(() => selectedIndex = index),
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        height: 38,
        padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 1),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: .11)
              : Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? color : Theme.of(context).colorScheme.outlineVariant,
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Transform.translate(
          offset: const Offset(0, -1.5),
          child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(tab.icon, size: 21, color: selected ? color : Theme.of(context).hintColor),
            const SizedBox(height: 0.5),
            Text(
              tab.label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                color: selected ? color : Theme.of(context).hintColor,
              ),
            ),
          ],
          ),
        ),
      ),
    );
    if (widget.scrollableTabs) {
      return Padding(
        padding: const EdgeInsets.only(right: 4),
        child: SizedBox(width: 88, child: button),
      );
    }
    return Padding(
      padding: EdgeInsets.only(right: index == widget.tabs.length - 1 ? 0 : 4),
      child: button,
    );
  }
}
