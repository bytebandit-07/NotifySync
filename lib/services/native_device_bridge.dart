import 'package:flutter/services.dart';
import 'package:notify_sync/models/pair_models.dart';

class NativeDeviceBridge {
  const NativeDeviceBridge([MethodChannel? channel])
      : _channel = channel ?? const MethodChannel(_channelName);

  static const String _channelName = 'com.batman.notify_sync/device';
  static final Map<String, String> _appNameCache = <String, String>{};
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
      final apps = result
          .whereType<Map>()
          .map((e) => InstalledAppInfo.fromMap(Map<String, dynamic>.from(e)))
          .where((e) => e.packageName.isNotEmpty)
          .toList(growable: false);
      for (final app in apps) {
        if (app.appName.isNotEmpty) {
          _appNameCache[app.packageName] = app.appName;
        }
      }
      return apps;
    } catch (_) {
      return const [];
    }
  }

  Future<String> getAppName(String packageName) async {
    final pkg = packageName.trim();
    if (pkg.isEmpty) return 'App';
    final cached = _appNameCache[pkg];
    if (cached != null && cached.isNotEmpty) return cached;

    try {
      final label = await _channel.invokeMethod<String>(
        'getAppName',
        {'packageName': pkg},
      );
      if (label != null && label.trim().isNotEmpty) {
        final clean = label.trim();
        _appNameCache[pkg] = clean;
        return clean;
      }
    } catch (_) {}

    final fallback = pkg.split('.').last;
    return fallback.isNotEmpty ? fallback : pkg;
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

  Future<bool> isLocationServiceEnabled() async {
    try {
      return await _channel.invokeMethod<bool>('isLocationServiceEnabled') ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> startFindMyDeviceRing({String? ringtoneUri}) async {
    try {
      return await _channel.invokeMethod<bool>(
            'startFindMyDeviceRing',
            ringtoneUri != null ? {'ringtoneUri': ringtoneUri} : null,
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> stopFindMyDeviceRing() async {
    try {
      return await _channel.invokeMethod<bool>('stopFindMyDeviceRing') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, String?>?> pickFindDeviceRingtone({
    String? currentUri,
  }) async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'pickRingtone',
      currentUri != null ? {'currentUri': currentUri} : null,
    );
    if (result == null) return null;
    return {
      'uri': result['uri'] as String?,
      'title': result['title'] as String?,
    };
  }

  Future<bool> openUrl(String url) async {
    if (url.trim().isEmpty) return false;
    try {
      return await _channel.invokeMethod<bool>(
            'openUrl',
            {'url': url.trim()},
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }
}
