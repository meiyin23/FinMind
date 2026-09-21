import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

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

  Future<UserCredential> signIn({required String email, required String password}) {
    return _auth.signInWithEmailAndPassword(email: email, password: password);
  }

  Future<void> signOut() => _auth.signOut();

  Future<void> sendPasswordReset(String email) {
    return _auth.sendPasswordResetEmail(email: email);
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
