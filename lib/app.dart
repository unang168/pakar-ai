import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/providers/app_providers.dart';
import 'core/theme/pakar_theme.dart';
import 'features/auth/login_register_screen.dart';
import 'features/auth/pending_approval_screen.dart';
import 'features/home/home_shell.dart';

class PakarApp extends ConsumerWidget {
  const PakarApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final auth = ref.watch(authProvider);

    Widget home;
    if (!auth.initialized) {
      home = const _SplashScreen();
    } else if (!auth.isAuthenticated) {
      home = const LoginRegisterScreen();
    } else if (auth.user!.isPending) {
      home = const PendingApprovalScreen();
    } else {
      home = const HomeShell();
    }

    return MaterialApp(
      title: 'PAKAR',
      debugShowCheckedModeBanner: false,
      themeMode: settings.themeMode,
      theme: PakarTheme.light(fontScale: settings.fontScale),
      darkTheme: PakarTheme.dark(fontScale: settings.fontScale),
      home: home,
    );
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [PakarColors.accent, PakarColors.violet],
                ),
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Icon(
                Icons.auto_awesome_rounded,
                color: Colors.white,
                size: 32,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'PAKAR',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 14),
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.2),
            ),
          ],
        ),
      ),
    );
  }
}
