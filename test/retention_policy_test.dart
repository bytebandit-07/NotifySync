import 'package:flutter_test/flutter_test.dart';
import 'package:notify_sync/models/device_role_mode.dart';
import 'package:notify_sync/models/synced_notification.dart';
import 'package:notify_sync/services/sync_engine.dart';

void main() {
  final now = DateTime(2026, 12, 25, 12, 0, 0);

  SyncedNotification item(String id, Duration age) {
    return SyncedNotification(
      id: id,
      senderDeviceId: 'dev-a',
      senderDeviceName: 'S10',
      packageName: 'com.whatsapp',
      appName: 'WhatsApp',
      title: 'Title $id',
      content: 'Body $id',
      timestamp: now.subtract(age),
      isIncoming: true,
    );
  }

  final items = [
    item('1h', const Duration(hours: 1)),
    item('24h_exact', const Duration(hours: 24)),
    item('25h', const Duration(hours: 25)),
    item('3d_exact', const Duration(days: 3)),
    item('4d', const Duration(days: 4)),
    item('7d_exact', const Duration(days: 7)),
    item('8d', const Duration(days: 8)),
    item('30d_exact', const Duration(days: 30)),
    item('31d', const Duration(days: 31)),
  ];

  group('RetentionPolicy filtering', () {
    test('hours24 keeps items within 24 hours inclusive', () {
      final result = NotificationFilterHelper.applyRetentionPolicy(
        items,
        RetentionPolicy.hours24,
        now: now,
      );
      expect(result.map((e) => e.id).toList(), ['1h', '24h_exact']);
    });

    test('days3 keeps items within 3 days inclusive', () {
      final result = NotificationFilterHelper.applyRetentionPolicy(
        items,
        RetentionPolicy.days3,
        now: now,
      );
      expect(
        result.map((e) => e.id).toList(),
        ['1h', '24h_exact', '25h', '3d_exact'],
      );
    });

    test('days7 keeps items within 7 days inclusive', () {
      final result = NotificationFilterHelper.applyRetentionPolicy(
        items,
        RetentionPolicy.days7,
        now: now,
      );
      expect(
        result.map((e) => e.id).toList(),
        ['1h', '24h_exact', '25h', '3d_exact', '4d', '7d_exact'],
      );
    });

    test('days30 keeps items within 30 days inclusive', () {
      final result = NotificationFilterHelper.applyRetentionPolicy(
        items,
        RetentionPolicy.days30,
        now: now,
      );
      expect(
        result.map((e) => e.id).toList(),
        [
          '1h',
          '24h_exact',
          '25h',
          '3d_exact',
          '4d',
          '7d_exact',
          '8d',
          '30d_exact',
        ],
      );
    });

    test('manualOnly retains all items without pruning', () {
      final result = NotificationFilterHelper.applyRetentionPolicy(
        items,
        RetentionPolicy.manualOnly,
        now: now,
      );
      expect(result.length, items.length);
    });
  });
}
