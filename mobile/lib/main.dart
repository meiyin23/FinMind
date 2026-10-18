import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'core/accent_colors.dart';
import 'core/app_messenger.dart';
import 'core/app_theme.dart';
import 'core/notifications_service.dart';
import 'core/text_scale.dart';
import 'features/auth/auth_gate.dart';
import 'features/auth/auth_repository.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await NotificationsService().initialize();
  runApp(const MainApp());
}

class AppScrollBehavior extends MaterialScrollBehavior {
  @override
  Set<PointerDeviceKind> get dragDevices => {
    ...super.dragDevices,
    PointerDeviceKind.mouse,
  };
}

class MainApp extends StatelessWidget {
  const MainApp({super.key});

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
                    final textScale = textScaleFromKey(
                      textScaleSnapshot.data,
                    );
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
