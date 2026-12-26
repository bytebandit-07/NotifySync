import 'package:flutter_test/flutter_test.dart';
import 'package:notify_sync/services/update_service.dart';

void main() {
  group('UpdateService.isNewerVersion', () {
    test('detects strictly newer major, minor, and patch versions', () {
      expect(UpdateService.isNewerVersion('3.0.0', '2.1.0'), isTrue);
      expect(UpdateService.isNewerVersion('2.2.0', '2.1.0'), isTrue);
      expect(UpdateService.isNewerVersion('2.1.1', '2.1.0'), isTrue);
      expect(UpdateService.isNewerVersion('v2.1.2', '2.1.0'), isTrue);
      expect(UpdateService.isNewerVersion('2.1.0.1', '2.1.0'), isTrue);
    });

    test('returns false for equal or older versions', () {
      expect(UpdateService.isNewerVersion('2.1.0', '2.1.0'), isFalse);
      expect(UpdateService.isNewerVersion('v2.1.0+5', '2.1.0+2'), isFalse);
      expect(UpdateService.isNewerVersion('2.0.9', '2.1.0'), isFalse);
      expect(UpdateService.isNewerVersion('1.9.9', '2.1.0'), isFalse);
    });

    test('handles leading v, pre-release, and build metadata cleanly', () {
      expect(UpdateService.isNewerVersion('V2.2.0-beta.1+9', '2.1.0'), isTrue);
      expect(UpdateService.isNewerVersion('v2.1.0-rc1', '2.1.0'), isFalse);
    });
  });

  group('UpdateService.parseTagFromRedirectLocation', () {
    test('extracts release tag from standard GitHub redirect URLs', () {
      expect(
        UpdateService.parseTagFromRedirectLocation(
          'https://github.com/bytebandit-07/NotifySync/releases/tag/v2.1.1',
        ),
        'v2.1.1',
      );
      expect(
        UpdateService.parseTagFromRedirectLocation(
          '/bytebandit-07/NotifySync/releases/tag/v2.2.0?foo=bar',
        ),
        'v2.2.0',
      );
      expect(
        UpdateService.parseTagFromRedirectLocation(
          'https://github.com/bytebandit-07/NotifySync/releases/tag/2.3.0#notes',
        ),
        '2.3.0',
      );
    });

    test('returns null when redirect has no release tag', () {
      expect(UpdateService.parseTagFromRedirectLocation(null), isNull);
      expect(UpdateService.parseTagFromRedirectLocation(''), isNull);
      expect(
        UpdateService.parseTagFromRedirectLocation(
          'https://github.com/bytebandit-07/NotifySync/releases',
        ),
        isNull,
      );
      expect(
        UpdateService.parseTagFromRedirectLocation(
          'https://github.com/bytebandit-07/NotifySync/releases/tag/',
        ),
        isNull,
      );
    });
  });
}
