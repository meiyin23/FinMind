import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/currency.dart';
import '../../core/dialogs.dart';
import 'group_pool_repository.dart';
import 'models.dart';

class GroupSettingsScreen extends StatefulWidget {
  final GroupModel group;
  final bool isOwner;
  const GroupSettingsScreen({
    super.key,
    required this.group,
    required this.isOwner,
  });

  @override
  State<GroupSettingsScreen> createState() => _GroupSettingsScreenState();
}

class _GroupSettingsScreenState extends State<GroupSettingsScreen> {
  final _repository = GroupPoolRepository();
  late final _nameController = TextEditingController(text: widget.group.name);
  late String _currencyCode = widget.group.currency;
  bool _isSaving = false;
  bool _isDeleting = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _pickCurrency() async {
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
    if (selected != null && selected != _currencyCode) {
      setState(() => _currencyCode = selected);
    }
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty || _isSaving) return;
    setState(() => _isSaving = true);
    try {
      await _repository.updateGroupSettings(
        groupId: widget.group.id,
        name: name,
        currency: _currencyCode,
      );
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _deleteGroup() async {
    if (_isDeleting) return;
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('Delete group?'),
        content: const Text(
          'This permanently deletes the group and all of its shared '
          'expenses, splits, and settlement history. This cannot be undone.',
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isDeleting = true);
    try {
      await _repository.deleteGroup(widget.group.id);
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } on ApiException catch (e) {
      if (mounted) {
        await showMessageDialog(
          context,
          title: 'Could Not Delete Group',
          message: e.detail ?? 'Something went wrong. Please try again.',
        );
      }
    } catch (_) {
      if (mounted) {
        await showMessageDialog(
          context,
          title: 'Could Not Delete Group',
          message: 'Something went wrong. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _isDeleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final canEdit = widget.isOwner;

    return Scaffold(
      appBar: AppBar(title: const Text('Group Settings')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            if (!canEdit)
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.lock_outline_rounded,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Only the group owner can change these settings.',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
              ),
            Text('Group name', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            TextField(
              controller: _nameController,
              enabled: canEdit,
              decoration: const InputDecoration(border: OutlineInputBorder()),
            ),
            const SizedBox(height: 24),
            Text('Currency', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: canEdit ? _pickCurrency : null,
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '$_currencyCode — ${currencySymbol(_currencyCode)}',
                      ),
                    ),
                    if (canEdit)
                      Icon(
                        Icons.chevron_right_rounded,
                        color: scheme.onSurfaceVariant,
                      ),
                  ],
                ),
              ),
            ),
            if (canEdit) ...[
              const SizedBox(height: 28),
              FilledButton(
                onPressed: _isSaving ? null : _save,
                child: const Text('Save'),
              ),
              const SizedBox(height: 32),
              Text(
                'Danger zone',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: scheme.error,
                  side: BorderSide(color: scheme.error),
                ),
                onPressed: _isDeleting ? null : _deleteGroup,
                child: _isDeleting
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Delete Group'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
