import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:notify_sync/core/theme/app_theme.dart';
import 'package:notify_sync/core/widgets/animated_battery_meter.dart';
import 'package:notify_sync/core/widgets/kinetic_splash_screen.dart';
import 'package:notify_sync/core/widgets/notify_sync_logo.dart';
import 'package:notify_sync/features/dashboard/home_shell.dart';
import 'package:notify_sync/features/notifications/notification_history_screen.dart';
import 'package:notify_sync/features/pairing/pairing_screen.dart';
import 'package:notify_sync/main.dart';
import 'package:notify_sync/models/device_role_mode.dart';
import 'package:notify_sync/models/pair_models.dart';
import 'package:notify_sync/models/synced_notification.dart';
import 'package:notify_sync/services/app_providers.dart';
import 'package:notify_sync/services/settings_repository.dart';

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('notifysync_widget_test_');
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
  final samplePeer = PairedDeviceInfo(
    deviceId: 'peer-1',
    deviceName: 'Huawei Nova',
    platform: 'android',
    isOnline: true,
    remoteMuted: false,
    lastSeen: DateTime(2026, 12, 25, 11, 55),
    telemetry: DeviceTelemetry(
      batteryLevel: 82,
      isCharging: true,
      chargingType: 'ac',
      wifiConnected: true,
      wifiSsid: 'HomeWiFi',
      mobileDataConnected: false,
      signalLevel: 4,
      simState: 'ready',
      carrierName: 'Jazz',
      ringerMode: 'normal',
      deviceModel: 'Nova 3i',
      androidVersion: '9',
      updatedAt: DateTime(2026, 12, 25, 11, 55),
    ),
  );

  final sampleSession = PairSession(
    pairId: 'pair-123',
    myDeviceId: 'me-1',
    myDeviceName: 'Samsung S10',
    peer: samplePeer,
    pairedAt: DateTime(2026, 12, 25, 10, 0),
  );

  final sampleNotification = SyncedNotification(
    id: 'n1',
    senderDeviceId: 'peer-1',
    senderDeviceName: 'Huawei Nova',
    packageName: 'com.whatsapp',
    appName: 'WhatsApp',
    title: 'Bob',
    content: 'On my way!',
    timestamp: DateTime(2026, 12, 25, 11, 50),
    isIncoming: true,
  );

  testWidgets('NotifySyncApp shows PairingScreen when unpaired',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          pairSessionProvider.overrideWith((ref) => Stream.value(null)),
        ],
        child: const NotifySyncApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(PairingScreen), findsOneWidget);
    expect(find.byType(NotifySyncLogo), findsOneWidget);
    expect(find.byType(HomeShell), findsNothing);
    expect(find.text('Show Code (Host)'), findsOneWidget);
    expect(find.text('Connect (Join)'), findsOneWidget);
  });

  testWidgets('NotifySyncApp shows HomeShell and navigates tabs when paired',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          pairSessionProvider.overrideWith((ref) => Stream.value(sampleSession)),
          peerDeviceProvider.overrideWith((ref) => Stream.value(samplePeer)),
          notificationFeedProvider
              .overrideWith((ref) => Stream.value([sampleNotification])),
        ],
        child: const NotifySyncApp(),
      ),
    );
    await tester.pump();
    // Complete cold-start KineticSplashScreen (2200ms).
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 2300));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(HomeShell), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Feed'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);

    // Peer telemetry card renders expected status values.
    expect(find.byType(NotifySyncLogo), findsWidgets);
    expect(find.byType(AnimatedBatteryMeter), findsOneWidget);
    expect(find.text('Huawei Nova'), findsWidgets);
    expect(find.text('82%'), findsOneWidget);
    expect(find.text('HomeWiFi'), findsOneWidget);
    expect(find.text('Find Device'), findsOneWidget);
    expect(find.text('SYNCED FEED PREVIEW'), findsNothing);

    // Navigate to Feed tab.
    await tester.tap(find.text('Feed'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('All'), findsOneWidget);
    expect(find.text('On my way!'), findsWidgets);
    expect(find.byIcon(Icons.history_rounded), findsOneWidget);

    // Open NotificationHistoryScreen and verify it renders cleanly.
    await tester.tap(find.byIcon(Icons.history_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(NotificationHistoryScreen), findsOneWidget);
    expect(find.text('On my way!'), findsWidgets);
    expect(tester.takeException(), isNull);

    // Navigate back to Feed tab and let the pop transition finish completely.
    await tester.pageBack();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(NotificationHistoryScreen), findsNothing);

    // Navigate to Settings tab.
    await tester.tap(find.text('Settings'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Device & Sync'), findsOneWidget);
    expect(find.text('Keep history for'), findsOneWidget);
    // Scroll down to verify the universal Permissions & Background section.
    await tester.scrollUntilVisible(
      find.text('Permissions & Background'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Permissions & Background'), findsOneWidget);
    // Scroll down to verify the Red & Black Rotating Ring GitHub nameplate.
    await tester.scrollUntilVisible(
      find.text('bytebandit-07'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('MADE BY'), findsOneWidget);
    expect(find.text('bytebandit-07'), findsOneWidget);
    expect(find.text('github.com/bytebandit-07'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('NotifySyncLogo renders bare and badge variants cleanly',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              NotifySyncLogo(size: 36),
              NotifySyncLogo(size: 48, showBadge: true),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(NotifySyncLogo), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'AnimatedBatteryMeter renders normal, low, unknown, and charging states',
      (WidgetTester tester) async {
    expect(AnimatedBatteryMeter.colorForLevel(85), AppTheme.green);
    expect(AnimatedBatteryMeter.colorForLevel(35), AppTheme.amber);
    expect(AnimatedBatteryMeter.colorForLevel(12), AppTheme.red);
    expect(AnimatedBatteryMeter.colorForLevel(-1), AppTheme.dim);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              AnimatedBatteryMeter(batteryLevel: 85, isCharging: false),
              AnimatedBatteryMeter(batteryLevel: 12, isCharging: false),
              AnimatedBatteryMeter(batteryLevel: -1, isCharging: false),
              AnimatedBatteryMeter(batteryLevel: 64, isCharging: true),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(AnimatedBatteryMeter), findsNWidgets(4));
    expect(find.byIcon(Icons.bolt_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('KineticSplashScreen renders wordmark and invokes onCompleted',
      (WidgetTester tester) async {
    var completed = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: KineticSplashScreen(
          onCompleted: () => completed = true,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('NOTIFYSYNC'), findsOneWidget);
    expect(completed, isFalse);

    // Advance past hold (~950ms) + split (~900ms) + fade (~350ms) = 2200ms total.
    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pump(const Duration(milliseconds: 1400));
    expect(completed, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AppTheme.lightTheme renders HomeShell cleanly',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          pairSessionProvider
              .overrideWith((ref) => Stream.value(sampleSession)),
          peerDeviceProvider.overrideWith((ref) => Stream.value(samplePeer)),
          notificationFeedProvider
              .overrideWith((ref) => Stream.value([sampleNotification])),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const HomeShell(),
        ),
      ),
    );
    await tester.pump();
    // Complete cold-start KineticSplashScreen (2200ms).
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 2300));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(HomeShell), findsOneWidget);
    expect(find.text('Huawei Nova'), findsWidgets);
    expect(find.text('82%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('AppThemeMode persists cleanly in SettingsRepository', () async {
    final repo = SettingsRepository();
    final defaults = await repo.load();
    expect(defaults.themeMode, AppThemeMode.dark);

    await repo.save(defaults.copyWith(themeMode: AppThemeMode.light));
    final loadedLight = await repo.load();
    expect(loadedLight.themeMode, AppThemeMode.light);

    await repo.save(loadedLight.copyWith(themeMode: AppThemeMode.system));
    final loadedSystem = await repo.load();
    expect(loadedSystem.themeMode, AppThemeMode.system);
    expect(AppThemeMode.system.label, 'System');
  });

  test('findDeviceRingtone Uri and Title persist in SettingsRepository',
      () async {
    final repo = SettingsRepository();
    final defaults = await repo.load();
    expect(defaults.findDeviceRingtoneUri, isNull);
    expect(defaults.findDeviceRingtoneTitle, 'Default Alarm');

    await repo.save(
      defaults.copyWith(
        findDeviceRingtoneUri: 'content://media/internal/audio/media/42',
        findDeviceRingtoneTitle: 'Argon Alarm',
      ),
    );
    final loaded = await repo.load();
    expect(
      loaded.findDeviceRingtoneUri,
      'content://media/internal/audio/media/42',
    );
    expect(loaded.findDeviceRingtoneTitle, 'Argon Alarm');
  });
}
