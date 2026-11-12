import 'package:flutter/material.dart';

import '../../core/currency.dart';
import '../../core/tap_scale.dart';
import 'category.dart';
import 'finance_repository.dart';
import 'models.dart';

class _DraftItem {
  final String filename;
  final String? error;
  bool included;
  final TextEditingController amountController;
  final TextEditingController merchantController;
  ExpenseCategory? category;
  DateTime date;
  bool dateMissing;
  final String currency;
  final double? originalAmount;
  final String? originalCurrency;

  _DraftItem({
    required this.filename,
    required this.error,
    required double? amount,
    required String? merchant,
    required String? categoryId,
    required this.date,
    required this.dateMissing,
    this.currency = 'MYR',
    this.originalAmount,
    this.originalCurrency,
  }) : included = error == null,
       amountController = TextEditingController(
         text: amount == null ? '' : amount.toStringAsFixed(2),
       ),
       merchantController = TextEditingController(text: merchant ?? ''),
       category = ExpenseCategory.fromId(categoryId);

  void dispose() {
    amountController.dispose();
    merchantController.dispose();
  }
}

class BatchScanReviewScreen extends StatefulWidget {
  final List<Map<String, dynamic>> results;
  const BatchScanReviewScreen({super.key, required this.results});

  @override
  State<BatchScanReviewScreen> createState() => _BatchScanReviewScreenState();
}

class _BatchScanReviewScreenState extends State<BatchScanReviewScreen> {
  late final List<_DraftItem> _items = widget.results.map((r) {
    final parsedDate = DateTime.tryParse(
      r['transaction_date'] as String? ?? '',
    );
    return _DraftItem(
      filename: r['filename'] as String? ?? 'Receipt',
      error: r['error'] as String?,
      amount: (r['amount'] as num?)?.toDouble(),
      merchant: r['merchant_name'] as String?,
      categoryId: r['category'] as String?,
      date: parsedDate ?? DateTime.now(),
      dateMissing: parsedDate == null,
      currency: r['currency'] as String? ?? 'MYR',
      originalAmount: (r['original_amount'] as num?)?.toDouble(),
      originalCurrency: r['original_currency'] as String?,
    );
  }).toList();

  bool _isSaving = false;
  String? _errorMessage;

  @override
  void dispose() {
    for (final item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  int get _includedCount => _items.where((i) => i.included).length;

  Future<void> _saveAll() async {
    setState(() => _errorMessage = null);
    final toSave = _items.where((i) => i.included).toList();
    for (final item in toSave) {
      final amount = double.tryParse(item.amountController.text.trim());
      if (amount == null || amount <= 0) {
        setState(
          () => _errorMessage =
              'Check the amount for "${item.merchantController.text}".',
        );
        return;
      }
      if (item.merchantController.text.trim().isEmpty) {
        setState(
          () => _errorMessage =
              'Enter a merchant name for every included receipt.',
        );
        return;
      }
      if (item.category == null) {
        setState(
          () => _errorMessage =
              'Select a category for "${item.merchantController.text}".',
        );
        return;
      }
    }

    setState(() => _isSaving = true);
    try {
      final repo = FinanceRepository();
      for (final item in toSave) {
        await repo.addManualTransaction(
          merchantName: item.merchantController.text.trim(),
          amount: double.parse(item.amountController.text.trim()),
          transactionType: TransactionType.expense,
          categoryID: item.category!.id,
          entryMethod: EntryMethod.ocr,
          transactionDate: item.date,
          currency: item.currency,
          originalAmount: item.originalAmount,
          originalCurrency: item.originalCurrency,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() => _errorMessage = 'Could not save: $e');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _pickDate(_DraftItem item) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: item.date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() {
        item.date = picked;
        item.dateMissing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text('Review ${_items.length} Receipts')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                itemCount: _items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 14),
                itemBuilder: (context, index) => _DraftCard(
                  item: _items[index],
                  scheme: scheme,
                  onToggleIncluded: () => setState(
                    () => _items[index].included = !_items[index].included,
                  ),
                  onPickDate: () => _pickDate(_items[index]),
                  onCategorySelected: (c) =>
                      setState(() => _items[index].category = c),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_errorMessage != null) ...[
                    Text(_errorMessage!, style: TextStyle(color: scheme.error)),
                    const SizedBox(height: 12),
                  ],
                  Text(
                    'AI-extracted receipt data — not financial advice.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: (_isSaving || _includedCount == 0)
                        ? null
                        : _saveAll,
                    child: _isSaving
                        ? SizedBox(
                            height: 22,
                            width: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.4,
                              color: scheme.onPrimary,
                            ),
                          )
                        : Text(
                            'Save $_includedCount Transaction${_includedCount == 1 ? '' : 's'}',
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DraftCard extends StatelessWidget {
  final _DraftItem item;
  final ColorScheme scheme;
  final VoidCallback onToggleIncluded;
  final VoidCallback onPickDate;
  final ValueChanged<ExpenseCategory> onCategorySelected;
  const _DraftCard({
    required this.item,
    required this.scheme,
    required this.onToggleIncluded,
    required this.onPickDate,
    required this.onCategorySelected,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
        border: item.error != null
            ? Border.all(color: scheme.error, width: 1.2)
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item.filename,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Checkbox(
                value: item.included,
                onChanged: item.error == null
                    ? (_) => onToggleIncluded()
                    : null,
              ),
            ],
          ),
          if (item.error != null)
            Text(item.error!, style: TextStyle(color: scheme.error))
          else ...[
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: item.merchantController,
                    decoration: const InputDecoration(labelText: 'Merchant'),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 110,
                  child: TextField(
                    controller: item.amountController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Amount (${currencySymbol(item.currency)})',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onPickDate,
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: 'Date',
                  helperText: item.dateMissing
                      ? 'No date found — please check'
                      : null,
                  helperStyle: TextStyle(color: scheme.error),
                ),
                child: Text(
                  '${item.date.day}/${item.date.month}/${item.date.year}',
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: ExpenseCategory.values.map((c) {
                final selected = item.category == c;
                return TapScale(
                  child: ChoiceChip(
                    label: Text(c.label),
                    avatar: Icon(
                      c.icon,
                      size: 16,
                      color: selected ? scheme.onPrimary : c.color,
                    ),
                    selected: selected,
                    onSelected: (_) => onCategorySelected(c),
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }
}
