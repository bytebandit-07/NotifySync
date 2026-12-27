import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:notify_sync/core/theme/app_theme.dart';
import 'package:notify_sync/core/widgets/app_lock_gate.dart';
import 'package:notify_sync/core/widgets/kinetic_splash_screen.dart';
import 'package:notify_sync/core/widgets/notify_sync_logo.dart';
import 'package:notify_sync/features/dashboard/home_shell.dart';
import 'package:notify_sync/features/pairing/pairing_screen.dart';
import 'package:notify_sync/models/device_role_mode.dart';
import 'package:notify_sync/services/app_providers.dart';
import 'package:notify_sync/services/background_service.dart';
import 'package:notify_sync/services/update_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Hive.initFlutter();
  await Hive.openBox('app_settings');
  await Hive.openBox('notifications');

  try {
    await Firebase.initializeApp();
    debugPrint('NotifySync: Firebase initialized');
  } catch (e) {
    debugPrint('NotifySync: Firebase initialization skipped/failed: $e');
  }

  try {
    await initializeService();
  } catch (e) {
    debugPrint('NotifySync: Background service init failed: $e');
  }

  try {
    await UpdateService.initializeNotificationTapHandling();
  } catch (e) {
    debugPrint('NotifySync: Update notification handler init failed: $e');
  }

  runApp(const ProviderScope(child: NotifySyncApp()));
}

class NotifySyncApp extends ConsumerStatefulWidget {
  const NotifySyncApp({super.key});

  @override
  ConsumerState<NotifySyncApp> createState() => _NotifySyncAppState();
}

class _NotifySyncAppState extends ConsumerState<NotifySyncApp> {
  bool _showSplash = true;

  ThemeMode _toFlutterThemeMode(AppThemeMode mode) {
    switch (mode) {
      case AppThemeMode.dark:
        return ThemeMode.dark;
      case AppThemeMode.light:
        return ThemeMode.light;
      case AppThemeMode.system:
        return ThemeMode.system;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pairSessionAsync = ref.watch(pairSessionProvider);
    final appThemeMode = ref.watch(
      appSettingsProvider.select((s) => s.themeMode),
    );

    return MaterialApp(
      title: 'NotifySync',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: _toFlutterThemeMode(appThemeMode),
      builder: (context, child) => Stack(
        children: [
          AppLockGate(child: child ?? const SizedBox.shrink()),
          if (_showSplash)
            Positioned.fill(
              child: KineticSplashScreen(
                onCompleted: () {
                  if (mounted) setState(() => _showSplash = false);
                },
              ),
            ),
        ],
      ),
      home: pairSessionAsync.when(
        data: (session) =>
            session == null ? const PairingScreen() : const HomeShell(),
        loading: () => const _MinimalLoadingScreen(),
        error: (_, _) => const PairingScreen(),
      ),
    );
  }
}

class _MinimalLoadingScreen extends StatelessWidget {
  const _MinimalLoadingScreen();

  @override
  Widget build(BuildContext context) {
    final bento = context.bento;
    return Scaffold(
      backgroundColor: bento.bg,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const NotifySyncLogo(size: 72, showBadge: false),
            const SizedBox(height: 16),
            Text(
              'NOTIFYSYNC',
              style: TextStyle(
                color: bento.logoColor,
                fontSize: 16,
                fontWeight: FontWeight.w800,
                letterSpacing: 3.6,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
