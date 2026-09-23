import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/hero_icon_avatar.dart';
import '../../core/segmented_toggle.dart';
import '../../core/tap_scale.dart';
import 'category.dart';
import 'finance_repository.dart';
import 'models.dart';

/// Add Transaction (CP1 §3.6.11.2, Fig 3.34-3.35). Manual entry is fully
/// wired (FR-02a). Scan Receipt's UI is built to the same shape as the
/// prototype, but the actual OCR/AI pipeline (FR-02e/f/g) isn't connected
/// yet — it needs the backend's Google Cloud Vision + OpenAI integration,
/// which comes once those accounts are set up. Tapping "Scan Receipt"
/// currently shows a "not available yet" message rather than pretending to
/// process the image.
class AddTransactionScreen extends StatefulWidget {
  final bool initialScanMode;
  final String? heroTag;
  const AddTransactionScreen({super.key, this.initialScanMode = false, this.heroTag});

  @override
  State<AddTransactionScreen> createState() => _AddTransactionScreenState();
}

class _AddTransactionScreenState extends State<AddTransactionScreen> {
  late bool _isScanMode = widget.initialScanMode;
  bool _isIncome = false;
  final _amountController = TextEditingController();
  final _merchantController = TextEditingController();
  final _noteController = TextEditingController();
  ExpenseCategory? _selectedCategory;
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void dispose() {
    _amountController.dispose();
    _merchantController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickReceiptImage() async {
    final picker = ImagePicker();
    final image = await picker.pickImage(source: ImageSource.camera);
    if (image == null) return;
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Receipt scanning is not available yet.')),
    );
  }

  Future<void> _save() async {
    final amount = double.tryParse(_amountController.text.trim());
    setState(() => _errorMessage = null);
    if (amount == null || amount <= 0) {
      setState(() => _errorMessage = 'Enter a valid amount.');
      return;
    }
    if (_merchantController.text.trim().isEmpty) {
      setState(() => _errorMessage = _isIncome ? 'Enter a source.' : 'Enter a merchant name.');
      return;
    }
    if (!_isIncome && _selectedCategory == null) {
      setState(() => _errorMessage = 'Select a category.');
      return;
    }

    setState(() => _isSaving = true);
    try {
      await FinanceRepository().addManualTransaction(
        merchantName: _merchantController.text.trim(),
        amount: amount,
        transactionType: _isIncome ? TransactionType.income : TransactionType.expense,
        categoryID: _isIncome ? null : _selectedCategory?.id,
        note: _noteController.text.trim().isEmpty ? null : _noteController.text.trim(),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      setState(() => _errorMessage = 'Could not save: $e');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (widget.heroTag != null)
                    Hero(
                      tag: widget.heroTag!,
                      child: HeroIconAvatar(
                        icon: Icons.receipt_long_rounded,
                        background: scheme.primary,
                        foreground: scheme.onPrimary,
                        size: 44,
                      ),
                    )
                  else
                    HeroIconAvatar(
                      icon: Icons.receipt_long_rounded,
                      background: scheme.primary,
                      foreground: scheme.onPrimary,
                      size: 44,
                    ),
                  const SizedBox(width: 14),
                  Text('Add Transaction', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                ],
              ),
              const SizedBox(height: 20),
              SegmentedToggle(
                leftLabel: 'Manual',
                rightLabel: 'Scan Receipt',
                isRightSelected: _isScanMode,
                selectedColor: scheme.primary,
                selectedTextColor: scheme.onPrimary,
                onChanged: (v) => setState(() => _isScanMode = v),
              ),
              const SizedBox(height: 20),
              if (_isScanMode)
                _ScanReceiptPanel(scheme: scheme, onScan: _pickReceiptImage)
              else ...[
                _DebitCreditSelector(
                  isIncome: _isIncome,
                  scheme: scheme,
                  onChanged: (v) => setState(() {
                    _isIncome = v;
                    _selectedCategory = null;
                  }),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _amountController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
                  decoration: const InputDecoration(labelText: 'Amount (MYR)', hintText: '0.00'),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _merchantController,
                  decoration: InputDecoration(
                    labelText: _isIncome ? 'Source' : 'Merchant',
                    hintText: _isIncome ? 'e.g. Salary, Freelance' : 'e.g. Grab, Watsons',
                  ),
                ),
                if (_isIncome) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: incomeSourceSuggestions.map((s) {
                      return TapScale(
                        child: ActionChip(
                          label: Text(s),
                          onPressed: () => _merchantController.text = s,
                        ),
                      );
                    }).toList(),
                  ),
                ],
                if (!_isIncome) ...[
                  const SizedBox(height: 20),
                  Text('Category', style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: ExpenseCategory.values.map((c) {
                      final selected = _selectedCategory == c;
                      return TapScale(
                        child: ChoiceChip(
                          label: Text(c.label),
                          avatar: Icon(c.icon, size: 16, color: selected ? scheme.onPrimary : c.color),
                          selected: selected,
                          onSelected: (_) => setState(() => _selectedCategory = c),
                        ),
                      );
                    }).toList(),
                  ),
                ],
                const SizedBox(height: 20),
                TextField(
                  controller: _noteController,
                  decoration: const InputDecoration(labelText: 'Note (optional)'),
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 16),
                  Text(_errorMessage!, style: TextStyle(color: scheme.error)),
                ],
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _isSaving ? null : _save,
                  child: _isSaving
                      ? SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.4, color: scheme.onPrimary),
                        )
                      : Text(_isIncome ? 'Save Income' : 'Save Expense'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DebitCreditSelector extends StatelessWidget {
  final bool isIncome;
  final ColorScheme scheme;
  final ValueChanged<bool> onChanged;
  const _DebitCreditSelector({required this.isIncome, required this.scheme, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _DirectionCard(
            title: 'DEBIT',
            subtitle: 'Money out · Expense',
            icon: Icons.arrow_downward_rounded,
            iconColor: const Color(0xFFE0805C),
            selected: !isIncome,
            selectedGradient: const LinearGradient(
              colors: [Color(0xFF4A2420), Color(0xFF6B342C)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            scheme: scheme,
            onTap: () => onChanged(false),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _DirectionCard(
            title: 'CREDIT',
            subtitle: 'Money in · Income',
            icon: Icons.arrow_upward_rounded,
            iconColor: scheme.primary,
            selected: isIncome,
            selectedGradient: const LinearGradient(
              colors: [Color(0xFF1F4A2E), Color(0xFF3FAA6B)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            scheme: scheme,
            onTap: () => onChanged(true),
          ),
        ),
      ],
    );
  }
}

class _DirectionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color iconColor;
  final bool selected;
  final Gradient selectedGradient;
  final ColorScheme scheme;
  final VoidCallback onTap;
  const _DirectionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.iconColor,
    required this.selected,
    required this.selectedGradient,
    required this.scheme,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return TapScale(
      child: Material(
        color: selected ? null : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
        child: Ink(
          decoration: BoxDecoration(
            gradient: selected ? selectedGradient : null,
            borderRadius: BorderRadius.circular(16),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
              child: Column(
                children: [
                  Icon(icon, color: iconColor, size: 22),
                  const SizedBox(height: 8),
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, letterSpacing: 0.5),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ScanReceiptPanel extends StatelessWidget {
  final ColorScheme scheme;
  final VoidCallback onScan;
  const _ScanReceiptPanel({required this.scheme, required this.onScan});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 3 / 4,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Center(
              child: Icon(Icons.receipt_long_rounded, size: 48, color: scheme.onSurfaceVariant),
            ),
          ),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: onScan,
          icon: const Icon(Icons.camera_alt_rounded),
          label: const Text('Scan Receipt'),
        ),
        const SizedBox(height: 12),
        Text(
          'Line items are extracted automatically so you can assign each to a category.',
          textAlign: TextAlign.center,
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
        ),
      ],
    );
  }
}
