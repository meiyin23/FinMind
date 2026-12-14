import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../shell/main_shell.dart';
import 'auth_repository.dart';
import 'login_screen.dart';
import 'verify_email_screen.dart';

/// Shows LoginScreen, VerifyEmailScreen, or MainShell depending on Firebase
/// Auth state and email-verification status.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: AuthRepository().authStateChanges,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final user = snapshot.data;
        if (user == null) {
          return const LoginScreen();
        }
        return _EmailVerificationGate(key: ValueKey(user.uid), uid: user.uid);
      },
    );
  }
}

/// Gates on whether the signed-in account requires email verification
/// (FR-01a/b) and hasn't completed it, before ever showing the main app.
/// This is the single authority for that check — every sign-in path
/// (email/password, Google, Apple, or a restored session) goes through it,
/// instead of relying on a check inside `AuthRepository.signIn()` that
/// raced against this widget's own `authStateChanges` listener.
class _EmailVerificationGate extends StatefulWidget {
  final String uid;
  const _EmailVerificationGate({required super.key, required this.uid});

  @override
  State<_EmailVerificationGate> createState() =>
      _EmailVerificationGateState();
}

class _EmailVerificationGateState extends State<_EmailVerificationGate> {
  late Future<bool> _requiresVerification;

  @override
  void initState() {
    super.initState();
    _requiresVerification = _check();
  }

  Future<bool> _check() async {
    final auth = FirebaseAuth.instance;
    await auth.currentUser?.reload();
    final refreshed = auth.currentUser;
    if (refreshed == null || refreshed.emailVerified) return false;
    final doc = await FirebaseFirestore.instance
        .collection('users')
        .doc(refreshed.uid)
        .get();
    return doc.data()?['emailVerificationRequired'] as bool? ?? false;
  }

  void _recheck() => setState(() => _requiresVerification = _check());

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _requiresVerification,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.data == true) {
          return VerifyEmailScreen(
            email: FirebaseAuth.instance.currentUser?.email ?? '',
            onRecheck: _recheck,
          );
        }
        return const MainShell();
      },
    );
  }
}
