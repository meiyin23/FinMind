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

  double get netAmount => amount - reimbursableAmount;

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
