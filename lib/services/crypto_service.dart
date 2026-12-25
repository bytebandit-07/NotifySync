import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class CryptoService {
  CryptoService({FlutterSecureStorage? secureStorage})
      : _secureStorage = secureStorage ?? const FlutterSecureStorage();

  static const String _roomKeyStorageKey = 'notifysync_room_key_v2';
  static const int _pbkdf2Iterations = 100000;
  static const int _keyLengthBytes = 32;
  static const int _nonceLengthBytes = 12;
  static const int _saltLengthBytes = 16;

  final FlutterSecureStorage _secureStorage;
  final AesGcm _aesGcm = AesGcm.with256bits();
  final Random _random = Random.secure();

  Future<String> generateRoomKeyBase64() async {
    final keyBytes = List<int>.generate(_keyLengthBytes, (_) => _random.nextInt(256));
    return base64Encode(keyBytes);
  }

  Future<Map<String, dynamic>> encryptMap(
    Map<String, dynamic> payload,
    String keyBase64,
  ) async {
    final secretKey = SecretKey(base64Decode(keyBase64));
    final nonce = List<int>.generate(_nonceLengthBytes, (_) => _random.nextInt(256));
    final plaintext = utf8.encode(jsonEncode(payload));

    final secretBox = await _aesGcm.encrypt(
      plaintext,
      secretKey: secretKey,
      nonce: nonce,
    );

    return {
      'v': 2,
      'alg': 'AES-256-GCM',
      'nonce': base64Encode(secretBox.nonce),
      'ciphertext': base64Encode(secretBox.cipherText),
      'mac': base64Encode(secretBox.mac.bytes),
    };
  }

  Future<Map<String, dynamic>> decryptMap(
    Map<String, dynamic> envelope,
    String keyBase64,
  ) async {
    final nonce = base64Decode(envelope['nonce'] as String);
    final cipherText = base64Decode(envelope['ciphertext'] as String);
    final macBytes = base64Decode(envelope['mac'] as String);
    final secretKey = SecretKey(base64Decode(keyBase64));

    final secretBox = SecretBox(
      cipherText,
      nonce: nonce,
      mac: Mac(macBytes),
    );

    final clearBytes = await _aesGcm.decrypt(
      secretBox,
      secretKey: secretKey,
    );
    final decoded = jsonDecode(utf8.decode(clearBytes));
    return Map<String, dynamic>.from(decoded as Map);
  }

  Future<Map<String, dynamic>> wrapKeyWithManualCode(
    String keyBase64,
    String manualCode,
    String saltBase64,
  ) async {
    final salt = base64Decode(saltBase64);
    final derivedKey = await _deriveKeyFromCode(manualCode, salt);
    final nonce = List<int>.generate(_nonceLengthBytes, (_) => _random.nextInt(256));
    final secretBox = await _aesGcm.encrypt(
      utf8.encode(keyBase64),
      secretKey: derivedKey,
      nonce: nonce,
    );

    return {
      'v': 2,
      'kdf': 'PBKDF2-HMAC-SHA256',
      'iterations': _pbkdf2Iterations,
      'salt': saltBase64,
      'nonce': base64Encode(secretBox.nonce),
      'ciphertext': base64Encode(secretBox.cipherText),
      'mac': base64Encode(secretBox.mac.bytes),
    };
  }

  Future<String> unwrapKeyWithManualCode(
    Map<String, dynamic> wrapped,
    String manualCode,
  ) async {
    final salt = base64Decode(wrapped['salt'] as String);
    final iterations = (wrapped['iterations'] as num?)?.toInt() ?? _pbkdf2Iterations;
    final nonce = base64Decode(wrapped['nonce'] as String);
    final cipherText = base64Decode(wrapped['ciphertext'] as String);
    final macBytes = base64Decode(wrapped['mac'] as String);

    final derivedKey = await _deriveKeyFromCode(
      manualCode,
      salt,
      iterations: iterations,
    );
    final secretBox = SecretBox(
      cipherText,
      nonce: nonce,
      mac: Mac(macBytes),
    );

    final clearBytes = await _aesGcm.decrypt(
      secretBox,
      secretKey: derivedKey,
    );
    return utf8.decode(clearBytes);
  }

  String generateSaltBase64() {
    final salt = List<int>.generate(_saltLengthBytes, (_) => _random.nextInt(256));
    return base64Encode(salt);
  }

  Future<SecretKey> _deriveKeyFromCode(
    String manualCode,
    List<int> salt, {
    int iterations = _pbkdf2Iterations,
  }) async {
    final normalized = manualCode.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: _keyLengthBytes * 8,
    );
    return pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(normalized)),
      nonce: salt,
    );
  }

  Future<void> saveRoomKey(String keyBase64) async {
    await _secureStorage.write(key: _roomKeyStorageKey, value: keyBase64);
  }

  Future<String?> loadRoomKey() async {
    return _secureStorage.read(key: _roomKeyStorageKey);
  }

  Future<void> deleteRoomKey() async {
    await _secureStorage.delete(key: _roomKeyStorageKey);
  }
}
