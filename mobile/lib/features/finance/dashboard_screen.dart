import 'package:fl_chart/fl_chart.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../core/animated_counter.dart';
import '../../core/currency.dart';
import '../../core/tap_scale.dart';
import '../auth/auth_repository.dart';
import '../settings/settings_screen.dart';
import 'add_transaction_screen.dart';
import 'category.dart';
import 'finance_repository.dart';
import 'history_screen.dart';
import 'models.dart';
import 'transaction_tile.dart';

/// Base delay + stagger step for the entrance animation of each Dashboard
/// section, so the cascade reads top-to-bottom rather than all sections
/// fading in simultaneously.
const _staggerStep = Duration(milliseconds: 70);

const _safeColor = Color(0xFF22C55E);
const _dangerColor = Color(0xFFEF4444);

extension _Reveal on Widget {
  Widget revealed(int index) {
    return animate(delay: _staggerStep * index)
        .fadeIn(duration: 360.ms, curve: Curves.easeOut)
        .slideY(begin: 0.08, end: 0, duration: 360.ms, curve: Curves.easeOut);
  }
}

/// Personal Finance Module — Dashboard (CP1 §3.6.11.2, Fig 3.34). Reworked
/// visually to match the app's established dark/light theme rather than a
/// literal copy of the prototype, per the user's direction. All figures are
/// computed live from this month's Firestore data — there's no stored
/// aggregate to trust yet, since the Finance Agent's transaction-write
/// endpoints (which would maintain Budget.spentAmount) aren't built.
class DashboardScreen extends StatelessWidget {
  final VoidCallback? onSeeAllTransactions;
  final VoidCallback? onOpenForecast;
  final VoidCallback? onOpenGroups;
  const DashboardScreen({
    super.key,
    this.onSeeAllTransactions,
    this.onOpenForecast,
    this.onOpenGroups,
  });

  @override
  Widget build(BuildContext context) {
    final repository = FinanceRepository();
    final user = FirebaseAuth.instance.currentUser;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: Stack(
        children: [
          const _AmbientGlow(),
          SafeArea(
            child: StreamBuilder<BudgetModel?>(
              stream: repository.currentMonthBudget(),
              builder: (context, budgetSnap) {
                return StreamBuilder<List<TransactionModel>>(
                  stream: repository.currentMonthTransactions(),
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

                    final today = DateTime.now();
                    final dailySpend = List<double>.filled(today.day, 0);
                    for (final t in transactions) {
                      if (t.transactionType != TransactionType.expense ||
                          t.pendingConversion) {
                        continue;
                      }
                      dailySpend[t.transactionDate.day - 1] += t.netAmount;
                    }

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
                              builder: (context, userSnap) => _DashboardHero(
                                user: userSnap.data ?? user,
                                scheme: scheme,
                                repository: repository,
                                budget: budget,
                                spent: totalExpense,
                                categoryTotals: categoryTotals,
                                income: totalIncome,
                                netCashFlow: netCashFlow,
                              ),
                            ).revealed(step++),
                            const SizedBox(height: 24),
                            _SectionTitle(
                              'Quick Actions',
                              scheme: scheme,
                            ).revealed(step++),
                            const SizedBox(height: 12),
                            _ShortcutsRow(
                              scheme: scheme,
                              onOpenForecast: onOpenForecast,
                              onOpenGroups: onOpenGroups,
                            ).revealed(step++),
                            const SizedBox(height: 28),
                            if (topCategories.isNotEmpty) ...[
                              _SectionTitle(
                                'Top categories this month',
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
                                    ),
                                  ),
                                ),
                              ).revealed(step++),
                              const SizedBox(height: 28),
                            ],
                            if (dailySpend.any((d) => d > 0)) ...[
                              _SectionTitle(
                                'Spending trend this month',
                                scheme: scheme,
                              ),
                              const SizedBox(height: 12),
                              _SpendingTrendChart(
                                dailySpend: dailySpend,
                                scheme: scheme,
                              ).revealed(step++),
                              const SizedBox(height: 28),
                            ],
                            _SectionTitle(
                              'Recent transactions',
                              scheme: scheme,
                              showLivePulse: true,
                              trailing: transactions.isEmpty
                                  ? null
                                  : TextButton(
                                      onPressed: onSeeAllTransactions,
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

class _DashboardHero extends StatelessWidget {
  final User? user;
  final ColorScheme scheme;
  final FinanceRepository repository;
  final BudgetModel? budget;
  final double spent;
  final Map<ExpenseCategory, double> categoryTotals;
  final double income;
  final double netCashFlow;
  const _DashboardHero({
    required this.user,
    required this.scheme,
    required this.repository,
    required this.budget,
    required this.spent,
    required this.categoryTotals,
    required this.income,
    required this.netCashFlow,
  });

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

  Future<void> _promptSetBudget(BuildContext context) async {
    final controller = TextEditingController();
    final result = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Set monthly budget'),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Budget limit (RM)',
            hintText: 'e.g. 900',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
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
    final textTheme = Theme.of(context).textTheme;
    final symbol = currencySymbol('MYR');
    final bg1 = Color.lerp(scheme.primary, Colors.black, 0.45)!;
    final bg2 = Color.lerp(scheme.primary, Colors.black, 0.78)!;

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
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _greeting,
                      style: textTheme.bodyMedium?.copyWith(
                        color: Colors.white70,
                      ),
                    ),
                    Text(
                      _firstName.isEmpty ? 'there' : _firstName,
                      style: textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                ),
                child: CircleAvatar(
                  radius: 22,
                  backgroundColor: Colors.white.withValues(alpha: 0.16),
                  child: Text(
                    _initials,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          if (budget == null)
            _HeroSetBudgetPrompt(onTap: () => _promptSetBudget(context))
          else
            _HeroBudgetSection(
              budget: budget!,
              spent: spent,
              categoryTotals: categoryTotals,
              scheme: scheme,
              symbol: symbol,
            ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _HeroStatTile(
                  icon: Icons.arrow_upward_rounded,
                  label: 'Income',
                  value: income,
                  valueColor: _safeColor,
                  currencyCode: 'MYR',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _HeroStatTile(
                  icon: Icons.swap_vert_rounded,
                  label: 'Net cash flow',
                  value: netCashFlow,
                  valueColor: netCashFlow >= 0 ? _safeColor : _dangerColor,
                  currencyCode: 'MYR',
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
  final VoidCallback onTap;
  const _HeroSetBudgetPrompt({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(Icons.savings_rounded, color: Colors.white, size: 22),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              "You haven't set a budget for this month yet",
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            onPressed: onTap,
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            child: const Text('Set'),
          ),
        ],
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
  const _HeroBudgetSection({
    required this.budget,
    required this.spent,
    required this.categoryTotals,
    required this.scheme,
    required this.symbol,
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

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text(
                  'SPENT THIS MONTH',
                  style: TextStyle(
                    color: Colors.white70,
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
                    color: (showWarningStyle ? scheme.error : Colors.white)
                        .withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$percent% of budget',
                    style: TextStyle(
                      color: showWarningStyle ? scheme.error : Colors.white,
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
                    color: Colors.white,
                  ),
                ),
                Text(
                  ' / $symbol ${budget.budgetLimit.toStringAsFixed(2)}',
                  style: const TextStyle(color: Colors.white60, fontSize: 15),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _CategoryBreakdownBar(
              progress: progress,
              sortedCategories: sortedCategories,
              totalSpent: totalCategorySpent,
              backgroundColor: Color.alphaBlend(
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
                textColor: Colors.white70,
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
                      color: showWarningStyle ? scheme.error : Colors.white70,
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
                style: const TextStyle(color: Colors.white70),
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
  const _HeroStatTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.valueColor,
    required this.currencyCode,
  });

  @override
  Widget build(BuildContext context) {
    final sign = value >= 0 ? '+' : '-';
    final symbol = currencySymbol(currencyCode);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Colors.white70, size: 16),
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
            style: const TextStyle(
              color: Colors.white60,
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

const kScanReceiptHeroTag = 'scan-receipt-hero';

class _ShortcutsRow extends StatelessWidget {
  final ColorScheme scheme;
  final VoidCallback? onOpenForecast;
  final VoidCallback? onOpenGroups;
  const _ShortcutsRow({
    required this.scheme,
    this.onOpenForecast,
    this.onOpenGroups,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _ShortcutButton(
            icon: Icons.document_scanner_rounded,
            label: 'Scan Receipt',
            scheme: scheme,
            heroTag: kScanReceiptHeroTag,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const AddTransactionScreen(
                  initialScanMode: true,
                  heroTag: kScanReceiptHeroTag,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _ShortcutButton(
            icon: Icons.psychology_alt_rounded,
            label: 'Ask FinMind',
            scheme: scheme,
            onTap: onOpenForecast ?? () {},
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _ShortcutButton(
            icon: Icons.call_split_rounded,
            label: 'Split Bill',
            scheme: scheme,
            onTap: onOpenGroups ?? () {},
          ),
        ),
      ],
    );
  }
}

/// A square icon tile with its label sitting below, outside the tile —
/// not a single bordered card wrapping both, per the reference layout.
class _ShortcutButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final ColorScheme scheme;
  final VoidCallback onTap;
  final String? heroTag;
  const _ShortcutButton({
    required this.icon,
    required this.label,
    required this.scheme,
    required this.onTap,
    this.heroTag,
  });

  // A neutral slate, used only here — distinct from the brand green
  // (already the bottom nav's selected-tab color) and from every expense
  // category color, so these badges don't visually collide with either.
  static const _accentColor = Color(0xFF64748B);

  @override
  Widget build(BuildContext context) {
    final iconBox = Container(
      width: 84,
      height: 84,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Center(child: Icon(icon, color: _accentColor, size: 36)),
    );
    return TapScale(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              children: [
                heroTag == null ? iconBox : Hero(tag: heroTag!, child: iconBox),
                const SizedBox(height: 8),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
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

class _SpendingTrendChart extends StatelessWidget {
  final List<double> dailySpend;
  final ColorScheme scheme;
  const _SpendingTrendChart({required this.dailySpend, required this.scheme});

  static const _panelColor = Color(0xFF060A14);
  static const _gridColor = Color(0x1FFFFFFF);
  static const _labelColor = Color(0xFFB7C0D8);
  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  @override
  Widget build(BuildContext context) {
    final spots = [
      for (var i = 0; i < dailySpend.length; i++)
        FlSpot((i + 1).toDouble(), dailySpend[i]),
    ];
    final maxSpend = dailySpend.fold<double>(0, (m, v) => v > m ? v : m);
    final maxY = maxSpend <= 0 ? 10.0 : maxSpend * 1.2;
    final totalSpend = dailySpend.fold<double>(0, (a, b) => a + b);
    final lastDay = dailySpend.length;
    final labelInterval = lastDay <= 7 ? 1.0 : (lastDay / 5).ceilToDouble();
    final glow = Color.lerp(scheme.primary, Colors.white, 0.35)!;

    final now = DateTime.now();
    var weekdayTotal = 0.0,
        weekdayCount = 0,
        weekendTotal = 0.0,
        weekendCount = 0;
    final weekendDays = <int>[];
    for (var day = 1; day <= lastDay; day++) {
      final isWeekend =
          DateTime(now.year, now.month, day).weekday >= DateTime.saturday;
      if (isWeekend) {
        weekendTotal += dailySpend[day - 1];
        weekendCount++;
        weekendDays.add(day);
      } else {
        weekdayTotal += dailySpend[day - 1];
        weekdayCount++;
      }
    }
    final weekdayAvg = weekdayCount == 0 ? 0.0 : weekdayTotal / weekdayCount;
    final weekendAvg = weekendCount == 0 ? 0.0 : weekendTotal / weekendCount;

    return Container(
      height: 234,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      decoration: BoxDecoration(
        color: _panelColor,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: scheme.primary.withValues(alpha: 0.25),
            blurRadius: 24,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _PulseDot(color: glow),
              const SizedBox(width: 6),
              const Text(
                'LIVE',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  letterSpacing: 1.5,
                ),
              ),
              const Spacer(),
              Text(
                'TOTAL RM ${totalSpend.toStringAsFixed(2)}',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: glow,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            'WEEKDAY AVG RM ${weekdayAvg.toStringAsFixed(2)}   '
            'WEEKEND AVG RM ${weekendAvg.toStringAsFixed(2)}',
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 9,
              color: _labelColor,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: _gridColor),
                    ),
                    child: LineChart(
                      LineChartData(
                        minX: 1,
                        maxX: lastDay.toDouble(),
                        minY: 0,
                        maxY: maxY,
                        gridData: FlGridData(
                          horizontalInterval: maxY / 4,
                          drawVerticalLine: false,
                          getDrawingHorizontalLine: (_) => const FlLine(
                            color: _gridColor,
                            strokeWidth: 0.6,
                            dashArray: [4, 4],
                          ),
                        ),
                        titlesData: FlTitlesData(
                          topTitles: const AxisTitles(),
                          rightTitles: const AxisTitles(),
                          leftTitles: const AxisTitles(),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              interval: labelInterval,
                              reservedSize: 24,
                              getTitlesWidget: (value, meta) {
                                final day = value.round();
                                if (day < 1 ||
                                    day > lastDay ||
                                    day % labelInterval != 0) {
                                  return const SizedBox.shrink();
                                }
                                return Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    '$day',
                                    style: const TextStyle(
                                      fontSize: 10,
                                      color: _labelColor,
                                      fontFamily: 'monospace',
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        borderData: FlBorderData(show: false),
                        rangeAnnotations: RangeAnnotations(
                          verticalRangeAnnotations: [
                            for (final day in weekendDays)
                              VerticalRangeAnnotation(
                                x1: day - 0.5,
                                x2: day + 0.5,
                                color: glow.withValues(alpha: 0.07),
                              ),
                          ],
                        ),
                        lineTouchData: LineTouchData(
                          touchTooltipData: LineTouchTooltipData(
                            getTooltipColor: (_) => Colors.black87,
                            fitInsideHorizontally: true,
                            fitInsideVertically: true,
                            getTooltipItems: (touchedSpots) =>
                                touchedSpots.map((s) {
                                  final date = DateTime(
                                    DateTime.now().year,
                                    DateTime.now().month,
                                    s.x.round(),
                                  );
                                  return LineTooltipItem(
                                    '${_months[date.month - 1]} ${date.day} · '
                                    'RM ${s.y.toStringAsFixed(2)}',
                                    const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      fontFamily: 'monospace',
                                    ),
                                  );
                                }).toList(),
                          ),
                        ),
                        lineBarsData: [
                          LineChartBarData(
                            spots: spots,
                            isCurved: true,
                            curveSmoothness: 0.2,
                            color: glow,
                            barWidth: 1.3,
                            shadow: Shadow(
                              color: glow.withValues(alpha: 0.75),
                              blurRadius: 10,
                            ),
                            dotData: FlDotData(
                              show: true,
                              getDotPainter: (spot, percent, bar, index) =>
                                  spot.x == lastDay
                                  ? FlDotCirclePainter(
                                      radius: 2.2,
                                      color: Colors.white,
                                      strokeWidth: 0,
                                    )
                                  : FlDotSquarePainter(
                                      size: 2,
                                      color: glow,
                                      strokeWidth: 0,
                                    ),
                            ),
                            belowBarData: BarAreaData(
                              show: true,
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  scheme.primary.withValues(alpha: 0.28),
                                  scheme.primary.withValues(alpha: 0),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(painter: _CornerBracketsPainter(glow)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PulseDot extends StatefulWidget {
  final Color color;
  const _PulseDot({required this.color});

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot>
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
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = Curves.easeInOut.transform(_controller.value);
        return Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.color.withValues(alpha: 0.5 + t * 0.5),
            boxShadow: [
              BoxShadow(
                color: widget.color.withValues(alpha: t * 0.5),
                blurRadius: 6 * t,
                spreadRadius: 1 * t,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CornerBracketsPainter extends CustomPainter {
  final Color color;
  _CornerBracketsPainter(this.color);

  static const _armLength = 12.0;
  static const _inset = 6.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.6)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    void bracket(Offset corner, Offset armX, Offset armY) {
      canvas.drawLine(corner, corner + armX, paint);
      canvas.drawLine(corner, corner + armY, paint);
    }

    bracket(
      const Offset(_inset, _inset),
      const Offset(_armLength, 0),
      const Offset(0, _armLength),
    );
    bracket(
      Offset(size.width - _inset, _inset),
      const Offset(-_armLength, 0),
      const Offset(0, _armLength),
    );
    bracket(
      Offset(_inset, size.height - _inset),
      const Offset(_armLength, 0),
      const Offset(0, -_armLength),
    );
    bracket(
      Offset(size.width - _inset, size.height - _inset),
      const Offset(-_armLength, 0),
      const Offset(0, -_armLength),
    );
  }

  @override
  bool shouldRepaint(covariant _CornerBracketsPainter oldDelegate) =>
      oldDelegate.color != color;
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
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = Curves.easeInOut.transform(_controller.value);
          return Positioned(
            top: -160 + (t * 20),
            right: -140,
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
          );
        },
      ),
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
    final glowColor = widget.isOverBudget ? _dangerColor : _safeColor;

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
                color: widget.scheme.primary.withValues(alpha: 0.5 + t * 0.5),
                boxShadow: [
                  BoxShadow(
                    color: widget.scheme.primary.withValues(alpha: t * 0.5),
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
