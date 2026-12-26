import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

class AppLockService {
  AppLockService({
    LocalAuthentication? localAuth,
    FlutterSecureStorage? secureStorage,
  })  : _localAuth = localAuth ?? LocalAuthentication(),
        _secureStorage = secureStorage ?? const FlutterSecureStorage();

  static const String _pinRecordKey = 'app_lock_pin_record_v2';
  static const String _legacyPinHashKey = 'notifysync_app_lock_pin_hash';
  static const String _legacyPinSaltKey = 'notifysync_app_lock_pin_salt';

  final LocalAuthentication _localAuth;
  final FlutterSecureStorage _secureStorage;
  final Random _random = Random.secure();

  Future<bool> isBiometricAvailable() async {
    try {
      final canCheck = await _localAuth.canCheckBiometrics;
      final isSupported = await _localAuth.isDeviceSupported();
      return canCheck || isSupported;
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticate({String reason = 'Unlock NotifySync'}) async {
    try {
      final available = await isBiometricAvailable();
      if (!available) return false;
      return await _localAuth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: false,
        ),
      );
    } catch (_) {
      return false;
    }
  }

  Future<void> setPin(String pin) async {
    final trimmed = pin.trim();
    if (trimmed.isEmpty) {
      await clearPin();
      return;
    }
    final saltBytes = List<int>.generate(16, (_) => _random.nextInt(256));
    final salt = base64Encode(saltBytes);
    final hash = await _hashPin(trimmed, salt);
    final record = jsonEncode({'salt': salt, 'hash': hash});
    await _secureStorage.write(key: _pinRecordKey, value: record);
    // Best-effort cleanup of legacy split keys so a delete error never fails setPin().
    try {
      await _secureStorage.delete(key: _legacyPinSaltKey);
    } catch (_) {}
    try {
      await _secureStorage.delete(key: _legacyPinHashKey);
    } catch (_) {}
  }

  Future<Map<String, String>?> _readPinRecord() async {
    final raw = await _secureStorage.read(key: _pinRecordKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final salt = decoded['salt'] as String?;
          final hash = decoded['hash'] as String?;
          if (salt != null &&
              salt.isNotEmpty &&
              hash != null &&
              hash.isNotEmpty) {
            return {'salt': salt, 'hash': hash};
          }
        }
      } catch (_) {
        return null;
      }
    }

    // Backwards-compatible fallback for legacy split keys.
    final legacyHash = await _secureStorage.read(key: _legacyPinHashKey);
    final legacySalt = await _secureStorage.read(key: _legacyPinSaltKey);
    if (legacyHash != null &&
        legacyHash.isNotEmpty &&
        legacySalt != null &&
        legacySalt.isNotEmpty) {
      return {'salt': legacySalt, 'hash': legacyHash};
    }
    return null;
  }

  Future<bool> verifyPin(String pin) async {
    final record = await _readPinRecord();
    if (record == null) return false;
    final candidate = await _hashPin(pin.trim(), record['salt']!);
    return candidate == record['hash']!;
  }

  Future<bool> hasPin() async {
    final record = await _readPinRecord();
    return record != null;
  }

  Future<void> clearPin() async {
    await _secureStorage.delete(key: _pinRecordKey);
    await _secureStorage.delete(key: _legacyPinSaltKey);
    await _secureStorage.delete(key: _legacyPinHashKey);
  }

  Future<String> _hashPin(String pin, String salt) async {
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: 50000,
      bits: 256,
    );
    final key = await pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(pin)),
      nonce: utf8.encode(salt),
    );
    final bytes = await key.extractBytes();
    return base64Encode(bytes);
  }
}
