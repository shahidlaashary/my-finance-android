import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/preferences/general_preferences.dart';
import 'package:my_finance/shared/widgets/shared_app_bar_actions.dart';

import 'package:my_finance/features/dashboard/screens/home_screen.dart' show HomePage;
import 'package:my_finance/modules/finance/screens/assets_screen.dart';
import 'package:my_finance/modules/finance/screens/budgets_screen.dart';
import 'package:my_finance/modules/finance/screens/goals_screen.dart';
import 'package:my_finance/modules/finance/screens/loans_screen.dart';
import 'package:my_finance/modules/finance/screens/stats_screen.dart';
import 'package:my_finance/modules/finance/screens/income_entry_form.dart' show IncomeEntryForm;
import 'package:my_finance/modules/finance/screens/expense_entry_form.dart' show ExpenseEntryForm;
import 'package:my_finance/modules/finance/screens/transfer_entry_form.dart' show TransferEntryForm;
import 'package:my_finance/modules/finance/screens/loan_entry_form.dart' show LoanEntryForm;
import 'package:my_finance/modules/finance/screens/asset_purchase_entry_form.dart' show AssetPurchaseEntryForm;
import 'package:my_finance/modules/finance/screens/budget_entry_form.dart' show BudgetEntryForm;
import 'package:my_finance/modules/finance/screens/goal_entry_form.dart' show GoalEntryForm;
import 'package:my_finance/modules/finance/screens/transactions_screen.dart';
import 'package:my_finance/modules/finance/screens/wallets_screen.dart' show WalletsPage;
import 'package:my_finance/app/screens/simple_feature_page.dart' show SimpleFeaturePage;

/// Main app navigation aur tamam primary sections ke darmiyan tab switching manage karta hai.
class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int selectedIndex = 0;
  bool _suppressNextPageHaptic = false;
  bool _skipHistoryForNextPageChange = false;
  late final List<Widget> _pages;
  late final PageController _pageController;
  final GlobalKey<LoansScreenState> _loansScreenKey = GlobalKey<LoansScreenState>();
  final Map<int, GlobalKey<NavigatorState>> _tabNavigatorKeys = {
    for (var i = 0; i < 8; i++) i: GlobalKey<NavigatorState>(),
  };
  final List<int> _tabHistory = [];
  late final Map<int, _MainTabNavigatorObserver> _tabObservers = {
    for (var i = 0; i < 8; i++)
      i: _MainTabNavigatorObserver(_onTabNavigationChanged),
  };

  @override
  void initState() {
    super.initState();
    _pages = [
      HomePage(featurePageBuilder: (title) => SimpleFeaturePage(title: title)),
      const AssetsScreen(),
      const BudgetsScreen(),
      const GoalsScreen(),
      LoansScreen(key: _loansScreenKey),
      const StatsScreen(),
      const TransactionsScreen(showAppBar: false),
      const WalletsPage(),
    ];
    _pageController = PageController(initialPage: selectedIndex);
  }

  void selectPage(int index) {
    if (index < 0 || index >= _pages.length || index == selectedIndex) return;

    _tabHistory.add(selectedIndex);
    _skipHistoryForNextPageChange = true;
    _suppressNextPageHaptic = true;
    _pageController.jumpToPage(index);
    setState(() => selectedIndex = index);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onPageChanged(int index) {
    if (!mounted) return;
    if (selectedIndex == index) {
      _suppressNextPageHaptic = false;
      _skipHistoryForNextPageChange = false;
      return;
    }
    if (_suppressNextPageHaptic) {
      _suppressNextPageHaptic = false;
    } else {
      HapticFeedback.selectionClick();
    }
    if (_skipHistoryForNextPageChange) {
      _skipHistoryForNextPageChange = false;
    } else {
      _tabHistory.add(selectedIndex);
    }
    setState(() => selectedIndex = index);
  }

  void _onTabNavigationChanged() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  bool get _activeTabCanPop =>
      _tabNavigatorKeys[selectedIndex]?.currentState?.canPop() ?? false;

  bool get _canHandleBack => _activeTabCanPop || _tabHistory.isNotEmpty;

  void _handleBack() {
    final navigator = _tabNavigatorKeys[selectedIndex]?.currentState;
    if (navigator?.canPop() ?? false) {
      navigator!.pop();
      return;
    }
    if (_tabHistory.isNotEmpty) {
      final previousIndex = _tabHistory.removeLast();
      _skipHistoryForNextPageChange = true;
      _suppressNextPageHaptic = true;
      _pageController.jumpToPage(previousIndex);
      setState(() => selectedIndex = previousIndex);
    }
  }

  void openPlusSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => const PlusActionSheet(),
    );
  }


  String _pageTitle(BuildContext context) {
    switch (selectedIndex) {
      case 1:
        return appText(context, 'My Assets', 'My Assets');
      case 2:
        return appText(context, 'My Budgets', 'My Budgets');
      case 3:
        return appText(context, 'My Goals', 'میرے اہداف');
      case 4:
        return appText(context, 'Loans & Repayments', 'قرضے اور واپسی');
      case 5:
        return appText(context, 'Reports & Analytics', 'Reports & Analytics');
      case 6:
        return appText(context, 'Transactions', 'Transactions');
      case 7:
        return appText(context, 'My Wallets', 'میرے والٹس');
      default:
        return appText(context, 'My Finance', 'My Finance');
    }
  }

  @override
  Widget build(BuildContext context) {
    final pageTitle = _pageTitle(context);
    return PopScope<Object?>(
      canPop: !_canHandleBack,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _canHandleBack) _handleBack();
      },
      child: Scaffold(
      appBar: _activeTabCanPop ? null : AppBar(
        leading: _tabHistory.isNotEmpty
            ? IconButton(
                tooltip: 'Back',
                icon: const Icon(Icons.arrow_back),
                onPressed: _handleBack,
              )
            : null,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        titleSpacing: 16,
        toolbarHeight: 56,
        title: GeneralPreferences.instance.personalizedHeaderTitle(
          context,
          Text(pageTitle, style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: Theme.of(context).colorScheme.onSurface,
          )),
        ),
        actions: selectedIndex == 7
            ? buildMainSectionAppBarActions(context)
            : buildSharedAppBarActions(context),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(
            height: 1,
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
      ),
      body: PageView(
        controller: _pageController,
        physics: const PageScrollPhysics(),
        onPageChanged: _onPageChanged,
        children: List.generate(
          _pages.length,
          (index) => Navigator(
            key: _tabNavigatorKeys[index],
            observers: [_tabObservers[index]!],
            onGenerateInitialRoutes: (navigator, initialRoute) => [
              MaterialPageRoute<void>(
                settings: RouteSettings(name: 'main-tab-$index'),
                builder: (_) => _pages[index],
              ),
            ],
          ),
        ),
      ),

      // Nau jagah: aath navigation tabs aur darmiyan mein Plus.
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.055),
              blurRadius: 14,
              offset: const Offset(0, -3),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 66,
            child: Row(
              children: [
                _navItem(
                  index: 0,
                  icon: Icons.home_outlined,
                  activeIcon: Icons.home_rounded,
                  label: appText(context, 'Home', 'ہوم'),
                ),
                _navItem(
                  index: 1,
                  icon: Icons.real_estate_agent_outlined,
                  activeIcon: Icons.real_estate_agent_rounded,
                  label: appText(context, 'Assets', 'اثاثے'),
                ),
                _navItem(
                  index: 2,
                  icon: Icons.account_balance_wallet_outlined,
                  activeIcon: Icons.account_balance_wallet_rounded,
                  label: appText(context, 'Budgets', 'بجٹ'),
                ),
                _navItem(
                  index: 3,
                  icon: Icons.flag_outlined,
                  activeIcon: Icons.flag_rounded,
                  label: appText(context, 'Goals', 'اہداف'),
                ),

                // Darmiyan ka Plus: sirf icon, koi text label nahi.
                Expanded(
                  flex: 1,
                  child: InkWell(
                    onTap: openPlusSheet,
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
                              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.22),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Icon(
                          Icons.add_rounded,
                          color: Theme.of(context).colorScheme.onPrimary,
                          size: 29,
                        ),
                      ),
                    ),
                  ),
                ),

                _navItem(
                  index: 4,
                  icon: Icons.handshake_outlined,
                  activeIcon: Icons.handshake_rounded,
                  label: appText(context, 'Loans', 'قرضے'),
                ),
                _navItem(
                  index: 5,
                  icon: Icons.bar_chart_outlined,
                  activeIcon: Icons.bar_chart_rounded,
                  label: appText(context, 'Stats', 'اعدادوشمار'),
                ),
                _navItem(
                  index: 6,
                  icon: Icons.receipt_long_outlined,
                  activeIcon: Icons.receipt_long_rounded,
                  label: appText(context, 'Txns', 'لین دین'),
                ),
                _navItem(
                  index: 7,
                  icon: Icons.account_balance_outlined,
                  activeIcon: Icons.account_balance_rounded,
                  label: appText(context, 'Wallets', 'والٹس'),
                ),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }

  // Har navigation item ko aik jaisi width milti hai.
  // FittedBox labels ko aik hi line mein fit rakhne mein madad deta hai.
  Widget _navItem({
    required int index,
    required IconData icon,
    required IconData activeIcon,
    required String label,
  }) {
    final isSelected = selectedIndex == index;

    return Expanded(
      flex: 1,
      child: InkWell(
        onTap: () => selectPage(index),
        child: SizedBox(
          height: 66,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Transform.translate(
                offset: Offset(0, index == 0 ? -1.25 : 0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 24,
                      height: 24,
                      child: Center(
                        child: Icon(
                          isSelected ? activeIcon : icon,
                          size: 22,
                          color: isSelected
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).hintColor,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    SizedBox(
                      height: 14,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 1),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              label,
                              maxLines: 1,
                              softWrap: false,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: isSelected
                                    ? Theme.of(context).colorScheme.primary
                                    : Theme.of(context).hintColor,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// Plus button ke options ka panel
// ============================================================

/// Plus action sheet mein app ke quick actions display karta hai.
class PlusActionSheet extends StatefulWidget {
  const PlusActionSheet({super.key});

  @override
  State<PlusActionSheet> createState() => _PlusActionSheetState();
}

class _PlusActionSheetState extends State<PlusActionSheet> {
  String selectedType = 'Expense';
  void _selectType(String type) {
    setState(() => selectedType = type);
  }

  String _sheetTitle(BuildContext context) {
    switch (selectedType) {
      case 'Income':
        return appText(context, 'Add Income', 'آمدنی شامل کریں');
      case 'Expense':
        return appText(context, 'Add Expense', 'اخراجات شامل کریں');
      case 'Transfer':
        return appText(context, 'Add Transfer', 'رقم منتقل کریں');
      case 'Loan':
        return appText(context, 'Add Loan', 'قرض شامل کریں');
      case 'Asset':
        return appText(context, 'Add Asset', 'اثاثہ شامل کریں');
      case 'Budget':
        return appText(context, 'Create Budget', 'بجٹ بنائیں');
      case 'Goal':
        return appText(context, 'New Goal', 'نیا ہدف');
      default:
        return appText(context, 'Add Income', 'آمدنی شامل کریں');
    }
  }

  Widget _buildQuickEntryForm() {
    switch (selectedType) {
      case 'Income':
        return const IncomeEntryForm(key: ValueKey('Income'));
      case 'Expense':
        return const ExpenseEntryForm(key: ValueKey('Expense'));
      case 'Transfer':
        return const TransferEntryForm(key: ValueKey('Transfer'));
      case 'Loan':
        return const LoanEntryForm(key: ValueKey('Loan'));
      case 'Asset':
        return const AssetPurchaseEntryForm(key: ValueKey('Asset'));
      case 'Budget':
        return const BudgetEntryForm(key: ValueKey('Budget'));
      case 'Goal':
        return const GoalEntryForm(key: ValueKey('Goal'));
      default:
        return const IncomeEntryForm(key: ValueKey('Income'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final keyboardHeight = MediaQuery.viewInsetsOf(context).bottom;
    final maxSheetHeight = keyboardHeight > 0
        ? (screenHeight - keyboardHeight).clamp(0.0, screenHeight) * 0.95
        : screenHeight * 0.70;

    return AnimatedPadding(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: keyboardHeight),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxSheetHeight),
          child: Container(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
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
                          _sheetTitle(context),
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded),
                        color: Theme.of(context).hintColor,
                      ),
                    ],
                  ),
                ),
                Padding(
                  // Seven quick actions remain in one consistent, horizontally scrollable row.
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(children: [
                      _transactionTab(title: appText(context, 'Income', 'آمدنی'), value: 'Income', icon: Icons.south_west_rounded, color: Theme.of(context).colorScheme.secondary),
                      const SizedBox(width: 1),
                      _transactionTab(title: appText(context, 'Expense', 'اخراجات'), value: 'Expense', icon: Icons.north_east_rounded, color: Theme.of(context).colorScheme.error),
                      const SizedBox(width: 1),
                      _transactionTab(title: appText(context, 'Transfer', 'منتقلی'), value: 'Transfer', icon: Icons.swap_horiz_rounded, color: Theme.of(context).colorScheme.primary),
                      const SizedBox(width: 1),
                      _transactionTab(title: appText(context, 'Loan', 'قرض'), value: 'Loan', icon: Icons.handshake_outlined, color: Theme.of(context).colorScheme.tertiary),
                      const SizedBox(width: 1),
                      _transactionTab(title: appText(context, 'Asset', 'اثاثہ'), value: 'Asset', icon: Icons.real_estate_agent_outlined, color: Theme.of(context).colorScheme.primary),
                      const SizedBox(width: 1),
                      _transactionTab(title: appText(context, 'Budget', 'بجٹ'), value: 'Budget', icon: Icons.pie_chart_outline_rounded, color: Theme.of(context).colorScheme.secondary),
                      const SizedBox(width: 1),
                      _transactionTab(title: appText(context, 'Goal', 'ہدف'), value: 'Goal', icon: Icons.flag_outlined, color: Theme.of(context).colorScheme.tertiary),
                    ]),
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(child: _buildQuickEntryForm()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _transactionTab({
    required String title,
    required IconData icon,
    required Color color,
    required String value,
  }) {
    final selected = selectedType == value;
    return SizedBox(
      width: 50,
      child: InkWell(
        onTap: () => _selectType(value),
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 38,
          padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 0.5),
          decoration: BoxDecoration(
            color: selected ? color.withValues(alpha: 0.11) : Theme.of(context).colorScheme.surfaceContainerHighest,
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
                Icon(icon, size: 21, color: selected ? color : Theme.of(context).hintColor),
                const SizedBox(height: 0.5),
                Text(title, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800,
                    color: selected ? color : Theme.of(context).hintColor)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================
// Home ka khulasa
// ============================================================

// ============================================================
// Assets ka safha
// ============================================================


class _MainTabNavigatorObserver extends NavigatorObserver {
  _MainTabNavigatorObserver(this.onChanged);

  final VoidCallback onChanged;

  // Sirf actual page navigation parent AppBar ko update karti hai.
  // Popup menus, dropdowns, dialogs aur bottom sheets temporary routes hain;
  // inke open/close hone par tab page state change nahi hoti.
  bool _isPageRoute(Route<dynamic> route) => route is PageRoute<dynamic>;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_isPageRoute(route)) onChanged();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_isPageRoute(route)) onChanged();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_isPageRoute(route)) onChanged();
  }
}
