import 'dart:async';
import 'dart:ui';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:notification_listener_service/notification_listener_service.dart';
import 'package:notify_sync/models/synced_notification.dart';
import 'package:notify_sync/services/crypto_service.dart';
import 'package:notify_sync/services/native_device_bridge.dart';
import 'package:notify_sync/services/settings_repository.dart';
import 'package:notify_sync/services/sync_engine.dart';
import 'package:notify_sync/services/telemetry_service.dart';
import 'package:notify_sync/services/update_service.dart';
import 'package:uuid/uuid.dart';

const String _serviceChannelId = 'notifysync_foreground_service';
const int _serviceNotificationId = 888;
const String _smallIconName = 'ic_stat_notifysync';

Future<void> initializeService() async {
  final service = FlutterBackgroundService();

  const AndroidNotificationChannel channel = AndroidNotificationChannel(
    _serviceChannelId,
    'NotifySync Background Service',
    description: 'Keeps notification sync and device status active',
    importance: Importance.low,
  );

  final localNotifications = FlutterLocalNotificationsPlugin();
  try {
    await localNotifications.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings(_smallIconName),
      ),
      onDidReceiveNotificationResponse: (response) {
        if (response.payload == UpdateService.updateNotificationPayload) {
          UpdateService.notifyUpdateNotificationTapped();
        }
      },
    );
    await localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);
  } catch (_) {}

  await service.configure(
    androidConfiguration: AndroidConfiguration(
      onStart: onStart,
      autoStart: false,
      isForegroundMode: true,
      notificationChannelId: _serviceChannelId,
      initialNotificationTitle: 'NotifySync Active',
      initialNotificationContent: 'Syncing notifications and status...',
      foregroundServiceNotificationId: _serviceNotificationId,
      foregroundServiceTypes: [AndroidForegroundType.specialUse],
    ),
    iosConfiguration: IosConfiguration(
      autoStart: false,
    ),
  );
}

@pragma('vm:entry-point')
void onStart(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();

  await Hive.initFlutter();
  if (!Hive.isBoxOpen(SettingsRepository.boxName)) {
    await Hive.openBox<dynamic>(SettingsRepository.boxName);
  }
  if (!Hive.isBoxOpen(SyncEngine.notificationsBoxName)) {
    await Hive.openBox<dynamic>(SyncEngine.notificationsBoxName);
  }

  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {
    // Firebase credentials may not be configured yet.
  }

  final settingsRepo = SettingsRepository();
  final crypto = CryptoService();
  final bridge = NativeDeviceBridge();
  final syncEngine = SyncEngine(
    cryptoService: crypto,
    settingsRepository: settingsRepo,
  );
  final telemetryService = TelemetryService(
    bridge: bridge,
    cryptoService: crypto,
    settingsRepository: settingsRepo,
  );
  const uuid = Uuid();

  AppSettingsState currentSettings = await settingsRepo.load();
  bool peerMutedMe = false;
  String? subscribedPairId;
  final List<SyncedNotification> recentSent = <SyncedNotification>[];
  final Set<String> pendingKeys = <String>{};

  StreamSubscription? notifSub;
  StreamSubscription? cloudSub;
  StreamSubscription? peerMuteSub;
  Timer? heartbeatTimer;
  Timer? cleanupTimer;
  Timer? updateCheckTimer;
  Timer? startupUpdateTimer;
  const updateService = UpdateService();

  // Watch PEER's remoteMuted flag and incoming notifications for the active pairId.
  // Cancels previous listeners whenever pairId changes or becomes null.
  void syncPairListeners({String? pairIdOverride, bool fromExplicitEvent = false}) {
    if (Firebase.apps.isEmpty) return;
    final pairId =
        fromExplicitEvent ? pairIdOverride : (pairIdOverride ?? settingsRepo.getPairIdSync());
    if (pairId == subscribedPairId &&
        (cloudSub != null || peerMuteSub != null || pairId == null)) {
      return;
    }

    cloudSub?.cancel();
    cloudSub = null;
    peerMuteSub?.cancel();
    peerMuteSub = null;
    peerMutedMe = false;
    subscribedPairId = pairId;

    if (pairId == null || pairId.isEmpty) {
      telemetryService.listenForRefreshCommands(
        pairIdOverride: null,
        fromExplicitEvent: true,
      );
      return;
    }

    final myUid = settingsRepo.getMyDeviceIdSync() ??
        FirebaseAuth.instance.currentUser?.uid;
    if (myUid != null) {
      peerMuteSub = FirebaseFirestore.instance
          .collection('pairs')
          .doc(pairId)
          .collection('devices')
          .snapshots()
          .listen(
        (snapshot) {
          bool muted = false;
          for (final doc in snapshot.docs) {
            if (doc.id == myUid) continue;
            if (doc.data()['remoteMuted'] == true) {
              muted = true;
              break;
            }
          }
          peerMutedMe = muted;
        },
        onError: (_) {},
      );
    }

    cloudSub = FirebaseFirestore.instance
        .collection('pairs')
        .doc(pairId)
        .collection('notifications')
        .orderBy('createdAt', descending: true)
        .limit(30)
        .snapshots()
        .listen(
      (snapshot) async {
        for (final change in snapshot.docChanges) {
          if (change.type == DocumentChangeType.added) {
            final data = change.doc.data();
            if (data != null) {
              final saved = await syncEngine.handleIncomingDocument(
                change.doc.id,
                data,
                showPopup: true,
                settingsOverride: currentSettings,
              );
              if (saved != null) {
                service.invoke('notificationSynced', saved.toMap());
                service.invoke('update');
              }
            }
          }
        }
      },
      onError: (_) {},
    );

    telemetryService.listenForRefreshCommands(
      pairIdOverride: pairId,
      fromExplicitEvent: true,
    );
  }

  // Receive live settings updates from the UI isolate so changes apply instantly.
  service.on('settingsUpdated').listen((event) async {
    if (event == null) return;
    try {
      final previousName = currentSettings.deviceName;
      currentSettings =
          AppSettingsState.fromMap(Map<String, dynamic>.from(event));
      await settingsRepo.save(currentSettings);
      if (currentSettings.deviceName != previousName) {
        unawaited(telemetryService.uploadMyTelemetry());
      }
    } catch (_) {}
  });

  // Reset cloud listeners immediately when UI pairs or unpairs.
  service.on('pairChanged').listen((event) async {
    final nextPairId = event?['pairId'] as String?;
    recentSent.clear();
    if (nextPairId == null || nextPairId.isEmpty) {
      await settingsRepo.clearPairMetadata();
      syncPairListeners(pairIdOverride: null, fromExplicitEvent: true);
    } else {
      syncPairListeners(pairIdOverride: nextPairId, fromExplicitEvent: true);
      unawaited(telemetryService.uploadMyTelemetry());
    }
  });

  // Clear local Hive history in background isolate when UI clears history so
  // deleted items are never resurrected.
  service.on('historyCleared').listen((_) async {
    recentSent.clear();
    await syncEngine.clearLocalHistoryOnly();
  });

  // Mirror single-item archive/undo, clear-feed, and permanent delete events from UI isolate.
  service.on('notificationDismissed').listen((event) async {
    final id = event?['id'] as String?;
    final dismissed = event?['dismissed'] as bool? ?? true;
    if (id != null && id.isNotEmpty) {
      await syncEngine.dismissNotification(
        id,
        dismissed: dismissed,
        broadcast: false,
      );
    }
  });

  service.on('allActiveDismissed').listen((_) async {
    await syncEngine.dismissAllActive(broadcast: false);
  });

  service.on('notificationDeleted').listen((event) async {
    final id = event?['id'] as String?;
    if (id != null && id.isNotEmpty) {
      await syncEngine.deleteNotificationPermanently(
        id,
        deleteFromCloud: false,
        broadcast: false,
      );
    }
  });

  syncPairListeners();
  unawaited(telemetryService.uploadMyTelemetry());

  // Periodic telemetry heartbeat (every 8 minutes — safely within 10m online window).
  heartbeatTimer = Timer.periodic(const Duration(minutes: 8), (_) {
    unawaited(telemetryService.uploadMyTelemetry());
    syncPairListeners();
  });

  // Periodic retention cleanup (every 1 hour).
  cleanupTimer = Timer.periodic(const Duration(hours: 1), (_) {
    unawaited(syncEngine.runRetentionCleanup());
  });

  // Automatic update check: once 20s after service start, then every 6 hours.
  startupUpdateTimer = Timer(const Duration(seconds: 20), () {
    unawaited(
      updateService.checkAndNotifyIfAvailable(settingsRepo: settingsRepo),
    );
  });
  updateCheckTimer = Timer.periodic(const Duration(hours: 6), (_) {
    unawaited(
      updateService.checkAndNotifyIfAvailable(settingsRepo: settingsRepo),
    );
  });

  // Listen for outgoing Android notifications.
  notifSub = NotificationListenerService.notificationsStream.listen(
    (event) async {
      final pkg = event.packageName;
      if (pkg == null || pkg.isEmpty) return;
      if (event.hasRemoved == true) return;

      final title = (event.title ?? '').trim();
      final content = (event.content ?? '').trim();

      final shouldSend = NotificationFilterHelper.shouldForward(
        packageName: pkg,
        title: title,
        content: content,
        allowAllApps: currentSettings.allowAllApps,
        allowedPackages: currentSettings.allowedPackages,
        direction: currentSettings.syncDirection,
        isOngoing: event.onGoing ?? false,
        remotePeerMuted: peerMutedMe,
      );
      if (!shouldSend) return;

      // Guard against concurrent duplicate events arriving while getAppName() awaits.
      final dedupKey = '$pkg\u0000$title\u0000$content';
      if (pendingKeys.contains(dedupKey)) return;

      if (NotificationFilterHelper.isRecentDuplicate(
        packageName: pkg,
        title: title,
        content: content,
        recentItems: recentSent,
      )) {
        return;
      }

      pendingKeys.add(dedupKey);
      try {
        final myUid = settingsRepo.getMyDeviceIdSync() ??
            (Firebase.apps.isNotEmpty
                ? FirebaseAuth.instance.currentUser?.uid
                : null) ??
            'local';
        final friendlyAppName = await bridge.getAppName(pkg);

        final outgoing = SyncedNotification(
          id: uuid.v4(),
          senderDeviceId: myUid,
          senderDeviceName: currentSettings.deviceName,
          packageName: pkg,
          appName: friendlyAppName,
          title: title,
          content: content,
          timestamp: DateTime.now(),
          isIncoming: false,
        );

        recentSent.insert(0, outgoing);
        if (recentSent.length > 30) {
          recentSent.removeLast();
        }
        // Release dedup key before local/cloud I/O so offline retries never block future posts.
        pendingKeys.remove(dedupKey);

        await syncEngine.recordLocalOutgoing(outgoing);
        service.invoke('notificationSynced', outgoing.toMap());
        service.invoke('update');
        await syncEngine.uploadOutgoingNotification(outgoing);
      } catch (_) {
      } finally {
        pendingKeys.remove(dedupKey);
      }
    },
    onError: (_) {},
  );

  service.on('stopService').listen((_) async {
    heartbeatTimer?.cancel();
    cleanupTimer?.cancel();
    updateCheckTimer?.cancel();
    startupUpdateTimer?.cancel();
    await notifSub?.cancel();
    await cloudSub?.cancel();
    await peerMuteSub?.cancel();
    telemetryService.dispose();
    syncEngine.dispose();
    try {
      await telemetryService.uploadMyTelemetry(isOnline: false);
    } catch (_) {}
    await service.stopSelf();
  });
}
