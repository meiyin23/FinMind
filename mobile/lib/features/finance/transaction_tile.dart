import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../core/currency.dart';
import '../../core/semantic_colors.dart';
import 'category.dart';
import 'models.dart';

class TransactionTile extends StatelessWidget {
  final TransactionModel transaction;
  final ColorScheme scheme;
  final VoidCallback? onTap;
  const TransactionTile({
    super.key,
    required this.transaction,
    required this.scheme,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isExpense = transaction.transactionType == TransactionType.expense;
    final category = ExpenseCategory.fromId(transaction.categoryID);
    final amountColor = isExpense ? expenseColor : incomeColor;
    final sign = isExpense ? '-' : '+';
    final symbol = currencySymbol(transaction.currency);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: isExpense
                  ? category.color.withValues(alpha: 0.18)
                  : incomeColor.withValues(alpha: 0.18),
              child: Icon(
                isExpense ? category.icon : Icons.arrow_upward_rounded,
                size: 18,
                color: isExpense ? category.color : incomeColor,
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
                  Text(
                    isExpense ? category.label : 'Income',
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                  if (isExpense && transaction.reimbursableAmount > 0)
                    Text(
                      '$symbol ${transaction.reimbursableAmount.toStringAsFixed(2)} owed back',
                      style: TextStyle(
                        color: AppTheme.accentOnSurface(scheme),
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
              ],
            ),
          ],
        ),
      ),
    );
  }
}
