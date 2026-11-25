import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import 'auth_repository.dart';

const _resendCooldownSeconds = 60;

/// FR-01c: reset a forgotten password via an in-app 6-digit verification
/// code emailed to the user, rather than Firebase's email-link flow — the
/// user never has to leave the app. Two steps in one screen (email, then
/// code + new password) kept as local state rather than separate routes so
/// the back button simply returns to the Login screen at either step.
class ForgotPasswordScreen extends StatefulWidget {
  final String initialEmail;
  const ForgotPasswordScreen({super.key, this.initialEmail = ''});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _authRepository = AuthRepository();
  final _emailFormKey = GlobalKey<FormState>();
  final _resetFormKey = GlobalKey<FormState>();
  late final _emailController = TextEditingController(
    text: widget.initialEmail,
  );
  final _codeController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _codeSent = false;
  bool _isSubmitting = false;
  bool _obscurePassword = true;
  String? _errorMessage;
  Timer? _cooldownTimer;
  int _cooldownSecondsLeft = 0;

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _emailController.dispose();
    _codeController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _cooldownTimer?.cancel();
    setState(() => _cooldownSecondsLeft = _resendCooldownSeconds);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_cooldownSecondsLeft <= 1) {
        timer.cancel();
        setState(() => _cooldownSecondsLeft = 0);
      } else {
        setState(() => _cooldownSecondsLeft -= 1);
      }
    });
  }

  Future<void> _sendCode() async {
    if (!(_emailFormKey.currentState?.validate() ?? false)) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      await _authRepository.requestPasswordResetCode(
        _emailController.text.trim(),
      );
      if (!mounted) return;
      setState(() => _codeSent = true);
      _startCooldown();
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _errorMessage = 'Could not send the code. Please try again.',
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _resendCode() async {
    if (_cooldownSecondsLeft > 0 || _isSubmitting) return;
    setState(() => _errorMessage = null);
    try {
      await _authRepository.requestPasswordResetCode(
        _emailController.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('A new code has been sent.')),
      );
      _startCooldown();
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _errorMessage = 'Could not resend the code. Please try again.',
      );
    }
  }

  Future<void> _resetPassword() async {
    if (!(_resetFormKey.currentState?.validate() ?? false)) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      await _authRepository.confirmPasswordReset(
        email: _emailController.text.trim(),
        code: _codeController.text.trim(),
        newPassword: _newPasswordController.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password updated — please log in.')),
      );
    } on ApiException catch (e) {
      setState(() => _errorMessage = e.detail ?? 'Invalid or expired code.');
    } catch (_) {
      setState(
        () => _errorMessage = 'Could not reset password. Please try again.',
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Reset Password')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!_codeSent) ..._buildEmailStep(scheme),
                  if (_codeSent) ..._buildResetStep(scheme),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildEmailStep(ColorScheme scheme) {
    return [
      Text(
        'Enter your account email and we\'ll send you a 6-digit '
        'verification code.',
        style: TextStyle(color: scheme.onSurfaceVariant),
      ),
      const SizedBox(height: 24),
      Form(
        key: _emailFormKey,
        child: TextFormField(
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => _sendCode(),
          decoration: const InputDecoration(
            labelText: 'Email address',
            hintText: 'you@example.com',
          ),
          validator: (v) {
            if (v == null || v.trim().isEmpty) return 'Enter your email';
            if (!v.contains('@') || !v.contains('.')) {
              return 'Enter a valid email';
            }
            return null;
          },
        ),
      ),
      if (_errorMessage != null) ...[
        const SizedBox(height: 16),
        _ErrorText(message: _errorMessage!, scheme: scheme),
      ],
      const SizedBox(height: 24),
      FilledButton(
        onPressed: _isSubmitting ? null : _sendCode,
        child: _isSubmitting
            ? SizedBox(
                height: 22,
                width: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: scheme.onPrimary,
                ),
              )
            : const Text('Send Code'),
      ),
    ];
  }

  List<Widget> _buildResetStep(ColorScheme scheme) {
    return [
      Text(
        'If that email is registered, a verification code has been sent '
        'to ${_emailController.text.trim()}.',
        style: TextStyle(color: scheme.onSurfaceVariant),
      ),
      const SizedBox(height: 24),
      Form(
        key: _resetFormKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _codeController,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.next,
              maxLength: 6,
              decoration: const InputDecoration(
                labelText: 'Verification code',
                hintText: '6-digit code',
                counterText: '',
              ),
              validator: (v) {
                if (v == null || v.trim().length != 6) {
                  return 'Enter the 6-digit code';
                }
                return null;
              },
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _newPasswordController,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: 'New password',
                hintText: 'Enter a new password',
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                ),
                helperText: 'Minimum 8 characters, with a number and a symbol',
                helperMaxLines: 2,
              ),
              validator: (v) {
                if (v == null || v.isEmpty) return 'Enter a new password';
                if (v.length < 8) return 'Use at least 8 characters';
                if (!RegExp(r'\d').hasMatch(v)) {
                  return 'Include at least one number';
                }
                if (!RegExp(r'[!@#\$&*~%^()\-_=+\[\]{};:,.<>?/]').hasMatch(v)) {
                  return 'Include at least one symbol';
                }
                return null;
              },
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _confirmPasswordController,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _resetPassword(),
              decoration: const InputDecoration(
                labelText: 'Confirm new password',
                hintText: 'Re-enter the new password',
              ),
              validator: (v) {
                if (v != _newPasswordController.text) {
                  return 'Passwords do not match';
                }
                return null;
              },
            ),
          ],
        ),
      ),
      if (_errorMessage != null) ...[
        const SizedBox(height: 16),
        _ErrorText(message: _errorMessage!, scheme: scheme),
      ],
      const SizedBox(height: 24),
      FilledButton(
        onPressed: _isSubmitting ? null : _resetPassword,
        child: _isSubmitting
            ? SizedBox(
                height: 22,
                width: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: scheme.onPrimary,
                ),
              )
            : const Text('Reset Password'),
      ),
      const SizedBox(height: 16),
      Center(
        child: TextButton(
          onPressed: _cooldownSecondsLeft > 0 ? null : _resendCode,
          child: Text(
            _cooldownSecondsLeft > 0
                ? 'Resend code in ${_cooldownSecondsLeft}s'
                : 'Resend code',
          ),
        ),
      ),
    ];
  }
}

class _ErrorText extends StatelessWidget {
  final String message;
  final ColorScheme scheme;
  const _ErrorText({required this.message, required this.scheme});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.errorContainer.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(
            Icons.error_outline_rounded,
            color: scheme.onErrorContainer,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: scheme.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}
