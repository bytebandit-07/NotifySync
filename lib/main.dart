import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:notify_sync/core/theme/app_theme.dart';
import 'package:notify_sync/core/widgets/notify_sync_logo.dart';
import 'package:notify_sync/features/dashboard/home_shell.dart';
import 'package:notify_sync/features/pairing/pairing_screen.dart';
import 'package:notify_sync/services/app_providers.dart';
import 'package:notify_sync/services/background_service.dart';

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

  runApp(const ProviderScope(child: NotifySyncApp()));
}

class NotifySyncApp extends ConsumerWidget {
  const NotifySyncApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pairSessionAsync = ref.watch(pairSessionProvider);

    return MaterialApp(
      title: 'NotifySync',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: pairSessionAsync.when(
        data: (session) =>
            session == null ? const PairingScreen() : const HomeShell(),
        loading: () => const _SplashScreen(),
        error: (_, _) => const PairingScreen(),
      ),
    );
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, -0.15),
                  radius: 0.75,
                  colors: [
                    AppTheme.blue.withValues(alpha: 0.16),
                    AppTheme.bg.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const NotifySyncLogo(
                  size: 80,
                  showBadge: true,
                  badgeRadius: 24,
                ),
                const SizedBox(height: 18),
                const Text(
                  'NotifySync',
                  style: TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'End-to-end encrypted sync',
                  style: TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: AppTheme.blueBright.withValues(alpha: 0.9),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
