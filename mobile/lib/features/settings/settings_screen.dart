import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/accent_colors.dart';
import '../../core/api_client.dart';
import '../../core/app_theme.dart';
import '../../core/text_scale.dart';
import '../auth/auth_repository.dart';
import '../finance/finance_repository.dart';
import '../finance/models.dart';
import '../subscription/paywall_launcher.dart';
import '../subscription/paywall_screen.dart';
import 'appearance_screen.dart';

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
  final _budgetFocusNode = FocusNode();
  bool _isSavingBudget = false;
  bool _isDeletingAccount = false;
  StreamSubscription<BudgetModel?>? _budgetSub;

  @override
  void initState() {
    super.initState();
    _budgetSub = _financeRepository.currentMonthBudget().listen((budget) {
      if (!mounted || budget == null) return;
      setState(() {
        if (!_budgetFocusNode.hasFocus) {
          _budgetController.text = budget.budgetLimit.toStringAsFixed(0);
        }
      });
    });
  }

  @override
  void dispose() {
    _budgetSub?.cancel();
    _budgetController.dispose();
    _budgetFocusNode.dispose();
    super.dispose();
  }

  Future<void> _saveBudget() async {
    final value = double.tryParse(_budgetController.text.trim());
    if (value == null || value <= 0) return;
    setState(() => _isSavingBudget = true);
    try {
      await _financeRepository.setMonthlyBudgetLimit(value);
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
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('Log out?'),
        content: const Text('You\'ll need to log in again to use FinMind.'),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Log Out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    await _showMessageDialog(
      title: 'Logged Out',
      message: 'You have been logged out successfully.',
    );
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    await _authRepository.signOut();
  }

  Future<void> _deleteAccount() async {
    if (_isDeletingAccount) return;
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('Delete account?'),
        content: const Text(
          'This permanently deletes your account and everything FinMind '
          'holds for it — transactions, budgets, and your profile. This '
          'cannot be undone.',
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
          message: e is NetworkException
              ? e.message
              : 'Something went wrong. Please try again.',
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
    return showCupertinoDialog<void>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          CupertinoDialogAction(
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
    final newName = await showCupertinoDialog<String>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('Edit Name'),
        content: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: CupertinoTextField(
            controller: controller,
            autofocus: true,
            placeholder: 'Full name',
          ),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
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

  String _themeModeLabel(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'Light';
      case ThemeMode.dark:
        return 'Dark';
      case ThemeMode.system:
        return 'System';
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
                        focusNode: _budgetFocusNode,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Monthly budget limit (RM)',
                          filled: true,
                          fillColor: scheme.surface,
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: scheme.outline),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(
                              color: AppTheme.accentOnSurface(scheme),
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
                        return _SettingsRow(
                          scheme: scheme,
                          icon: Icons.notifications_rounded,
                          title: 'Budget warning alerts',
                          subtitle: enabled ? 'On' : 'Off',
                          trailing: Switch(
                            value: enabled,
                            onChanged: (v) => _authRepository
                                .setBudgetWarningAlertsEnabled(v),
                          ),
                        );
                      },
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
                  builder: (context, themeSnapshot) {
                    final mode = themeSnapshot.data ?? ThemeMode.system;
                    return StreamBuilder<String>(
                      stream: _authRepository.accentColorKeyStream(),
                      builder: (context, accentSnapshot) {
                        final accentLabel = accentLabelFromKey(
                          accentSnapshot.data,
                        );
                        return StreamBuilder<String>(
                          stream: _authRepository.textScaleKeyStream(),
                          builder: (context, textScaleSnapshot) {
                            final textSizeLabel = textScaleLabelFromKey(
                              textScaleSnapshot.data,
                            );
                            return _SettingsRow(
                              scheme: scheme,
                              icon: Icons.palette_rounded,
                              title: 'Appearance',
                              subtitle:
                                  '${_themeModeLabel(mode)} · $accentLabel · $textSizeLabel',
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const AppearanceScreen(),
                                ),
                              ),
                            );
                          },
                        );
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: 24),
              _SectionLabel('PREMIUM', scheme: scheme),
              const SizedBox(height: 10),
              _SettingsCard(
                scheme: scheme,
                child: _SettingsRow(
                  scheme: scheme,
                  icon: Icons.workspace_premium_rounded,
                  title: 'FinMind Premium',
                  subtitle: 'Unlock unlimited scanning, forecasts & groups',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          const PaywallScreen(trigger: PaywallTrigger.general),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              _SectionLabel('ACCOUNT', scheme: scheme),
              const SizedBox(height: 10),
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

class _SettingsRow extends StatelessWidget {
  final ColorScheme scheme;
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  const _SettingsRow({
    required this.scheme,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            _IconBadge(icon: icon, scheme: scheme),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null)
              trailing!
            else if (onTap != null)
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
          ],
        ),
      ),
    );
  }
}

class _IconBadge extends StatelessWidget {
  final IconData icon;
  final ColorScheme scheme;
  const _IconBadge({required this.icon, required this.scheme});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
        border: AppTheme.needsContrastBorder(scheme)
            ? Border.all(color: scheme.onSurface, width: 1.2)
            : null,
      ),
      child: Icon(icon, size: 18, color: AppTheme.accentOnSurface(scheme)),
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
