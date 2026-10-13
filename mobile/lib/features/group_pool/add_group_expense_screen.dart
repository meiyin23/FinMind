import 'package:flutter/material.dart';

import '../../core/avatar_colors.dart';
import '../../core/currency.dart';
import 'group_pool_repository.dart';
import 'models.dart';

/// Group Pool Agent — Add Expense, manual entry with Equal/Custom split
/// (CP1 Fig 3.40). Itemized split (via receipt scan) follows in a later
/// pass, per NFR-11d it's the one split method allowed to be unavailable.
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
  bool _isSaving = false;
  String? _errorMessage;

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
    if (_splitMethod == SplitMethod.custom) {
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
                    message: 'Scan a receipt to itemize — coming soon',
                    child: ChoiceChip(
                      label: const Text('Itemized'),
                      selected: false,
                      onSelected: null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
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
                          style: const TextStyle(fontWeight: FontWeight.w500),
                        ),
                      ),
                      if (_splitMethod == SplitMethod.custom)
                        SizedBox(
                          width: 110,
                          child: TextField(
                            controller: _customControllers[member.uid],
                            keyboardType: const TextInputType.numberWithOptions(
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
          ),
        ),
      ),
    );
  }
}
