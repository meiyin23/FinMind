import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/api_client.dart';
import '../../core/app_messenger.dart';
import '../../core/currency.dart';
import '../../core/hero_icon_avatar.dart';
import '../../core/segmented_toggle.dart';
import '../../core/tap_scale.dart';
import '../subscription/paywall_launcher.dart';
import '../subscription/subscription_constants.dart';
import '../subscription/subscription_repository.dart';
import '../subscription/usage_indicator.dart';
import 'batch_scan_review_screen.dart';
import 'category.dart';
import 'finance_repository.dart';
import 'models.dart';

class AddTransactionScreen extends StatefulWidget {
  final bool initialScanMode;
  final String? heroTag;
  final TransactionModel? existingTransaction;
  const AddTransactionScreen({
    super.key,
    this.initialScanMode = false,
    this.heroTag,
    this.existingTransaction,
  });

  @override
  State<AddTransactionScreen> createState() => _AddTransactionScreenState();
}

class _AddTransactionScreenState extends State<AddTransactionScreen> {
  bool get _isEditing => widget.existingTransaction != null;
  late bool _isScanMode = !_isEditing && widget.initialScanMode;
  bool _isIncome = false;
  String? _selectedIncomeSource;
  final _amountController = TextEditingController();
  final _merchantController = TextEditingController();
  final _merchantFocusNode = FocusNode();
  final _noteController = TextEditingController();
  final _reimbursableController = TextEditingController();
  final _manualConvertedController = TextEditingController();
  ExpenseCategory? _selectedCategory;
  bool _isSaving = false;
  bool _isScanning = false;
  bool _isFromScan = false;
  DateTime _selectedDate = DateTime.now();
  bool _dateMissing = false;
  String? _errorMessage;
  String _currencyCode = 'MYR';
  double? _scanOriginalAmount;
  String? _scanOriginalCurrency;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingTransaction;
    if (existing != null) {
      _isIncome = existing.transactionType == TransactionType.income;
      _merchantController.text = existing.merchantName;
      _noteController.text = existing.note ?? '';
      _selectedDate = existing.transactionDate;
      if (existing.hasOriginalCurrency) {
        _currencyCode = existing.originalCurrency!;
        _amountController.text = existing.originalAmount!.toStringAsFixed(2);
        _manualConvertedController.text = existing.amount.toStringAsFixed(2);
      } else {
        _currencyCode = 'MYR';
        _amountController.text = existing.amount.toStringAsFixed(2);
      }
      if (!_isIncome) {
        _selectedCategory = ExpenseCategory.fromId(existing.categoryID);
        if (existing.reimbursableAmount > 0) {
          _reimbursableController.text = existing.reimbursableAmount
              .toStringAsFixed(2);
        }
      }
    }
    _merchantFocusNode.addListener(() {
      if (!_merchantFocusNode.hasFocus) _suggestCategory();
    });
  }

  @override
  void dispose() {
    _amountController.dispose();
    _merchantController.dispose();
    _merchantFocusNode.dispose();
    _noteController.dispose();
    _reimbursableController.dispose();
    _manualConvertedController.dispose();
    super.dispose();
  }

  Future<bool> _suggestCategory() async {
    if (_isIncome || _selectedCategory != null) return true;
    final merchant = _merchantController.text.trim();
    if (merchant.isEmpty) return false;
    try {
      final idToken = await FirebaseAuth.instance.currentUser!.getIdToken();
      final result = await ApiClient().get(
        '/transactions/suggest-category?merchant_name=${Uri.encodeQueryComponent(merchant)}',
        idToken: idToken!,
      );
      if (!mounted) return false;
      if (_selectedCategory == null) {
        setState(
          () => _selectedCategory = ExpenseCategory.fromId(
            result['category'] as String?,
          ),
        );
      }
      if (result['used_fallback'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'AI unavailable — category guessed from keywords, please double-check.',
            ),
          ),
        );
      }
      return true;
    } catch (e) {
      debugPrint('suggest-category failed: $e');
      return false;
    }
  }

  Future<ImageSource?> _chooseImageSource() {
    return showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_rounded),
              title: const Text('Take Photo'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('Choose from Gallery'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickReceiptImage() async {
    if (!await SubscriptionRepository().canScan()) {
      if (!mounted) return;
      await showLimitReachedDialog(
        context,
        trigger: PaywallTrigger.scanLimit,
        message:
            'You\'ve used all $freeScanLimit free receipt scans for this '
            'month. Upgrade for unlimited scanning.',
      );
      return;
    }
    final source = await _chooseImageSource();
    if (source == null) return;
    if (!mounted) return;

    final picker = ImagePicker();
    final image = await picker.pickImage(source: source);
    if (image == null) return;
    if (!mounted) return;

    setState(() => _isScanning = true);
    try {
      final idToken = await FirebaseAuth.instance.currentUser!.getIdToken();
      final bytes = await image.readAsBytes();
      final draft = await ApiClient().postFile(
        '/transactions/scan',
        idToken: idToken!,
        fileBytes: bytes,
        filename: image.name,
        fields: const {'target_currency': 'MYR'},
      );

      _merchantController.text = (draft['merchant_name'] as String?) ?? '';
      final amount = draft['amount'];
      _amountController.text = amount == null
          ? ''
          : (amount as num).toStringAsFixed(2);
      _selectedCategory = ExpenseCategory.fromId(draft['category'] as String?);
      final parsedDate = DateTime.tryParse(
        draft['transaction_date'] as String? ?? '',
      );
      final originalCurrency = draft['original_currency'] as String?;
      final originalAmountNum = draft['original_amount'] as num?;

      if (!mounted) return;
      setState(() {
        _isScanMode = false;
        _isFromScan = true;
        _currencyCode = 'MYR';
        _scanOriginalAmount = originalAmountNum?.toDouble();
        _scanOriginalCurrency = originalCurrency;
        if (parsedDate != null) _selectedDate = parsedDate;
        _dateMissing = parsedDate == null;
      });

      if (draft['used_fallback'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'AI unavailable — please double-check the extracted details.',
            ),
          ),
        );
      } else {
        if (parsedDate == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'No date found on the receipt — please set it manually.',
              ),
            ),
          );
        }
        if (originalCurrency != null) {
          final originalAmountText = originalAmountNum!.toStringAsFixed(2);
          final rate = (draft['exchange_rate'] as num).toStringAsFixed(4);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Converted $originalCurrency $originalAmountText to MYR at '
                'today\'s rate ($rate).',
              ),
            ),
          );
        }
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 402) {
        await showLimitReachedDialog(
          context,
          trigger: PaywallTrigger.scanLimit,
          message:
              e.detail ??
              'You\'ve used all $freeScanLimit free receipt scans for this '
                  'month. Upgrade for unlimited scanning.',
        );
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.detail ??
                (e.statusCode == 422
                    ? 'Could not read the receipt. Please enter it manually.'
                    : 'Scan failed: ${e.statusCode}'),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is NetworkException
                ? e.message
                : 'Scan failed. Please try again.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isScanning = false);
    }
  }

  Future<void> _pickMultipleReceiptImages() async {
    if (!await SubscriptionRepository().canScan()) {
      if (!mounted) return;
      await showLimitReachedDialog(
        context,
        trigger: PaywallTrigger.scanLimit,
        message:
            'You\'ve used all $freeScanLimit free receipt scans for this '
            'month. Upgrade for unlimited scanning.',
      );
      return;
    }
    final picker = ImagePicker();
    final images = await picker.pickMultiImage();
    if (images.isEmpty) return;
    if (!mounted) return;

    setState(() => _isScanning = true);
    try {
      final idToken = await FirebaseAuth.instance.currentUser!.getIdToken();
      final files = <(List<int>, String)>[];
      for (final image in images) {
        files.add((await image.readAsBytes(), image.name));
      }
      final response = await ApiClient().postFiles(
        '/transactions/scan-batch',
        idToken: idToken!,
        files: files,
        fields: const {'target_currency': 'MYR'},
      );
      final results = (response['results'] as List)
          .cast<Map<String, dynamic>>();

      if (!mounted) return;
      final saved = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => BatchScanReviewScreen(results: results),
        ),
      );
      if (saved == true && mounted) Navigator.pop(context);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 402) {
        await showLimitReachedDialog(
          context,
          trigger: PaywallTrigger.scanLimit,
          message:
              e.detail ??
              'You\'ve used all $freeScanLimit free receipt scans for this '
                  'month. Upgrade for unlimited scanning.',
        );
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Batch scan failed: ${e.statusCode}')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is NetworkException
                ? e.message
                : 'Batch scan failed. Please try again.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isScanning = false);
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() {
        _selectedDate = picked;
        _dateMissing = false;
      });
    }
  }

  Future<void> _pickTransactionCurrency() async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        var query = '';
        return SafeArea(
          child: FractionallySizedBox(
            heightFactor: 0.75,
            child: StatefulBuilder(
              builder: (context, setSheetState) {
                final filtered = supportedCurrencies.where((c) {
                  final q = query.toLowerCase();
                  return c.code.toLowerCase().contains(q) ||
                      c.label.toLowerCase().contains(q);
                }).toList();
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: TextField(
                        autofocus: true,
                        decoration: const InputDecoration(
                          hintText: 'Search currency',
                          prefixIcon: Icon(Icons.search_rounded),
                        ),
                        onChanged: (value) =>
                            setSheetState(() => query = value),
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        children: [
                          for (final c in filtered)
                            ListTile(
                              title: Text('${c.code} — ${c.label}'),
                              trailing: Text(c.symbol),
                              selected: c.code == _currencyCode,
                              onTap: () => Navigator.pop(context, c.code),
                            ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
    if (selected != null) setState(() => _currencyCode = selected);
  }

  Future<(double, double, double?, String?, bool)> _resolveAmountForSave(
    double amount,
    double reimbursable,
  ) async {
    if (_isFromScan) {
      return (
        amount,
        reimbursable,
        _scanOriginalAmount,
        _scanOriginalCurrency,
        false,
      );
    }
    if (_currencyCode == 'MYR') {
      return (amount, reimbursable, null, null, false);
    }
    final manualConverted = double.tryParse(
      _manualConvertedController.text.trim(),
    );
    if (manualConverted != null && manualConverted > 0) {
      final impliedRate = manualConverted / amount;
      final convertedReimbursable = double.parse(
        (reimbursable * impliedRate).toStringAsFixed(2),
      );
      return (
        manualConverted,
        convertedReimbursable,
        amount,
        _currencyCode,
        false,
      );
    }
    try {
      final rate = await FinanceRepository().fetchExchangeRate(
        fromCode: _currencyCode,
        toCode: 'MYR',
      );
      final convertedAmount = double.parse((amount * rate).toStringAsFixed(2));
      final convertedReimbursable = double.parse(
        (reimbursable * rate).toStringAsFixed(2),
      );
      return (
        convertedAmount,
        convertedReimbursable,
        amount,
        _currencyCode,
        false,
      );
    } catch (e) {
      return (amount, reimbursable, amount, _currencyCode, true);
    }
  }

  Future<void> _save() async {
    final amount = double.tryParse(_amountController.text.trim());
    setState(() => _errorMessage = null);
    if (amount == null || amount <= 0) {
      setState(() => _errorMessage = 'Enter a valid amount.');
      return;
    }
    if (_merchantController.text.trim().isEmpty) {
      setState(
        () => _errorMessage = _isIncome
            ? 'Enter a source.'
            : 'Enter a merchant name.',
      );
      return;
    }
    var suggestionSucceeded = true;
    if (!_isIncome && _selectedCategory == null) {
      suggestionSucceeded = await _suggestCategory();
    }
    if (!_isIncome && _selectedCategory == null) {
      setState(
        () => _errorMessage = suggestionSucceeded
            ? 'Select a category.'
            : "Couldn't suggest a category (check your connection) — please pick one.",
      );
      return;
    }
    final reimbursable =
        double.tryParse(_reimbursableController.text.trim()) ?? 0;
    if (!_isIncome && reimbursable > amount) {
      setState(
        () => _errorMessage = "Amount owed back can't be more than the total.",
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final (
        officialAmount,
        officialReimbursable,
        originalAmount,
        originalCurrency,
        pendingConversion,
      ) = await _resolveAmountForSave(
        amount,
        _isIncome ? 0 : reimbursable,
      );

      if (_isEditing) {
        await FinanceRepository().updateTransaction(
          transactionId: widget.existingTransaction!.id,
          merchantName: _merchantController.text.trim(),
          amount: officialAmount,
          transactionType: _isIncome
              ? TransactionType.income
              : TransactionType.expense,
          categoryID: _isIncome ? null : _selectedCategory?.id,
          note: _noteController.text.trim().isEmpty
              ? null
              : _noteController.text.trim(),
          transactionDate: _selectedDate,
          reimbursableAmount: officialReimbursable,
          originalAmount: originalAmount,
          originalCurrency: originalCurrency,
          pendingConversion: pendingConversion,
        );
      } else {
        await FinanceRepository().addManualTransaction(
          merchantName: _merchantController.text.trim(),
          amount: officialAmount,
          transactionType: _isIncome
              ? TransactionType.income
              : TransactionType.expense,
          categoryID: _isIncome ? null : _selectedCategory?.id,
          note: _noteController.text.trim().isEmpty
              ? null
              : _noteController.text.trim(),
          entryMethod: _isFromScan ? EntryMethod.ocr : EntryMethod.manual,
          transactionDate: _selectedDate,
          reimbursableAmount: officialReimbursable,
          originalAmount: originalAmount,
          originalCurrency: originalCurrency,
          pendingConversion: pendingConversion,
        );
      }
      if (mounted) {
        Navigator.pop(context);
        if (pendingConversion) {
          rootScaffoldMessengerKey.currentState?.showSnackBar(
            SnackBar(
              content: Text(
                'Saved — no connection to fetch the $originalCurrency → MYR '
                'rate right now. It\'ll convert automatically once you\'re '
                'back online.',
              ),
            ),
          );
        }
      }
    } catch (e) {
      setState(
        () => _errorMessage = e is NetworkException
            ? e.message
            : 'Could not save. Please try again.',
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            if (widget.heroTag != null)
              Hero(
                tag: widget.heroTag!,
                child: HeroIconAvatar(
                  icon: Icons.receipt_long_rounded,
                  background: scheme.primary,
                  foreground: scheme.onPrimary,
                  size: 36,
                ),
              )
            else
              HeroIconAvatar(
                icon: _isEditing
                    ? Icons.edit_rounded
                    : Icons.receipt_long_rounded,
                background: scheme.primary,
                foreground: scheme.onPrimary,
                size: 36,
              ),
            const SizedBox(width: 12),
            Text(
              _isEditing ? 'Edit Transaction' : 'Add Transaction',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!_isEditing) ...[
                SegmentedToggle(
                  leftLabel: 'Manual',
                  rightLabel: 'Scan Receipt',
                  isRightSelected: _isScanMode,
                  selectedColor: scheme.primary,
                  selectedTextColor: scheme.onPrimary,
                  onChanged: (v) => setState(() => _isScanMode = v),
                ),
                const SizedBox(height: 20),
              ],
              if (_isScanMode) ...[
                const Align(
                  alignment: Alignment.centerRight,
                  child: UsageIndicator(kind: UsageIndicatorKind.scan),
                ),
                const SizedBox(height: 8),
                _ScanReceiptPanel(
                  scheme: scheme,
                  isScanning: _isScanning,
                  onScan: _pickReceiptImage,
                  onScanMultiple: _pickMultipleReceiptImages,
                ),
              ] else ...[
                _ExpenseIncomeSelector(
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
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Amount (${currencySymbol(_currencyCode)})',
                    hintText: '0.00',
                  ),
                ),
                if (!_isFromScan) ...[
                  const SizedBox(height: 10),
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: _pickTransactionCurrency,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Icon(
                            Icons.public_rounded,
                            size: 16,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Paid in $_currencyCode',
                            style: TextStyle(
                              fontSize: 13,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                            color: scheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_currencyCode != 'MYR') ...[
                    const SizedBox(height: 4),
                    Text(
                      'Converted to MYR using a live exchange rate when saved, '
                      'unless you enter the actual charged amount below.',
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _manualConvertedController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Actual amount charged in MYR (optional)',
                        hintText: 'e.g. from your bank statement',
                      ),
                    ),
                  ],
                ],
                const SizedBox(height: 20),
                TextField(
                  controller: _merchantController,
                  focusNode: _merchantFocusNode,
                  decoration: InputDecoration(
                    labelText: _isIncome ? 'Source' : 'Merchant',
                    hintText: _isIncome
                        ? 'e.g. Salary, Freelance'
                        : 'e.g. Grab, Watsons',
                  ),
                ),
                const SizedBox(height: 20),
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: _pickDate,
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: 'Date',
                      helperText: _dateMissing
                          ? 'No date found — please check'
                          : null,
                      helperStyle: TextStyle(color: scheme.error),
                    ),
                    child: Text(
                      '${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}',
                    ),
                  ),
                ),
                if (_isIncome) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: incomeSourceSuggestions.map((s) {
                      final selected = _selectedIncomeSource == s;
                      return TapScale(
                        child: ChoiceChip(
                          label: Text(s),
                          selected: selected,
                          onSelected: (_) => setState(() {
                            _selectedIncomeSource = s;
                            _merchantController.text = s;
                          }),
                        ),
                      );
                    }).toList(),
                  ),
                ],
                if (!_isIncome) ...[
                  const SizedBox(height: 20),
                  Text(
                    'Category',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: ExpenseCategory.values.map((c) {
                      final selected = _selectedCategory == c;
                      return TapScale(
                        child: ChoiceChip(
                          label: Text(c.label),
                          avatar: Icon(
                            c.icon,
                            size: 16,
                            color: selected ? scheme.onPrimary : c.color,
                          ),
                          selected: selected,
                          onSelected: (_) =>
                              setState(() => _selectedCategory = c),
                        ),
                      );
                    }).toList(),
                  ),
                ],
                if (!_isIncome) ...[
                  const SizedBox(height: 20),
                  TextField(
                    controller: _reimbursableController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Amount others owe you back (optional)',
                      hintText: 'e.g. paid for a group dinner, split 3 ways',
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                TextField(
                  controller: _noteController,
                  decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                  ),
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 16),
                  Text(_errorMessage!, style: TextStyle(color: scheme.error)),
                ],
                if (!_isIncome) ...[
                  const SizedBox(height: 16),
                  Text(
                    'AI-suggested category — not financial advice.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _isSaving ? null : _save,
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
                          _isEditing
                              ? 'Save Changes'
                              : (_isIncome ? 'Save Income' : 'Save Expense'),
                        ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ExpenseIncomeSelector extends StatelessWidget {
  final bool isIncome;
  final ColorScheme scheme;
  final ValueChanged<bool> onChanged;
  const _ExpenseIncomeSelector({
    required this.isIncome,
    required this.scheme,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _DirectionCard(
            title: 'EXPENSE',
            subtitle: 'Money out',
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
            title: 'INCOME',
            subtitle: 'Money in',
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final needsLightText = selected && !isDark;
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
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      letterSpacing: 0.5,
                      color: needsLightText ? Colors.white : null,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: needsLightText
                          ? Colors.white70
                          : scheme.onSurfaceVariant,
                      fontSize: 11,
                    ),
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
  final bool isScanning;
  final VoidCallback onScan;
  final VoidCallback onScanMultiple;
  const _ScanReceiptPanel({
    required this.scheme,
    required this.isScanning,
    required this.onScan,
    required this.onScanMultiple,
  });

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
              child: Icon(
                Icons.receipt_long_rounded,
                size: 48,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: isScanning ? null : onScan,
          icon: isScanning
              ? SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: scheme.onPrimary,
                  ),
                )
              : const Icon(Icons.camera_alt_rounded),
          label: Text(isScanning ? 'Scanning...' : 'Scan Receipt'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: isScanning ? null : onScanMultiple,
          icon: const Icon(Icons.photo_library_outlined),
          label: const Text('Scan Multiple Receipts'),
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
