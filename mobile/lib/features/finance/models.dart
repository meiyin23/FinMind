import 'package:cloud_firestore/cloud_firestore.dart';

enum TransactionType { expense, income }

enum EntryMethod { manual, ocr }

/// Mirrors the CP1 data dictionary's Transaction table (Table 3.9).
/// categoryID is only meaningful for Expense transactions.
class TransactionModel {
  final String id;
  final String userID;
  final String? budgetID;
  final String? categoryID;
  final String merchantName;
  final double amount;
  final TransactionType transactionType;
  final DateTime transactionDate;
  final EntryMethod entryMethod;
  final String? note;
  final double reimbursableAmount;
  final String currency;
  final double? originalAmount;
  final String? originalCurrency;
  final bool pendingConversion;

  double get netAmount => amount - reimbursableAmount;

  /// True when this was recorded in a foreign currency and converted to
  /// MYR at entry time (FR-02l-style conversion, but for manual entries
  /// too) — [amount]/[currency] is always the official MYR figure that
  /// counts toward budgets/aggregates; [originalAmount]/[originalCurrency]
  /// is what the user actually paid, kept only for display.
  bool get hasOriginalCurrency => originalCurrency != null;

  TransactionModel({
    required this.id,
    required this.userID,
    this.budgetID,
    this.categoryID,
    required this.merchantName,
    required this.amount,
    required this.transactionType,
    required this.transactionDate,
    required this.entryMethod,
    this.note,
    this.reimbursableAmount = 0,
    this.currency = 'MYR',
    this.originalAmount,
    this.originalCurrency,
    this.pendingConversion = false,
  });

  factory TransactionModel.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data()!;
    return TransactionModel(
      id: doc.id,
      userID: d['userID'] as String,
      budgetID: d['budgetID'] as String?,
      categoryID: d['categoryID'] as String?,
      merchantName: d['merchantName'] as String? ?? '',
      amount: (d['amount'] as num).toDouble(),
      transactionType: (d['transactionType'] == 'Income')
          ? TransactionType.income
          : TransactionType.expense,
      transactionDate: (d['transactionDate'] as Timestamp).toDate(),
      entryMethod: (d['entryMethod'] == 'OCR')
          ? EntryMethod.ocr
          : EntryMethod.manual,
      note: d['note'] as String?,
      reimbursableAmount: (d['reimbursableAmount'] as num?)?.toDouble() ?? 0,
      currency: d['currency'] as String? ?? 'MYR',
      originalAmount: (d['originalAmount'] as num?)?.toDouble(),
      originalCurrency: d['originalCurrency'] as String?,
      pendingConversion: d['pendingConversion'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'userID': userID,
      'budgetID': budgetID,
      'categoryID': categoryID,
      'merchantName': merchantName,
      'amount': amount,
      'transactionType': transactionType == TransactionType.income
          ? 'Income'
          : 'Expense',
      'transactionDate': Timestamp.fromDate(transactionDate),
      'entryMethod': entryMethod == EntryMethod.ocr ? 'OCR' : 'Manual',
      'note': note,
      'reimbursableAmount': reimbursableAmount,
      'currency': currency,
      'originalAmount': originalAmount,
      'originalCurrency': originalCurrency,
      'pendingConversion': pendingConversion,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }
}

/// Mirrors the CP1 data dictionary's Budget table (Table 3.10). One overall
/// monthly budget per user — no categoryID field.
class BudgetModel {
  final String id;
  final String userID;
  final int budgetMonth;
  final int budgetYear;
  final double budgetLimit;
  final String currency;

  BudgetModel({
    required this.id,
    required this.userID,
    required this.budgetMonth,
    required this.budgetYear,
    required this.budgetLimit,
    this.currency = 'MYR',
  });

  factory BudgetModel.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data()!;
    return BudgetModel(
      id: doc.id,
      userID: d['userID'] as String,
      budgetMonth: d['budgetMonth'] as int,
      budgetYear: d['budgetYear'] as int,
      budgetLimit: (d['budgetLimit'] as num).toDouble(),
      currency: d['currency'] as String? ?? 'MYR',
    );
  }
}
