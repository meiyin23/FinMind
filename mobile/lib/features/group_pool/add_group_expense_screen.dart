import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/api_client.dart';
import '../../core/avatar_colors.dart';
import '../../core/currency.dart';
import '../../core/segmented_toggle.dart';
import 'group_pool_repository.dart';
import 'models.dart';

/// Group Pool Agent — Add Expense: manual entry (Equal/Custom split) or
/// Scan Receipt (Itemized split), per CP1 Fig 3.40-3.41. Per NFR-11d,
/// Itemized is only ever reachable through a successful scan — if OpenAI
/// is unavailable the scan simply fails and Equal/Custom remain available.
class AddGroupExpenseScreen extends StatefulWidget {
  final GroupModel group;
  final List<GroupMemberModel> members;
  const AddGroupExpenseScreen({
    super.key,
    required this.group,
    required this.members,
  });

  @override
  State<AddGroupExpenseScreen> createState() => _AddGroupExpenseScreenState();
}

class _AddGroupExpenseScreenState extends State<AddGroupExpenseScreen> {
  final _repository = GroupPoolRepository();
  final _descriptionController = TextEditingController();
  final _amountController = TextEditingController();
  late final Map<String, TextEditingController> _customControllers = {
    for (final m in widget.members) m.uid: TextEditingController(text: '0.00'),
  };
  late String _paidByUid = widget.members.first.uid;
  SplitMethod _splitMethod = SplitMethod.equal;
  bool _isScanMode = false;
  bool _isScanning = false;
  bool _isSaving = false;
  String? _errorMessage;

  List<ReceiptItemDraft> _scannedItems = [];
  List<String> _itemAssignedToUids = [];

  @override
  void dispose() {
    _descriptionController.dispose();
    _amountController.dispose();
    for (final c in _customControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  double get _amount => double.tryParse(_amountController.text.trim()) ?? 0;

  double get _customTotal => _customControllers.values.fold<double>(
    0,
    (sum, c) => sum + (double.tryParse(c.text.trim()) ?? 0),
  );

  bool get _hasScannedItems => _scannedItems.isNotEmpty;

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

  Future<void> _scanReceipt() async {
    final source = await _chooseImageSource();
    if (source == null) return;
    if (!mounted) return;

    final picker = ImagePicker();
    final image = await picker.pickImage(source: source);
    if (image == null) return;
    if (!mounted) return;

    setState(() => _isScanning = true);
    try {
      final bytes = await image.readAsBytes();
      final result = await _repository.scanReceiptForItems(
        fileBytes: bytes,
        filename: image.name,
        targetCurrency: widget.group.currency,
      );
      if (!mounted) return;
      setState(() {
        _descriptionController.text = result.merchantName;
        _amountController.text = result.total.toStringAsFixed(2);
        _scannedItems = result.items;
        _itemAssignedToUids = List.filled(
          result.items.length,
          FirebaseAuth.instance.currentUser!.uid,
        );
        _splitMethod = SplitMethod.itemized;
        _isScanMode = false;
      });
      if (result.originalCurrency != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Converted ${result.originalCurrency} '
              '${result.originalTotal!.toStringAsFixed(2)} to ${result.currency}.',
            ),
          ),
        );
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.detail ?? 'Scan failed: ${e.statusCode}')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Scan failed: $e')));
    } finally {
      if (mounted) setState(() => _isScanning = false);
    }
  }

  void _reassignItem(int index) {
    final currentUid = _itemAssignedToUids[index];
    final currentIndex = widget.members.indexWhere((m) => m.uid == currentUid);
    final nextMember =
        widget.members[(currentIndex + 1) % widget.members.length];
    setState(() => _itemAssignedToUids[index] = nextMember.uid);
  }

  Future<void> _save() async {
    final amount = _amount;
    setState(() => _errorMessage = null);
    if (amount <= 0) {
      setState(() => _errorMessage = 'Enter a valid amount.');
      return;
    }
    if (_descriptionController.text.trim().isEmpty) {
      setState(() => _errorMessage = 'Enter what this expense was for.');
      return;
    }

    Map<String, double> splits;
    if (_splitMethod == SplitMethod.itemized) {
      splits = GroupPoolRepository.itemizedSplit(
        _scannedItems,
        _itemAssignedToUids,
      );
    } else if (_splitMethod == SplitMethod.custom) {
      splits = {
        for (final entry in _customControllers.entries)
          entry.key: double.tryParse(entry.value.text.trim()) ?? 0,
      };
      if ((_customTotal - amount).abs() > 0.01) {
        setState(
          () => _errorMessage =
              'Custom amounts must add up to the total (${_customTotal.toStringAsFixed(2)} '
              'of ${amount.toStringAsFixed(2)}).',
        );
        return;
      }
    } else {
      splits = GroupPoolRepository.equalSplit(
        amount,
        widget.members.map((m) => m.uid).toList(),
      );
    }

    setState(() => _isSaving = true);
    try {
      await _repository.addExpense(
        groupId: widget.group.id,
        description: _descriptionController.text.trim(),
        amount: amount,
        currency: widget.group.currency,
        paidByUid: _paidByUid,
        splitMethod: _splitMethod,
        splitsByUid: splits,
        entryMethod: _splitMethod == SplitMethod.itemized ? 'ocr' : 'manual',
        items: _splitMethod == SplitMethod.itemized ? _scannedItems : null,
        itemAssignedToUids: _splitMethod == SplitMethod.itemized
            ? _itemAssignedToUids
            : null,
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
    final symbol = currencySymbol(widget.group.currency);
    final equalSplits = _splitMethod == SplitMethod.equal
        ? GroupPoolRepository.equalSplit(
            _amount,
            widget.members.map((m) => m.uid).toList(),
          )
        : const <String, double>{};

    return Scaffold(
      appBar: AppBar(title: const Text('Add Expense')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
                _ScanReceiptPanel(
                  scheme: scheme,
                  isScanning: _isScanning,
                  onScan: _scanReceipt,
                )
              else ...[
                TextField(
                  controller: _descriptionController,
                  decoration: const InputDecoration(
                    labelText: 'What was it for?',
                    hintText: 'e.g. Seminyak Dinner',
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _amountController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => setState(() {}),
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Amount ($symbol)',
                    hintText: '0.00',
                  ),
                ),
                const SizedBox(height: 20),
                Text('Paid by', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final member in widget.members)
                      ChoiceChip(
                        label: Text(member.displayName),
                        avatar: CircleAvatar(
                          radius: 10,
                          backgroundColor: avatarColorFor(member.uid),
                          child: Text(
                            member.initials,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                            ),
                          ),
                        ),
                        selected: _paidByUid == member.uid,
                        onSelected: (_) =>
                            setState(() => _paidByUid = member.uid),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                Text(
                  'Split method',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('Equal'),
                      selected: _splitMethod == SplitMethod.equal,
                      onSelected: (_) =>
                          setState(() => _splitMethod = SplitMethod.equal),
                    ),
                    ChoiceChip(
                      label: const Text('Custom'),
                      selected: _splitMethod == SplitMethod.custom,
                      onSelected: (_) =>
                          setState(() => _splitMethod = SplitMethod.custom),
                    ),
                    Tooltip(
                      message: _hasScannedItems
                          ? 'Split by receipt line item'
                          : 'Scan a receipt to itemize',
                      child: ChoiceChip(
                        label: const Text('Itemized'),
                        selected: _splitMethod == SplitMethod.itemized,
                        onSelected: _hasScannedItems
                            ? (_) => setState(
                                () => _splitMethod = SplitMethod.itemized,
                              )
                            : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                if (_splitMethod == SplitMethod.itemized)
                  _ItemizedList(
                    items: _scannedItems,
                    assignedToUids: _itemAssignedToUids,
                    members: widget.members,
                    symbol: symbol,
                    scheme: scheme,
                    onTapItem: _reassignItem,
                  )
                else
                  for (final member in widget.members)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 14,
                            backgroundColor: avatarColorFor(member.uid),
                            child: Text(
                              member.initials,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              member.displayName,
                              style: const TextStyle(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          if (_splitMethod == SplitMethod.custom)
                            SizedBox(
                              width: 110,
                              child: TextField(
                                controller: _customControllers[member.uid],
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                onChanged: (_) => setState(() {}),
                                decoration: InputDecoration(labelText: symbol),
                              ),
                            )
                          else
                            Text(
                              '$symbol ${(equalSplits[member.uid] ?? 0).toStringAsFixed(2)}',
                              style: TextStyle(color: scheme.onSurfaceVariant),
                            ),
                        ],
                      ),
                    ),
                if (_splitMethod == SplitMethod.custom) ...[
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      'Total assigned: $symbol ${_customTotal.toStringAsFixed(2)} of '
                      '$symbol ${_amount.toStringAsFixed(2)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: (_customTotal - _amount).abs() > 0.01
                            ? scheme.error
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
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
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: scheme.onPrimary,
                          ),
                        )
                      : const Text('Save Expense'),
                ),
              ],
            ],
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
  const _ScanReceiptPanel({
    required this.scheme,
    required this.isScanning,
    required this.onScan,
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
        const SizedBox(height: 12),
        Text(
          'Line items are extracted automatically so you can assign each to a member.',
          textAlign: TextAlign.center,
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
        ),
      ],
    );
  }
}

class _ItemizedList extends StatelessWidget {
  final List<ReceiptItemDraft> items;
  final List<String> assignedToUids;
  final List<GroupMemberModel> members;
  final String symbol;
  final ColorScheme scheme;
  final ValueChanged<int> onTapItem;
  const _ItemizedList({
    required this.items,
    required this.assignedToUids,
    required this.members,
    required this.symbol,
    required this.scheme,
    required this.onTapItem,
  });

  GroupMemberModel? _memberFor(String uid) {
    for (final m in members) {
      if (m.uid == uid) return m;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final (i, item) in items.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                      Text(
                        '$symbol ${item.amount.toStringAsFixed(2)}',
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => onTapItem(i),
                  child: Tooltip(
                    message: "Tap to reassign",
                    child: CircleAvatar(
                      radius: 16,
                      backgroundColor: avatarColorFor(assignedToUids[i]),
                      child: Text(
                        _memberFor(assignedToUids[i])?.initials ?? '?',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        Align(
          alignment: Alignment.centerRight,
          child: Text(
            'Tap a member\'s initials to reassign an item',
            style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}
