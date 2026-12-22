import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/providers/app_providers.dart';
import 'core/theme/pakar_theme.dart';
import 'features/auth/login_register_screen.dart';
import 'features/auth/pending_approval_screen.dart';
import 'features/home/home_shell.dart';
import 'features/settings/force_update_screen.dart';

class PakarApp extends ConsumerStatefulWidget {
  const PakarApp({super.key});

  @override
  ConsumerState<PakarApp> createState() => _PakarAppState();
}

class _PakarAppState extends ConsumerState<PakarApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(appUpdateProvider.notifier).checkNow();
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final auth = ref.watch(authProvider);
    final updateState = ref.watch(appUpdateProvider);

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
      builder: (context, child) {
        if (updateState.updateRequired && updateState.latest != null) {
          return ForceUpdateScreen(latest: updateState.latest!);
        }
        return child ?? const SizedBox.shrink();
      },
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
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Image.asset(
                'assets/images/pakar_icon.png',
                width: 72,
                height: 72,
                fit: BoxFit.cover,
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
