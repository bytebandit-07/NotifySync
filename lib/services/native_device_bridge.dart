import 'package:flutter/services.dart';
import 'package:notify_sync/models/pair_models.dart';

class NativeDeviceBridge {
  const NativeDeviceBridge([MethodChannel? channel])
      : _channel = channel ?? const MethodChannel(_channelName);

  static const String _channelName = 'com.batman.notify_sync/device';
  final MethodChannel _channel;

  Future<DeviceTelemetry> getDeviceTelemetry() async {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'getDeviceTelemetry',
      );
      if (result == null) return DeviceTelemetry.empty();
      return DeviceTelemetry.fromMap({
        ...result,
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (_) {
      return DeviceTelemetry.empty();
    }
  }

  Future<List<InstalledAppInfo>> getInstalledApps({
    bool includeSystem = false,
  }) async {
    try {
      final result = await _channel.invokeListMethod<dynamic>(
        'getInstalledApps',
        {'includeSystem': includeSystem},
      );
      if (result == null) return const [];
      return result
          .whereType<Map>()
          .map((e) => InstalledAppInfo.fromMap(Map<String, dynamic>.from(e)))
          .where((e) => e.packageName.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  Future<Uint8List?> getAppIcon(String packageName) async {
    if (packageName.isEmpty) return null;
    try {
      return await _channel.invokeMethod<Uint8List>(
        'getAppIcon',
        {'packageName': packageName},
      );
    } catch (_) {
      return null;
    }
  }

  Future<bool> openOemBatterySettings() async {
    try {
      return await _channel.invokeMethod<bool>('openOemBatterySettings') ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> openNotificationListenerSettings() async {
    try {
      return await _channel
              .invokeMethod<bool>('openNotificationListenerSettings') ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> isNotificationListenerEnabled() async {
    try {
      return await _channel
              .invokeMethod<bool>('isNotificationListenerEnabled') ??
          false;
    } catch (_) {
      return false;
    }
  }
}
