import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'auth_repository.dart';

/// Shown by [AuthGate] instead of the main app whenever the signed-in
/// account requires email verification (FR-01a/b) and hasn't completed it
/// yet. This is the single gate for that requirement — it replaces an
/// earlier check inside `AuthRepository.signIn()` that raced against
/// AuthGate's own auth-state listener and could flash the dashboard before
/// signing the user back out with no visible message.
class VerifyEmailScreen extends StatefulWidget {
  final String email;
  final VoidCallback onRecheck;
  const VerifyEmailScreen({
    super.key,
    required this.email,
    required this.onRecheck,
  });

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  bool _isResending = false;
  bool _isChecking = false;
  bool _isSigningOut = false;
  String? _statusMessage;

  Future<void> _resend() async {
    setState(() {
      _isResending = true;
      _statusMessage = null;
    });
    try {
      await FirebaseAuth.instance.currentUser?.sendEmailVerification();
      if (mounted) {
        setState(() => _statusMessage = 'Verification email sent.');
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _statusMessage = 'Could not resend right now. Try again shortly.',
        );
      }
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  Future<void> _refresh() async {
    setState(() {
      _isChecking = true;
      _statusMessage = null;
    });
    await FirebaseAuth.instance.currentUser?.reload();
    if (!mounted) return;
    if (FirebaseAuth.instance.currentUser?.emailVerified == true) {
      // AuthGate's authStateChanges listener won't fire on its own just
      // because emailVerified changed (reload() doesn't emit a new auth
      // state), so ask it to redo its check explicitly instead.
      widget.onRecheck();
      return;
    }
    setState(() {
      _isChecking = false;
      _statusMessage = 'Still not verified — tap the link in the email first.';
    });
  }

  Future<void> _signOut() async {
    setState(() => _isSigningOut = true);
    await AuthRepository().signOut();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(Icons.mark_email_unread_outlined, size: 64, color: scheme.primary),
              const SizedBox(height: 24),
              Text(
                'Verify your email',
                style: Theme.of(
                  context,
                ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                'We\'ve sent a verification link to ${widget.email}. '
                'Please verify your email before continuing.',
                style: TextStyle(color: scheme.onSurfaceVariant),
                textAlign: TextAlign.center,
              ),
              if (_statusMessage != null) ...[
                const SizedBox(height: 16),
                Text(
                  _statusMessage!,
                  style: TextStyle(color: scheme.primary),
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: 32),
              FilledButton(
                onPressed: _isChecking ? null : _refresh,
                child: _isChecking
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('I\'ve verified — Continue'),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _isResending ? null : _resend,
                child: _isResending
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Resend verification email'),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: _isSigningOut ? null : _signOut,
                child: const Text('Sign out'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
