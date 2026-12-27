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
import 'package:notify_sync/services/update_service.dart';

/// A labeled group of notifications for 12-hour History display.
class NotificationTimeBlock {
  const NotificationTimeBlock({
    required this.label,
    required this.items,
  });

  final String label;
  final List<SyncedNotification> items;
}

/// Pure, unit-testable notification filtering and retention helper.
class NotificationFilterHelper {
  NotificationFilterHelper._();

  static const String selfPackageName = 'com.notifysync.app';

  static const Set<String> _noisySystemPackages = {
    'android',
    'com.android.systemui',
    'com.android.providers.downloads',
    'com.google.android.gms',
  };

  static final RegExp _groupSummaryPattern = RegExp(
    r'^\d+\s+messages?\s+from\s+\d+\s+chats?$',
    caseSensitive: false,
  );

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

    // Filter Android/WhatsApp group summary & checking noise.
    if (_isGroupSummaryNoise(cleanTitle) || _isGroupSummaryNoise(cleanContent)) {
      return false;
    }

    // Filter ongoing system noise (e.g. battery status, media progress, foreground service bar).
    if (isOngoing && _noisySystemPackages.contains(pkg)) return false;
    if (isOngoing && allowAllApps) return false;

    // Whitelist check when Allow All Apps is turned off.
    if (!allowAllApps && !allowedPackages.contains(pkg)) {
      return false;
    }

    return true;
  }

  static bool _isGroupSummaryNoise(String text) {
    if (text.isEmpty) return false;
    if (_groupSummaryPattern.hasMatch(text)) return true;
    final lower = text.toLowerCase();
    if (lower.contains('checking for new messages')) return true;
    return false;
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

  /// Returns true if a notification with the same package/title/content appeared
  /// within the last [window] across the most recent 30 items.
  static bool isRecentDuplicate({
    required String packageName,
    required String title,
    required String content,
    required List<SyncedNotification> recentItems,
    Duration window = const Duration(minutes: 5),
    DateTime? now,
  }) {
    if (recentItems.isEmpty) return false;
    final reference = now ?? DateTime.now();
    final checkCount = recentItems.length < 30 ? recentItems.length : 30;
    for (var i = 0; i < checkCount; i++) {
      final item = recentItems[i];
      if (item.packageName == packageName &&
          item.title == title &&
          item.content == content &&
          reference.difference(item.timestamp).abs() <= window) {
        return true;
      }
    }
    return false;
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

  /// Groups notifications into strictly 12-hour formatted time blocks for History.
  static List<NotificationTimeBlock> groupBy12HourTimeBlocks(
    List<SyncedNotification> items, {
    DateTime? now,
  }) {
    if (items.isEmpty) return const [];
    final reference = (now ?? DateTime.now()).toLocal();
    final todayStart = DateTime(reference.year, reference.month, reference.day);
    final yesterdayStart =
        DateTime(reference.year, reference.month, reference.day - 1);
    final weekStart =
        DateTime(reference.year, reference.month, reference.day - 7);

    final sorted = List<SyncedNotification>.from(items)
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

    final grouped = <String, List<SyncedNotification>>{};
    final order = <String>[];

    void addToBucket(String label, SyncedNotification item) {
      if (!grouped.containsKey(label)) {
        grouped[label] = <SyncedNotification>[];
        order.add(label);
      }
      grouped[label]!.add(item);
    }

    for (final item in sorted) {
      final ts = item.timestamp.toLocal();
      final age = reference.difference(ts);
      String label;

      if (!age.isNegative && age <= const Duration(minutes: 60)) {
        label = 'New · Last Hour';
      } else if (!ts.isBefore(todayStart)) {
        final blockIndex = ts.hour ~/ 3; // 0..7 (3-hour blocks)
        final startHour = blockIndex * 3;
        final endHour = (startHour + 3) % 24;
        label =
            'Today · ${_formatHour12(startHour)} – ${_formatHour12(endHour)}';
      } else if (!ts.isBefore(yesterdayStart)) {
        label = 'Yesterday';
      } else if (!ts.isBefore(weekStart)) {
        label = 'Earlier This Week';
      } else {
        label = 'Older';
      }

      addToBucket(label, item);
    }

    return order
        .map((label) => NotificationTimeBlock(label: label, items: grouped[label]!))
        .toList(growable: false);
  }

  static String _formatHour12(int hour24) {
    final normalized = hour24 % 24;
    final period = normalized < 12 ? 'AM' : 'PM';
    final h12 = normalized % 12 == 0 ? 12 : normalized % 12;
    return '$h12:00 $period';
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
  static const String _deletedIdsKey = 'deleted_ids';
  static const int _maxDeletedTombstones = 500;
  static const String _popupSoundChannelId = 'notifysync_incoming_sound_v2';
  static const String _popupSilentChannelId = 'notifysync_incoming_silent_v2';
  static const String _smallIconName = 'ic_stat_notifysync';

  final CryptoService _crypto;
  final SettingsRepository _settings;
  final FlutterLocalNotificationsPlugin _localNotifications;

  bool _popupChannelsReady = false;
  String? _subscribedPairId;
  Future<void> _historyQueue = Future<void>.value();
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _cloudSub;
  StreamSubscription<Map<String, dynamic>?>? _bgNotifSub;
  final StreamController<List<SyncedNotification>> _feedController =
      StreamController<List<SyncedNotification>>.broadcast();

  bool get _firebaseReady => Firebase.apps.isNotEmpty;
  FirebaseFirestore get _db => FirebaseFirestore.instance;
  FirebaseAuth get _auth => FirebaseAuth.instance;

  /// Serializes all Hive read-modify-write operations so overlapping stream
  /// callbacks never overwrite each other.
  Future<T> _runSerialized<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _historyQueue = _historyQueue.then((_) async {
      try {
        final result = await action();
        if (!completer.isCompleted) completer.complete(result);
      } catch (error, stackTrace) {
        if (!completer.isCompleted) completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  Future<Box<dynamic>> _openBox() async {
    if (Hive.isBoxOpen(notificationsBoxName)) {
      return Hive.box<dynamic>(notificationsBoxName);
    }
    return Hive.openBox<dynamic>(notificationsBoxName);
  }

  Future<void> _ensurePopupChannels() async {
    if (_popupChannelsReady) return;
    const initSettings = InitializationSettings(
      android: AndroidInitializationSettings(_smallIconName),
    );
    try {
      await _localNotifications.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: (response) {
          if (response.payload == UpdateService.updateNotificationPayload) {
            UpdateService.notifyUpdateNotificationTapped();
          }
        },
      );
      final launchDetails =
          await _localNotifications.getNotificationAppLaunchDetails();
      if (launchDetails?.didNotificationLaunchApp == true &&
          launchDetails?.notificationResponse?.payload ==
              UpdateService.updateNotificationPayload) {
        UpdateService.markPendingUpdateLaunch();
      }
      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          _popupSoundChannelId,
          'Mirrored Notifications (Sound)',
          description: 'Mirrored notifications with sound enabled',
          importance: Importance.high,
          playSound: true,
        ),
      );
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          _popupSilentChannelId,
          'Mirrored Notifications (Silent)',
          description: 'Mirrored notifications delivered silently',
          importance: Importance.high,
          playSound: false,
        ),
      );
      _popupChannelsReady = true;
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

  Future<Set<String>> _loadDeletedIds() async {
    final box = await _openBox();
    final raw = box.get(_deletedIdsKey, defaultValue: const <dynamic>[]);
    if (raw is! List) return <String>{};
    return raw.map((e) => e.toString()).toSet();
  }

  Future<void> _addDeletedTombstones(Iterable<String> ids) async {
    final box = await _openBox();
    final raw = box.get(_deletedIdsKey, defaultValue: const <dynamic>[]);
    final list = raw is List
        ? raw.map((e) => e.toString()).toList()
        : <String>[];
    for (final id in ids) {
      if (id.isEmpty) continue;
      list.remove(id);
      list.add(id);
    }
    if (list.length > _maxDeletedTombstones) {
      list.removeRange(0, list.length - _maxDeletedTombstones);
    }
    await box.put(_deletedIdsKey, list);
  }

  Future<bool> _isDeletedTombstone(String id) async {
    if (id.isEmpty) return false;
    final deleted = await _loadDeletedIds();
    return deleted.contains(id);
  }

  Future<void> _saveLocalHistory(List<SyncedNotification> items) async {
    final box = await _openBox();
    await box.put(_logsKey, items.map((e) => e.toMap()).toList());
    _feedController.add(List<SyncedNotification>.unmodifiable(items));
  }

  Future<void> mergeSyncedNotification(SyncedNotification notification) {
    return _runSerialized(() async {
      if (await _isDeletedTombstone(notification.id)) return;
      final items = List<SyncedNotification>.from(await loadLocalHistory());
      if (items.any((e) => e.id == notification.id)) return;
      items.insert(0, notification);
      items.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      final settings = await _settings.load();
      final pruned = NotificationFilterHelper.applyRetentionPolicy(
        items,
        settings.retentionPolicy,
      );
      await _saveLocalHistory(pruned);
    });
  }

  Future<void> mergeIntoLocalHistory(SyncedNotification notification) {
    return mergeSyncedNotification(notification);
  }

  Future<void> recordLocalOutgoing(SyncedNotification notification) {
    return mergeSyncedNotification(notification);
  }

  Future<void> clearLocalHistoryOnly() {
    return _runSerialized(() => _saveLocalHistory(const []));
  }

  Future<void> dismissNotification(
    String id, {
    bool dismissed = true,
    bool broadcast = true,
  }) async {
    await _runSerialized(() async {
      final items = List<SyncedNotification>.from(await loadLocalHistory());
      var changed = false;
      for (var i = 0; i < items.length; i++) {
        if (items[i].id == id && items[i].isDismissed != dismissed) {
          items[i] = items[i].copyWith(isDismissed: dismissed);
          changed = true;
          break;
        }
      }
      if (changed) {
        await _saveLocalHistory(items);
      }
    });
    if (broadcast) {
      try {
        FlutterBackgroundService().invoke(
          'notificationDismissed',
          {'id': id, 'dismissed': dismissed},
        );
      } catch (_) {}
    }
  }

  Future<void> dismissAllActive({bool broadcast = true}) async {
    await _runSerialized(() async {
      final items = List<SyncedNotification>.from(await loadLocalHistory());
      var changed = false;
      for (var i = 0; i < items.length; i++) {
        if (!items[i].isDismissed) {
          items[i] = items[i].copyWith(isDismissed: true);
          changed = true;
        }
      }
      if (changed) {
        await _saveLocalHistory(items);
      }
    });
    if (broadcast) {
      try {
        FlutterBackgroundService().invoke('allActiveDismissed');
      } catch (_) {}
    }
  }

  Future<void> deleteNotificationPermanently(
    String id, {
    bool deleteFromCloud = false,
    bool broadcast = true,
  }) async {
    await _runSerialized(() async {
      await _addDeletedTombstones([id]);
      final items = List<SyncedNotification>.from(await loadLocalHistory());
      items.removeWhere((item) => item.id == id);
      await _saveLocalHistory(items);
    });

    if (broadcast) {
      try {
        FlutterBackgroundService().invoke('notificationDeleted', {'id': id});
      } catch (_) {}
    }

    if (!deleteFromCloud) return;
    final pairId = _settings.getPairIdSync() ?? await _settings.getPairId();
    if (!_firebaseReady || pairId == null) return;

    try {
      await _db
          .collection('pairs')
          .doc(pairId)
          .collection('notifications')
          .doc(id)
          .delete();
    } catch (_) {
      // Best-effort cloud single-item delete.
    }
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

  Future<SyncedNotification?> handleIncomingDocument(
    String docId,
    Map<String, dynamic> data, {
    bool showPopup = true,
    AppSettingsState? settingsOverride,
  }) async {
    final settings = settingsOverride ?? await _settings.load();
    final myUid = _settings.getMyDeviceIdSync() ??
        (_firebaseReady ? _auth.currentUser?.uid : null);
    final senderUid = data['senderDeviceId'] as String?;
    final isOwnSent = myUid != null && senderUid == myUid;

    if (!isOwnSent && !settings.syncDirection.canReceive) {
      return null;
    }

    final roomKey = await _crypto.loadRoomKey();
    final envelopeRaw = data['envelope'];
    if (roomKey == null || envelopeRaw is! Map) return null;

    SyncedNotification decodedNotification;
    try {
      final decrypted = await _crypto.decryptMap(
        Map<String, dynamic>.from(envelopeRaw),
        roomKey,
      );
      decodedNotification = SyncedNotification.fromMap({
        ...decrypted,
        'id': docId,
        'isIncoming': !isOwnSent,
      });
    } catch (_) {
      return null;
    }

    if (await _isDeletedTombstone(docId)) return null;

    final added = await _runSerialized(() async {
      if (await _isDeletedTombstone(decodedNotification.id)) return false;
      final current = List<SyncedNotification>.from(await loadLocalHistory());
      if (current.any((item) => item.id == decodedNotification.id)) {
        return false;
      }

      current.insert(0, decodedNotification);
      current.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      final pruned = NotificationFilterHelper.applyRetentionPolicy(
        current,
        settings.retentionPolicy,
      );
      await _saveLocalHistory(pruned);
      return true;
    });

    if (!added) return null;

    // Never show a popup for our own sent items, or when popups are off / peer is muted.
    if (!isOwnSent &&
        showPopup &&
        settings.showSystemPopups &&
        !settings.remotePeerMuted) {
      await showMirroredPopup(decodedNotification, settings);
    }

    return decodedNotification;
  }

  Future<void> showMirroredPopup(
    SyncedNotification notification,
    AppSettingsState settings,
  ) async {
    await _ensurePopupChannels();
    final title = '[${notification.senderDeviceName}] ${notification.appName}';
    final body = settings.hideContentOnLockscreen
        ? 'New notification'
        : (notification.title.isNotEmpty
            ? '${notification.title}: ${notification.content}'
            : notification.content);

    final useSound = settings.popupSoundEnabled;
    final channelId = useSound ? _popupSoundChannelId : _popupSilentChannelId;
    final channelName = useSound
        ? 'Mirrored Notifications (Sound)'
        : 'Mirrored Notifications (Silent)';

    final androidDetails = AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: 'Notifications mirrored from your paired device',
      icon: _smallIconName,
      importance: Importance.high,
      priority: Priority.high,
      playSound: useSound,
      visibility: settings.hideContentOnLockscreen
          ? NotificationVisibility.private
          : NotificationVisibility.public,
      groupKey: 'com.notifysync.app.MIRRORED',
    );

    // Deterministic ID per peer+app so repeated alerts update 1 clean notification
    // instead of flooding the status bar.
    final notificationId =
        '${notification.senderDeviceId}:${notification.packageName}'.hashCode &
            0x7fffffff;

    try {
      await _localNotifications.show(
        id: notificationId,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(android: androidDetails),
      );
    } catch (_) {
      // Safe fallback if notification posting is unavailable.
    }
  }

  Stream<List<SyncedNotification>> watchNotifications() async* {
    _startBackgroundBridgeListener();
    _syncCloudSubscription();
    yield await loadLocalHistory();

    yield* _feedController.stream;
  }

  void _startBackgroundBridgeListener() {
    if (_bgNotifSub != null) return;
    try {
      _bgNotifSub = FlutterBackgroundService().on('notificationSynced').listen(
        (event) async {
          if (event == null) return;
          try {
            final notif =
                SyncedNotification.fromMap(Map<String, dynamic>.from(event));
            await mergeSyncedNotification(notif);
          } catch (_) {}
        },
        onError: (_) {},
      );
    } catch (_) {
      // Safe fallback in headless or widget-test environments.
    }
  }

  void _syncCloudSubscription({String? pairIdOverride}) {
    if (!_firebaseReady) return;
    final pairId = pairIdOverride ?? _settings.getPairIdSync();
    if (pairId == _subscribedPairId && (_cloudSub != null || pairId == null)) {
      return;
    }

    _cloudSub?.cancel();
    _cloudSub = null;
    _subscribedPairId = pairId;

    if (pairId == null || pairId.isEmpty) return;

    _cloudSub = _db
        .collection('pairs')
        .doc(pairId)
        .collection('notifications')
        .orderBy('createdAt', descending: true)
        .limit(100)
        .snapshots()
        .listen(
      (snapshot) async {
        final bgRunning = await isServiceRunning();
        for (final change in snapshot.docChanges) {
          if (change.type == DocumentChangeType.added) {
            final data = change.doc.data();
            if (data != null) {
              // Avoid double-popups when the background isolate is already posting popups.
              await handleIncomingDocument(
                change.doc.id,
                data,
                showPopup: !bgRunning,
              );
            }
          }
        }
      },
      onError: (_) {},
    );
  }

  Future<void> runRetentionCleanup() async {
    final settings = await _settings.load();
    await _runSerialized(() async {
      final current = await loadLocalHistory();
      final pruned = NotificationFilterHelper.applyRetentionPolicy(
        current,
        settings.retentionPolicy,
      );
      if (pruned.length != current.length) {
        await _saveLocalHistory(pruned);
      }
    });

    final duration = settings.retentionPolicy.duration;
    final pairId = _settings.getPairIdSync() ?? await _settings.getPairId();
    if (!_firebaseReady || duration == null || pairId == null) return;

    try {
      final cutoff = Timestamp.fromDate(DateTime.now().subtract(duration));
      while (true) {
        final oldDocs = await _db
            .collection('pairs')
            .doc(pairId)
            .collection('notifications')
            .where('createdAt', isLessThan: cutoff)
            .limit(200)
            .get();
        if (oldDocs.docs.isEmpty) break;
        final batch = _db.batch();
        for (final doc in oldDocs.docs) {
          batch.delete(doc.reference);
        }
        await batch.commit();
        if (oldDocs.docs.length < 200) break;
      }
    } catch (_) {
      // Non-fatal background cleanup failure.
    }
  }

  Future<void> clearHistory({bool clearCloud = true}) async {
    await _runSerialized(() async {
      final current = await loadLocalHistory();
      if (current.isNotEmpty) {
        await _addDeletedTombstones(current.map((e) => e.id));
      }
      await _saveLocalHistory(const []);
    });
    try {
      FlutterBackgroundService().invoke('historyCleared');
    } catch (_) {
      // Safe fallback in widget tests or headless isolate.
    }

    if (!clearCloud) return;

    final pairId = _settings.getPairIdSync() ?? await _settings.getPairId();
    if (!_firebaseReady || pairId == null) return;

    // Loop paginated batch deletes until the cloud collection is completely cleared.
    // Cloud errors intentionally propagate so the UI reports failures accurately.
    while (true) {
      final snap = await _db
          .collection('pairs')
          .doc(pairId)
          .collection('notifications')
          .limit(200)
          .get();
      if (snap.docs.isEmpty) break;
      final batch = _db.batch();
      for (final doc in snap.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
      if (snap.docs.length < 200) break;
    }
  }

  Future<void> startForegroundSync() async {
    final service = FlutterBackgroundService();
    final running = await service.isRunning();
    if (!running) {
      await service.startService();
    }
    _startBackgroundBridgeListener();
    _syncCloudSubscription();
  }

  Future<void> stopForegroundSync() async {
    final service = FlutterBackgroundService();
    service.invoke('stopService');
    await _cloudSub?.cancel();
    _cloudSub = null;
    _subscribedPairId = null;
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
    _cloudSub = null;
    _subscribedPairId = null;
    _bgNotifSub?.cancel();
    _bgNotifSub = null;
    _feedController.close();
  }
}
