import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final mutedStyle = (theme.inputDecorationTheme.labelStyle ?? const TextStyle()).copyWith(color: theme.hintColor);
    final mutedHintStyle = (theme.inputDecorationTheme.hintStyle ?? const TextStyle()).copyWith(color: theme.hintColor);
    return decoration.copyWith(
      labelStyle: (decoration.labelStyle ?? mutedStyle).copyWith(color: theme.hintColor),
      floatingLabelStyle: (decoration.floatingLabelStyle ?? mutedStyle).copyWith(color: theme.hintColor),
      hintStyle: (decoration.hintStyle ?? mutedHintStyle).copyWith(color: theme.hintColor),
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

  /// Builds a validated text field whose error message replaces the
  /// in-field hint without changing the shared 48px field height.
  /// Existing label/floating-label behavior is preserved; only while invalid
  /// is the label forced to its normal floated position and the error shown
  /// using the theme's hint typography.
  static Widget validatedTextFormField({
    required BuildContext context,
    required TextEditingController controller,
    required InputDecoration decoration,
    String? Function(String?)? validator,
    ValueChanged<String>? onChanged,
    FormFieldSetter<String>? onSaved,
    TextInputType? keyboardType,
    TextCapitalization textCapitalization = TextCapitalization.none,
    List<TextInputFormatter>? inputFormatters,
    int? maxLines = 1,
    int? minLines,
    bool enabled = true,
    bool autofocus = false,
    bool readOnly = false,
    bool obscureText = false,
    TextStyle? style,
    TextInputAction? textInputAction,
    GestureTapCallback? onTap,
    AutovalidateMode autovalidateMode = AutovalidateMode.disabled,
    double textLeftShift = 0,
  }) {
    final baseFieldDecoration = BottomSheet.fieldDecoration(
      context,
      decoration,
      multiline: maxLines != null && maxLines > 1,
    );
    final basePadding = baseFieldDecoration.contentPadding as EdgeInsets? ?? fieldContentPadding;
    final shift = textLeftShift.clamp(0.0, basePadding.left);
    final fieldDecoration = shift == 0
        ? baseFieldDecoration
        : baseFieldDecoration.copyWith(
            contentPadding: EdgeInsets.fromLTRB(
              basePadding.left - shift,
              basePadding.top,
              basePadding.right,
              basePadding.bottom,
            ),
          );
    return FormField<String>(
      initialValue: controller.text,
      enabled: enabled,
      validator: (_) => validator?.call(controller.text),
      onSaved: (_) => onSaved?.call(controller.text),
      autovalidateMode: autovalidateMode,
      builder: (fieldState) {
        final errorText = fieldState.errorText;
        final hasError = errorText != null && errorText.isNotEmpty;
        final colors = Theme.of(context).colorScheme;
        final effectiveDecoration = fieldDecoration.copyWith(
          hintText: hasError ? errorText : fieldDecoration.hintText,
          floatingLabelBehavior: hasError
              ? FloatingLabelBehavior.always
              : fieldDecoration.floatingLabelBehavior,
          errorText: null,
          border: hasError ? fieldBorder(colors.error) : fieldDecoration.border,
          enabledBorder: hasError
              ? fieldBorder(colors.error)
              : fieldDecoration.enabledBorder,
          focusedBorder: hasError
              ? fieldBorder(colors.error)
              : fieldDecoration.focusedBorder,
        );
        return TextField(
          controller: controller,
          keyboardType: keyboardType,
          textCapitalization: textCapitalization,
          inputFormatters: inputFormatters,
          maxLines: maxLines,
          minLines: minLines,
          enabled: enabled,
          autofocus: autofocus,
          readOnly: readOnly,
          obscureText: obscureText,
          style: style ?? Theme.of(context).textTheme.bodyLarge?.copyWith(color: colors.onSurfaceVariant),
          textInputAction: textInputAction,
          onTap: onTap,
          decoration: effectiveDecoration,
          onChanged: (value) {
            fieldState.didChange(value);
            if (fieldState.errorText != null) fieldState.validate();
            onChanged?.call(value);
          },
        );
      },
    );
  }

  /// Validated dropdown variant that renders its validation message in the
  /// field's hint position and keeps the shared field height unchanged.
  static Widget validatedDropdownFormField<T>({
    required BuildContext context,
    T? value,
    T? initialValue,
    required List<DropdownMenuItem<T>> items,
    required InputDecoration decoration,
    required ValueChanged<T?>? onChanged,
    String? Function(T?)? validator,
    FormFieldSetter<T>? onSaved,
    Widget? hint,
    bool isExpanded = false,
    bool enabled = true,
    double? menuMaxHeight,
    BorderRadius? borderRadius,
  }) {
    return FormField<T>(
      initialValue: value ?? initialValue,
      enabled: enabled,
      validator: validator,
      onSaved: onSaved,
      builder: (fieldState) {
        final errorText = fieldState.errorText;
        final hasError = errorText != null && errorText.isNotEmpty;
        final colors = Theme.of(context).colorScheme;
        final sharedDecoration = fieldDecoration(context, decoration);
        final effectiveDecoration = sharedDecoration.copyWith(
          hintText: hasError ? errorText : sharedDecoration.hintText,
          floatingLabelBehavior: hasError
              ? FloatingLabelBehavior.always
              : sharedDecoration.floatingLabelBehavior,
          errorText: null,
          border: hasError ? fieldBorder(colors.error) : sharedDecoration.border,
          enabledBorder: hasError
              ? fieldBorder(colors.error)
              : sharedDecoration.enabledBorder,
          focusedBorder: hasError
              ? fieldBorder(colors.error)
              : sharedDecoration.focusedBorder,
        );
        return DropdownButtonFormField<T>(
          value: hasError ? null : fieldState.value,
          items: items,
          isExpanded: isExpanded,
          onChanged: enabled ? (nextValue) {
            fieldState.didChange(nextValue);
            if (fieldState.errorText != null) fieldState.validate();
            onChanged?.call(nextValue);
          } : null,
          menuMaxHeight: menuMaxHeight,
          borderRadius: borderRadius,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: colors.onSurfaceVariant),
          decoration: effectiveDecoration,
          hint: hasError
              ? Text(errorText, style: Theme.of(context).inputDecorationTheme.hintStyle)
              : hint,
        );
      },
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
    Widget? leading,
    VoidCallback? onBack,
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
                leading: leading,
                onBack: onBack,
                onClose: () => Navigator.of(sheetContext).pop(),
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

  static Widget header({
    required BuildContext context,
    required String title,
    Widget? leading,
    VoidCallback? onBack,
  }) => _buildHeader(
        title: title,
        leading: leading,
        onBack: onBack,
        onClose: () => Navigator.of(context).pop(),
      );

  static Widget _buildHeader({
    Key? key,
    required String title,
    required VoidCallback? onClose,
    Widget? leading,
    VoidCallback? onBack,
    String closeTooltip = 'Close',
  }) {
    return Builder(
      builder: (context) {
        final theme = Theme.of(context);
        return Container(
          key: key,
          height: 44,
          padding: const EdgeInsets.fromLTRB(
            AppPagePadding.defaultHorizontal,
            0,
            4,
            0,
          ),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: theme.dividerColor, width: 1.25),
            ),
          ),
          child: Stack(
            children: [
              // Keep the drag handle inside the 44px header rather than in
              // a separate strip above it. Its 6px top inset matches the
              // sheet's top spacing while the title and close action remain
              // vertically centered.
              Positioned(
                top: 6,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    width: 32,
                    height: 3,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.onSurfaceVariant
                          .withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (leading != null && onBack != null)
                    IconButton(
                      tooltip: 'Back',
                      onPressed: onBack,
                      visualDensity: VisualDensity.standard,
                      constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                      padding: EdgeInsets.zero,
                      icon: leading,
                    ),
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
                  IconButton(
                    tooltip: closeTooltip,
                    onPressed: onClose,
                    visualDensity: VisualDensity.standard,
                    constraints:
                        const BoxConstraints.tightFor(width: 24, height: 24),
                    padding: EdgeInsets.zero,
                    icon: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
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

/// Standard form scroll view for shared sheets. It always uses the
/// controller supplied by [BottomSheet.show], so keyboard auto-scroll and
/// drag-to-dismiss behavior are controlled centrally.
class AppBottomSheetScrollView extends StatelessWidget {
  const AppBottomSheetScrollView({
    super.key,
    required this.child,
    this.padding,
    this.physics,
    this.primary = true,
    this.keyboardDismissBehavior = ScrollViewKeyboardDismissBehavior.onDrag,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final ScrollPhysics? physics;

  /// Retained for source compatibility. Shared sheets always use the shared
  /// primary scroll controller, regardless of this legacy value.
  final bool primary;

  /// Retained for source compatibility. Shared sheets always dismiss the
  /// keyboard when the user drags the form.
  final ScrollViewKeyboardDismissBehavior keyboardDismissBehavior;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        primary: true,
        padding: padding,
        physics: physics,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: child,
      );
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
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        height: 38,
        padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 1),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: .11)
              : Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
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
