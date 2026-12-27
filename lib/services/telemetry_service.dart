import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:notify_sync/models/pair_models.dart';
import 'package:notify_sync/services/crypto_service.dart';
import 'package:notify_sync/services/native_device_bridge.dart';
import 'package:notify_sync/services/settings_repository.dart';
import 'package:notify_sync/services/update_service.dart';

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
  static const String _smallIconName = 'ic_stat_notifysync';
  static const int _findMyDeviceNotificationId = 9105;
  static const int _lowBatteryThreshold = 20;
  static const Duration _offlineAlertDuration = Duration(minutes: 15);
  static const Duration _staleRingWindow = Duration(seconds: 45);
  static const Duration _telemetryThrottleWindow = Duration(minutes: 14);

  final NativeDeviceBridge _bridge;
  final CryptoService _crypto;
  final SettingsRepository _settings;
  final FlutterLocalNotificationsPlugin _localNotifications;

  bool _lowBatteryAlerted = false;
  bool _fullChargeAlerted = false;
  bool _offlineAlerted = false;
  bool _alertChannelReady = false;
  String? _subscribedPairId;
  DateTime? _lastHandledRefresh;
  DateTime? _lastHandledRing;
  DateTime? _lastHandledStopRing;
  int _ringGeneration = 0;
  String? _lastUploadedSignature;
  DateTime? _lastUploadedAt;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _refreshSub;

  bool get _firebaseReady => Firebase.apps.isNotEmpty;
  FirebaseFirestore get _db => FirebaseFirestore.instance;
  FirebaseAuth get _auth => FirebaseAuth.instance;

  Future<void> _ensureAlertChannel() async {
    if (_alertChannelReady) return;
    try {
      await _localNotifications.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings(_smallIconName),
        ),
        onDidReceiveNotificationResponse: (response) {
          if (response.payload == UpdateService.updateNotificationPayload) {
            UpdateService.notifyUpdateNotificationTapped();
          }
        },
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

  Future<void> uploadMyTelemetry({
    bool isOnline = true,
    bool force = false,
  }) async {
    final pairId = _settings.getPairIdSync() ?? await _settings.getPairId();
    final myUid = _settings.getMyDeviceIdSync() ??
        (_firebaseReady ? _auth.currentUser?.uid : null);
    final roomKey = await _crypto.loadRoomKey();
    if (!_firebaseReady || pairId == null || myUid == null) return;

    final telemetry = await _bridge.getDeviceTelemetry();
    final settings = await _settings.load();

    // Battery optimization: skip redundant Firestore writes when telemetry is unchanged
    // and last upload happened less than 14 minutes ago (unless force == true).
    final signature = [
      telemetry.batteryLevel,
      telemetry.isCharging,
      telemetry.chargingType,
      telemetry.wifiConnected,
      telemetry.wifiSsid ?? '',
      telemetry.mobileDataConnected,
      telemetry.signalLevel,
      telemetry.simState,
      telemetry.carrierName,
      telemetry.ringerMode,
      settings.deviceName,
      isOnline,
    ].join('|');

    final now = DateTime.now();
    if (!force &&
        _lastUploadedSignature == signature &&
        _lastUploadedAt != null &&
        now.difference(_lastUploadedAt!) < _telemetryThrottleWindow) {
      return;
    }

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

    _lastUploadedSignature = signature;
    _lastUploadedAt = now;
  }

  void listenForRefreshCommands({
    String? pairIdOverride,
    bool fromExplicitEvent = false,
  }) {
    if (!_firebaseReady) return;
    final pairId =
        fromExplicitEvent ? pairIdOverride : (pairIdOverride ?? _settings.getPairIdSync());
    if (pairId == _subscribedPairId && (_refreshSub != null || pairId == null)) {
      return;
    }

    _refreshSub?.cancel();
    _refreshSub = null;
    _subscribedPairId = pairId;
    _lastHandledRefresh = null;
    _lastHandledRing = null;
    _lastHandledStopRing = null;

    if (pairId == null || pairId.isEmpty) return;

    _refreshSub = _db
        .collection('pairs')
        .doc(pairId)
        .snapshots()
        .listen((doc) async {
      final data = doc.data();
      if (data == null) return;
      final myUid = _settings.getMyDeviceIdSync() ??
          (_firebaseReady ? _auth.currentUser?.uid : null);

      final ts = data['refreshRequestedAt'];
      final requestedBy = data['refreshRequestedBy'] as String?;
      final isOwnRefresh =
          requestedBy != null && myUid != null && requestedBy == myUid;
      if (!isOwnRefresh && ts is Timestamp) {
        final requestedAt = ts.toDate();
        if (_lastHandledRefresh == null ||
            requestedAt.isAfter(_lastHandledRefresh!)) {
          _lastHandledRefresh = requestedAt;
          await uploadMyTelemetry(force: true);
        }
      }

      // Compare fresh ring vs stop-ring commands and execute ONLY the newest one.
      final ringTs = data['ringRequestedAt'];
      final ringBy = data['ringRequestedBy'] as String?;
      final isOwnRing = ringBy != null && myUid != null && ringBy == myUid;
      DateTime? freshRingAt;
      if (!isOwnRing && ringTs is Timestamp) {
        final candidate = ringTs.toDate();
        final age = DateTime.now().difference(candidate).abs();
        final isNewRing =
            _lastHandledRing == null || candidate.isAfter(_lastHandledRing!);
        if (isNewRing && age <= _staleRingWindow) {
          freshRingAt = candidate;
        }
      }

      final stopTs = data['ringStopRequestedAt'];
      final stopBy = data['ringStopRequestedBy'] as String?;
      final isOwnStop = stopBy != null && myUid != null && stopBy == myUid;
      DateTime? freshStopAt;
      if (!isOwnStop && stopTs is Timestamp) {
        final candidate = stopTs.toDate();
        final age = DateTime.now().difference(candidate).abs();
        final isNewStop = _lastHandledStopRing == null ||
            candidate.isAfter(_lastHandledStopRing!);
        if (isNewStop && age <= _staleRingWindow) {
          freshStopAt = candidate;
        }
      }

      if (freshRingAt != null && freshStopAt != null) {
        // Record both as seen; only execute whichever command is newer.
        _lastHandledRing = freshRingAt;
        _lastHandledStopRing = freshStopAt;
        if (freshStopAt.isBefore(freshRingAt)) {
          await _startRingWithGenerationCheck();
        } else {
          await stopRinging();
        }
      } else if (freshRingAt != null) {
        _lastHandledRing = freshRingAt;
        await _startRingWithGenerationCheck();
      } else if (freshStopAt != null) {
        _lastHandledStopRing = freshStopAt;
        await stopRinging();
      }
    }, onError: (_) {});
  }

  Future<void> _startRingWithGenerationCheck() async {
    final gen = ++_ringGeneration;
    final settings = await _settings.load();
    if (_ringGeneration != gen) return;
    await _bridge.startFindMyDeviceRing(
      ringtoneUri: settings.findDeviceRingtoneUri,
    );
    if (_ringGeneration != gen) {
      await _bridge.stopFindMyDeviceRing();
      return;
    }
    await _postAlert(
      id: _findMyDeviceNotificationId,
      title: 'Find My Device',
      body: 'Your paired phone is ringing this device',
      expectedRingGeneration: gen,
    );
  }

  Future<void> stopRinging() async {
    _ringGeneration++;
    await _bridge.stopFindMyDeviceRing();
    try {
      await _localNotifications.cancel(id: _findMyDeviceNotificationId);
    } catch (_) {}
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
    int? expectedRingGeneration,
  }) async {
    await _ensureAlertChannel();
    if (expectedRingGeneration != null &&
        _ringGeneration != expectedRingGeneration) {
      return;
    }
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
            icon: _smallIconName,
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
    _subscribedPairId = null;
  }
}
