import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../auth/auth_repository.dart';
import 'add_transaction_screen.dart';
import 'category.dart';
import 'finance_repository.dart';
import 'models.dart';

/// Personal Finance Module — Dashboard (CP1 §3.6.11.2, Fig 3.34). Reworked
/// visually to match the app's established dark/light theme rather than a
/// literal copy of the prototype, per the user's direction. All figures are
/// computed live from this month's Firestore data — there's no stored
/// aggregate to trust yet, since the Finance Agent's transaction-write
/// endpoints (which would maintain Budget.spentAmount) aren't built.
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repository = FinanceRepository();
    final user = FirebaseAuth.instance.currentUser;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: SafeArea(
        child: StreamBuilder<BudgetModel?>(
          stream: repository.currentMonthBudget(),
          builder: (context, budgetSnap) {
            return StreamBuilder<List<TransactionModel>>(
              stream: repository.currentMonthTransactions(),
              builder: (context, txSnap) {
                final budget = budgetSnap.data;
                final transactions = txSnap.data ?? const <TransactionModel>[];
                final isLoading =
                    budgetSnap.connectionState == ConnectionState.waiting ||
                        txSnap.connectionState == ConnectionState.waiting;

                final totalExpense = transactions
                    .where((t) => t.transactionType == TransactionType.expense)
                    .fold<double>(0, (sum, t) => sum + t.amount);
                final totalIncome = transactions
                    .where((t) => t.transactionType == TransactionType.income)
                    .fold<double>(0, (sum, t) => sum + t.amount);
                final netCashFlow = totalIncome - totalExpense;

                final categoryTotals = <ExpenseCategory, double>{};
                for (final t in transactions) {
                  if (t.transactionType != TransactionType.expense) continue;
                  final cat = ExpenseCategory.fromId(t.categoryID);
                  categoryTotals[cat] = (categoryTotals[cat] ?? 0) + t.amount;
                }
                final topCategories = categoryTotals.entries.toList()
                  ..sort((a, b) => b.value.compareTo(a.value));

                return RefreshIndicator(
                  onRefresh: () async {},
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                    children: [
                      _Header(user: user, scheme: scheme),
                      const SizedBox(height: 24),
                      if (isLoading)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 40),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else ...[
                        if (budget == null)
                          _SetBudgetCard(repository: repository, scheme: scheme)
                        else
                          _BudgetCard(budget: budget, spent: totalExpense, scheme: scheme),
                        const SizedBox(height: 16),
                        _StatsRow(income: totalIncome, netCashFlow: netCashFlow, scheme: scheme),
                        const SizedBox(height: 24),
                        _ShortcutsRow(scheme: scheme),
                        const SizedBox(height: 28),
                        if (topCategories.isNotEmpty) ...[
                          _SectionTitle('Top categories this month', scheme: scheme),
                          const SizedBox(height: 12),
                          _TopCategories(entries: topCategories.take(3).toList(), scheme: scheme),
                          const SizedBox(height: 28),
                        ],
                        _SectionTitle(
                          'Recent transactions',
                          scheme: scheme,
                          trailing: transactions.isEmpty
                              ? null
                              : TextButton(onPressed: () {}, child: const Text('See all')),
                        ),
                        const SizedBox(height: 8),
                        if (transactions.isEmpty)
                          _EmptyTransactions(scheme: scheme)
                        else
                          ..._buildTransactionTiles(transactions.take(5).toList(), scheme),
                      ],
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  List<Widget> _buildTransactionTiles(List<TransactionModel> items, ColorScheme scheme) {
    return items.map((t) => _TransactionTile(transaction: t, scheme: scheme)).toList();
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
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1)).toUpperCase();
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
              Text(_greeting, style: textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
              Text(
                _firstName.isEmpty ? 'there' : _firstName,
                style: textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ),
        PopupMenuButton<String>(
          onSelected: (value) {
            if (value == 'logout') AuthRepository().signOut();
          },
          itemBuilder: (context) => const [
            PopupMenuItem(value: 'logout', child: Text('Log out')),
          ],
          child: CircleAvatar(
            radius: 22,
            backgroundColor: scheme.surfaceContainerHighest,
            child: Text(_initials, style: TextStyle(color: scheme.onSurface, fontWeight: FontWeight.w700)),
          ),
        ),
      ],
    );
  }
}

class _SetBudgetCard extends StatelessWidget {
  final FinanceRepository repository;
  final ColorScheme scheme;
  const _SetBudgetCard({required this.repository, required this.scheme});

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
          decoration: const InputDecoration(labelText: 'Budget limit (MYR)', hintText: 'e.g. 900'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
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
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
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
  final ColorScheme scheme;
  const _BudgetCard({required this.budget, required this.spent, required this.scheme});

  @override
  Widget build(BuildContext context) {
    final remaining = budget.budgetLimit - spent;
    final isOverBudget = remaining < 0;
    final progress = budget.budgetLimit <= 0 ? 0.0 : (spent / budget.budgetLimit).clamp(0.0, 1.0);
    final textTheme = Theme.of(context).textTheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
        border: isOverBudget ? Border.all(color: scheme.error, width: 1.2) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                'RM ${spent.toStringAsFixed(2)}',
                style: textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(width: 6),
              Text(
                'of RM ${budget.budgetLimit.toStringAsFixed(2)} budget',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 10,
              backgroundColor: scheme.surface,
              color: isOverBudget ? scheme.error : scheme.primary,
            ),
          ),
          const SizedBox(height: 10),
          if (isOverBudget)
            Row(
              children: [
                Icon(Icons.warning_rounded, color: scheme.error, size: 18),
                const SizedBox(width: 6),
                Text(
                  'RM ${remaining.abs().toStringAsFixed(2)} over budget this month',
                  style: TextStyle(color: scheme.error, fontWeight: FontWeight.w600),
                ),
              ],
            )
          else
            Text(
              'RM ${remaining.toStringAsFixed(2)} left this month',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
        ],
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  final double income;
  final double netCashFlow;
  final ColorScheme scheme;
  const _StatsRow({required this.income, required this.netCashFlow, required this.scheme});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _StatTile(
            label: 'Income',
            value: income,
            scheme: scheme,
            valueColor: const Color(0xFF6EE787),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _StatTile(
            label: 'Net cash flow',
            value: netCashFlow,
            scheme: scheme,
            valueColor: netCashFlow >= 0 ? const Color(0xFF6EE787) : scheme.error,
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
  const _StatTile({
    required this.label,
    required this.value,
    required this.scheme,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final sign = value >= 0 ? '+' : '-';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.toUpperCase(),
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 11, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(
            '$sign RM ${value.abs().toStringAsFixed(2)}',
            style: TextStyle(color: valueColor, fontWeight: FontWeight.w800, fontSize: 16),
          ),
        ],
      ),
    );
  }
}

class _ShortcutsRow extends StatelessWidget {
  final ColorScheme scheme;
  const _ShortcutsRow({required this.scheme});

  void _comingSoon(BuildContext context, String feature) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$feature is not available yet.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _ShortcutButton(
            icon: Icons.document_scanner_rounded,
            label: 'Scan Receipt',
            scheme: scheme,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AddTransactionScreen(initialScanMode: true)),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _ShortcutButton(
            icon: Icons.psychology_alt_rounded,
            label: 'Ask FinMind',
            scheme: scheme,
            onTap: () => _comingSoon(context, 'Ask FinMind'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _ShortcutButton(
            icon: Icons.call_split_rounded,
            label: 'Split Bill',
            scheme: scheme,
            onTap: () => _comingSoon(context, 'Split Bill'),
          ),
        ),
      ],
    );
  }
}

class _ShortcutButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final ColorScheme scheme;
  final VoidCallback onTap;
  const _ShortcutButton({
    required this.icon,
    required this.label,
    required this.scheme,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
          child: Column(
            children: [
              Icon(icon, color: scheme.primary, size: 22),
              const SizedBox(height: 8),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: scheme.onSurface),
              ),
            ],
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
  const _SectionTitle(this.title, {required this.scheme, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        ),
        ?trailing,
      ],
    );
  }
}

class _TopCategories extends StatelessWidget {
  final List<MapEntry<ExpenseCategory, double>> entries;
  final ColorScheme scheme;
  const _TopCategories({required this.entries, required this.scheme});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: entries.map((e) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(e.key.icon, size: 16, color: e.key.color),
              const SizedBox(width: 8),
              Text('${e.key.label} · RM ${e.value.toStringAsFixed(2)}',
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
            ],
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
          Text('No transactions yet this month', style: TextStyle(color: scheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

class _TransactionTile extends StatelessWidget {
  final TransactionModel transaction;
  final ColorScheme scheme;
  const _TransactionTile({required this.transaction, required this.scheme});

  @override
  Widget build(BuildContext context) {
    final isExpense = transaction.transactionType == TransactionType.expense;
    final category = ExpenseCategory.fromId(transaction.categoryID);
    final amountColor = isExpense ? scheme.error : const Color(0xFF6EE787);
    final sign = isExpense ? '-' : '+';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: isExpense
                ? category.color.withValues(alpha: 0.18)
                : const Color(0xFF6EE787).withValues(alpha: 0.18),
            child: Icon(
              isExpense ? category.icon : Icons.arrow_downward_rounded,
              size: 18,
              color: isExpense ? category.color : const Color(0xFF6EE787),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(transaction.merchantName, style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(
                  isExpense ? category.label : 'Income',
                  style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
                ),
              ],
            ),
          ),
          Text(
            '$sign RM ${transaction.amount.toStringAsFixed(2)}',
            style: TextStyle(color: amountColor, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
