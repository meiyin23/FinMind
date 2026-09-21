import 'package:firebase_auth/firebase_auth.dart';

/// Thin wrapper around FirebaseAuth (FR-01a/b: register + log in with
/// email/password). Session persistence across app restarts (NFR-07c) is
/// the default behavior of firebase_auth, so no extra code is needed here
/// for that.
class AuthRepository {
  final FirebaseAuth _auth;
  AuthRepository({FirebaseAuth? auth}) : _auth = auth ?? FirebaseAuth.instance;

  Stream<User?> get authStateChanges => _auth.authStateChanges();
  User? get currentUser => _auth.currentUser;

  Future<UserCredential> signUp({required String email, required String password}) {
    return _auth.createUserWithEmailAndPassword(email: email, password: password);
  }

  Future<UserCredential> signIn({required String email, required String password}) {
    return _auth.signInWithEmailAndPassword(email: email, password: password);
  }

  Future<void> signOut() => _auth.signOut();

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
