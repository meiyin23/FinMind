import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../core/api_client.dart';
import '../../core/currency.dart';
import '../../core/notifications_service.dart';
import '../auth/auth_repository.dart';
import 'models.dart';

/// Direct Firestore access for reads (per the CP2 plan's architecture note:
/// "reads that require no processing go directly to Firebase" — no AI or
/// recompute logic is involved in displaying the dashboard). Only the
/// backend Finance Agent endpoints (not yet built) handle transaction
/// writes that need AI categorization or OCR.
class FinanceRepository {
  final FirebaseFirestore _firestore;
  final String _uid;

  FinanceRepository({FirebaseFirestore? firestore, String? uid})
    : _firestore = firestore ?? FirebaseFirestore.instance,
      _uid = uid ?? FirebaseAuth.instance.currentUser!.uid;

  /// The current month's budget document, or null if the user hasn't set
  /// one yet (FR-04a).
  Stream<BudgetModel?> currentMonthBudget() {
    final now = DateTime.now();
    return _firestore
        .collection('budgets')
        .where('userID', isEqualTo: _uid)
        .where('budgetMonth', isEqualTo: now.month)
        .where('budgetYear', isEqualTo: now.year)
        .limit(1)
        .snapshots()
        .map(
          (snap) =>
              snap.docs.isEmpty ? null : BudgetModel.fromDoc(snap.docs.first),
        );
  }

  /// All of this month's transactions, newest first. Spent/income/net cash
  /// flow and the category breakdown are computed client-side from this
  /// stream rather than trusting a stored aggregate, since nothing has
  /// written to Budget.spentAmount yet (the Finance Agent write endpoints
  /// come later in the CP2 plan).
  Stream<List<TransactionModel>> currentMonthTransactions() {
    final now = DateTime.now();
    final startOfMonth = DateTime(now.year, now.month, 1);
    final startOfNextMonth = DateTime(now.year, now.month + 1, 1);
    return _firestore
        .collection('transactions')
        .where('userID', isEqualTo: _uid)
        .where(
          'transactionDate',
          isGreaterThanOrEqualTo: Timestamp.fromDate(startOfMonth),
        )
        .where(
          'transactionDate',
          isLessThan: Timestamp.fromDate(startOfNextMonth),
        )
        .orderBy('transactionDate', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map(TransactionModel.fromDoc).toList());
  }

  Stream<List<TransactionModel>> transactionsFrom(DateTime start) {
    return _firestore
        .collection('transactions')
        .where('userID', isEqualTo: _uid)
        .where(
          'transactionDate',
          isGreaterThanOrEqualTo: Timestamp.fromDate(start),
        )
        .orderBy('transactionDate', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map(TransactionModel.fromDoc).toList());
  }

  Future<void> setMonthlyBudgetLimit(
    double limit, {
    String currency = 'MYR',
  }) async {
    final now = DateTime.now();
    final existing = await _firestore
        .collection('budgets')
        .where('userID', isEqualTo: _uid)
        .where('budgetMonth', isEqualTo: now.month)
        .where('budgetYear', isEqualTo: now.year)
        .limit(1)
        .get();
    if (existing.docs.isNotEmpty) {
      await existing.docs.first.reference.update({
        'budgetLimit': limit,
        'currency': currency,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } else {
      await _firestore.collection('budgets').add({
        'userID': _uid,
        'budgetMonth': now.month,
        'budgetYear': now.year,
        'budgetLimit': limit,
        'currency': currency,
        'spentAmount': 0,
        'remainingAmount': limit,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
  }

  /// [amount] must always be the official MYR figure — the one that counts
  /// toward budgets/aggregates. If this was actually paid in a foreign
  /// currency (FR-02l-style, but for manual entries too — e.g. recording
  /// an expense while travelling), pass the real paid amount/currency as
  /// [originalAmount]/[originalCurrency] for display purposes only; they
  /// never affect budget math.
  Future<void> addManualTransaction({
    required String merchantName,
    required double amount,
    required TransactionType transactionType,
    String? categoryID,
    String? note,
    EntryMethod entryMethod = EntryMethod.manual,
    DateTime? transactionDate,
    double reimbursableAmount = 0,
    String currency = 'MYR',
    double? originalAmount,
    String? originalCurrency,
    bool pendingConversion = false,
  }) async {
    final date = transactionDate ?? DateTime.now();
    String? budgetID;
    double? budgetLimit;
    if (transactionType == TransactionType.expense) {
      final budgetQuery = await _firestore
          .collection('budgets')
          .where('userID', isEqualTo: _uid)
          .where('budgetMonth', isEqualTo: date.month)
          .where('budgetYear', isEqualTo: date.year)
          .limit(1)
          .get();
      if (budgetQuery.docs.isNotEmpty) {
        budgetID = budgetQuery.docs.first.id;
        budgetLimit = (budgetQuery.docs.first.data()['budgetLimit'] as num?)
            ?.toDouble();
      }
    }

    final netAmount = amount - reimbursableAmount;
    final now = DateTime.now();
    final isCurrentMonth = date.year == now.year && date.month == now.month;
    double? spentBeforeThisMonth;
    if (!pendingConversion &&
        transactionType == TransactionType.expense &&
        isCurrentMonth &&
        budgetLimit != null &&
        budgetLimit > 0) {
      final existing = await currentMonthTransactions().first;
      spentBeforeThisMonth = existing
          .where(
            (t) =>
                t.transactionType == TransactionType.expense &&
                !t.pendingConversion,
          )
          .fold<double>(0, (total, t) => total + t.netAmount);
    }

    final transaction = TransactionModel(
      id: '',
      userID: _uid,
      budgetID: budgetID,
      categoryID: transactionType == TransactionType.expense
          ? categoryID
          : null,
      merchantName: merchantName,
      amount: amount,
      transactionType: transactionType,
      transactionDate: date,
      entryMethod: entryMethod,
      note: note,
      reimbursableAmount: transactionType == TransactionType.expense
          ? reimbursableAmount
          : 0,
      currency: currency,
      originalAmount: originalAmount,
      originalCurrency: originalCurrency,
      pendingConversion: pendingConversion,
    );
    await _firestore.collection('transactions').add(transaction.toMap());

    if (spentBeforeThisMonth != null && budgetLimit != null) {
      final spentAfter = spentBeforeThisMonth + netAmount;
      final justCrossedOverBudget =
          spentBeforeThisMonth <= budgetLimit && spentAfter > budgetLimit;
      if (justCrossedOverBudget) {
        final alertsEnabled = await AuthRepository()
            .budgetWarningAlertsEnabled()
            .first;
        if (alertsEnabled) {
          final symbol = currencySymbol(currency);
          await NotificationsService().showBudgetExceeded(
            title: 'Over budget this month',
            body:
                'You\'ve exceeded your $symbol ${budgetLimit.toStringAsFixed(2)} '
                'monthly budget.',
          );
        }
      }
    }
  }

  Future<void> deleteTransaction(String transactionId) {
    return _firestore.collection('transactions').doc(transactionId).delete();
  }

  Future<void> updateTransaction({
    required String transactionId,
    required String merchantName,
    required double amount,
    required TransactionType transactionType,
    String? categoryID,
    String? note,
    required DateTime transactionDate,
    double reimbursableAmount = 0,
    double? originalAmount,
    String? originalCurrency,
    bool pendingConversion = false,
  }) async {
    String? budgetID;
    if (transactionType == TransactionType.expense) {
      final budgetQuery = await _firestore
          .collection('budgets')
          .where('userID', isEqualTo: _uid)
          .where('budgetMonth', isEqualTo: transactionDate.month)
          .where('budgetYear', isEqualTo: transactionDate.year)
          .limit(1)
          .get();
      if (budgetQuery.docs.isNotEmpty) {
        budgetID = budgetQuery.docs.first.id;
      }
    }
    await _firestore.collection('transactions').doc(transactionId).update({
      'budgetID': budgetID,
      'pendingConversion': pendingConversion,
      'categoryID': transactionType == TransactionType.expense
          ? categoryID
          : null,
      'merchantName': merchantName,
      'amount': amount,
      'transactionType': transactionType == TransactionType.income
          ? 'Income'
          : 'Expense',
      'transactionDate': Timestamp.fromDate(transactionDate),
      'note': note,
      'reimbursableAmount': transactionType == TransactionType.expense
          ? reimbursableAmount
          : 0,
      'originalAmount': originalAmount,
      'originalCurrency': originalCurrency,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Live MYR<->foreign exchange rate, for converting a manually-entered
  /// foreign-currency amount to the official MYR figure at save time.
  Future<double> fetchExchangeRate({
    required String fromCode,
    required String toCode,
  }) async {
    final idToken = await FirebaseAuth.instance.currentUser!.getIdToken();
    final response = await ApiClient().get(
      '/currency/rate?from_code=$fromCode&to_code=$toCode',
      idToken: idToken!,
    );
    return (response['rate'] as num).toDouble();
  }

  /// Converts any transaction saved while offline in a foreign currency
  /// (where [addManualTransaction] couldn't fetch a live rate, so it fell
  /// back to storing the original foreign-currency figures as a
  /// placeholder MYR amount) now that a rate can actually be fetched.
  /// Safe to call opportunistically — a transaction that's still
  /// unreachable (still offline) is simply left pending for next time.
  Future<void> resolvePendingConversions() async {
    final pending = await _firestore
        .collection('transactions')
        .where('userID', isEqualTo: _uid)
        .where('pendingConversion', isEqualTo: true)
        .get();
    for (final doc in pending.docs) {
      final data = doc.data();
      final originalCurrency = data['originalCurrency'] as String?;
      if (originalCurrency == null) continue;
      try {
        final rate = await fetchExchangeRate(
          fromCode: originalCurrency,
          toCode: 'MYR',
        );
        final placeholderAmount = (data['amount'] as num).toDouble();
        final placeholderReimbursable =
            (data['reimbursableAmount'] as num?)?.toDouble() ?? 0;
        await doc.reference.update({
          'amount': double.parse((placeholderAmount * rate).toStringAsFixed(2)),
          'reimbursableAmount': double.parse(
            (placeholderReimbursable * rate).toStringAsFixed(2),
          ),
          'pendingConversion': false,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      } catch (_) {
        continue;
      }
    }
  }
}
