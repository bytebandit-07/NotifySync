import 'package:flutter_test/flutter_test.dart';
import 'package:notify_sync/models/device_role_mode.dart';
import 'package:notify_sync/models/synced_notification.dart';
import 'package:notify_sync/services/sync_engine.dart';

void main() {
  group('NotificationFilterHelper.shouldForward', () {
    test('prevents loops by always ignoring com.batman.notify_sync', () {
      expect(
        NotificationFilterHelper.shouldForward(
          packageName: 'com.batman.notify_sync',
          title: 'Mirrored',
          content: 'From peer',
          allowAllApps: true,
          allowedPackages: const ['com.batman.notify_sync'],
          direction: SyncDirection.bothWays,
        ),
        isFalse,
      );
    });

    test('respects SyncDirection send rules', () {
      expect(SyncDirection.bothWays.canSend, isTrue);
      expect(SyncDirection.bothWays.canReceive, isTrue);
      expect(SyncDirection.sendOnly.canSend, isTrue);
      expect(SyncDirection.sendOnly.canReceive, isFalse);
      expect(SyncDirection.receiveOnly.canSend, isFalse);
      expect(SyncDirection.receiveOnly.canReceive, isTrue);
      expect(SyncDirection.paused.canSend, isFalse);
      expect(SyncDirection.paused.canReceive, isFalse);

      expect(
        NotificationFilterHelper.shouldForward(
          packageName: 'com.whatsapp',
          title: 'Hi',
          content: 'Message',
          allowAllApps: true,
          allowedPackages: const [],
          direction: SyncDirection.receiveOnly,
        ),
        isFalse,
      );

      expect(
        NotificationFilterHelper.shouldForward(
          packageName: 'com.whatsapp',
          title: 'Hi',
          content: 'Message',
          allowAllApps: true,
          allowedPackages: const [],
          direction: SyncDirection.paused,
        ),
        isFalse,
      );

      expect(
        NotificationFilterHelper.shouldForward(
          packageName: 'com.whatsapp',
          title: 'Hi',
          content: 'Message',
          allowAllApps: true,
          allowedPackages: const [],
          direction: SyncDirection.sendOnly,
        ),
        isTrue,
      );
    });

    test('blocks forwarding when remotePeerMuted is true', () {
      expect(
        NotificationFilterHelper.shouldForward(
          packageName: 'com.whatsapp',
          title: 'Hi',
          content: 'Message',
          allowAllApps: true,
          allowedPackages: const [],
          direction: SyncDirection.bothWays,
          remotePeerMuted: true,
        ),
        isFalse,
      );
    });

    test('filters empty package or empty title and content', () {
      expect(
        NotificationFilterHelper.shouldForward(
          packageName: '   ',
          title: 'Title',
          content: 'Body',
          allowAllApps: true,
          allowedPackages: const [],
          direction: SyncDirection.bothWays,
        ),
        isFalse,
      );

      expect(
        NotificationFilterHelper.shouldForward(
          packageName: 'com.whatsapp',
          title: '  ',
          content: '',
          allowAllApps: true,
          allowedPackages: const [],
          direction: SyncDirection.bothWays,
        ),
        isFalse,
      );
    });

    test('enforces whitelist when allowAllApps is false', () {
      expect(
        NotificationFilterHelper.shouldForward(
          packageName: 'com.whatsapp',
          title: 'Bob',
          content: 'Ping',
          allowAllApps: false,
          allowedPackages: const ['com.whatsapp', 'com.google.android.gm'],
          direction: SyncDirection.bothWays,
        ),
        isTrue,
      );

      expect(
        NotificationFilterHelper.shouldForward(
          packageName: 'com.instagram.android',
          title: 'Like',
          content: 'Someone liked your post',
          allowAllApps: false,
          allowedPackages: const ['com.whatsapp', 'com.google.android.gm'],
          direction: SyncDirection.bothWays,
        ),
        isFalse,
      );
    });

    test('filters ongoing system noise', () {
      for (final pkg in const [
        'android',
        'com.android.systemui',
        'com.android.providers.downloads',
        'com.google.android.gms',
      ]) {
        expect(
          NotificationFilterHelper.shouldForward(
            packageName: pkg,
            title: 'Ongoing',
            content: 'Status bar item',
            allowAllApps: false,
            allowedPackages: [pkg],
            direction: SyncDirection.bothWays,
            isOngoing: true,
          ),
          isFalse,
          reason: '$pkg ongoing notification should be filtered',
        );
      }

      // Ongoing notifications from any app are filtered when allowAllApps is true.
      expect(
        NotificationFilterHelper.shouldForward(
          packageName: 'com.spotify.music',
          title: 'Track',
          content: 'Playing',
          allowAllApps: true,
          allowedPackages: const [],
          direction: SyncDirection.bothWays,
          isOngoing: true,
        ),
        isFalse,
      );
    });
  });

  group('NotificationFilterHelper.isConsecutiveDuplicate', () {
    final baseTime = DateTime(2026, 12, 25, 12, 0, 0);
    final last = SyncedNotification(
      id: '1',
      senderDeviceId: 'dev-a',
      senderDeviceName: 'S10',
      packageName: 'com.whatsapp',
      appName: 'WhatsApp',
      title: 'Alice',
      content: 'Hey there',
      timestamp: baseTime,
      isIncoming: false,
    );

    test('returns false when lastNotification is null', () {
      expect(
        NotificationFilterHelper.isConsecutiveDuplicate(
          packageName: 'com.whatsapp',
          title: 'Alice',
          content: 'Hey there',
          lastNotification: null,
          now: baseTime,
        ),
        isFalse,
      );
    });

    test('detects identical notification within dedup window', () {
      expect(
        NotificationFilterHelper.isConsecutiveDuplicate(
          packageName: 'com.whatsapp',
          title: 'Alice',
          content: 'Hey there',
          lastNotification: last,
          now: baseTime.add(const Duration(seconds: 5)),
        ),
        isTrue,
      );
    });

    test('allows identical notification after dedup window expires', () {
      expect(
        NotificationFilterHelper.isConsecutiveDuplicate(
          packageName: 'com.whatsapp',
          title: 'Alice',
          content: 'Hey there',
          lastNotification: last,
          now: baseTime.add(const Duration(seconds: 15)),
        ),
        isFalse,
      );
    });

    test('allows notification with different content or package', () {
      expect(
        NotificationFilterHelper.isConsecutiveDuplicate(
          packageName: 'com.whatsapp',
          title: 'Alice',
          content: 'Different text',
          lastNotification: last,
          now: baseTime.add(const Duration(seconds: 2)),
        ),
        isFalse,
      );

      expect(
        NotificationFilterHelper.isConsecutiveDuplicate(
          packageName: 'org.telegram.messenger',
          title: 'Alice',
          content: 'Hey there',
          lastNotification: last,
          now: baseTime.add(const Duration(seconds: 2)),
        ),
        isFalse,
      );
    });
  });
}
