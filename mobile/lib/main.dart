import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'core/app_theme.dart';
import 'features/auth/auth_gate.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(const MainApp());
}

/// Flutter's default ScrollBehavior only treats touch/stylus input as a
/// drag-to-scroll gesture, not mouse. On a real device that's irrelevant,
/// but a Mac's mouse driving the iOS Simulator can be reported to Flutter
/// as PointerDeviceKind.mouse, which silently disables scrolling via
/// click-and-drag. Adding mouse here only adds capability — it never
/// removes real touch support.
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
    return MaterialApp(
      title: 'FinMind',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      scrollBehavior: AppScrollBehavior(),
      home: const AuthGate(),
    );
  }
}
