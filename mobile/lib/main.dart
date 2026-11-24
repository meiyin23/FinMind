import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'core/accent_colors.dart';
import 'core/app_messenger.dart';
import 'core/app_navigator.dart';
import 'core/app_theme.dart';
import 'core/dialogs.dart';
import 'core/notifications_service.dart';
import 'core/text_scale.dart';
import 'features/auth/auth_gate.dart';
import 'features/auth/auth_repository.dart';
import 'features/group_pool/group_pool_repository.dart';
import 'features/subscription/subscription_repository.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await NotificationsService().initialize();
  try {
    await SubscriptionRepository.configure();
  } catch (_) {
    // RevenueCat isn't connected to a real project/API key yet — the rest
    // of the app must still start normally, with offerings unavailable.
  }
  runApp(const MainApp());
}

class AppScrollBehavior extends MaterialScrollBehavior {
  @override
  Set<PointerDeviceKind> get dragDevices => {
    ...super.dragDevices,
    PointerDeviceKind.mouse,
  };
}

class MainApp extends StatefulWidget {
  const MainApp({super.key});

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> {
  final _appLinks = AppLinks();
  StreamSubscription<Uri>? _linkSubscription;
  StreamSubscription<User?>? _authSubscription;
  StreamSubscription<User?>? _subscriptionAuthSubscription;
  String? _pendingJoinCode;

  @override
  void initState() {
    super.initState();
    _appLinks.getInitialLink().then((uri) {
      if (uri != null) _handleIncomingUri(uri);
    });
    _linkSubscription = _appLinks.uriLinkStream.listen(_handleIncomingUri);
    _subscriptionAuthSubscription = FirebaseAuth.instance
        .authStateChanges()
        .listen((user) {
          if (user != null) {
            SubscriptionRepository().logIn(user.uid).catchError((_) {});
          } else {
            SubscriptionRepository().logOut().catchError((_) {});
          }
        });
  }

  @override
  void dispose() {
    _linkSubscription?.cancel();
    _authSubscription?.cancel();
    _subscriptionAuthSubscription?.cancel();
    super.dispose();
  }

  void _handleIncomingUri(Uri uri) {
    if (uri.scheme != 'finmind' || uri.host != 'join') return;
    final code = uri.queryParameters['code'];
    if (code == null || code.isEmpty) return;

    if (FirebaseAuth.instance.currentUser == null) {
      _pendingJoinCode = code;
      _authSubscription ??= FirebaseAuth.instance.authStateChanges().listen((
        user,
      ) {
        if (user != null && _pendingJoinCode != null) {
          final pending = _pendingJoinCode!;
          _pendingJoinCode = null;
          _joinWithCode(pending);
        }
      });
      return;
    }
    _joinWithCode(code);
  }

  Future<void> _joinWithCode(String code) async {
    final error = await GroupPoolRepository().joinGroupByCode(code);
    final navigatorState = rootNavigatorKey.currentState;
    if (navigatorState == null || !navigatorState.mounted) return;
    await showMessageDialog(
      navigatorState.context,
      title: error == null ? 'Joined group' : 'Could not join',
      message: error ?? 'You\'ve joined the group via invite link.',
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, authSnapshot) {
        if (authSnapshot.data == null) {
          return _buildApp(ThemeMode.system, AppTheme.defaultAccent, 1.0);
        }
        return StreamBuilder<ThemeMode>(
          stream: AuthRepository().themeModeStream(),
          builder: (context, themeSnapshot) {
            return StreamBuilder<String>(
              stream: AuthRepository().accentColorKeyStream(),
              builder: (context, accentSnapshot) {
                final accent = accentColorFromKey(accentSnapshot.data);
                return StreamBuilder<String>(
                  stream: AuthRepository().textScaleKeyStream(),
                  builder: (context, textScaleSnapshot) {
                    final textScale = textScaleFromKey(textScaleSnapshot.data);
                    return _buildApp(
                      themeSnapshot.data ?? ThemeMode.system,
                      accent,
                      textScale,
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildApp(ThemeMode themeMode, Color accent, double textScale) {
    return MaterialApp(
      title: 'FinMind',
      debugShowCheckedModeBanner: false,
      navigatorKey: rootNavigatorKey,
      scaffoldMessengerKey: rootScaffoldMessengerKey,
      theme: AppTheme.light(accent),
      darkTheme: AppTheme.dark(accent),
      themeMode: themeMode,
      scrollBehavior: AppScrollBehavior(),
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: AnimatedTheme(
            data: Theme.of(context),
            duration: themeTransitionDuration,
            curve: Curves.easeInOut,
            child: child!,
          ),
        );
      },
      home: const AuthGate(),
    );
  }
}
