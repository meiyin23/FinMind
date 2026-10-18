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

/// Fixed regardless of the user's chosen accent color — these carry a
/// specific safe/over-budget (or positive/negative) meaning, not a
/// decorative brand color, so they must never change with theming.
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
                            budgetSnap.connectionState ==
                                ConnectionState.waiting ||
                            txSnap.connectionState == ConnectionState.waiting;

                        final totalExpense = transactions
                            .where(
                              (t) =>
                                  t.transactionType ==
                                      TransactionType.expense &&
                                  !t.pendingConversion,
                            )
                            .fold<double>(0, (sum, t) => sum + t.netAmount);
                        final totalIncome = transactions
                            .where(
                              (t) =>
                                  t.transactionType ==
                                      TransactionType.income &&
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
                              StreamBuilder<User?>(
                                stream: FirebaseAuth.instance.userChanges(),
                                initialData: user,
                                builder: (context, userSnap) => _Header(
                                  user: userSnap.data ?? user,
                                  scheme: scheme,
                                ),
                              ).revealed(step++),
                              const SizedBox(height: 24),
                              if (isLoading)
                                _DashboardSkeleton(scheme: scheme)
                              else ...[
                                (budget == null
                                        ? _SetBudgetCard(
                                            repository: repository,
                                            scheme: scheme,
                                            currencyCode: 'MYR',
                                          )
                                        : _BudgetCard(
                                            budget: budget,
                                            spent: totalExpense,
                                            categoryTotals: categoryTotals,
                                            scheme: scheme,
                                          ))
                                    .revealed(step++),
                                const SizedBox(height: 16),
                                _StatsRow(
                                  income: totalIncome,
                                  netCashFlow: netCashFlow,
                                  scheme: scheme,
                                  currencyCode: 'MYR',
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
                                    onTap: (category) =>
                                        Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                TransactionHistoryScreen(
                                                  initialCategoryFilter:
                                                      category.id,
                                                ),
                                          ),
                                        ),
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

class _SetBudgetCard extends StatelessWidget {
  final FinanceRepository repository;
  final ColorScheme scheme;
  final String currencyCode;
  const _SetBudgetCard({
    required this.repository,
    required this.scheme,
    required this.currencyCode,
  });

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
          decoration: InputDecoration(
            labelText: 'Budget limit (${currencySymbol(currencyCode)})',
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
      await repository.setMonthlyBudgetLimit(result, currency: currencyCode);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.savings_rounded, color: scheme.primary, size: 28),
          const SizedBox(height: 12),
          Text(
            "You haven't set a budget for this month yet",
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'Set a monthly limit so FinMind can track your spending against it.',
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => _promptSetBudget(context),
            child: const Text('Set monthly budget'),
          ),
        ],
      ),
    );
  }
}

class _BudgetCard extends StatelessWidget {
  final BudgetModel budget;
  final double spent;
  final Map<ExpenseCategory, double> categoryTotals;
  final ColorScheme scheme;
  const _BudgetCard({
    required this.budget,
    required this.spent,
    required this.categoryTotals,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context) {
    final remaining = budget.budgetLimit - spent;
    final isOverBudget = remaining < 0;
    final progress = budget.budgetLimit <= 0
        ? 0.0
        : (spent / budget.budgetLimit).clamp(0.0, 1.0);
    final textTheme = Theme.of(context).textTheme;
    final symbol = currencySymbol('MYR');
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

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(20),
            border: showWarningStyle
                ? Border.all(color: scheme.error, width: 1.2)
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedRM(
                value: spent,
                prefix: '$symbol ',
                style: textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'of $symbol ${budget.budgetLimit.toStringAsFixed(2)} budget',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              _CategoryBreakdownBar(
                progress: progress,
                sortedCategories: sortedCategories,
                totalSpent: totalCategorySpent,
                backgroundColor: scheme.surface,
                isOverBudget: showWarningStyle,
                scheme: scheme,
              ),
              if (sortedCategories.isNotEmpty) ...[
                const SizedBox(height: 10),
                _CategoryLegend(
                  sortedCategories: sortedCategories,
                  scheme: scheme,
                ),
              ],
              const SizedBox(height: 10),
              if (isOverBudget)
                Row(
                  children: [
                    if (showWarningStyle) ...[
                      Icon(
                        Icons.warning_rounded,
                        color: scheme.error,
                        size: 18,
                      ),
                      const SizedBox(width: 6),
                    ],
                    Text(
                      '$symbol ${remaining.abs().toStringAsFixed(2)} over budget this month',
                      style: TextStyle(
                        color: showWarningStyle
                            ? scheme.error
                            : scheme.onSurfaceVariant,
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
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _CategoryLegend extends StatelessWidget {
  final List<MapEntry<ExpenseCategory, double>> sortedCategories;
  final ColorScheme scheme;
  const _CategoryLegend({required this.sortedCategories, required this.scheme});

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
                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
      ],
    );
  }
}

class _StatsRow extends StatelessWidget {
  final double income;
  final double netCashFlow;
  final ColorScheme scheme;
  final String currencyCode;
  const _StatsRow({
    required this.income,
    required this.netCashFlow,
    required this.scheme,
    required this.currencyCode,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _StatTile(
            label: 'Income',
            value: income,
            scheme: scheme,
            valueColor: _safeColor,
            currencyCode: currencyCode,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _StatTile(
            label: 'Net cash flow',
            value: netCashFlow,
            scheme: scheme,
            valueColor: netCashFlow >= 0 ? _safeColor : _dangerColor,
            currencyCode: currencyCode,
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final double value;
  final ColorScheme scheme;
  final Color valueColor;
  final String currencyCode;
  const _StatTile({
    required this.label,
    required this.value,
    required this.scheme,
    required this.valueColor,
    required this.currencyCode,
  });

  @override
  Widget build(BuildContext context) {
    final sign = value >= 0 ? '+' : '-';
    final symbol = currencySymbol(currencyCode);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            valueColor.withValues(alpha: 0.22),
            scheme.surfaceContainerHighest,
          ],
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          AnimatedRM(
            value: value.abs(),
            prefix: '$sign $symbol ',
            style: TextStyle(
              color: valueColor,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
        ],
      ),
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
                heroTag == null
                    ? iconBox
                    : Hero(tag: heroTag!, child: iconBox),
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
