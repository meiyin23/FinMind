import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/currency.dart';
import '../auth/auth_repository.dart';
import '../finance/finance_repository.dart';

/// Account Settings Module (CP1 Fig 3.42). Reachable by tapping the avatar
/// on the Dashboard.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _authRepository = AuthRepository();
  final _financeRepository = FinanceRepository();
  final _budgetController = TextEditingController();
  bool _isSavingBudget = false;
  bool _isDeletingAccount = false;
  String _currencyCode = 'MYR';
  StreamSubscription<String>? _currencySub;

  @override
  void initState() {
    super.initState();
    _financeRepository.currentMonthBudget().first.then((budget) {
      if (mounted && budget != null) {
        setState(
          () => _budgetController.text = budget.budgetLimit.toStringAsFixed(0),
        );
      }
    });
    _currencySub = _authRepository.homeCurrencyStream().listen((code) {
      if (mounted) setState(() => _currencyCode = code);
    });
  }

  @override
  void dispose() {
    _currencySub?.cancel();
    _budgetController.dispose();
    super.dispose();
  }

  Future<void> _saveBudget() async {
    final value = double.tryParse(_budgetController.text.trim());
    if (value == null || value <= 0) return;
    setState(() => _isSavingBudget = true);
    try {
      await _financeRepository.setMonthlyBudgetLimit(
        value,
        currency: _currencyCode,
      );
      if (mounted) {
        _showMessageDialog(
          title: 'Budget Updated',
          message: 'Your monthly budget limit has been saved.',
        );
      }
    } finally {
      if (mounted) setState(() => _isSavingBudget = false);
    }
  }

  Future<void> _logOut() async {
    await _showMessageDialog(
      title: 'Logged Out',
      message: 'You have been logged out successfully.',
    );
    if (mounted) await _authRepository.signOut();
  }

  Future<void> _deleteAccount() async {
    if (_isDeletingAccount) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete account?'),
        content: const Text(
          'This permanently deletes your account and everything FinMind '
          'holds for it — transactions, budgets, and your profile. This '
          'cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              'Delete',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isDeletingAccount = true);
    try {
      await _authRepository.deleteAccount();
    } on ApiException catch (e) {
      if (mounted) {
        await _showMessageDialog(
          title: 'Could Not Delete Account',
          message: e.detail ?? 'Something went wrong. Please try again.',
        );
      }
    } catch (e) {
      if (mounted) {
        await _showMessageDialog(
          title: 'Could Not Delete Account',
          message: 'Something went wrong: $e',
        );
      }
    } finally {
      if (mounted) setState(() => _isDeletingAccount = false);
    }
  }

  Future<void> _showMessageDialog({
    required String title,
    required String message,
  }) {
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _editName() async {
    final user = FirebaseAuth.instance.currentUser;
    final controller = TextEditingController(text: user?.displayName ?? '');
    final newName = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit Name'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Full name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (newName == null || newName.isEmpty || newName == user?.displayName) {
      return;
    }
    await user?.updateDisplayName(newName);
    await user?.reload();
    await _authRepository.updateFullName(newName);
    if (mounted) setState(() {});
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
      await _authRepository.setHomeCurrency(selected);
    }
  }

  String _initials(String? name) {
    final trimmed = name?.trim();
    if (trimmed == null || trimmed.isEmpty) return '?';
    final parts = trimmed.split(' ').where((p) => p.isNotEmpty).toList();
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SettingsCard(
                scheme: scheme,
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: scheme.surface,
                      child: Text(
                        _initials(user?.displayName),
                        style: TextStyle(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w700,
                          fontSize: 18,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user?.displayName?.trim().isNotEmpty == true
                                ? user!.displayName!
                                : 'FinMind User',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            user?.email ?? '',
                            style: TextStyle(
                              color: scheme.onSurfaceVariant,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: _editName,
                      icon: Icon(
                        Icons.edit_rounded,
                        size: 20,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              _SectionLabel('BUDGET', scheme: scheme),
              const SizedBox(height: 10),
              _SettingsCard(
                scheme: scheme,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _budgetController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText:
                              'Monthly budget limit (${currencySymbol(_currencyCode)})',
                          filled: true,
                          fillColor: scheme.surface,
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: scheme.outline),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(
                              color: scheme.primary,
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(64, 48),
                        ),
                        onPressed: _isSavingBudget ? null : _saveBudget,
                        child: _isSavingBudget
                            ? SizedBox(
                                height: 18,
                                width: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: scheme.onPrimary,
                                ),
                              )
                            : const Text('Save'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              _SectionLabel('PREFERENCES', scheme: scheme),
              const SizedBox(height: 10),
              _SettingsCard(
                scheme: scheme,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    StreamBuilder<bool>(
                      stream: _authRepository.budgetWarningAlertsEnabled(),
                      builder: (context, snapshot) {
                        final enabled = snapshot.data ?? true;
                        return SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: Text(
                            'Budget warning alerts',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: scheme.onSurface,
                            ),
                          ),
                          subtitle: Text(
                            "Notify me when I'm near my limit",
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          value: enabled,
                          onChanged: (v) =>
                              _authRepository.setBudgetWarningAlertsEnabled(v),
                        );
                      },
                    ),
                    const Divider(height: 24),
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: _pickCurrency,
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Currency',
                              style: TextStyle(
                                fontSize: 14,
                                color: scheme.onSurface,
                              ),
                            ),
                          ),
                          Text(
                            '$_currencyCode (${currencySymbol(_currencyCode)})',
                            style: TextStyle(
                              fontSize: 13,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: scheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              _SectionLabel('APPEARANCE', scheme: scheme),
              const SizedBox(height: 10),
              _SettingsCard(
                scheme: scheme,
                child: StreamBuilder<ThemeMode>(
                  stream: _authRepository.themeModeStream(),
                  builder: (context, snapshot) {
                    final mode = snapshot.data ?? ThemeMode.system;
                    return SegmentedButton<ThemeMode>(
                      segments: const [
                        ButtonSegment(
                          value: ThemeMode.system,
                          label: Text('System'),
                          icon: Icon(Icons.brightness_auto),
                        ),
                        ButtonSegment(
                          value: ThemeMode.light,
                          label: Text('Light'),
                          icon: Icon(Icons.light_mode),
                        ),
                        ButtonSegment(
                          value: ThemeMode.dark,
                          label: Text('Dark'),
                          icon: Icon(Icons.dark_mode),
                        ),
                      ],
                      selected: {mode},
                      onSelectionChanged: (selection) =>
                          _authRepository.setThemeMode(selection.first),
                    );
                  },
                ),
              ),
              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: scheme.errorContainer,
                    foregroundColor: scheme.onErrorContainer,
                  ),
                  onPressed: _logOut,
                  child: const Text('Log Out'),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: scheme.error,
                    side: BorderSide(color: scheme.error),
                  ),
                  onPressed: _isDeletingAccount ? null : _deleteAccount,
                  child: _isDeletingAccount
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Delete Account'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  final ColorScheme scheme;
  final Widget child;
  const _SettingsCard({required this.scheme, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: child,
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String label;
  final ColorScheme scheme;
  const _SectionLabel(this.label, {required this.scheme});

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: TextStyle(
        color: scheme.onSurfaceVariant,
        fontSize: 12,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.5,
      ),
    );
  }
}
