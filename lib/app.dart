import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/constants.dart';
import 'core/providers.dart';
import 'core/theme.dart';
import 'features/auth/login_screen.dart';
import 'features/setup/setup_wizard.dart';
import 'features/shell/home_shell.dart';
import 'features/splash/splash_view.dart';

final navigatorKey = GlobalKey<NavigatorState>();

class KapitanApp extends ConsumerStatefulWidget {
  const KapitanApp({super.key});

  @override
  ConsumerState<KapitanApp> createState() => _KapitanAppState();
}

class _KapitanAppState extends ConsumerState<KapitanApp>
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
    // Coming back from the background: lock if idle for too long.
    if (state == AppLifecycleState.resumed) {
      ref.read(sessionProvider.notifier).checkIdle();
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(prefsValueProvider);

    // When the session locks, close every pushed screen and dialog so no
    // private screen stays visible behind the PIN pad.
    ref.listen(sessionProvider, (prev, next) {
      if (!next.isLoggedIn) {
        navigatorKey.currentState?.popUntil((r) => r.isFirst);
      }
    });

    return MaterialApp(
      navigatorKey: navigatorKey,
      title: AppInfo.name,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: prefs.flutterThemeMode,
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        final scale = mq.textScaler.scale(1.0) * prefs.textScaleFactor;
        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => ref.read(sessionProvider.notifier).touch(),
          child: MediaQuery(
            data: mq.copyWith(textScaler: TextScaler.linear(scale)),
            child: child ?? const SizedBox.shrink(),
          ),
        );
      },
      home: const RootGate(),
    );
  }
}

/// Decides what to show: splash -> setup wizard -> PIN login -> main app.
class RootGate extends ConsumerWidget {
  const RootGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(storeProfileProvider);
    return store.when(
      loading: () => const SplashView(),
      error: (e, _) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'KAPITAN POS could not open its local database.\n'
              'Please restart the app. Your data has not been deleted.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
      data: (profile) {
        if (profile == null) return const SetupWizard();
        final session = ref.watch(sessionProvider);
        return session.isLoggedIn ? const HomeShell() : const LoginScreen();
      },
    );
  }
}
