import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/animated_counter.dart';
import '../../core/app_theme.dart';
import '../../core/currency.dart';
import '../../core/semantic_colors.dart';
import '../auth/auth_repository.dart';
import '../settings/settings_screen.dart';
import 'add_transaction_screen.dart';
import 'category.dart';
import 'finance_repository.dart';
import 'history_screen.dart';
import 'models.dart';
import 'spending_trend_screen.dart';
import 'transaction_tile.dart';

extension _Reveal on Widget {
  Widget revealed(int index) => this;
}

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// Personal Finance Module — Dashboard (CP1 §3.6.11.2, Fig 3.34). Reworked
/// visually to match the app's established dark/light theme rather than a
/// literal copy of the prototype, per the user's direction. All figures are
/// computed live from this month's Firestore data — there's no stored
/// aggregate to trust yet, since the Finance Agent's transaction-write
/// endpoints (which would maintain Budget.spentAmount) aren't built.
class DashboardScreen extends StatefulWidget {
  final VoidCallback? onSeeAllTransactions;
  const DashboardScreen({super.key, this.onSeeAllTransactions});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _repository = FinanceRepository();
  late DateTime _selectedMonth = _firstOfMonth(DateTime.now());
  DateTime? _earliestMonth;

  static DateTime _firstOfMonth(DateTime d) => DateTime(d.year, d.month, 1);

  String get _selectedMonthLabel =>
      '${_monthNames[_selectedMonth.month - 1]} ${_selectedMonth.year}';

  @override
  void initState() {
    super.initState();
    _repository.earliestTransactionMonth().then((month) {
      if (mounted) setState(() => _earliestMonth = month);
    });
  }

  bool get _isCurrentMonth =>
      _selectedMonth == _firstOfMonth(DateTime.now());

  bool get _canGoPrev {
    final earliest = _earliestMonth;
    if (earliest == null) return false;
    return _selectedMonth.isAfter(earliest);
  }

  bool get _canGoNext => !_isCurrentMonth;

  void _goToPrevMonth() {
    setState(
      () => _selectedMonth = DateTime(
        _selectedMonth.year,
        _selectedMonth.month - 1,
        1,
      ),
    );
  }

  void _goToNextMonth() {
    setState(
      () => _selectedMonth = DateTime(
        _selectedMonth.year,
        _selectedMonth.month + 1,
        1,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final repository = _repository;
    final user = FirebaseAuth.instance.currentUser;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: Stack(
        children: [
          const _AmbientGlow(),
          SafeArea(
            child: StreamBuilder<BudgetModel?>(
              stream: repository.budgetForMonth(
                _selectedMonth.year,
                _selectedMonth.month,
              ),
              builder: (context, budgetSnap) {
                return StreamBuilder<List<TransactionModel>>(
                  stream: repository.transactionsForMonth(
                    _selectedMonth.year,
                    _selectedMonth.month,
                  ),
                  builder: (context, txSnap) {
                    final budget = budgetSnap.data;
                    final transactions =
                        txSnap.data ?? const <TransactionModel>[];
                    final isLoading =
                        budgetSnap.connectionState == ConnectionState.waiting ||
                        txSnap.connectionState == ConnectionState.waiting;

                    final totalExpense = transactions
                        .where(
                          (t) =>
                              t.transactionType == TransactionType.expense &&
                              !t.pendingConversion,
                        )
                        .fold<double>(0, (sum, t) => sum + t.netAmount);
                    final totalIncome = transactions
                        .where(
                          (t) =>
                              t.transactionType == TransactionType.income &&
                              !t.pendingConversion,
                        )
                        .fold<double>(0, (sum, t) => sum + t.amount);
                    final netCashFlow = totalIncome - totalExpense;

                    final categoryTotals = <ExpenseCategory, double>{};
                    for (final t in transactions) {
                      if (t.transactionType != TransactionType.expense ||
                          t.pendingConversion) {
                        continue;
                      }
                      final cat = ExpenseCategory.fromId(t.categoryID);
                      categoryTotals[cat] =
                          (categoryTotals[cat] ?? 0) + t.netAmount;
                    }
                    final topCategories = categoryTotals.entries.toList()
                      ..sort((a, b) => b.value.compareTo(a.value));

                    var step = 0;
                    return RefreshIndicator(
                      onRefresh: () async {},
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                        children: [
                          if (isLoading)
                            _DashboardSkeleton(scheme: scheme)
                          else ...[
                            StreamBuilder<User?>(
                              stream: FirebaseAuth.instance.userChanges(),
                              initialData: user,
                              builder: (context, userSnap) => _Header(
                                user: userSnap.data ?? user,
                                scheme: scheme,
                              ),
                            ).revealed(step++),
                            const SizedBox(height: 20),
                            _DashboardHero(
                              scheme: scheme,
                              repository: repository,
                              budget: budget,
                              spent: totalExpense,
                              categoryTotals: categoryTotals,
                              income: totalIncome,
                              netCashFlow: netCashFlow,
                              selectedMonth: _selectedMonth,
                              isCurrentMonth: _isCurrentMonth,
                              canGoPrev: _canGoPrev,
                              canGoNext: _canGoNext,
                              onPrevMonth: _goToPrevMonth,
                              onNextMonth: _goToNextMonth,
                            ).revealed(step++),
                            const SizedBox(height: 24),
                            if (topCategories.isNotEmpty) ...[
                              _SectionTitle(
                                _isCurrentMonth
                                    ? 'Top categories this month'
                                    : 'Top categories in $_selectedMonthLabel',
                                scheme: scheme,
                              ),
                              const SizedBox(height: 12),
                              _TopCategories(
                                entries: topCategories.take(3).toList(),
                                scheme: scheme,
                                currencyCode: 'MYR',
                                onTap: (category) => Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => TransactionHistoryScreen(
                                      initialCategoryFilter: category.id,
                                      initialMonth: _selectedMonth,
                                    ),
                                  ),
                                ),
                              ).revealed(step++),
                              const SizedBox(height: 28),
                            ],
                            _SectionTitle(
                              _isCurrentMonth
                                  ? 'Recent transactions'
                                  : 'Transactions in $_selectedMonthLabel',
                              scheme: scheme,
                              showLivePulse: _isCurrentMonth,
                              trailing: transactions.isEmpty
                                  ? null
                                  : TextButton(
                                      onPressed: widget.onSeeAllTransactions,
                                      child: const Text('See all'),
                                    ),
                            ),
                            const SizedBox(height: 8),
                            if (transactions.isEmpty)
                              _EmptyTransactions(
                                scheme: scheme,
                              ).revealed(step++)
                            else
                              ..._buildTransactionTiles(
                                context,
                                transactions.take(5).toList(),
                                scheme,
                                step++,
                              ),
                          ],
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildTransactionTiles(
    BuildContext context,
    List<TransactionModel> items,
    ColorScheme scheme,
    int baseStep,
  ) {
    return [
      for (final (i, t) in items.indexed)
        TransactionTile(
          transaction: t,
          scheme: scheme,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => AddTransactionScreen(existingTransaction: t),
            ),
          ),
        ).revealed(baseStep + i),
    ];
  }
}

class _Header extends StatelessWidget {
  final User? user;
  final ColorScheme scheme;
  const _Header({required this.user, required this.scheme});

  String get _greeting {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 18) return 'Good afternoon';
    return 'Good evening';
  }

  String get _firstName {
    final name = user?.displayName;
    if (name == null || name.trim().isEmpty) return '';
    return name.trim().split(' ').first;
  }

  String get _initials {
    final name = user?.displayName?.trim();
    if (name == null || name.isEmpty) return '?';
    final parts = name.split(' ').where((p) => p.isNotEmpty).toList();
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _greeting,
                style: textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              Text(
                _firstName.isEmpty ? 'there' : _firstName,
                style: textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
        Tooltip(
          message: 'Spending trend',
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SpendingTrendScreen()),
            ),
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.15),
                shape: BoxShape.circle,
                border: AppTheme.needsContrastBorder(scheme)
                    ? Border.all(color: scheme.onSurface, width: 1.2)
                    : null,
              ),
              child: Icon(
                Icons.show_chart_rounded,
                color: AppTheme.accentOnSurface(scheme),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
          child: CircleAvatar(
            radius: 22,
            backgroundColor: scheme.surfaceContainerHighest,
            child: Text(
              _initials,
              style: TextStyle(
                color: scheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DashboardHero extends StatelessWidget {
  final ColorScheme scheme;
  final FinanceRepository repository;
  final BudgetModel? budget;
  final double spent;
  final Map<ExpenseCategory, double> categoryTotals;
  final double income;
  final double netCashFlow;
  final DateTime selectedMonth;
  final bool isCurrentMonth;
  final bool canGoPrev;
  final bool canGoNext;
  final VoidCallback onPrevMonth;
  final VoidCallback onNextMonth;
  const _DashboardHero({
    required this.scheme,
    required this.repository,
    required this.budget,
    required this.spent,
    required this.categoryTotals,
    required this.income,
    required this.netCashFlow,
    required this.selectedMonth,
    required this.isCurrentMonth,
    required this.canGoPrev,
    required this.canGoNext,
    required this.onPrevMonth,
    required this.onNextMonth,
  });

  Future<void> _promptSetBudget(BuildContext context) async {
    final controller = TextEditingController();
    final result = await showCupertinoDialog<double>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('Set monthly budget'),
        content: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: CupertinoTextField(
            controller: controller,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            autofocus: true,
            placeholder: 'Budget limit (RM), e.g. 900',
          ),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            onPressed: () {
              final value = double.tryParse(controller.text.trim());
              Navigator.pop(context, value);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result != null && result > 0) {
      await repository.setMonthlyBudgetLimit(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final symbol = currencySymbol('MYR');
    final isLightAccent = scheme.primary.computeLuminance() > 0.5;
    final bg1 = isLightAccent
        ? Color.lerp(scheme.primary, Colors.white, 0.3)!
        : Color.lerp(scheme.primary, Colors.black, 0.45)!;
    final bg2 = isLightAccent
        ? scheme.primary
        : Color.lerp(scheme.primary, Colors.black, 0.78)!;
    final cardFg = isLightAccent ? Colors.black : Colors.white;
    final cardNeedsBorder = AppTheme.needsContrastBorder(scheme);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [bg1, bg2],
        ),
        borderRadius: BorderRadius.circular(24),
        border: cardNeedsBorder
            ? Border.all(color: scheme.onSurface, width: 1.2)
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _MonthNav(
            label:
                '${_monthNames[selectedMonth.month - 1]} ${selectedMonth.year}',
            foregroundColor: cardFg,
            canGoPrev: canGoPrev,
            canGoNext: canGoNext,
            onPrevMonth: onPrevMonth,
            onNextMonth: onNextMonth,
          ),
          const SizedBox(height: 10),
          if (budget == null)
            _HeroSetBudgetPrompt(
              foregroundColor: cardFg,
              isCurrentMonth: isCurrentMonth,
              onTap: () => _promptSetBudget(context),
            )
          else
            _HeroBudgetSection(
              budget: budget!,
              spent: spent,
              categoryTotals: categoryTotals,
              scheme: scheme,
              symbol: symbol,
              foregroundColor: cardFg,
              isCurrentMonth: isCurrentMonth,
            ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _HeroStatTile(
                  icon: Icons.arrow_upward_rounded,
                  label: 'Income',
                  value: income,
                  valueColor: incomeColor,
                  currencyCode: 'MYR',
                  foregroundColor: cardFg,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _HeroStatTile(
                  icon: Icons.swap_vert_rounded,
                  label: 'Net cash flow',
                  value: netCashFlow,
                  valueColor: netCashFlow >= 0 ? incomeColor : expenseColor,
                  currencyCode: 'MYR',
                  foregroundColor: cardFg,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroSetBudgetPrompt extends StatelessWidget {
  final Color foregroundColor;
  final bool isCurrentMonth;
  final VoidCallback onTap;
  const _HeroSetBudgetPrompt({
    required this.foregroundColor,
    required this.isCurrentMonth,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: foregroundColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(Icons.savings_rounded, color: foregroundColor, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              isCurrentMonth
                  ? "You haven't set a budget for this month yet"
                  : 'No budget was set for this month',
              style: TextStyle(
                color: foregroundColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (isCurrentMonth)
            TextButton(
              onPressed: onTap,
              style: TextButton.styleFrom(foregroundColor: foregroundColor),
              child: const Text('Set'),
            ),
        ],
      ),
    );
  }
}

class _MonthNav extends StatelessWidget {
  final String label;
  final Color foregroundColor;
  final bool canGoPrev;
  final bool canGoNext;
  final VoidCallback onPrevMonth;
  final VoidCallback onNextMonth;
  const _MonthNav({
    required this.label,
    required this.foregroundColor,
    required this.canGoPrev,
    required this.canGoNext,
    required this.onPrevMonth,
    required this.onNextMonth,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _MonthNavButton(
          icon: Icons.chevron_left_rounded,
          color: foregroundColor,
          onPressed: canGoPrev ? onPrevMonth : null,
        ),
        Expanded(
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                color: foregroundColor,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ),
        ),
        _MonthNavButton(
          icon: Icons.chevron_right_rounded,
          color: foregroundColor,
          onPressed: canGoNext ? onNextMonth : null,
        ),
      ],
    );
  }
}

class _MonthNavButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final VoidCallback? onPressed;
  const _MonthNavButton({
    required this.icon,
    required this.color,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 32,
      height: 32,
      child: IconButton(
        padding: EdgeInsets.zero,
        onPressed: onPressed,
        icon: Icon(icon, size: 20),
        color: color,
        disabledColor: color.withValues(alpha: 0.25),
      ),
    );
  }
}

class _HeroBudgetSection extends StatelessWidget {
  final BudgetModel budget;
  final double spent;
  final Map<ExpenseCategory, double> categoryTotals;
  final ColorScheme scheme;
  final String symbol;
  final Color foregroundColor;
  final bool isCurrentMonth;
  const _HeroBudgetSection({
    required this.budget,
    required this.spent,
    required this.categoryTotals,
    required this.scheme,
    required this.symbol,
    required this.foregroundColor,
    required this.isCurrentMonth,
  });

  @override
  Widget build(BuildContext context) {
    final remaining = budget.budgetLimit - spent;
    final isOverBudget = remaining < 0;
    final progress = budget.budgetLimit <= 0
        ? 0.0
        : (spent / budget.budgetLimit).clamp(0.0, 1.0);
    final percent = budget.budgetLimit <= 0
        ? 0
        : ((spent / budget.budgetLimit) * 100).round();
    final sortedCategories = categoryTotals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final totalCategorySpent = categoryTotals.values.fold<double>(
      0,
      (sum, v) => sum + v,
    );

    return StreamBuilder<bool>(
      stream: AuthRepository().budgetWarningAlertsEnabled(),
      builder: (context, snapshot) {
        final alertsEnabled = snapshot.data ?? true;
        final showWarningStyle = isOverBudget && alertsEnabled;

        final isLightCard = foregroundColor == Colors.black;
        final mutedForeground = foregroundColor.withValues(alpha: 0.7);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  isCurrentMonth ? 'SPENT THIS MONTH' : 'SPENT THAT MONTH',
                  style: TextStyle(
                    color: mutedForeground,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: (showWarningStyle ? scheme.error : foregroundColor)
                        .withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$percent% of budget',
                    style: TextStyle(
                      color: showWarningStyle ? scheme.error : foregroundColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                AnimatedRM(
                  value: spent,
                  prefix: '$symbol ',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: foregroundColor,
                  ),
                ),
                Text(
                  ' / $symbol ${budget.budgetLimit.toStringAsFixed(2)}',
                  style: TextStyle(
                    color: foregroundColor.withValues(alpha: 0.6),
                    fontSize: 15,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _CategoryBreakdownBar(
              progress: progress,
              sortedCategories: sortedCategories,
              totalSpent: totalCategorySpent,
              backgroundColor: isLightCard
                  ? Color.alphaBlend(
                      Colors.black.withValues(alpha: 0.12),
                      Colors.white,
                    )
                  : Color.alphaBlend(
                      Colors.white.withValues(alpha: 0.16),
                      Colors.black,
                    ),
              isOverBudget: showWarningStyle,
              scheme: scheme,
            ),
            if (sortedCategories.isNotEmpty) ...[
              const SizedBox(height: 10),
              _CategoryLegend(
                sortedCategories: sortedCategories,
                scheme: scheme,
                textColor: mutedForeground,
              ),
            ],
            const SizedBox(height: 10),
            if (isOverBudget)
              Row(
                children: [
                  if (showWarningStyle) ...[
                    Icon(Icons.warning_rounded, color: scheme.error, size: 18),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    '$symbol ${remaining.abs().toStringAsFixed(2)} over budget this month',
                    style: TextStyle(
                      color: showWarningStyle ? scheme.error : mutedForeground,
                      fontWeight: showWarningStyle
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                ],
              )
            else
              Text(
                '$symbol ${remaining.toStringAsFixed(2)} left this month',
                style: TextStyle(color: mutedForeground),
              ),
          ],
        );
      },
    );
  }
}

class _HeroStatTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final double value;
  final Color valueColor;
  final String currencyCode;
  final Color foregroundColor;
  const _HeroStatTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.valueColor,
    required this.currencyCode,
    required this.foregroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final sign = value >= 0 ? '+' : '-';
    final symbol = currencySymbol(currencyCode);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: foregroundColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: foregroundColor.withValues(alpha: 0.7), size: 16),
          const SizedBox(height: 8),
          AnimatedRM(
            value: value.abs(),
            prefix: '$sign $symbol ',
            style: TextStyle(
              color: valueColor,
              fontWeight: FontWeight.w800,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label.toUpperCase(),
            style: TextStyle(
              color: foregroundColor.withValues(alpha: 0.6),
              fontSize: 10,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryLegend extends StatelessWidget {
  final List<MapEntry<ExpenseCategory, double>> sortedCategories;
  final ColorScheme scheme;
  final Color? textColor;
  const _CategoryLegend({
    required this.sortedCategories,
    required this.scheme,
    this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 6,
      children: [
        for (final entry in sortedCategories)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: entry.key.color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                entry.key.label,
                style: TextStyle(
                  fontSize: 11,
                  color: textColor ?? scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  final ColorScheme scheme;
  final Widget? trailing;
  final bool showLivePulse;
  const _SectionTitle(
    this.title, {
    required this.scheme,
    this.trailing,
    this.showLivePulse = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          title,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        if (showLivePulse) ...[
          const SizedBox(width: 8),
          _LivePulse(scheme: scheme),
        ],
        const Spacer(),
        ?trailing,
      ],
    );
  }
}

class _TopCategories extends StatelessWidget {
  final List<MapEntry<ExpenseCategory, double>> entries;
  final ColorScheme scheme;
  final String currencyCode;
  final ValueChanged<ExpenseCategory>? onTap;
  const _TopCategories({
    required this.entries,
    required this.scheme,
    required this.currencyCode,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final symbol = currencySymbol(currencyCode);
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: entries.map((e) {
        return InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap == null ? null : () => onTap!(e.key),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: e.key.color.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: e.key.color.withValues(alpha: 0.35)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 10,
                  backgroundColor: e.key.color,
                  child: Icon(e.key.icon, size: 12, color: Colors.white),
                ),
                const SizedBox(width: 8),
                Text(
                  '${e.key.label} · $symbol ${e.value.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _EmptyTransactions extends StatelessWidget {
  final ColorScheme scheme;
  const _EmptyTransactions({required this.scheme});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 32),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Icon(Icons.inbox_rounded, color: scheme.onSurfaceVariant, size: 28),
          const SizedBox(height: 8),
          Text(
            'No transactions yet this month',
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

/// A slow, continuous "breathing" glow behind the top of the screen —
/// ambient motion that's always running, not just on first load. Purely
/// decorative, echoes the login screen's visual language.
class _AmbientGlow extends StatefulWidget {
  const _AmbientGlow();

  @override
  State<_AmbientGlow> createState() => _AmbientGlowState();
}

class _AmbientGlowState extends State<_AmbientGlow>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 5),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = Curves.easeInOut.transform(_controller.value);
        return Positioned(
          top: -160 + (t * 20),
          right: -140,
          child: IgnorePointer(
            child: Container(
              width: 340,
              height: 340,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    color.withValues(alpha: 0.16 + t * 0.10),
                    color.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Budget progress bar, Apple-Storage-style: segmented by category (each
/// segment's width proportional to that category's share of this month's
/// spending), with a pulsing glow around the bar — green while within
/// budget, red once exceeded (gated on the same budget-warning-alerts
/// toggle as the rest of the card's warning styling).
class _CategoryBreakdownBar extends StatefulWidget {
  final double progress;
  final List<MapEntry<ExpenseCategory, double>> sortedCategories;
  final double totalSpent;
  final Color backgroundColor;
  final bool isOverBudget;
  final ColorScheme scheme;
  const _CategoryBreakdownBar({
    required this.progress,
    required this.sortedCategories,
    required this.totalSpent,
    required this.backgroundColor,
    required this.isOverBudget,
    required this.scheme,
  });

  @override
  State<_CategoryBreakdownBar> createState() => _CategoryBreakdownBarState();
}

class _CategoryBreakdownBarState extends State<_CategoryBreakdownBar>
    with SingleTickerProviderStateMixin {
  static const _totalFlexUnits = 100000;

  late final _glowController = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _glowController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final glowColor = widget.isOverBudget ? expenseColor : incomeColor;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: widget.progress),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, animatedProgress, _) {
        final segments = <(Color, int)>[];
        if (widget.totalSpent > 0 && animatedProgress > 0) {
          for (final entry in widget.sortedCategories) {
            if (entry.value <= 0) continue;
            final fraction =
                (entry.value / widget.totalSpent) * animatedProgress;
            final flex = (fraction * _totalFlexUnits).round();
            if (flex > 0) segments.add((entry.key.color, flex));
          }
        }
        final usedFlex = segments.fold<int>(0, (sum, s) => sum + s.$2);
        final trackFlex = (_totalFlexUnits - usedFlex).clamp(
          0,
          _totalFlexUnits,
        );

        return AnimatedBuilder(
          animation: _glowController,
          builder: (context, _) {
            final glowT = Curves.easeInOut.transform(_glowController.value);
            return Container(
              height: 10,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                boxShadow: [
                  BoxShadow(
                    color: glowColor.withValues(alpha: 0.35 + glowT * 0.35),
                    blurRadius: 6 + glowT * 6,
                    spreadRadius: 0.5 + glowT * 0.5,
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Row(
                  children: [
                    for (final (color, flex) in segments)
                      Expanded(
                        flex: flex,
                        child: Container(color: color),
                      ),
                    if (trackFlex > 0)
                      Expanded(
                        flex: trackFlex,
                        child: Container(color: widget.backgroundColor),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

/// Small pulsing dot + label indicating this data is live (genuinely true —
/// it's a direct Firestore stream, not a cached snapshot).
class _LivePulse extends StatefulWidget {
  final ColorScheme scheme;
  const _LivePulse({required this.scheme});

  @override
  State<_LivePulse> createState() => _LivePulseState();
}

class _LivePulseState extends State<_LivePulse>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = Curves.easeInOut.transform(_controller.value);
            return Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: incomeColor.withValues(alpha: 0.5 + t * 0.5),
                boxShadow: [
                  BoxShadow(
                    color: incomeColor.withValues(alpha: t * 0.5),
                    blurRadius: 6 * t,
                    spreadRadius: 1 * t,
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(width: 6),
        Text(
          'Live',
          style: TextStyle(
            color: widget.scheme.onSurfaceVariant,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

/// A single shimmering placeholder box (a muted rounded rectangle with a
/// looping light sweep), the building block for the skeleton loading state.
class _SkeletonBox extends StatelessWidget {
  final double width;
  final double height;
  final double borderRadius;
  const _SkeletonBox({
    this.width = double.infinity,
    required this.height,
    this.borderRadius = 8,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
    );
  }
}

/// Placeholder shapes matching the real Dashboard's layout, shown while
/// the first Firestore snapshot is still loading — replaces a plain
/// spinner with something that previews the eventual content shape.
/// The whole group shimmers together via a single looping sweep.
class _DashboardSkeleton extends StatefulWidget {
  final ColorScheme scheme;
  const _DashboardSkeleton({required this.scheme});

  @override
  State<_DashboardSkeleton> createState() => _DashboardSkeletonState();
}

class _DashboardSkeletonState extends State<_DashboardSkeleton>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final dx = (_controller.value * 3) - 1;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (rect) {
            return LinearGradient(
              colors: [
                Colors.white.withValues(alpha: 0),
                Colors.white.withValues(alpha: 0.10),
                Colors.white.withValues(alpha: 0),
              ],
              stops: const [0.35, 0.5, 0.65],
              begin: Alignment(dx - 0.4, 0),
              end: Alignment(dx + 0.4, 0),
            ).createShader(rect);
          },
          child: child,
        );
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SkeletonBox(height: 128, borderRadius: 20),
          const SizedBox(height: 16),
          Row(
            children: const [
              Expanded(child: _SkeletonBox(height: 76, borderRadius: 16)),
              SizedBox(width: 12),
              Expanded(child: _SkeletonBox(height: 76, borderRadius: 16)),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            children: const [
              Expanded(child: _SkeletonBox(height: 82, borderRadius: 16)),
              SizedBox(width: 10),
              Expanded(child: _SkeletonBox(height: 82, borderRadius: 16)),
              SizedBox(width: 10),
              Expanded(child: _SkeletonBox(height: 82, borderRadius: 16)),
            ],
          ),
          const SizedBox(height: 28),
          const _SkeletonBox(width: 160, height: 20),
          const SizedBox(height: 12),
          const _SkeletonBox(height: 56, borderRadius: 16),
        ],
      ),
    );
  }
}
