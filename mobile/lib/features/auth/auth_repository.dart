import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../core/api_client.dart';

String _generateNonce([int length = 32]) {
  const charset =
      '0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._';
  final random = Random.secure();
  return List.generate(
    length,
    (_) => charset[random.nextInt(charset.length)],
  ).join();
}

String _sha256(String input) => sha256.convert(utf8.encode(input)).toString();

class EmailNotVerifiedException implements Exception {
  final String message;
  const EmailNotVerifiedException([
    this.message =
        'Please verify your email before logging in. We\'ve sent a new '
        'verification link to your inbox.',
  ]);
}

/// Thin wrapper around FirebaseAuth (FR-01a/b/c: register, log in, reset
/// password, all via email/password). Session persistence across app
/// restarts (NFR-07c) is the default behavior of firebase_auth, so no extra
/// code is needed here for that.
class AuthRepository {
  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  static bool _googleSignInInitialized = false;
  AuthRepository({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance;

  Stream<User?> get authStateChanges => _auth.authStateChanges();
  User? get currentUser => _auth.currentUser;

  /// Creates the Firebase Auth account, then writes the corresponding
  /// `users/{uid}` Firestore document (per the CP1 data dictionary: userID,
  /// email, fullName, createdAt, updatedAt).
  Future<UserCredential> signUp({
    required String email,
    required String password,
    required String fullName,
  }) async {
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    await credential.user?.updateDisplayName(fullName);
    await credential.user?.sendEmailVerification();
    await _firestore.collection('users').doc(credential.user!.uid).set({
      'userID': credential.user!.uid,
      'email': email,
      'fullName': fullName,
      'profileImageURL': null,
      'emailVerificationRequired': true,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await _auth.signOut();
    return credential;
  }

  /// Blocks sign-in for accounts created after email verification became
  /// mandatory (flagged via `emailVerificationRequired` on the user doc)
  /// until they've clicked the link in their verification email. Accounts
  /// that existed before this requirement are grandfathered in and skip
  /// this check entirely.
  Future<UserCredential> signIn({
    required String email,
    required String password,
  }) async {
    final credential = await _auth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
    final user = credential.user!;
    await user.reload();
    final refreshed = _auth.currentUser!;
    if (!refreshed.emailVerified) {
      final doc = await _firestore.collection('users').doc(refreshed.uid).get();
      final requiresVerification =
          doc.data()?['emailVerificationRequired'] as bool? ?? false;
      if (requiresVerification) {
        await refreshed.sendEmailVerification();
        await _auth.signOut();
        throw const EmailNotVerifiedException();
      }
    }
    return credential;
  }

  Future<UserCredential> signInWithGoogle() async {
    if (!_googleSignInInitialized) {
      await GoogleSignIn.instance.initialize();
      _googleSignInInitialized = true;
    }
    final account = await GoogleSignIn.instance.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw StateError('Google sign-in did not return an ID token.');
    }
    final credential = GoogleAuthProvider.credential(idToken: idToken);
    final userCredential = await _auth.signInWithCredential(credential);
    final user = userCredential.user;
    if (user != null &&
        (userCredential.additionalUserInfo?.isNewUser ?? false)) {
      await _firestore.collection('users').doc(user.uid).set({
        'userID': user.uid,
        'email': user.email,
        'fullName': user.displayName ?? '',
        'profileImageURL': user.photoURL,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    return userCredential;
  }

  /// FR-01a (Apple App Store Review Guideline 4.8: any app offering a
  /// third-party login — here, Google — must offer "Sign in with Apple" as
  /// an equivalent option). The nonce round-trip (generate -> hash -> send
  /// hashed -> verify raw) is Apple's required replay-attack protection for
  /// the native flow.
  Future<UserCredential> signInWithApple() async {
    final rawNonce = _generateNonce();
    final credentialNonce = _sha256(rawNonce);
    final appleCredential = await SignInWithApple.getAppleIDCredential(
      scopes: [
        AppleIDAuthorizationScopes.email,
        AppleIDAuthorizationScopes.fullName,
      ],
      nonce: credentialNonce,
    );
    final oauthCredential = OAuthProvider('apple.com').credential(
      idToken: appleCredential.identityToken,
      rawNonce: rawNonce,
      accessToken: appleCredential.authorizationCode,
    );
    final userCredential = await _auth.signInWithCredential(oauthCredential);
    final user = userCredential.user;
    if (user != null &&
        (userCredential.additionalUserInfo?.isNewUser ?? false)) {
      final fullName = [
        appleCredential.givenName,
        appleCredential.familyName,
      ].where((part) => part != null && part.isNotEmpty).join(' ');
      await _firestore.collection('users').doc(user.uid).set({
        'userID': user.uid,
        'email': user.email,
        'fullName': fullName.isNotEmpty ? fullName : (user.displayName ?? ''),
        'profileImageURL': user.photoURL,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    return userCredential;
  }

  Future<void> signOut() => _auth.signOut();

  /// Requests a 6-digit verification code be emailed to [email]. Always
  /// succeeds from the caller's point of view — the backend returns the
  /// same generic response whether or not the email is registered, to
  /// avoid leaking which emails have accounts.
  Future<void> requestPasswordResetCode(String email) {
    return ApiClient().post(
      '/auth/request-password-reset-code',
      body: {'email': email},
    );
  }

  /// Verifies [code] against the one emailed to [email] and, if valid, sets
  /// [newPassword] directly via the backend's Firebase Admin SDK access.
  /// Throws [ApiException] with a 400 status on an invalid/expired code.
  Future<void> confirmPasswordReset({
    required String email,
    required String code,
    required String newPassword,
  }) {
    return ApiClient().post(
      '/auth/confirm-password-reset',
      body: {'email': email, 'code': code, 'newPassword': newPassword},
    );
  }

  Stream<bool> budgetWarningAlertsEnabled() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return Stream.value(true);
    return _firestore
        .collection('users')
        .doc(uid)
        .snapshots()
        .map(
          (doc) => doc.data()?['budgetWarningAlertsEnabled'] as bool? ?? true,
        );
  }

  Future<void> setBudgetWarningAlertsEnabled(bool value) {
    final uid = _auth.currentUser!.uid;
    return _firestore.collection('users').doc(uid).set({
      'budgetWarningAlertsEnabled': value,
    }, SetOptions(merge: true));
  }

  Future<void> updateFullName(String name) {
    final uid = _auth.currentUser!.uid;
    return _firestore.collection('users').doc(uid).set({
      'fullName': name,
    }, SetOptions(merge: true));
  }

  Stream<ThemeMode> themeModeStream() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return Stream.value(ThemeMode.system);
    return _firestore.collection('users').doc(uid).snapshots().map((doc) {
      final value = doc.data()?['themeMode'] as String?;
      return switch (value) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
    });
  }

  Future<void> setThemeMode(ThemeMode mode) {
    final uid = _auth.currentUser!.uid;
    final value = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    return _firestore.collection('users').doc(uid).set({
      'themeMode': value,
    }, SetOptions(merge: true));
  }

  Stream<String> accentColorKeyStream() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return Stream.value('green');
    return _firestore
        .collection('users')
        .doc(uid)
        .snapshots()
        .map((doc) => doc.data()?['accentColor'] as String? ?? 'green');
  }

  Future<void> setAccentColorKey(String key) {
    final uid = _auth.currentUser!.uid;
    return _firestore.collection('users').doc(uid).set({
      'accentColor': key,
    }, SetOptions(merge: true));
  }

  Stream<String> textScaleKeyStream() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return Stream.value('default');
    return _firestore
        .collection('users')
        .doc(uid)
        .snapshots()
        .map((doc) => doc.data()?['textScale'] as String? ?? 'default');
  }

  Future<void> setTextScaleKey(String key) {
    final uid = _auth.currentUser!.uid;
    return _firestore.collection('users').doc(uid).set({
      'textScale': key,
    }, SetOptions(merge: true));
  }

  /// Deletes every piece of data FinMind holds for this account, then the
  /// Firebase Auth account itself — handled entirely server-side via the
  /// Admin SDK (Apple App Store Review Guideline 5.1.1(v): any app that
  /// supports account creation must offer in-app account deletion). May
  /// throw [ApiException] with a 409 status if the user owns a group that
  /// still has other members — surfaced with a specific, actionable message
  /// from the backend rather than a generic failure.
  Future<void> deleteAccount() async {
    final idToken = await getIdToken();
    await ApiClient().delete('/account', idToken: idToken);
    await _auth.signOut();
  }

  Future<String> getIdToken() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('No signed-in user to get an ID token for.');
    }
    final token = await user.getIdToken();
    if (token == null) {
      throw StateError('Firebase returned a null ID token.');
    }
    return token;
  }
}
