import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/currency.dart';
import '../../core/semantic_colors.dart';
import '../../core/tap_scale.dart';
import 'add_transaction_screen.dart';
import 'category.dart';
import 'finance_repository.dart';
import 'models.dart';

enum _TimeRange { all, week, month }

extension on _TimeRange {
  String get label {
    switch (this) {
      case _TimeRange.all:
        return 'All Time';
      case _TimeRange.week:
        return 'This Week';
      case _TimeRange.month:
        return 'This Month';
    }
  }

  DateTime get start {
    final now = DateTime.now();
    switch (this) {
      case _TimeRange.all:
        return DateTime(2000);
      case _TimeRange.week:
        return now.subtract(const Duration(days: 7));
      case _TimeRange.month:
        return DateTime(now.year, now.month, 1);
    }
  }
}

bool _isSameMonth(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month;

const _months = [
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

String _exactDate(DateTime date) =>
    '${date.day} ${_months[date.month - 1]} ${date.year}';

String _relativeDay(DateTime date) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(date.year, date.month, date.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  if (diff <= 30) return '$diff days ago';
  return _exactDate(date);
}

class TransactionHistoryScreen extends StatefulWidget {
  final String? initialCategoryFilter;
  final DateTime? initialMonth;
  const TransactionHistoryScreen({
    super.key,
    this.initialCategoryFilter,
    this.initialMonth,
  });

  @override
  State<TransactionHistoryScreen> createState() =>
      _TransactionHistoryScreenState();
}

class _TransactionHistoryScreenState extends State<TransactionHistoryScreen> {
  _TimeRange _range = _TimeRange.all;
  DateTime _monthAnchor = DateTime.now();
  DateTimeRange? _customRange;
  String? _categoryFilterId;
  final _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _categoryFilterId = widget.initialCategoryFilter;
    final month = widget.initialMonth;
    if (month != null) {
      _monthAnchor = month;
      _range = _TimeRange.month;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  DateTime get _monthRangeStart =>
      DateTime(_monthAnchor.year, _monthAnchor.month, 1);
  DateTime get _monthRangeEnd =>
      DateTime(_monthAnchor.year, _monthAnchor.month + 1, 0);

  String get _monthChipLabel => _isSameMonth(_monthAnchor, DateTime.now())
      ? 'This Month'
      : '${_months[_monthAnchor.month - 1]} ${_monthAnchor.year}';

  bool _matchesCustomRange(TransactionModel t) {
    final range = _customRange;
    if (range == null) return true;
    return !t.transactionDate.isAfter(range.end.add(const Duration(days: 1)));
  }

  bool _matchesMonthAnchor(TransactionModel t) {
    if (_range != _TimeRange.month) return true;
    return !t.transactionDate.isBefore(_monthRangeStart) &&
        !t.transactionDate.isAfter(
          _monthRangeEnd.add(const Duration(days: 1)),
        );
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: now,
      initialDateRange: _customRange,
    );
    if (picked != null) setState(() => _customRange = picked);
  }

  bool _matchesCategory(TransactionModel t) {
    if (_categoryFilterId == null) return true;
    if (_categoryFilterId == 'income')
      return t.transactionType == TransactionType.income;
    return t.transactionType == TransactionType.expense &&
        t.categoryID == _categoryFilterId;
  }

  bool _matchesSearch(TransactionModel t) {
    if (_searchQuery.isEmpty) return true;
    final query = _searchQuery.toLowerCase();
    return t.merchantName.toLowerCase().contains(query) ||
        (t.note?.toLowerCase().contains(query) ?? false);
  }

  Future<bool> _confirmDelete() async {
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('Delete transaction?'),
        content: const Text("This can't be undone."),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(title: const Text('Transaction History')),
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextField(
                controller: _searchController,
                onChanged: (v) => setState(() => _searchQuery = v.trim()),
                style: const TextStyle(fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'Search merchant or note (e.g. "card")',
                  hintStyle: const TextStyle(fontSize: 13),
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  prefixIconConstraints: const BoxConstraints(minWidth: 34),
                  suffixIcon: _searchQuery.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => setState(() {
                            _searchController.clear();
                            _searchQuery = '';
                          }),
                        ),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  for (final r in _TimeRange.values) ...[
                    _FilterChip(
                      label: r == _TimeRange.month ? _monthChipLabel : r.label,
                      selected: _customRange == null && _range == r,
                      scheme: scheme,
                      onTap: () => setState(() {
                        _range = r;
                        _customRange = null;
                        if (r == _TimeRange.month) {
                          _monthAnchor = DateTime.now();
                        }
                      }),
                    ),
                    const SizedBox(width: 8),
                  ],
                  _FilterChip(
                    label: _customRange == null
                        ? 'Custom Range'
                        : '${_exactDate(_customRange!.start)} – ${_exactDate(_customRange!.end)}',
                    icon: Icons.date_range_rounded,
                    iconColor: scheme.onSurfaceVariant,
                    selected: _customRange != null,
                    scheme: scheme,
                    onTap: _pickCustomRange,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  _FilterChip(
                    label: 'All',
                    selected: _categoryFilterId == null,
                    scheme: scheme,
                    selectedColor: isDark ? Colors.white : Colors.black,
                    selectedTextColor: isDark ? Colors.black : Colors.white,
                    onTap: () => setState(() => _categoryFilterId = null),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'Income',
                    icon: Icons.arrow_upward_rounded,
                    iconColor: scheme.primary,
                    selected: _categoryFilterId == 'income',
                    scheme: scheme,
                    selectedColor: isDark ? Colors.white : Colors.black,
                    selectedTextColor: isDark ? Colors.black : Colors.white,
                    onTap: () => setState(() => _categoryFilterId = 'income'),
                  ),
                  for (final c in ExpenseCategory.values) ...[
                    const SizedBox(width: 8),
                    _FilterChip(
                      label: c.label,
                      icon: c.icon,
                      iconColor: c.color,
                      selected: _categoryFilterId == c.id,
                      scheme: scheme,
                      selectedColor: isDark ? Colors.white : Colors.black,
                      selectedTextColor: isDark ? Colors.black : Colors.white,
                      onTap: () => setState(() => _categoryFilterId = c.id),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: StreamBuilder<List<TransactionModel>>(
                stream: FinanceRepository().transactionsFrom(
                  _customRange?.start ??
                      (_range == _TimeRange.month
                          ? _monthRangeStart
                          : _range.start),
                ),
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final transactions = snapshot.data!
                      .where(_matchesCategory)
                      .where(_matchesSearch)
                      .where(_matchesCustomRange)
                      .where(_matchesMonthAnchor)
                      .toList();
                  if (transactions.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.inbox_rounded,
                            color: scheme.onSurfaceVariant,
                            size: 28,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _searchQuery.isEmpty
                                ? 'No transactions in this range'
                                : 'No matches for "$_searchQuery"',
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    );
                  }

                  final groups = <DateTime, List<TransactionModel>>{};
                  for (final t in transactions) {
                    final day = DateTime(
                      t.transactionDate.year,
                      t.transactionDate.month,
                      t.transactionDate.day,
                    );
                    groups.putIfAbsent(day, () => []).add(t);
                  }

                  return Column(
                    children: [
                      if (_searchQuery.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                          child: _SearchSummaryBar(
                            transactions: transactions,
                            scheme: scheme,
                          ),
                        ),
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                          children: groups.entries.expand((entry) sync* {
                            yield Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Text.rich(
                                TextSpan(
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                  children: [
                                    TextSpan(text: _relativeDay(entry.key)),
                                    TextSpan(
                                      text: '  ·  ${_exactDate(entry.key)}',
                                      style: TextStyle(
                                        color: scheme.onSurfaceVariant,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                            yield Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    scheme.surfaceContainerHighest,
                                    scheme.surfaceContainerHighest.withValues(
                                      alpha: 0.5,
                                    ),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Column(
                                children: [
                                  for (final (i, t) in entry.value.indexed) ...[
                                    Dismissible(
                                      key: ValueKey(t.id),
                                      direction: DismissDirection.endToStart,
                                      confirmDismiss: (_) => _confirmDelete(),
                                      onDismissed: (_) => FinanceRepository()
                                          .deleteTransaction(t.id),
                                      background: Container(
                                        alignment: Alignment.centerRight,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                        ),
                                        child: Icon(
                                          Icons.delete_rounded,
                                          color: scheme.error,
                                        ),
                                      ),
                                      child: _HistoryTile(
                                        transaction: t,
                                        scheme: scheme,
                                        onTap: () => Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                AddTransactionScreen(
                                                  existingTransaction: t,
                                                ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (i != entry.value.length - 1)
                                      Divider(
                                        height: 1,
                                        color: scheme.outlineVariant.withValues(
                                          alpha: 0.3,
                                        ),
                                      ),
                                  ],
                                ],
                              ),
                            );
                            yield const SizedBox(height: 20);
                          }).toList(),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchSummaryBar extends StatelessWidget {
  final List<TransactionModel> transactions;
  final ColorScheme scheme;
  const _SearchSummaryBar({required this.transactions, required this.scheme});

  @override
  Widget build(BuildContext context) {
    final symbol = currencySymbol('MYR');
    final spent = transactions
        .where((t) => t.transactionType == TransactionType.expense)
        .fold<double>(0, (sum, t) => sum + t.amount);
    final income = transactions
        .where((t) => t.transactionType == TransactionType.income)
        .fold<double>(0, (sum, t) => sum + t.amount);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(
            Icons.query_stats_rounded,
            size: 18,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${transactions.length} match${transactions.length == 1 ? '' : 'es'}',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
            ),
          ),
          if (spent > 0)
            Text(
              '- $symbol ${spent.toStringAsFixed(2)}',
              style: const TextStyle(
                color: expenseColor,
                fontWeight: FontWeight.w700,
              ),
            ),
          if (spent > 0 && income > 0) const SizedBox(width: 10),
          if (income > 0)
            Text(
              '+ $symbol ${income.toStringAsFixed(2)}',
              style: const TextStyle(
                color: incomeColor,
                fontWeight: FontWeight.w700,
              ),
            ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color? iconColor;
  final bool selected;
  final ColorScheme scheme;
  final VoidCallback onTap;
  final Color selectedColor;
  final Color selectedTextColor;
  const _FilterChip({
    required this.label,
    this.icon,
    this.iconColor,
    required this.selected,
    required this.scheme,
    required this.onTap,
    this.selectedColor = const Color(0xFF5AC8FA),
    this.selectedTextColor = Colors.black,
  });

  @override
  Widget build(BuildContext context) {
    return TapScale(
      child: Material(
        color: selected ? selectedColor : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(
                    icon,
                    size: 16,
                    color: selected ? selectedTextColor : iconColor,
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  style: TextStyle(
                    color: selected ? selectedTextColor : scheme.onSurface,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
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

class _HistoryTile extends StatelessWidget {
  final TransactionModel transaction;
  final ColorScheme scheme;
  final VoidCallback? onTap;
  const _HistoryTile({
    required this.transaction,
    required this.scheme,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isExpense = transaction.transactionType == TransactionType.expense;
    final category = ExpenseCategory.fromId(transaction.categoryID);
    final swatchColor = isExpense ? category.color : incomeColor;
    final amountColor = isExpense ? expenseColor : incomeColor;
    final sign = isExpense ? '-' : '+';
    final symbol = currencySymbol(transaction.currency);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: swatchColor.withValues(alpha: 0.18),
              child: Icon(
                isExpense ? category.icon : Icons.arrow_upward_rounded,
                size: 18,
                color: swatchColor,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    transaction.merchantName,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (isExpense) ...[
                    const SizedBox(height: 2),
                    Text(
                      category.label,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ],
                  if (isExpense && transaction.reimbursableAmount > 0)
                    Text(
                      '$symbol ${transaction.reimbursableAmount.toStringAsFixed(2)} owed back',
                      style: TextStyle(
                        color: incomeColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  transaction.hasOriginalCurrency
                      ? '$sign ${currencySymbol(transaction.originalCurrency!)} '
                            '${transaction.originalAmount!.toStringAsFixed(2)}'
                      : '$sign $symbol ${transaction.amount.toStringAsFixed(2)}',
                  style: TextStyle(
                    color: amountColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (transaction.hasOriginalCurrency)
                  Text(
                    transaction.pendingConversion
                        ? 'Pending conversion'
                        : '≈ $symbol ${transaction.amount.toStringAsFixed(2)}',
                    style: TextStyle(
                      fontSize: 11,
                      color: transaction.pendingConversion
                          ? scheme.error
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                const SizedBox(height: 2),
                Text(
                  transaction.entryMethod == EntryMethod.ocr ? 'OCR' : 'MANUAL',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 10,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
