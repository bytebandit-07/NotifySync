import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:notify_sync/core/widgets/app_lock_gate.dart';
import 'package:notify_sync/models/pair_models.dart';
import 'package:notify_sync/services/app_lock_service.dart';
import 'package:notify_sync/services/app_providers.dart';
import 'package:notify_sync/services/settings_repository.dart';

class _InMemorySecureStorage extends FlutterSecureStorage {
  final Map<String, String> store = {};

  _InMemorySecureStorage();

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      store.remove(key);
    } else {
      store[key] = value;
    }
  }

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    return store[key];
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    store.remove(key);
  }
}

class _PendingAppLockService extends AppLockService {
  final Completer<bool> bioCompleter = Completer<bool>();

  @override
  Future<bool> isBiometricAvailable() => bioCompleter.future;

  @override
  Future<bool> hasPin() async => false;
}

class _FailingAppLockService extends AppLockService {
  @override
  Future<bool> isBiometricAvailable() async {
    throw Exception('biometric check failed');
  }

  @override
  Future<bool> hasPin() async => false;
}

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('notifysync_applock_test_');
    Hive.init(tempDir.path);
    await Hive.openBox<dynamic>('app_settings');
    await Hive.openBox<dynamic>('notifications');
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('AppLockService atomic PIN record', () {
    test('stores single JSON record, verifies, and clears legacy keys',
        () async {
      final storage = _InMemorySecureStorage();
      // Seed legacy split keys to verify cleanup on setPin.
      storage.store['notifysync_app_lock_pin_hash'] = 'oldhash';
      storage.store['notifysync_app_lock_pin_salt'] = 'oldsalt';

      final service = AppLockService(secureStorage: storage);
      expect(await service.hasPin(), isTrue); // legacy fallback works

      await service.setPin('4829');
      expect(storage.store.containsKey('app_lock_pin_record_v2'), isTrue);
      expect(storage.store.containsKey('notifysync_app_lock_pin_hash'), isFalse);
      expect(storage.store.containsKey('notifysync_app_lock_pin_salt'), isFalse);

      final decoded =
          jsonDecode(storage.store['app_lock_pin_record_v2']!) as Map;
      expect(decoded['salt'], isA<String>());
      expect(decoded['hash'], isA<String>());

      expect(await service.verifyPin('4829'), isTrue);
      expect(await service.verifyPin('0000'), isFalse);

      await service.clearPin();
      expect(await service.hasPin(), isFalse);
      expect(storage.store.isEmpty, isTrue);
    });
  });

  group('AppLockGate security states', () {
    final sampleSession = PairSession(
      pairId: 'pair-1',
      myDeviceId: 'me-1',
      myDeviceName: 'Primary Phone',
      pairedAt: DateTime(2026, 12, 26, 12, 0),
    );

    setUp(() async {
      final box = Hive.box<dynamic>('app_settings');
      await box.clear();
      await box.put('app_lock_enabled', true);
    });

    testWidgets('pending capability state never exposes Continue bypass',
        (WidgetTester tester) async {
      final pendingService = _PendingAppLockService();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsRepositoryProvider.overrideWithValue(SettingsRepository()),
            pairSessionProvider
                .overrideWith((ref) => Stream.value(sampleSession)),
            appLockServiceProvider.overrideWithValue(pendingService),
          ],
          child: const MaterialApp(
            home: AppLockGate(
              child: Scaffold(body: Text('SECRET_CONTENT')),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('Checking security...'), findsOneWidget);
      expect(find.text('Continue'), findsNothing);
    });

    testWidgets('error capability state shows Retry and never Continue bypass',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsRepositoryProvider.overrideWithValue(SettingsRepository()),
            pairSessionProvider
                .overrideWith((ref) => Stream.value(sampleSession)),
            appLockServiceProvider.overrideWithValue(_FailingAppLockService()),
          ],
          child: const MaterialApp(
            home: AppLockGate(
              child: Scaffold(body: Text('SECRET_CONTENT')),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Continue'), findsNothing);
    });
  });
}
