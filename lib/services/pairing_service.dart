import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:notify_sync/models/pair_models.dart';
import 'package:notify_sync/services/crypto_service.dart';
import 'package:notify_sync/services/settings_repository.dart';
import 'package:uuid/uuid.dart';

class PairingService {
  PairingService({
    required CryptoService cryptoService,
    required SettingsRepository settingsRepository,
  })  : _crypto = cryptoService,
        _settings = settingsRepository;

  final CryptoService _crypto;
  final SettingsRepository _settings;
  final Uuid _uuid = const Uuid();
  final Random _random = Random.secure();
  final StreamController<PairSession?> _sessionController =
      StreamController<PairSession?>.broadcast();
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _hostWaitSub;

  bool get _firebaseReady => Firebase.apps.isNotEmpty;

  FirebaseAuth get _auth => FirebaseAuth.instance;
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  Future<String> ensureSignedIn() async {
    if (!_firebaseReady) {
      throw StateError(
        'Firebase is not configured yet. Add google-services.json and restart the app.',
      );
    }
    final existing = _auth.currentUser;
    if (existing != null) return existing.uid;
    final cred = await _auth.signInAnonymously();
    final uid = cred.user?.uid;
    if (uid == null) {
      throw StateError('Unable to create anonymous session.');
    }
    return uid;
  }

  Future<String?> _getFcmTokenSafe() async {
    try {
      if (!_firebaseReady) return null;
      return await FirebaseMessaging.instance.getToken();
    } catch (_) {
      return null;
    }
  }

  String _generateManualCode() {
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final chars = List<String>.generate(
      8,
      (_) => alphabet[_random.nextInt(alphabet.length)],
    );
    return '${chars.sublist(0, 4).join()}-${chars.sublist(4).join()}';
  }

  String _normalizeCode(String code) {
    return code.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  }

  void _notifyBackgroundPairChanged(String? pairId) {
    try {
      FlutterBackgroundService().invoke('pairChanged', {'pairId': pairId});
    } catch (_) {
      // Safe fallback in headless or widget-test environments.
    }
  }

  Future<PairingInvite> createPairingInvite({
    required String deviceName,
  }) async {
    final uid = await ensureSignedIn();
    final pairId = _uuid.v4();
    final manualCode = _generateManualCode();
    final normalizedCode = _normalizeCode(manualCode);
    final roomKey = await _crypto.generateRoomKeyBase64();
    final salt = _crypto.generateSaltBase64();
    final wrappedKey = await _crypto.wrapKeyWithManualCode(
      roomKey,
      normalizedCode,
      salt,
    );
    final expiresAt = DateTime.now().add(const Duration(minutes: 10));
    final fcmToken = await _getFcmTokenSafe();
    final now = DateTime.now();

    final pairRef = _db.collection('pairs').doc(pairId);
    await pairRef.set({
      'pairId': pairId,
      'createdBy': uid,
      'memberIds': [uid],
      'createdAt': FieldValue.serverTimestamp(),
      'active': true,
    });

    await pairRef.collection('devices').doc(uid).set({
      'deviceId': uid,
      'deviceName': deviceName.trim().isEmpty ? 'My Phone' : deviceName.trim(),
      'platform': 'android',
      'fcmToken': fcmToken,
      'isOnline': true,
      'remoteMuted': false,
      'lastSeen': FieldValue.serverTimestamp(),
    });

    await _db.collection('pairing_invites').doc(normalizedCode).set({
      'pairId': pairId,
      'hostUid': uid,
      'wrappedRoomKey': wrappedKey,
      'expiresAt': Timestamp.fromDate(expiresAt),
      'consumed': false,
      'createdAt': FieldValue.serverTimestamp(),
    });

    await _crypto.saveRoomKey(roomKey);
    await _settings.savePairMetadata(
      pairId: pairId,
      myDeviceId: uid,
      pairedAt: now,
      isCompleted: false,
    );
    await _settings.setRoomKeyCache(roomKey);
    await _settings.setDeviceName(deviceName);

    final qrPayload = jsonEncode({
      'v': 2,
      'pairId': pairId,
      'key': roomKey,
      'code': manualCode,
      'exp': expiresAt.toUtc().millisecondsSinceEpoch,
    });

    // Stay on PairingScreen until Phone 2 joins pairs/{pairId}.memberIds.
    _watchForPeerJoin(pairId);

    return PairingInvite(
      pairId: pairId,
      manualCode: manualCode,
      qrPayload: qrPayload,
      expiresAt: expiresAt,
    );
  }

  void _watchForPeerJoin(String pairId) {
    if (!_firebaseReady) return;
    _hostWaitSub?.cancel();
    _hostWaitSub = _db
        .collection('pairs')
        .doc(pairId)
        .snapshots()
        .listen(
      (doc) async {
        final data = doc.data();
        if (data == null) return;
        final members = data['memberIds'];
        if (members is List && members.length >= 2) {
          await _hostWaitSub?.cancel();
          _hostWaitSub = null;
          await _settings.setPairCompleted(true);
          _notifyBackgroundPairChanged(pairId);
          _emitCurrentSession();
        }
      },
      onError: (_) {},
    );
  }

  Future<PairSession> joinByQrPayload(
    String qrPayload, {
    required String deviceName,
  }) async {
    final decoded = jsonDecode(qrPayload);
    if (decoded is! Map) {
      throw const FormatException('Invalid QR code format.');
    }
    final pairId = decoded['pairId'] as String?;
    final roomKey = decoded['key'] as String?;
    final rawCode = decoded['code'] as String?;
    final expMs = (decoded['exp'] as num?)?.toInt();

    if (pairId == null || pairId.isEmpty || roomKey == null || roomKey.isEmpty) {
      throw const FormatException('QR code is missing pairing credentials.');
    }
    final inviteCode = rawCode != null ? _normalizeCode(rawCode) : '';
    if (inviteCode.isEmpty) {
      throw const FormatException('QR code is missing pairing invite code.');
    }
    if (expMs != null && DateTime.now().millisecondsSinceEpoch > expMs) {
      throw StateError('This pairing QR code has expired.');
    }

    return _completeJoin(
      pairId: pairId,
      roomKey: roomKey,
      deviceName: deviceName,
      inviteCode: inviteCode,
    );
  }

  Future<PairSession> joinByManualCode(
    String manualCode, {
    required String deviceName,
  }) async {
    final uid = await ensureSignedIn();
    final normalized = _normalizeCode(manualCode);
    if (normalized.length < 6) {
      throw const FormatException('Please enter a valid pairing code.');
    }

    final inviteDoc = await _db.collection('pairing_invites').doc(normalized).get();
    if (!inviteDoc.exists || inviteDoc.data() == null) {
      throw StateError('Pairing code not found or already expired.');
    }

    final data = inviteDoc.data()!;
    final consumed = data['consumed'] as bool? ?? false;
    final consumedByMe = consumed && data['consumedBy'] == uid;
    if (consumed && !consumedByMe) {
      throw StateError('This pairing code has already been used.');
    }

    final expTs = data['expiresAt'] as Timestamp?;
    if (!consumedByMe &&
        expTs != null &&
        DateTime.now().isAfter(expTs.toDate())) {
      throw StateError('This pairing code has expired.');
    }

    final pairId = data['pairId'] as String?;
    final wrappedRaw = data['wrappedRoomKey'];
    if (pairId == null || wrappedRaw is! Map) {
      throw StateError('Pairing invite data is incomplete.');
    }

    final roomKey = await _crypto.unwrapKeyWithManualCode(
      Map<String, dynamic>.from(wrappedRaw),
      normalized,
    );

    return _completeJoin(
      pairId: pairId,
      roomKey: roomKey,
      deviceName: deviceName,
      inviteCode: normalized,
      overrideUid: uid,
      alreadyConsumedByMe: consumedByMe,
    );
  }

  Future<PairSession> _completeJoin({
    required String pairId,
    required String roomKey,
    required String deviceName,
    required String inviteCode,
    String? overrideUid,
    bool alreadyConsumedByMe = false,
  }) async {
    final uid = overrideUid ?? await ensureSignedIn();
    final fcmToken = await _getFcmTokenSafe();
    final safeName = deviceName.trim().isEmpty ? 'My Phone' : deviceName.trim();
    final now = DateTime.now();

    final pairRef = _db.collection('pairs').doc(pairId);
    final inviteRef = _db.collection('pairing_invites').doc(inviteCode);

    // Skip the invite-consume batch when resuming a join where this exact UID
    // already consumed the invite (or already joined memberIds) before an interruption.
    bool shouldRunJoinBatch = !alreadyConsumedByMe;
    if (shouldRunJoinBatch) {
      try {
        final pairSnap = await pairRef.get();
        final members = pairSnap.data()?['memberIds'];
        if (members is List && members.contains(uid)) {
          shouldRunJoinBatch = false;
        }
      } catch (_) {
        // Non-member cannot read pair doc yet; proceed with atomic join batch.
      }
    }

    if (shouldRunJoinBatch) {
      // Atomic batch proves possession of the valid unconsumed invite code
      // while joining the pair and marking the invite consumed in one transaction.
      final batch = _db.batch();
      batch.update(pairRef, {
        'memberIds': FieldValue.arrayUnion([uid]),
        'joinInviteCode': inviteCode,
      });
      batch.update(inviteRef, {
        'consumed': true,
        'consumedBy': uid,
        'consumedAt': FieldValue.serverTimestamp(),
      });
      await batch.commit();
    }

    // Now that caller is a pair member, create their device profile document.
    await pairRef.collection('devices').doc(uid).set({
      'deviceId': uid,
      'deviceName': safeName,
      'platform': 'android',
      'fcmToken': fcmToken,
      'isOnline': true,
      'remoteMuted': false,
      'lastSeen': FieldValue.serverTimestamp(),
    });

    await _hostWaitSub?.cancel();
    _hostWaitSub = null;

    await _crypto.saveRoomKey(roomKey);
    await _settings.savePairMetadata(
      pairId: pairId,
      myDeviceId: uid,
      pairedAt: now,
      isCompleted: true,
    );
    await _settings.setRoomKeyCache(roomKey);
    await _settings.setDeviceName(safeName);

    _notifyBackgroundPairChanged(pairId);

    final session = PairSession(
      pairId: pairId,
      myDeviceId: uid,
      myDeviceName: safeName,
      pairedAt: now,
    );
    _sessionController.add(session);
    return session;
  }

  Future<void> unpairAndRevoke() async {
    await _hostWaitSub?.cancel();
    _hostWaitSub = null;

    final pairId = _settings.getPairIdSync() ?? await _settings.getPairId();
    if (_firebaseReady && pairId != null && _auth.currentUser != null) {
      final uid = _auth.currentUser!.uid;
      try {
        final pairRef = _db.collection('pairs').doc(pairId);
        await pairRef.collection('devices').doc(uid).delete();
        await pairRef.update({
          'memberIds': FieldValue.arrayRemove([uid]),
        });
      } catch (_) {
        // Best-effort remote cleanup; always clear local credentials.
      }
    }

    await _crypto.deleteRoomKey();
    await _settings.clearPairMetadata();
    _notifyBackgroundPairChanged(null);
    _sessionController.add(null);
  }

  void _emitCurrentSession() {
    final pairId = _settings.getPairIdSync();
    final myUid = _settings.getMyDeviceIdSync();
    final settings = _settings.loadSync();
    if (pairId == null || myUid == null || !_settings.isPairCompletedSync()) {
      _sessionController.add(null);
      return;
    }
    _sessionController.add(
      PairSession(
        pairId: pairId,
        myDeviceId: myUid,
        myDeviceName: settings.deviceName,
        pairedAt: _settings.getPairedAtSync() ?? DateTime.now(),
      ),
    );
  }

  Stream<PairSession?> watchPairSession() async* {
    final pairId = _settings.getPairIdSync() ?? await _settings.getPairId();
    final myUid = _settings.getMyDeviceIdSync();
    final settings = await _settings.load();

    if (pairId != null && myUid != null && _settings.isPairCompletedSync()) {
      yield PairSession(
        pairId: pairId,
        myDeviceId: myUid,
        myDeviceName: settings.deviceName,
        pairedAt: _settings.getPairedAtSync() ?? DateTime.now(),
      );
    } else {
      // Resume waiting for peer join if host restarted before Phone 2 scanned.
      if (pairId != null && myUid != null && !_settings.isPairCompletedSync()) {
        _watchForPeerJoin(pairId);
      }
      yield null;
    }

    yield* _sessionController.stream;
  }

  Stream<PairedDeviceInfo?> watchPeerDevice() {
    final pairId = _settings.getPairIdSync();
    final myUid = _settings.getMyDeviceIdSync() ??
        (_firebaseReady ? _auth.currentUser?.uid : null);

    if (!_firebaseReady || pairId == null || myUid == null) {
      return Stream<PairedDeviceInfo?>.value(null);
    }

    return _db
        .collection('pairs')
        .doc(pairId)
        .collection('devices')
        .snapshots()
        .asyncMap((snapshot) async {
      final roomKey = await _crypto.loadRoomKey();
      for (final doc in snapshot.docs) {
        if (doc.id == myUid) continue;
        final data = Map<String, dynamic>.from(doc.data());
        final lastSeenRaw = data['lastSeen'];
        DateTime? lastSeen;
        if (lastSeenRaw is Timestamp) {
          lastSeen = lastSeenRaw.toDate().toLocal();
        } else if (lastSeenRaw is String) {
          lastSeen = DateTime.tryParse(lastSeenRaw)?.toLocal();
        }

        DeviceTelemetry? telemetry;
        final encTelemetry = data['telemetryEncrypted'];
        if (encTelemetry is Map && roomKey != null) {
          try {
            final decrypted = await _crypto.decryptMap(
              Map<String, dynamic>.from(encTelemetry),
              roomKey,
            );
            telemetry = DeviceTelemetry.fromMap(decrypted);
          } catch (_) {
            telemetry = null;
          }
        } else if (data['telemetry'] is Map) {
          telemetry = DeviceTelemetry.fromMap(
            Map<String, dynamic>.from(data['telemetry'] as Map),
          );
        }

        final isRecent = lastSeen != null &&
            DateTime.now().difference(lastSeen) < const Duration(minutes: 10);

        return PairedDeviceInfo(
          deviceId: data['deviceId'] as String? ?? doc.id,
          deviceName: data['deviceName'] as String? ?? 'Paired Device',
          platform: data['platform'] as String? ?? 'android',
          fcmToken: data['fcmToken'] as String?,
          isOnline: (data['isOnline'] as bool? ?? false) && isRecent,
          remoteMuted: data['remoteMuted'] as bool? ?? false,
          lastSeen: lastSeen,
          telemetry: telemetry,
        );
      }
      return null;
    });
  }

  Future<void> requestPeerStatusRefresh() async {
    final pairId = _settings.getPairIdSync() ?? await _settings.getPairId();
    if (!_firebaseReady || pairId == null) return;
    await _db.collection('pairs').doc(pairId).set(
      {
        'refreshRequestedAt': FieldValue.serverTimestamp(),
        'refreshRequestedBy': _auth.currentUser?.uid,
      },
      SetOptions(merge: true),
    );
  }

  Future<void> requestPeerRing() async {
    final pairId = _settings.getPairIdSync() ?? await _settings.getPairId();
    if (!_firebaseReady || pairId == null) return;
    await _db.collection('pairs').doc(pairId).set(
      {
        'ringRequestedAt': FieldValue.serverTimestamp(),
        'ringRequestedBy': _auth.currentUser?.uid,
      },
      SetOptions(merge: true),
    );
  }

  Future<void> requestPeerStopRing() async {
    final pairId = _settings.getPairIdSync() ?? await _settings.getPairId();
    if (!_firebaseReady || pairId == null) return;
    await _db.collection('pairs').doc(pairId).set(
      {
        'ringStopRequestedAt': FieldValue.serverTimestamp(),
        'ringStopRequestedBy': _auth.currentUser?.uid,
      },
      SetOptions(merge: true),
    );
  }

  Future<void> setPeerMuted(bool muted) async {
    await _settings.load();
    final settings = _settings.loadSync();
    await _settings.save(settings.copyWith(remotePeerMuted: muted));

    final pairId = _settings.getPairIdSync() ?? await _settings.getPairId();
    final myUid = _settings.getMyDeviceIdSync() ??
        (_firebaseReady ? _auth.currentUser?.uid : null);
    if (!_firebaseReady || pairId == null || myUid == null) return;

    await _db
        .collection('pairs')
        .doc(pairId)
        .collection('devices')
        .doc(myUid)
        .set({'remoteMuted': muted}, SetOptions(merge: true));
  }

  void dispose() {
    _hostWaitSub?.cancel();
    _hostWaitSub = null;
    _sessionController.close();
  }
}
