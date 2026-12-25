import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:notify_sync/models/device_role_mode.dart';
import 'package:notify_sync/models/synced_notification.dart';
import 'package:notify_sync/services/crypto_service.dart';
import 'package:notify_sync/services/settings_repository.dart';

/// Pure, unit-testable notification filtering and retention helper.
class NotificationFilterHelper {
  NotificationFilterHelper._();

  static const String selfPackageName = 'com.batman.notify_sync';

  static const Set<String> _noisySystemPackages = {
    'android',
    'com.android.systemui',
    'com.android.providers.downloads',
    'com.google.android.gms',
  };

  /// Returns true when the notification should be forwarded to the paired peer.
  static bool shouldForward({
    required String packageName,
    required String? title,
    required String? content,
    required bool allowAllApps,
    required List<String> allowedPackages,
    required SyncDirection direction,
    bool isOngoing = false,
    bool remotePeerMuted = false,
  }) {
    if (!direction.canSend || remotePeerMuted) return false;
    final pkg = packageName.trim();
    if (pkg.isEmpty) return false;

    // Anti-loop: never re-sync notifications posted by NotifySync itself.
    if (pkg == selfPackageName) return false;

    // Filter empty/meaningless notifications.
    final cleanTitle = title?.trim() ?? '';
    final cleanContent = content?.trim() ?? '';
    if (cleanTitle.isEmpty && cleanContent.isEmpty) return false;

    // Filter ongoing system noise (e.g. battery status, media progress, foreground service bar).
    if (isOngoing && _noisySystemPackages.contains(pkg)) return false;
    if (isOngoing && allowAllApps) return false;

    // Whitelist check when Allow All Apps is turned off.
    if (!allowAllApps && !allowedPackages.contains(pkg)) {
      return false;
    }

    return true;
  }

  /// Returns true if [candidate] duplicates the most recent logged notification.
  static bool isConsecutiveDuplicate({
    required String packageName,
    required String title,
    required String content,
    required SyncedNotification? lastNotification,
    Duration window = const Duration(seconds: 10),
    DateTime? now,
  }) {
    if (lastNotification == null) return false;
    final sameContent = lastNotification.packageName == packageName &&
        lastNotification.title == title &&
        lastNotification.content == content;
    if (!sameContent) return false;

    final reference = now ?? DateTime.now();
    return reference.difference(lastNotification.timestamp).abs() <= window;
  }

  /// Filters out notifications older than the [policy] retention cutoff.
  static List<SyncedNotification> applyRetentionPolicy(
    List<SyncedNotification> items,
    RetentionPolicy policy, {
    DateTime? now,
  }) {
    final duration = policy.duration;
    if (duration == null) return List<SyncedNotification>.from(items);
    final cutoff = (now ?? DateTime.now()).subtract(duration);
    return items.where((item) => !item.timestamp.isBefore(cutoff)).toList();
  }
}

class SyncEngine {
  SyncEngine({
    required CryptoService cryptoService,
    required SettingsRepository settingsRepository,
    FlutterLocalNotificationsPlugin? localNotifications,
  })  : _crypto = cryptoService,
        _settings = settingsRepository,
        _localNotifications =
            localNotifications ?? FlutterLocalNotificationsPlugin();

  static const String notificationsBoxName = 'notifications';
  static const String _logsKey = 'items';
  static const String _popupChannelId = 'notifysync_incoming_popups';

  final CryptoService _crypto;
  final SettingsRepository _settings;
  final FlutterLocalNotificationsPlugin _localNotifications;

  bool _popupChannelReady = false;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _cloudSub;
  final StreamController<List<SyncedNotification>> _feedController =
      StreamController<List<SyncedNotification>>.broadcast();

  bool get _firebaseReady => Firebase.apps.isNotEmpty;
  FirebaseFirestore get _db => FirebaseFirestore.instance;
  FirebaseAuth get _auth => FirebaseAuth.instance;

  Future<Box<dynamic>> _openBox() async {
    if (Hive.isBoxOpen(notificationsBoxName)) {
      return Hive.box<dynamic>(notificationsBoxName);
    }
    return Hive.openBox<dynamic>(notificationsBoxName);
  }

  Future<void> _ensurePopupChannel() async {
    if (_popupChannelReady) return;
    const initSettings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    try {
      await _localNotifications.initialize(settings: initSettings);
      const channel = AndroidNotificationChannel(
        _popupChannelId,
        'Mirrored Notifications',
        description: 'Notifications mirrored from your paired device',
        importance: Importance.high,
      );
      await _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(channel);
      _popupChannelReady = true;
    } catch (_) {
      // Safe fallback in headless/unit-test environments.
    }
  }

  Future<List<SyncedNotification>> loadLocalHistory() async {
    final box = await _openBox();
    final raw = box.get(_logsKey, defaultValue: const <dynamic>[]);
    if (raw is! List) return const [];
    final items = raw
        .whereType<Map>()
        .map((m) => SyncedNotification.fromMap(Map<String, dynamic>.from(m)))
        .toList();
    items.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return items;
  }

  Future<void> _saveLocalHistory(List<SyncedNotification> items) async {
    final box = await _openBox();
    await box.put(_logsKey, items.map((e) => e.toMap()).toList());
    _feedController.add(List<SyncedNotification>.unmodifiable(items));
  }

  Future<void> recordLocalOutgoing(SyncedNotification notification) async {
    final items = List<SyncedNotification>.from(await loadLocalHistory());
    if (items.any((e) => e.id == notification.id)) return;
    items.insert(0, notification);
    final settings = await _settings.load();
    final pruned = NotificationFilterHelper.applyRetentionPolicy(
      items,
      settings.retentionPolicy,
    );
    await _saveLocalHistory(pruned);
  }

  Future<void> uploadOutgoingNotification(SyncedNotification notification) async {
    final pairId = _settings.getPairIdSync() ?? await _settings.getPairId();
    final roomKey = await _crypto.loadRoomKey();
    if (!_firebaseReady || pairId == null || roomKey == null) return;

    final encrypted = await _crypto.encryptMap(notification.toMap(), roomKey);
    await _db
        .collection('pairs')
        .doc(pairId)
        .collection('notifications')
        .doc(notification.id)
        .set({
      'id': notification.id,
      'senderDeviceId': notification.senderDeviceId,
      'envelope': encrypted,
      'createdAt': FieldValue.serverTimestamp(),
      'expiresAt': _computeExpiryTimestamp(
        (await _settings.load()).retentionPolicy,
      ),
    });
  }

  Timestamp? _computeExpiryTimestamp(RetentionPolicy policy) {
    final duration = policy.duration;
    if (duration == null) return null;
    return Timestamp.fromDate(DateTime.now().add(duration));
  }

  Future<void> handleIncomingDocument(
    String docId,
    Map<String, dynamic> data, {
    bool showPopup = true,
  }) async {
    final settings = await _settings.load();
    if (!settings.syncDirection.canReceive) return;

    final myUid = _settings.getMyDeviceIdSync() ??
        (_firebaseReady ? _auth.currentUser?.uid : null);
    final senderUid = data['senderDeviceId'] as String?;
    if (myUid != null && senderUid == myUid) return;

    final roomKey = await _crypto.loadRoomKey();
    final envelopeRaw = data['envelope'];
    if (roomKey == null || envelopeRaw is! Map) return;

    SyncedNotification incoming;
    try {
      final decrypted = await _crypto.decryptMap(
        Map<String, dynamic>.from(envelopeRaw),
        roomKey,
      );
      incoming = SyncedNotification.fromMap({
        ...decrypted,
        'id': docId,
        'isIncoming': true,
      });
    } catch (_) {
      return;
    }

    final current = List<SyncedNotification>.from(await loadLocalHistory());
    if (current.any((item) => item.id == incoming.id)) return;

    current.insert(0, incoming);
    current.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    final pruned = NotificationFilterHelper.applyRetentionPolicy(
      current,
      settings.retentionPolicy,
    );
    await _saveLocalHistory(pruned);

    if (showPopup) {
      await showMirroredPopup(incoming, settings);
    }
  }

  Future<void> showMirroredPopup(
    SyncedNotification notification,
    AppSettingsState settings,
  ) async {
    await _ensurePopupChannel();
    final title = '[${notification.senderDeviceName}] ${notification.appName}';
    final body = settings.hideContentOnLockscreen
        ? 'New notification'
        : (notification.title.isNotEmpty
            ? '${notification.title}: ${notification.content}'
            : notification.content);

    final androidDetails = AndroidNotificationDetails(
      _popupChannelId,
      'Mirrored Notifications',
      channelDescription: 'Notifications mirrored from your paired device',
      importance: Importance.high,
      priority: Priority.high,
      playSound: settings.popupSoundEnabled,
      visibility: settings.hideContentOnLockscreen
          ? NotificationVisibility.private
          : NotificationVisibility.public,
      groupKey: 'com.batman.notify_sync.MIRRORED',
    );

    try {
      await _localNotifications.show(
        id: notification.id.hashCode & 0x7fffffff,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(android: androidDetails),
      );
    } catch (_) {
      // Safe fallback if notification posting is unavailable.
    }
  }

  Stream<List<SyncedNotification>> watchNotifications() async* {
    _startCloudListenerIfPossible();
    yield await loadLocalHistory();

    yield* _feedController.stream;
  }

  void _startCloudListenerIfPossible() {
    if (_cloudSub != null || !_firebaseReady) return;
    final pairId = _settings.getPairIdSync();
    if (pairId == null) return;

    _cloudSub = _db
        .collection('pairs')
        .doc(pairId)
        .collection('notifications')
        .orderBy('createdAt', descending: true)
        .limit(100)
        .snapshots()
        .listen(
      (snapshot) async {
        for (final change in snapshot.docChanges) {
          if (change.type == DocumentChangeType.added) {
            final data = change.doc.data();
            if (data != null) {
              await handleIncomingDocument(change.doc.id, data);
            }
          }
        }
      },
      onError: (_) {},
    );
  }

  Future<void> runRetentionCleanup() async {
    final settings = await _settings.load();
    final current = await loadLocalHistory();
    final pruned = NotificationFilterHelper.applyRetentionPolicy(
      current,
      settings.retentionPolicy,
    );
    if (pruned.length != current.length) {
      await _saveLocalHistory(pruned);
    }

    final duration = settings.retentionPolicy.duration;
    final pairId = _settings.getPairIdSync() ?? await _settings.getPairId();
    if (!_firebaseReady || duration == null || pairId == null) return;

    try {
      final cutoff = Timestamp.fromDate(DateTime.now().subtract(duration));
      final oldDocs = await _db
          .collection('pairs')
          .doc(pairId)
          .collection('notifications')
          .where('createdAt', isLessThan: cutoff)
          .limit(100)
          .get();
      if (oldDocs.docs.isEmpty) return;
      final batch = _db.batch();
      for (final doc in oldDocs.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    } catch (_) {
      // Non-fatal cleanup failure.
    }
  }

  Future<void> clearHistory({bool clearCloud = true}) async {
    await _saveLocalHistory(const []);
    if (!clearCloud) return;

    final pairId = _settings.getPairIdSync() ?? await _settings.getPairId();
    if (!_firebaseReady || pairId == null) return;

    try {
      final snap = await _db
          .collection('pairs')
          .doc(pairId)
          .collection('notifications')
          .limit(200)
          .get();
      if (snap.docs.isEmpty) return;
      final batch = _db.batch();
      for (final doc in snap.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    } catch (_) {
      // Best-effort cloud cleanup.
    }
  }

  Future<void> startForegroundSync() async {
    final service = FlutterBackgroundService();
    final running = await service.isRunning();
    if (!running) {
      await service.startService();
    }
    _startCloudListenerIfPossible();
  }

  Future<void> stopForegroundSync() async {
    final service = FlutterBackgroundService();
    service.invoke('stopService');
    await _cloudSub?.cancel();
    _cloudSub = null;
  }

  Future<bool> isServiceRunning() async {
    try {
      return await FlutterBackgroundService().isRunning();
    } catch (_) {
      return false;
    }
  }

  void dispose() {
    _cloudSub?.cancel();
    _feedController.close();
  }
}
