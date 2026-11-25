import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_theme.dart';
import '../../core/dialogs.dart';
import '../../core/segmented_toggle.dart';
import 'auth_repository.dart';
import 'forgot_password_screen.dart';

const _termsUrl = 'https://finmind-23013634.web.app/terms.html';
const _privacyUrl = 'https://finmind-23013634.web.app/privacy.html';

/// FR-01a/b/c: register a new account / log in / reset password, all via
/// email + password. Follows the CP1 prototype layout (Fig 3.33): logo +
/// tagline, Log In/Sign Up toggle, underlined fields, password hint,
/// Terms/Privacy checkbox on Sign Up, and a "continue with" Google row.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

String _friendlyAuthError(FirebaseAuthException e) {
  switch (e.code) {
    case 'invalid-credential':
    case 'user-not-found':
    case 'wrong-password':
      return 'Email or password is wrong.';
    case 'invalid-email':
      return 'Enter a valid email address.';
    case 'email-already-in-use':
      return 'An account already exists with this email.';
    case 'weak-password':
      return 'Password is too weak — use at least 6 characters.';
    case 'too-many-requests':
      return 'Too many attempts. Please try again later.';
    case 'network-request-failed':
      return 'Network error — check your connection and try again.';
    case 'user-disabled':
      return 'This account has been disabled.';
    default:
      return e.message ?? 'Authentication failed (${e.code}).';
  }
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
      setState(
        () => _errorMessage =
            'Please agree to the Terms of Service and Privacy Policy.',
      );
      return;
    }
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      if (_isSignUp) {
        final email = _emailController.text.trim();
        await _authRepository.signUp(
          email: email,
          password: _passwordController.text,
          fullName: _nameController.text.trim(),
        );
        if (!mounted) return;
        await showMessageDialog(
          context,
          title: 'Verify your email',
          message:
              'We\'ve sent a verification link to $email. Please verify '
              'your email, then log in below.',
        );
        if (!mounted) return;
        setState(() {
          _isSignUp = false;
          _passwordController.clear();
        });
      } else {
        await _authRepository.signIn(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );
        // On success, AuthGate's authStateChanges listener navigates on for us.
      }
    } on EmailNotVerifiedException catch (e) {
      setState(() => _errorMessage = e.message);
    } on FirebaseAuthException catch (e) {
      setState(() => _errorMessage = _friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _forgotPassword() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            ForgotPasswordScreen(initialEmail: _emailController.text.trim()),
      ),
    );
  }

  Future<void> _signInWithGoogle() async {
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      await _authRepository.signInWithGoogle();
      // On success, AuthGate's authStateChanges listener navigates on for us.
    } on GoogleSignInException catch (e) {
      if (e.code != GoogleSignInExceptionCode.canceled) {
        setState(
          () => _errorMessage = 'Google sign-in failed. Please try again.',
        );
      }
    } on FirebaseAuthException catch (e) {
      setState(() => _errorMessage = _friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _signInWithApple() async {
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      await _authRepository.signInWithApple();
      // On success, AuthGate's authStateChanges listener navigates on for us.
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code != AuthorizationErrorCode.canceled) {
        setState(
          () => _errorMessage = 'Apple sign-in failed. Please try again.',
        );
      }
    } on FirebaseAuthException catch (e) {
      setState(() => _errorMessage = _friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _openUrl(String url) async {
    final ok = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Could not open the link.')));
    }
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
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 32,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 12),
                      _BrandHeader(scheme: scheme, textTheme: textTheme),
                      const SizedBox(height: 40),
                      SegmentedToggle(
                        leftLabel: 'Log In',
                        rightLabel: 'Sign Up',
                        isRightSelected: _isSignUp,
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
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        TextFormField(
                                          controller: _nameController,
                                          textInputAction: TextInputAction.next,
                                          decoration: const InputDecoration(
                                            labelText: 'Full name',
                                            hintText: 'e.g. Chooi Mei Yin',
                                          ),
                                          validator: (v) =>
                                              (v == null || v.trim().isEmpty)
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
                                if (v == null || v.trim().isEmpty)
                                  return 'Enter your email';
                                if (!v.contains('@') || !v.contains('.'))
                                  return 'Enter a valid email';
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
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                  onPressed: () => setState(
                                    () => _obscurePassword = !_obscurePassword,
                                  ),
                                ),
                                helperText: _isSignUp
                                    ? 'Minimum 8 characters, with a number and a symbol'
                                    : null,
                                helperMaxLines: 2,
                              ),
                              validator: (v) {
                                if (v == null || v.isEmpty)
                                  return 'Enter your password';
                                if (_isSignUp) {
                                  if (v.length < 8)
                                    return 'Use at least 8 characters';
                                  if (!RegExp(r'\d').hasMatch(v))
                                    return 'Include at least one number';
                                  if (!RegExp(
                                    r'[!@#\$&*~%^()\-_=+\[\]{};:,.<>?/]',
                                  ).hasMatch(v)) {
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
                                        onChanged: (v) =>
                                            setState(() => _agreedToTerms = v),
                                        onTapTerms: () => _openUrl(_termsUrl),
                                        onTapPrivacy: () =>
                                            _openUrl(_privacyUrl),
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
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.4,
                                  color: scheme.onPrimary,
                                ),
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
                              icon: const Icon(
                                Icons.g_mobiledata_rounded,
                                size: 26,
                              ),
                              label: 'Google',
                              onPressed: _isSubmitting
                                  ? null
                                  : _signInWithGoogle,
                              scheme: scheme,
                            ),
                          ),
                          if (Platform.isIOS) ...[
                            const SizedBox(width: 12),
                            Expanded(
                              child: _SocialButton(
                                icon: const Icon(Icons.apple_rounded, size: 26),
                                label: 'Apple',
                                onPressed: _isSubmitting
                                    ? null
                                    : _signInWithApple,
                                scheme: scheme,
                              ),
                            ),
                          ],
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
        Icon(
          Icons.credit_card_rounded,
          color: AppTheme.accentOnSurface(scheme),
          size: 40,
        ),
        const SizedBox(height: 20),
        Text(
          'FinMind',
          style: textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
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
      color: AppTheme.accentOnSurface(scheme),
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
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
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
  final VoidCallback? onPressed;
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
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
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
          child: Text(
            'or continue with',
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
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
                    colors: [
                      color.withValues(alpha: 0.16),
                      color.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              top: -60,
              left: -80,
              child: _ring(260, color.withValues(alpha: 0.35)),
            ),
            Positioned(
              top: -10,
              left: -40,
              child: _ring(160, color.withValues(alpha: 0.35)),
            ),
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
