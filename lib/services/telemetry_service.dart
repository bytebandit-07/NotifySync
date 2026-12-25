import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:notify_sync/models/pair_models.dart';
import 'package:notify_sync/services/crypto_service.dart';
import 'package:notify_sync/services/native_device_bridge.dart';
import 'package:notify_sync/services/settings_repository.dart';

class TelemetryService {
  TelemetryService({
    required NativeDeviceBridge bridge,
    required CryptoService cryptoService,
    required SettingsRepository settingsRepository,
    FlutterLocalNotificationsPlugin? localNotifications,
  })  : _bridge = bridge,
        _crypto = cryptoService,
        _settings = settingsRepository,
        _localNotifications =
            localNotifications ?? FlutterLocalNotificationsPlugin();

  static const String _alertChannelId = 'notifysync_smart_alerts';
  static const int _lowBatteryThreshold = 20;
  static const Duration _offlineAlertDuration = Duration(minutes: 15);

  final NativeDeviceBridge _bridge;
  final CryptoService _crypto;
  final SettingsRepository _settings;
  final FlutterLocalNotificationsPlugin _localNotifications;

  bool _lowBatteryAlerted = false;
  bool _fullChargeAlerted = false;
  bool _offlineAlerted = false;
  bool _alertChannelReady = false;
  DateTime? _lastHandledRefresh;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _refreshSub;

  bool get _firebaseReady => Firebase.apps.isNotEmpty;
  FirebaseFirestore get _db => FirebaseFirestore.instance;
  FirebaseAuth get _auth => FirebaseAuth.instance;

  Future<void> _ensureAlertChannel() async {
    if (_alertChannelReady) return;
    try {
      await _localNotifications.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
      );
      await _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(
            const AndroidNotificationChannel(
              _alertChannelId,
              'Device Health Alerts',
              description: 'Low battery, full charge, and offline alerts',
              importance: Importance.high,
            ),
          );
      _alertChannelReady = true;
    } catch (_) {}
  }

  Future<void> uploadMyTelemetry({bool isOnline = true}) async {
    final pairId = _settings.getPairIdSync() ?? await _settings.getPairId();
    final myUid = _settings.getMyDeviceIdSync() ??
        (_firebaseReady ? _auth.currentUser?.uid : null);
    final roomKey = await _crypto.loadRoomKey();
    if (!_firebaseReady || pairId == null || myUid == null) return;

    final telemetry = await _bridge.getDeviceTelemetry();
    final settings = await _settings.load();

    final updateData = <String, dynamic>{
      'deviceId': myUid,
      'deviceName': settings.deviceName,
      'platform': 'android',
      'isOnline': isOnline,
      'lastSeen': FieldValue.serverTimestamp(),
    };

    if (roomKey != null) {
      final isBridgeEmpty = telemetry.batteryLevel < 0 &&
          !telemetry.wifiConnected &&
          !telemetry.mobileDataConnected;
      if (!isBridgeEmpty) {
        updateData['telemetryEncrypted'] = await _crypto.encryptMap(
          telemetry.toMap(),
          roomKey,
        );
      }
    }

    await _db
        .collection('pairs')
        .doc(pairId)
        .collection('devices')
        .doc(myUid)
        .set(updateData, SetOptions(merge: true));
  }

  void listenForRefreshCommands() {
    if (_refreshSub != null || !_firebaseReady) return;
    final pairId = _settings.getPairIdSync();
    if (pairId == null) return;

    _refreshSub = _db
        .collection('pairs')
        .doc(pairId)
        .snapshots()
        .listen((doc) async {
      final data = doc.data();
      if (data == null) return;
      final ts = data['refreshRequestedAt'];
      final requestedBy = data['refreshRequestedBy'] as String?;
      final myUid = _settings.getMyDeviceIdSync() ??
          (_firebaseReady ? _auth.currentUser?.uid : null);
      if (requestedBy != null && myUid != null && requestedBy == myUid) {
        return;
      }
      if (ts is Timestamp) {
        final requestedAt = ts.toDate();
        if (_lastHandledRefresh == null ||
            requestedAt.isAfter(_lastHandledRefresh!)) {
          _lastHandledRefresh = requestedAt;
          await uploadMyTelemetry();
        }
      }
    }, onError: (_) {});
  }

  Future<void> evaluateSmartAlerts(PairedDeviceInfo peer) async {
    final settings = await _settings.load();
    final telemetry = peer.telemetry;

    if (settings.offlineAlert && peer.lastSeen != null) {
      final offlineFor = DateTime.now().difference(peer.lastSeen!);
      if (offlineFor >= _offlineAlertDuration) {
        if (!_offlineAlerted) {
          _offlineAlerted = true;
          await _postAlert(
            id: 9101,
            title: '${peer.deviceName} is offline',
            body: 'No update received for over 15 minutes.',
          );
        }
      } else {
        _offlineAlerted = false;
      }
    }

    if (telemetry == null || telemetry.batteryLevel < 0) return;

    if (settings.lowBatteryAlert) {
      if (!telemetry.isCharging &&
          telemetry.batteryLevel <= _lowBatteryThreshold) {
        if (!_lowBatteryAlerted) {
          _lowBatteryAlerted = true;
          await _postAlert(
            id: 9102,
            title: '${peer.deviceName} battery low',
            body: 'Battery is at ${telemetry.batteryLevel}%.',
          );
        }
      } else if (telemetry.batteryLevel > _lowBatteryThreshold + 5 ||
          telemetry.isCharging) {
        _lowBatteryAlerted = false;
      }
    }

    if (settings.fullChargeAlert) {
      if (telemetry.isCharging && telemetry.batteryLevel >= 100) {
        if (!_fullChargeAlerted) {
          _fullChargeAlerted = true;
          await _postAlert(
            id: 9103,
            title: '${peer.deviceName} fully charged',
            body: 'Battery reached 100%.',
          );
        }
      } else if (telemetry.batteryLevel < 95) {
        _fullChargeAlerted = false;
      }
    }
  }

  Future<void> _postAlert({
    required int id,
    required String title,
    required String body,
  }) async {
    await _ensureAlertChannel();
    try {
      await _localNotifications.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _alertChannelId,
            'Device Health Alerts',
            channelDescription: 'Low battery, full charge, and offline alerts',
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
      );
    } catch (_) {}
  }

  void dispose() {
    _refreshSub?.cancel();
    _refreshSub = null;
  }
}
