import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../core/api_client.dart';

/// Thin wrapper around FirebaseAuth (FR-01a/b/c: register, log in, reset
/// password, all via email/password). Session persistence across app
/// restarts (NFR-07c) is the default behavior of firebase_auth, so no extra
/// code is needed here for that.
class AuthRepository {
  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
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
    await _firestore.collection('users').doc(credential.user!.uid).set({
      'userID': credential.user!.uid,
      'email': email,
      'fullName': fullName,
      'profileImageURL': null,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return credential;
  }

  Future<UserCredential> signIn({
    required String email,
    required String password,
  }) {
    return _auth.signInWithEmailAndPassword(email: email, password: password);
  }

  Future<void> signOut() => _auth.signOut();

  Future<void> sendPasswordReset(String email) {
    return _auth.sendPasswordResetEmail(email: email);
  }

  Stream<bool> budgetWarningAlertsEnabled() {
    final uid = _auth.currentUser!.uid;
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
