import 'package:flutter_test/flutter_test.dart';
import 'package:notify_sync/models/device_role_mode.dart';
import 'package:notify_sync/models/synced_notification.dart';
import 'package:notify_sync/services/sync_engine.dart';

void main() {
  group('NotificationFilterHelper.shouldForward', () {
    test('prevents loops by always ignoring com.notifysync.app', () {
      expect(
        NotificationFilterHelper.shouldForward(
          packageName: 'com.notifysync.app',
          title: 'Mirrored',
          content: 'From peer',
          allowAllApps: true,
          allowedPackages: const ['com.notifysync.app'],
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

  group('Group summary spam & 5-minute multi-item dedup', () {
    test('filters WhatsApp group summary and checking-for-messages spam', () {
      expect(
        NotificationFilterHelper.shouldForward(
          packageName: 'com.whatsapp.w4b',
          title: 'WhatsApp Business',
          content: '15 messages from 3 chats',
          allowAllApps: true,
          allowedPackages: const [],
          direction: SyncDirection.bothWays,
        ),
        isFalse,
      );

      expect(
        NotificationFilterHelper.shouldForward(
          packageName: 'com.whatsapp',
          title: '1 message from 1 chat',
          content: '',
          allowAllApps: true,
          allowedPackages: const [],
          direction: SyncDirection.bothWays,
        ),
        isFalse,
      );

      expect(
        NotificationFilterHelper.shouldForward(
          packageName: 'com.whatsapp',
          title: 'WhatsApp',
          content: 'Checking for new messages',
          allowAllApps: true,
          allowedPackages: const [],
          direction: SyncDirection.bothWays,
        ),
        isFalse,
      );
    });

    test('isRecentDuplicate catches repeated unread chat within 5 minutes', () {
      final base = DateTime(2026, 12, 25, 14, 0, 0);
      final recent = [
        SyncedNotification(
          id: 'newer',
          senderDeviceId: 'dev-a',
          senderDeviceName: 'S10',
          packageName: 'com.whatsapp',
          appName: 'WhatsApp',
          title: 'Bob',
          content: 'Newer ping',
          timestamp: base.add(const Duration(minutes: 2)),
          isIncoming: false,
        ),
        SyncedNotification(
          id: 'older-batch',
          senderDeviceId: 'dev-a',
          senderDeviceName: 'S10',
          packageName: 'com.whatsapp',
          appName: 'WhatsApp',
          title: 'IELTS Male (Batch 1) (15 messages)',
          content: 'Old message',
          timestamp: base,
          isIncoming: false,
        ),
      ];

      expect(
        NotificationFilterHelper.isRecentDuplicate(
          packageName: 'com.whatsapp',
          title: 'IELTS Male (Batch 1) (15 messages)',
          content: 'Old message',
          recentItems: recent,
          now: base.add(const Duration(minutes: 4)),
        ),
        isTrue,
      );

      expect(
        NotificationFilterHelper.isRecentDuplicate(
          packageName: 'com.whatsapp',
          title: 'IELTS Male (Batch 1) (15 messages)',
          content: 'Old message',
          recentItems: recent,
          now: base.add(const Duration(minutes: 6)),
        ),
        isFalse,
      );
    });
  });

  group('AppLockTimeout durations & labels', () {
    test('returns expected durations and human-readable labels', () {
      expect(AppLockTimeout.immediately.duration, Duration.zero);
      expect(AppLockTimeout.seconds30.duration, const Duration(seconds: 30));
      expect(AppLockTimeout.minutes1.duration, const Duration(minutes: 1));
      expect(AppLockTimeout.minutes5.duration, const Duration(minutes: 5));
      expect(AppLockTimeout.minutes15.duration, const Duration(minutes: 15));

      expect(AppLockTimeout.immediately.label, 'Immediately');
      expect(AppLockTimeout.seconds30.label, 'After 30 seconds');
      expect(AppLockTimeout.minutes1.label, 'After 1 minute');
      expect(AppLockTimeout.minutes5.label, 'After 5 minutes');
      expect(AppLockTimeout.minutes15.label, 'After 15 minutes');
    });
  });

  group('SyncedNotification.isDismissed serialization', () {
    test('defaults false and round-trips through toMap/fromMap/copyWith', () {
      final n = SyncedNotification(
        id: 'n1',
        senderDeviceId: 'd1',
        senderDeviceName: 'Phone A',
        packageName: 'com.whatsapp',
        appName: 'WhatsApp',
        title: 'Alice',
        content: 'Hi',
        timestamp: DateTime(2026, 12, 27, 19, 0),
        isIncoming: true,
      );
      expect(n.isDismissed, isFalse);
      expect(n.toMap()['isDismissed'], isFalse);

      final archived = n.copyWith(isDismissed: true);
      expect(archived.isDismissed, isTrue);

      final restored = SyncedNotification.fromMap(archived.toMap());
      expect(restored.isDismissed, isTrue);

      // Legacy maps without isDismissed default safely to false.
      final legacyMap = Map<String, dynamic>.from(n.toMap())
        ..remove('isDismissed');
      expect(SyncedNotification.fromMap(legacyMap).isDismissed, isFalse);
    });
  });

  group('NotificationFilterHelper.groupBy12HourTimeBlocks', () {
    final now = DateTime(2026, 12, 27, 20, 30);

    SyncedNotification at(String id, DateTime ts) => SyncedNotification(
          id: id,
          senderDeviceId: 'd1',
          senderDeviceName: 'Phone A',
          packageName: 'com.whatsapp',
          appName: 'WhatsApp',
          title: 'T$id',
          content: 'C$id',
          timestamp: ts,
          isIncoming: true,
        );

    test('groups into strictly 12-hour AM/PM blocks without 24h strings', () {
      final items = [
        at('recent', DateTime(2026, 12, 27, 20, 5)), // Last Hour
        at('evening', DateTime(2026, 12, 27, 18, 15)), // 6:00 PM – 9:00 PM
        at('afternoon', DateTime(2026, 12, 27, 14, 0)), // 12:00 PM – 3:00 PM
        at('morning', DateTime(2026, 12, 27, 7, 45)), // 6:00 AM – 9:00 AM
        at('midnight', DateTime(2026, 12, 27, 1, 10)), // 12:00 AM – 3:00 AM
        at('yesterday', DateTime(2026, 12, 26, 22, 0)), // Yesterday
        at('week', DateTime(2026, 12, 23, 10, 0)), // Earlier This Week
        at('older', DateTime(2026, 12, 10, 9, 0)), // Older
      ];

      final blocks = NotificationFilterHelper.groupBy12HourTimeBlocks(
        items,
        now: now,
      );

      expect(
        blocks.map((b) => b.label).toList(),
        [
          'New · Last Hour',
          'Today · 6:00 PM – 9:00 PM',
          'Today · 12:00 PM – 3:00 PM',
          'Today · 6:00 AM – 9:00 AM',
          'Today · 12:00 AM – 3:00 AM',
          'Yesterday',
          'Earlier This Week',
          'Older',
        ],
      );

      // Assert zero 24-hour markers (e.g. "18:00", "21:00", "15:00", "00:00").
      for (final block in blocks) {
        expect(
          RegExp(r'\b(1[3-9]|2[0-3]|00):\d{2}\b').hasMatch(block.label),
          isFalse,
          reason: 'Block label "${block.label}" must use 12-hour format',
        );
      }
    });
  });
}
