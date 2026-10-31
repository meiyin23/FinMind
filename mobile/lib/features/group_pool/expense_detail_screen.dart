import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/avatar_colors.dart';
import '../../core/currency.dart';
import 'add_group_expense_screen.dart';
import 'group_pool_repository.dart';
import 'models.dart';

/// Group Pool Agent — Expense detail: who paid, and the split breakdown
/// (FR-06d/k). Reached by tapping an expense in the Expenses tab.
class ExpenseDetailScreen extends StatelessWidget {
  final GroupModel group;
  final GroupExpenseModel expense;
  final List<GroupMemberModel> members;
  const ExpenseDetailScreen({
    super.key,
    required this.group,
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

  Future<void> _editExpense(
    BuildContext context,
    GroupPoolRepository repository,
  ) async {
    final items = expense.splitMethod == SplitMethod.itemized
        ? await repository.expenseItems(expense.id, expense.groupId).first
        : const <GroupExpenseItemModel>[];
    final splits = await repository
        .expenseSplitsFor(expense.id, expense.groupId)
        .first;
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AddGroupExpenseScreen(
          group: group,
          members: members,
          existingExpense: expense,
          existingItems: items,
          existingSplits: splits,
        ),
      ),
    );
  }

  Future<void> _deleteExpense(
    BuildContext context,
    GroupPoolRepository repository,
  ) async {
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('Delete expense?'),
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
    if (confirmed != true) return;
    await repository.deleteExpense(expense.id, expense.groupId);
    if (context.mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final symbol = currencySymbol(expense.currency);
    final repository = GroupPoolRepository();
    final payer = _memberFor(expense.paidByUid);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Expense'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_rounded),
            tooltip: 'Edit expense',
            onPressed: () => _editExpense(context, repository),
          ),
          IconButton(
            icon: Icon(Icons.delete_rounded, color: scheme.error),
            tooltip: 'Delete expense',
            onPressed: () => _deleteExpense(context, repository),
          ),
        ],
      ),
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
            if (expense.splitMethod == SplitMethod.itemized) ...[
              const SizedBox(height: 24),
              Text('Items', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 10),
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
                        _ItemRow(
                          members: item.assignedToUids.map(_memberFor).toList(),
                          uids: item.assignedToUids,
                          label: item.name,
                          amount: item.amount,
                          symbol: symbol,
                          scheme: scheme,
                        ),
                    ],
                  );
                },
              ),
            ],
            const SizedBox(height: 24),
            Text(
              'Split breakdown',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(16),
              ),
              child: StreamBuilder<List<ExpenseSplitModel>>(
                stream: repository.expenseSplitsFor(
                  expense.id,
                  expense.groupId,
                ),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        'Could not load splits',
                        style: TextStyle(color: scheme.error),
                      ),
                    );
                  }
                  if (!snapshot.hasData) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 10),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  final splits = List<ExpenseSplitModel>.from(snapshot.data!)
                    ..sort((a, b) => b.amount.compareTo(a.amount));
                  final owedToPayer = splits.where(
                    (s) => s.memberUid != expense.paidByUid && s.amount > 0.01,
                  );
                  final payerName =
                      _memberFor(expense.paidByUid)?.displayName ?? 'Someone';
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
                      if (owedToPayer.isNotEmpty) ...[
                        Divider(color: scheme.outlineVariant, height: 20),
                        for (final split in owedToPayer)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Text(
                              '${_memberFor(split.memberUid)?.displayName ?? 'Someone'} '
                              'owes $payerName '
                              '$symbol ${split.amount.toStringAsFixed(2)}',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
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

class _ItemRow extends StatelessWidget {
  final List<GroupMemberModel?> members;
  final List<String> uids;
  final String label;
  final double amount;
  final String symbol;
  final ColorScheme scheme;
  const _ItemRow({
    required this.members,
    required this.uids,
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
          SizedBox(
            height: 28,
            width: 14 + 16.0 * uids.length.clamp(1, 4),
            child: Stack(
              children: [
                for (final (j, uid) in uids.take(4).toList().indexed)
                  Positioned(
                    left: j * 16.0,
                    child: CircleAvatar(
                      radius: 14,
                      backgroundColor: scheme.surface,
                      child: CircleAvatar(
                        radius: 12,
                        backgroundColor: avatarColorFor(uid),
                        child: Text(
                          members[j]?.initials ?? '?',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label),
                if (uids.length > 1)
                  Text(
                    'split ${uids.length} ways',
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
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
