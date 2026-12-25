import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:notify_sync/core/theme/app_theme.dart';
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
      backgroundColor: AppTheme.black,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: AppTheme.electricBlue.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: AppTheme.electricBlue.withValues(alpha: 0.35),
                ),
              ),
              child: const Icon(
                Icons.sync_rounded,
                color: AppTheme.electricBlue,
                size: 38,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'NotifySync',
              style: TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 20),
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
          ],
        ),
      ),
    );
  }
}
