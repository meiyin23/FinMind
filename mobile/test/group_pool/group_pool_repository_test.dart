import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/group_pool/group_pool_repository.dart';
import 'package:mobile/features/group_pool/models.dart';

GroupExpenseModel _expense({
  required String id,
  required double amount,
  required String paidByUid,
}) {
  return GroupExpenseModel(
    id: id,
    groupId: 'g1',
    description: 'test expense',
    amount: amount,
    currency: 'MYR',
    paidByUid: paidByUid,
    splitMethod: SplitMethod.equal,
    date: DateTime(2026, 1, 1),
    entryMethod: 'manual',
    createdAt: DateTime(2026, 1, 1),
  );
}

ExpenseSplitModel _split({
  required String expenseId,
  required String memberUid,
  required double amount,
}) {
  return ExpenseSplitModel(
    id: '$expenseId-$memberUid',
    expenseId: expenseId,
    groupId: 'g1',
    memberUid: memberUid,
    amount: amount,
  );
}

SettlementTransactionModel _paid({
  required String fromUid,
  required String toUid,
  required double amount,
}) {
  return SettlementTransactionModel(
    id: '$fromUid-$toUid',
    groupId: 'g1',
    fromUid: fromUid,
    toUid: toUid,
    amount: amount,
    createdAt: DateTime(2026, 1, 2),
  );
}

void main() {
  group('computeGroupBalances', () {
    test('single expense split equally across three members', () {
      final expenses = [_expense(id: 'e1', amount: 90, paidByUid: 'a')];
      final splits = [
        _split(expenseId: 'e1', memberUid: 'a', amount: 30),
        _split(expenseId: 'e1', memberUid: 'b', amount: 30),
        _split(expenseId: 'e1', memberUid: 'c', amount: 30),
      ];
      final balances = computeGroupBalances(expenses, splits);
      expect(balances['a'], 60); // paid 90, owes 30 back to the pool
      expect(balances['b'], -30);
      expect(balances['c'], -30);
    });

    test('multiple expenses accumulate per member', () {
      final expenses = [
        _expense(id: 'e1', amount: 60, paidByUid: 'a'),
        _expense(id: 'e2', amount: 40, paidByUid: 'b'),
      ];
      final splits = [
        _split(expenseId: 'e1', memberUid: 'a', amount: 30),
        _split(expenseId: 'e1', memberUid: 'b', amount: 30),
        _split(expenseId: 'e2', memberUid: 'a', amount: 20),
        _split(expenseId: 'e2', memberUid: 'b', amount: 20),
      ];
      final balances = computeGroupBalances(expenses, splits);
      // a: +60 (paid e1) -30 (owes e1 share) -20 (owes e2 share) = +10
      // b: +40 (paid e2) -30 (owes e1 share) -20 (owes e2 share) = -10
      expect(balances['a'], closeTo(10, 0.001));
      expect(balances['b'], closeTo(-10, 0.001));
    });
  });

  group('computeNetGroupBalances', () {
    test('a paid settlement nets out the raw balance', () {
      final expenses = [_expense(id: 'e1', amount: 60, paidByUid: 'a')];
      final splits = [
        _split(expenseId: 'e1', memberUid: 'a', amount: 30),
        _split(expenseId: 'e1', memberUid: 'b', amount: 30),
      ];
      // Before any settlement: a is owed 30, b owes 30.
      final raw = computeGroupBalances(expenses, splits);
      expect(raw['a'], 30);
      expect(raw['b'], -30);

      // b pays a the full 30 — should net both to zero.
      final net = computeNetGroupBalances(expenses, splits, [
        _paid(fromUid: 'b', toUid: 'a', amount: 30),
      ]);
      expect(net['a'], closeTo(0, 0.001));
      expect(net['b'], closeTo(0, 0.001));
    });

    test('a partial settlement leaves the remainder owed', () {
      final expenses = [_expense(id: 'e1', amount: 60, paidByUid: 'a')];
      final splits = [
        _split(expenseId: 'e1', memberUid: 'a', amount: 30),
        _split(expenseId: 'e1', memberUid: 'b', amount: 30),
      ];
      final net = computeNetGroupBalances(expenses, splits, [
        _paid(fromUid: 'b', toUid: 'a', amount: 10),
      ]);
      expect(net['a'], closeTo(20, 0.001));
      expect(net['b'], closeTo(-20, 0.001));
    });
  });

  group('GroupPoolRepository.itemizedSplit', () {
    test('sums items onto the member each is assigned to', () {
      final items = [
        ReceiptItemDraft(name: 'Fried rice', amount: 12.50),
        ReceiptItemDraft(name: 'Teh tarik', amount: 3.50),
        ReceiptItemDraft(name: 'Noodles', amount: 11.00),
      ];
      final splits = GroupPoolRepository.itemizedSplit(items, [
        ['a'],
        ['a'],
        ['b'],
      ]);
      expect(splits['a'], closeTo(16.00, 0.001));
      expect(splits['b'], closeTo(11.00, 0.001));
    });

    test('divides a shared item evenly across everyone assigned to it', () {
      final items = [ReceiptItemDraft(name: 'Pizza', amount: 30.00)];
      final splits = GroupPoolRepository.itemizedSplit(items, [
        ['a', 'b', 'c'],
      ]);
      expect(splits['a'], closeTo(10.00, 0.001));
      expect(splits['b'], closeTo(10.00, 0.001));
      expect(splits['c'], closeTo(10.00, 0.001));
    });

    test('rounds each member total to 2 decimal places', () {
      final items = [
        ReceiptItemDraft(name: 'x', amount: 10.005),
        ReceiptItemDraft(name: 'y', amount: 0.001),
      ];
      final splits = GroupPoolRepository.itemizedSplit(items, [
        ['a'],
        ['a'],
      ]);
      expect(splits['a'], 10.01);
    });
  });

  group('GroupPoolRepository.equalSplit', () {
    test('splits evenly when the amount divides cleanly', () {
      final splits = GroupPoolRepository.equalSplit(90, ['a', 'b', 'c']);
      expect(splits['a'], 30);
      expect(splits['b'], 30);
      expect(splits['c'], 30);
    });

    test(
      'rounding remainder goes to the last member, total matches exactly',
      () {
        final splits = GroupPoolRepository.equalSplit(100, ['a', 'b', 'c']);
        final total = splits.values.fold<double>(0, (sum, v) => sum + v);
        expect(total, closeTo(100, 0.001));
        // First two members get the same base share; the last absorbs the
        // rounding remainder so the three don't have to be identical.
        expect(splits['a'], splits['b']);
      },
    );

    test('empty member list returns an empty split', () {
      expect(GroupPoolRepository.equalSplit(100, []), isEmpty);
    });
  });
}
