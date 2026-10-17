import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/finance/models.dart';

void main() {
  group('TransactionModel.netAmount', () {
    test('subtracts the reimbursable amount from the total', () {
      final tx = TransactionModel(
        id: 't1',
        userID: 'u1',
        merchantName: 'Grab',
        amount: 100,
        transactionType: TransactionType.expense,
        transactionDate: DateTime(2026, 1, 1),
        entryMethod: EntryMethod.manual,
        reimbursableAmount: 30,
        currency: 'MYR',
      );
      expect(tx.netAmount, 70);
    });

    test('defaults to the full amount when nothing is reimbursable', () {
      final tx = TransactionModel(
        id: 't1',
        userID: 'u1',
        merchantName: 'Grab',
        amount: 100,
        transactionType: TransactionType.expense,
        transactionDate: DateTime(2026, 1, 1),
        entryMethod: EntryMethod.manual,
        reimbursableAmount: 0,
        currency: 'MYR',
      );
      expect(tx.netAmount, 100);
    });
  });
}
