import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notify_sync/services/crypto_service.dart';

void main() {
  late CryptoService crypto;

  setUp(() {
    crypto = CryptoService();
  });

  group('CryptoService AES-256-GCM', () {
    test('encrypts and decrypts JSON map round-trip accurately', () async {
      final key = await crypto.generateRoomKeyBase64();
      final payload = <String, dynamic>{
        'id': 'notif-1',
        'appName': 'WhatsApp',
        'title': 'Alice',
        'content': 'Hello from S10! 🔐',
        'battery': 87,
        'isIncoming': true,
      };

      final envelope = await crypto.encryptMap(payload, key);

      expect(envelope['v'], 2);
      expect(envelope['alg'], 'AES-256-GCM');
      expect(envelope['nonce'], isA<String>());
      expect(envelope['ciphertext'], isA<String>());
      expect(envelope['mac'], isA<String>());

      final decrypted = await crypto.decryptMap(envelope, key);
      expect(decrypted, payload);
    });

    test('produces different ciphertext for identical payload (random nonce)',
        () async {
      final key = await crypto.generateRoomKeyBase64();
      final payload = <String, dynamic>{'title': 'Same', 'content': 'Message'};

      final env1 = await crypto.encryptMap(payload, key);
      final env2 = await crypto.encryptMap(payload, key);

      expect(env1['nonce'], isNot(env2['nonce']));
      expect(env1['ciphertext'], isNot(env2['ciphertext']));
    });

    test('decryption fails with wrong key', () async {
      final keyA = await crypto.generateRoomKeyBase64();
      final keyB = await crypto.generateRoomKeyBase64();
      final envelope = await crypto.encryptMap({'msg': 'secret'}, keyA);

      expect(
        () => crypto.decryptMap(envelope, keyB),
        throwsA(isA<SecretBoxAuthenticationError>()),
      );
    });

    test('decryption fails when ciphertext is tampered', () async {
      final key = await crypto.generateRoomKeyBase64();
      final envelope = await crypto.encryptMap({'msg': 'integrity'}, key);
      final original = envelope['ciphertext'] as String;
      // Flip the first character of the base64 ciphertext.
      final flippedChar = original[0] == 'A' ? 'B' : 'A';
      final tampered = Map<String, dynamic>.from(envelope)
        ..['ciphertext'] = '$flippedChar${original.substring(1)}';

      expect(
        () => crypto.decryptMap(tampered, key),
        throwsA(anything),
      );
    });
  });

  group('CryptoService PBKDF2 manual-code key wrapping', () {
    test('wraps and unwraps room key round-trip with normalization', () async {
      final roomKey = await crypto.generateRoomKeyBase64();
      final salt = crypto.generateSaltBase64();

      final wrapped = await crypto.wrapKeyWithManualCode(
        roomKey,
        'AB12-CD34',
        salt,
      );

      expect(wrapped['v'], 2);
      expect(wrapped['kdf'], 'PBKDF2-HMAC-SHA256');
      expect(wrapped['iterations'], 100000);
      expect(wrapped['salt'], salt);

      // Should succeed even with lowercase and spaces.
      final unwrapped = await crypto.unwrapKeyWithManualCode(
        wrapped,
        ' ab12 cd34 ',
      );
      expect(unwrapped, roomKey);
    });

    test('unwrap fails with wrong manual code', () async {
      final roomKey = await crypto.generateRoomKeyBase64();
      final salt = crypto.generateSaltBase64();

      final wrapped = await crypto.wrapKeyWithManualCode(
        roomKey,
        'RIGHT-CODE',
        salt,
      );

      expect(
        () => crypto.unwrapKeyWithManualCode(wrapped, 'WRONG-CODE'),
        throwsA(isA<SecretBoxAuthenticationError>()),
      );
    });
  });
}
