import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'auth_repository.dart';

/// FR-01a/b/c: register a new account / log in / reset password, all via
/// email + password. Follows the CP1 prototype layout (Fig 3.33): logo +
/// tagline, Log In/Sign Up toggle, underlined fields, password hint,
/// Terms/Privacy checkbox on Sign Up, and a "continue with" Google/Apple
/// row. The Google/Apple buttons and Terms/Privacy links are visual only —
/// FR-01 only specifies email/password, and there's no real policy content
/// yet, so both show a placeholder message instead of pretending to work.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _authRepository = AuthRepository();
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isSignUp = false;
  bool _isSubmitting = false;
  bool _obscurePassword = true;
  bool _agreedToTerms = false;
  String? _errorMessage;

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_isSignUp && !_agreedToTerms) {
      setState(() => _errorMessage = 'Please agree to the Terms of Service and Privacy Policy.');
      return;
    }
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      if (_isSignUp) {
        await _authRepository.signUp(
          email: _emailController.text.trim(),
          password: _passwordController.text,
          fullName: _nameController.text.trim(),
        );
      } else {
        await _authRepository.signIn(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );
      }
      // On success, AuthGate's authStateChanges listener navigates on for us.
    } on FirebaseAuthException catch (e) {
      setState(() => _errorMessage = e.message ?? 'Authentication failed (${e.code}).');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _forgotPassword() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      setState(() => _errorMessage = 'Enter your email above, then tap "Forgot password?" again.');
      return;
    }
    try {
      await _authRepository.sendPasswordReset(email);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Password reset email sent to $email')),
      );
    } on FirebaseAuthException catch (e) {
      setState(() => _errorMessage = e.message ?? 'Could not send reset email (${e.code}).');
    }
  }

  void _showComingSoon(String feature) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$feature is not available yet.')),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: Stack(
        children: [
          _BackgroundGlow(color: scheme.primary),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 12),
                      _BrandHeader(scheme: scheme, textTheme: textTheme),
                      const SizedBox(height: 40),
                      _AuthModeToggle(
                        isSignUp: _isSignUp,
                        onChanged: (value) => setState(() {
                          _isSignUp = value;
                          _errorMessage = null;
                        }),
                      ),
                      const SizedBox(height: 28),
                      Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            AnimatedSize(
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOut,
                              alignment: Alignment.topCenter,
                              child: _isSignUp
                                  ? Column(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        TextFormField(
                                          controller: _nameController,
                                          textInputAction: TextInputAction.next,
                                          decoration: const InputDecoration(
                                            labelText: 'Full name',
                                            hintText: 'e.g. Chooi Mei Yin',
                                          ),
                                          validator: (v) => (v == null || v.trim().isEmpty)
                                              ? 'Enter your name'
                                              : null,
                                        ),
                                        const SizedBox(height: 20),
                                      ],
                                    )
                                  : const SizedBox.shrink(),
                            ),
                            TextFormField(
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'Email address',
                                hintText: 'you@example.com',
                              ),
                              validator: (v) {
                                if (v == null || v.trim().isEmpty) return 'Enter your email';
                                if (!v.contains('@') || !v.contains('.')) return 'Enter a valid email';
                                return null;
                              },
                            ),
                            const SizedBox(height: 20),
                            TextFormField(
                              controller: _passwordController,
                              obscureText: _obscurePassword,
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) => _submit(),
                              decoration: InputDecoration(
                                labelText: 'Password',
                                hintText: 'Enter your password',
                                suffixIcon: IconButton(
                                  icon: Icon(_obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined),
                                  onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                                ),
                                helperText: _isSignUp ? 'Minimum 8 characters, with a number and a symbol' : null,
                                helperMaxLines: 2,
                              ),
                              validator: (v) {
                                if (v == null || v.isEmpty) return 'Enter your password';
                                if (_isSignUp) {
                                  if (v.length < 8) return 'Use at least 8 characters';
                                  if (!RegExp(r'\d').hasMatch(v)) return 'Include at least one number';
                                  if (!RegExp(r'[!@#\$&*~%^()\-_=+\[\]{};:,.<>?/]').hasMatch(v)) {
                                    return 'Include at least one symbol';
                                  }
                                }
                                return null;
                              },
                            ),
                            if (!_isSignUp)
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: _forgotPassword,
                                  child: const Text('Forgot password?'),
                                ),
                              ),
                            AnimatedSize(
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOut,
                              alignment: Alignment.topCenter,
                              child: _isSignUp
                                  ? Padding(
                                      padding: const EdgeInsets.only(top: 12),
                                      child: _TermsCheckbox(
                                        value: _agreedToTerms,
                                        onChanged: (v) => setState(() => _agreedToTerms = v),
                                        onTapTerms: () => _showComingSoon('Terms of Service'),
                                        onTapPrivacy: () => _showComingSoon('Privacy Policy'),
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ),
                      ),
                      if (_errorMessage != null) ...[
                        const SizedBox(height: 12),
                        _ErrorBanner(message: _errorMessage!, scheme: scheme),
                      ],
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: _isSubmitting ? null : _submit,
                        child: _isSubmitting
                            ? SizedBox(
                                height: 22,
                                width: 22,
                                child: CircularProgressIndicator(strokeWidth: 2.4, color: scheme.onPrimary),
                              )
                            : Text(_isSignUp ? 'Create Account' : 'Log In'),
                      ),
                      const SizedBox(height: 24),
                      _OrDivider(scheme: scheme),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: _SocialButton(
                              icon: const Icon(Icons.g_mobiledata_rounded, size: 26),
                              label: 'Google',
                              onPressed: () => _showComingSoon('Google sign-in'),
                              scheme: scheme,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _SocialButton(
                              icon: const Icon(Icons.apple_rounded, size: 20),
                              label: 'Apple',
                              onPressed: () => _showComingSoon('Apple sign-in'),
                              scheme: scheme,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BrandHeader extends StatelessWidget {
  final ColorScheme scheme;
  final TextTheme textTheme;
  const _BrandHeader({required this.scheme, required this.textTheme});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(Icons.credit_card_rounded, color: scheme.primary, size: 40),
        const SizedBox(height: 20),
        Text('FinMind', style: textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(
          'Know what you can spend, before you spend it.',
          textAlign: TextAlign.center,
          style: textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _AuthModeToggle extends StatelessWidget {
  final bool isSignUp;
  final ValueChanged<bool> onChanged;
  const _AuthModeToggle({required this.isSignUp, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 52,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final segmentWidth = constraints.maxWidth / 2;
          return Stack(
            children: [
              AnimatedAlign(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                alignment: isSignUp ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  width: segmentWidth,
                  decoration: BoxDecoration(
                    color: scheme.inverseSurface,
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              Row(
                children: [
                  _ToggleLabel(
                    label: 'Log In',
                    selected: !isSignUp,
                    onTap: () => onChanged(false),
                    scheme: scheme,
                  ),
                  _ToggleLabel(
                    label: 'Sign Up',
                    selected: isSignUp,
                    onTap: () => onChanged(true),
                    scheme: scheme,
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ToggleLabel extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final ColorScheme scheme;
  const _ToggleLabel({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Center(
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 220),
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: selected ? scheme.onInverseSurface : scheme.onSurfaceVariant,
            ),
            child: Text(label),
          ),
        ),
      ),
    );
  }
}

class _TermsCheckbox extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  final VoidCallback onTapTerms;
  final VoidCallback onTapPrivacy;
  const _TermsCheckbox({
    required this.value,
    required this.onChanged,
    required this.onTapTerms,
    required this.onTapPrivacy,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final linkStyle = TextStyle(
      color: scheme.primary,
      decoration: TextDecoration.underline,
      fontWeight: FontWeight.w600,
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Checkbox(value: value, onChanged: (v) => onChanged(v ?? false)),
        Expanded(
          child: RichText(
            text: TextSpan(
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              children: [
                const TextSpan(text: "I agree to FinMind's "),
                TextSpan(
                  text: 'Terms of Service',
                  style: linkStyle,
                  recognizer: TapGestureRecognizer()..onTap = onTapTerms,
                ),
                const TextSpan(text: ' and '),
                TextSpan(
                  text: 'Privacy Policy',
                  style: linkStyle,
                  recognizer: TapGestureRecognizer()..onTap = onTapPrivacy,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SocialButton extends StatelessWidget {
  final Widget icon;
  final String label;
  final VoidCallback onPressed;
  final ColorScheme scheme;
  const _SocialButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: FilledButton.tonal(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: scheme.surfaceContainerHighest,
          foregroundColor: scheme.onSurface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [icon, const SizedBox(width: 8), Text(label)],
        ),
      ),
    );
  }
}

class _OrDivider extends StatelessWidget {
  final ColorScheme scheme;
  const _OrDivider({required this.scheme});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Divider(color: scheme.outlineVariant)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text('or continue with', style: TextStyle(color: scheme.onSurfaceVariant)),
        ),
        Expanded(child: Divider(color: scheme.outlineVariant)),
      ],
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String message;
  final ColorScheme scheme;
  const _ErrorBanner({required this.message, required this.scheme});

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
          Icon(Icons.error_outline_rounded, color: scheme.onErrorContainer, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: TextStyle(color: scheme.onErrorContainer))),
        ],
      ),
    );
  }
}

/// Purely decorative concentric ring outlines (top-left) and a partial arc
/// (achieved by placing a large circle mostly off-screen), matching the
/// CP1 prototype reference. Not part of any CP1 requirement — just polish.
class _BackgroundGlow extends StatelessWidget {
  final Color color;
  const _BackgroundGlow({required this.color});

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment.topLeft,
                    radius: 1.2,
                    colors: [color.withValues(alpha: 0.16), color.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
            Positioned(top: -60, left: -80, child: _ring(260, color.withValues(alpha: 0.35))),
            Positioned(top: -10, left: -40, child: _ring(160, color.withValues(alpha: 0.35))),
            Positioned(
              top: 260,
              right: -420,
              child: _ring(520, color.withValues(alpha: 0.25)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _ring(double size, Color color) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: color, width: 1),
      ),
    );
  }
}
