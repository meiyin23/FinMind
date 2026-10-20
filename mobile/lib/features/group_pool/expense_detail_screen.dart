import 'package:flutter/material.dart';

import '../../core/avatar_colors.dart';
import '../../core/currency.dart';
import 'group_pool_repository.dart';
import 'models.dart';

/// Group Pool Agent — Expense detail: who paid, and who owes what
/// (FR-06d/k). Reached by tapping an expense in the Expenses tab.
class ExpenseDetailScreen extends StatelessWidget {
  final GroupExpenseModel expense;
  final List<GroupMemberModel> members;
  const ExpenseDetailScreen({
    super.key,
    required this.expense,
    required this.members,
  });

  GroupMemberModel? _memberFor(String uid) {
    for (final m in members) {
      if (m.uid == uid) return m;
    }
    return null;
  }

  String get _splitLabel {
    switch (expense.splitMethod) {
      case SplitMethod.equal:
        return 'Split equally';
      case SplitMethod.custom:
        return 'Custom split';
      case SplitMethod.itemized:
        return 'Split by item';
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final symbol = currencySymbol(expense.currency);
    final repository = GroupPoolRepository();
    final payer = _memberFor(expense.paidByUid);

    return Scaffold(
      appBar: AppBar(title: const Text('Expense')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            Text(
              expense.description,
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              '${expense.date.day}/${expense.date.month}/${expense.date.year} · $_splitLabel',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: avatarColorFor(expense.paidByUid),
                    child: Text(
                      payer?.initials ?? '?',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${payer?.displayName ?? 'Someone'} paid',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          'Total expense',
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '$symbol ${expense.amount.toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Text(
              expense.splitMethod == SplitMethod.itemized
                  ? 'Items'
                  : 'Who owes what',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 10),
            if (expense.splitMethod == SplitMethod.itemized)
              StreamBuilder<List<GroupExpenseItemModel>>(
                stream: repository.expenseItems(expense.id, expense.groupId),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Text(
                      'Could not load items',
                      style: TextStyle(color: scheme.error),
                    );
                  }
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final items = snapshot.data!;
                  return Column(
                    children: [
                      for (final item in items)
                        _Row(
                          member: _memberFor(item.assignedToUid),
                          uid: item.assignedToUid,
                          label: item.name,
                          amount: item.amount,
                          symbol: symbol,
                          scheme: scheme,
                        ),
                    ],
                  );
                },
              )
            else
              StreamBuilder<List<ExpenseSplitModel>>(
                stream: repository.expenseSplitsFor(
                  expense.id,
                  expense.groupId,
                ),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Text(
                      'Could not load splits',
                      style: TextStyle(color: scheme.error),
                    );
                  }
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final splits = List<ExpenseSplitModel>.from(snapshot.data!)
                    ..sort((a, b) => b.amount.compareTo(a.amount));
                  return Column(
                    children: [
                      for (final split in splits)
                        _Row(
                          member: _memberFor(split.memberUid),
                          uid: split.memberUid,
                          label:
                              _memberFor(split.memberUid)?.displayName ??
                              'Someone',
                          amount: split.amount,
                          symbol: symbol,
                          scheme: scheme,
                        ),
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final GroupMemberModel? member;
  final String uid;
  final String label;
  final double amount;
  final String symbol;
  final ColorScheme scheme;
  const _Row({
    required this.member,
    required this.uid,
    required this.label,
    required this.amount,
    required this.symbol,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor: avatarColorFor(uid),
            child: Text(
              member?.initials ?? '?',
              style: const TextStyle(color: Colors.white, fontSize: 10),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(label)),
          Text(
            '$symbol ${amount.toStringAsFixed(2)}',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}
