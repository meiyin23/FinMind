import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../auth/auth_repository.dart';

/// Week 1 acceptance test screen: proves the full round trip — the user is
/// signed in via Firebase Auth, this screen gets their ID token and sends it
/// as a bearer token to the FastAPI backend's /whoami endpoint, which
/// verifies it via the Firebase Admin SDK and echoes back the uid.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _authRepository = AuthRepository();
  final _apiClient = ApiClient();

  String _status = 'Not called yet.';
  bool _isLoading = false;

  Future<void> _callWhoami() async {
    setState(() {
      _isLoading = true;
      _status = 'Calling backend...';
    });
    try {
      final idToken = await _authRepository.getIdToken();
      final result = await _apiClient.get('/whoami', idToken: idToken);
      setState(() {
        _status = 'Backend verified uid: ${result['uid']}';
      });
    } catch (e) {
      setState(() {
        _status = 'Failed: $e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = _authRepository.currentUser;
    return Scaffold(
      appBar: AppBar(
        title: const Text('FinMind'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () => _authRepository.signOut(),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Signed in as: ${user?.email ?? 'unknown'}'),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _isLoading ? null : _callWhoami,
              child: const Text('Call backend /whoami'),
            ),
            const SizedBox(height: 24),
            Text(_status),
          ],
        ),
      ),
    );
  }
}
