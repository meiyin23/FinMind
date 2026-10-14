import 'dart:math';

/// A suggested (not yet paid) transfer from one member to another, computed
/// by [computeMinimumTransfers].
class SettlementTransfer {
  final String fromUid;
  final String toUid;
  final double amount;
  SettlementTransfer({
    required this.fromUid,
    required this.toUid,
    required this.amount,
  });
}

/// Greedy largest-creditor/largest-debtor matching (FR-06l) — the standard
/// practical approach used by expense-splitting apps. Repeatedly pairs
/// whoever is owed the most with whoever owes the most, transfers the
/// smaller of the two amounts, and repeats until every balance is zero.
/// Not a formally-proven minimum in every case (that's NP-hard in
/// general), but it minimizes transfers far better than naively settling
/// every pairwise debt, and is the accepted standard for this problem.
List<SettlementTransfer> computeMinimumTransfers(Map<String, double> balances) {
  final working = <String, double>{};
  for (final entry in balances.entries) {
    if (entry.value.abs() > 0.01) working[entry.key] = entry.value;
  }

  final transfers = <SettlementTransfer>[];
  while (true) {
    String? maxCreditor;
    var maxCredit = 0.01;
    String? maxDebtor;
    var maxDebt = -0.01;

    working.forEach((uid, balance) {
      if (balance > maxCredit) {
        maxCredit = balance;
        maxCreditor = uid;
      }
      if (balance < maxDebt) {
        maxDebt = balance;
        maxDebtor = uid;
      }
    });

    if (maxCreditor == null || maxDebtor == null) break;
    final amount = double.parse(min(maxCredit, -maxDebt).toStringAsFixed(2));
    if (amount <= 0) break;

    transfers.add(
      SettlementTransfer(
        fromUid: maxDebtor!,
        toUid: maxCreditor!,
        amount: amount,
      ),
    );
    working[maxDebtor!] = working[maxDebtor!]! + amount;
    working[maxCreditor!] = working[maxCreditor!]! - amount;
  }
  return transfers;
}
