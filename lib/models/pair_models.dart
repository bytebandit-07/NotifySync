class DeviceTelemetry {
  const DeviceTelemetry({
    required this.batteryLevel,
    required this.isCharging,
    required this.chargingType,
    required this.wifiConnected,
    this.wifiSsid,
    required this.mobileDataConnected,
    required this.signalLevel,
    required this.simState,
    required this.carrierName,
    required this.ringerMode,
    required this.deviceModel,
    required this.androidVersion,
    required this.updatedAt,
  });

  final int batteryLevel;
  final bool isCharging;
  final String chargingType;
  final bool wifiConnected;
  final String? wifiSsid;
  final bool mobileDataConnected;
  final int signalLevel;
  final String simState;
  final String carrierName;
  final String ringerMode;
  final String deviceModel;
  final String androidVersion;
  final DateTime updatedAt;

  factory DeviceTelemetry.empty() {
    return DeviceTelemetry(
      batteryLevel: -1,
      isCharging: false,
      chargingType: 'none',
      wifiConnected: false,
      wifiSsid: null,
      mobileDataConnected: false,
      signalLevel: -1,
      simState: 'unknown',
      carrierName: '',
      ringerMode: 'normal',
      deviceModel: 'Unknown Device',
      androidVersion: '',
      updatedAt: DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'batteryLevel': batteryLevel,
      'isCharging': isCharging,
      'chargingType': chargingType,
      'wifiConnected': wifiConnected,
      'wifiSsid': wifiSsid,
      'mobileDataConnected': mobileDataConnected,
      'signalLevel': signalLevel,
      'simState': simState,
      'carrierName': carrierName,
      'ringerMode': ringerMode,
      'deviceModel': deviceModel,
      'androidVersion': androidVersion,
      'updatedAt': updatedAt.toUtc().toIso8601String(),
    };
  }

  factory DeviceTelemetry.fromMap(Map<String, dynamic> map) {
    final rawUpdated = map['updatedAt'];
    DateTime parsedTime;
    if (rawUpdated is DateTime) {
      parsedTime = rawUpdated;
    } else if (rawUpdated is int) {
      parsedTime = DateTime.fromMillisecondsSinceEpoch(rawUpdated, isUtc: true).toLocal();
    } else if (rawUpdated is String) {
      parsedTime = DateTime.tryParse(rawUpdated)?.toLocal() ??
          DateTime.fromMillisecondsSinceEpoch(0);
    } else {
      parsedTime = DateTime.fromMillisecondsSinceEpoch(0);
    }

    return DeviceTelemetry(
      batteryLevel: (map['batteryLevel'] as num?)?.toInt() ?? -1,
      isCharging: map['isCharging'] as bool? ?? false,
      chargingType: map['chargingType'] as String? ?? 'none',
      wifiConnected: map['wifiConnected'] as bool? ?? false,
      wifiSsid: map['wifiSsid'] as String?,
      mobileDataConnected: map['mobileDataConnected'] as bool? ?? false,
      signalLevel: (map['signalLevel'] as num?)?.toInt() ?? -1,
      simState: map['simState'] as String? ?? 'unknown',
      carrierName: map['carrierName'] as String? ?? '',
      ringerMode: map['ringerMode'] as String? ?? 'normal',
      deviceModel: map['deviceModel'] as String? ?? 'Unknown Device',
      androidVersion: map['androidVersion'] as String? ?? '',
      updatedAt: parsedTime,
    );
  }

  DeviceTelemetry copyWith({
    int? batteryLevel,
    bool? isCharging,
    String? chargingType,
    bool? wifiConnected,
    String? wifiSsid,
    bool? mobileDataConnected,
    int? signalLevel,
    String? simState,
    String? carrierName,
    String? ringerMode,
    String? deviceModel,
    String? androidVersion,
    DateTime? updatedAt,
  }) {
    return DeviceTelemetry(
      batteryLevel: batteryLevel ?? this.batteryLevel,
      isCharging: isCharging ?? this.isCharging,
      chargingType: chargingType ?? this.chargingType,
      wifiConnected: wifiConnected ?? this.wifiConnected,
      wifiSsid: wifiSsid ?? this.wifiSsid,
      mobileDataConnected: mobileDataConnected ?? this.mobileDataConnected,
      signalLevel: signalLevel ?? this.signalLevel,
      simState: simState ?? this.simState,
      carrierName: carrierName ?? this.carrierName,
      ringerMode: ringerMode ?? this.ringerMode,
      deviceModel: deviceModel ?? this.deviceModel,
      androidVersion: androidVersion ?? this.androidVersion,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class PairedDeviceInfo {
  const PairedDeviceInfo({
    required this.deviceId,
    required this.deviceName,
    required this.platform,
    this.fcmToken,
    required this.isOnline,
    required this.remoteMuted,
    this.lastSeen,
    this.telemetry,
  });

  final String deviceId;
  final String deviceName;
  final String platform;
  final String? fcmToken;
  final bool isOnline;
  final bool remoteMuted;
  final DateTime? lastSeen;
  final DeviceTelemetry? telemetry;

  Map<String, dynamic> toMap() {
    return {
      'deviceId': deviceId,
      'deviceName': deviceName,
      'platform': platform,
      'fcmToken': fcmToken,
      'isOnline': isOnline,
      'remoteMuted': remoteMuted,
      'lastSeen': lastSeen?.toUtc().toIso8601String(),
      'telemetry': telemetry?.toMap(),
    };
  }

  factory PairedDeviceInfo.fromMap(Map<String, dynamic> map) {
    DateTime? parsedLastSeen;
    final rawLastSeen = map['lastSeen'];
    if (rawLastSeen is DateTime) {
      parsedLastSeen = rawLastSeen.toLocal();
    } else if (rawLastSeen is int) {
      parsedLastSeen = DateTime.fromMillisecondsSinceEpoch(rawLastSeen, isUtc: true).toLocal();
    } else if (rawLastSeen is String) {
      parsedLastSeen = DateTime.tryParse(rawLastSeen)?.toLocal();
    }

    DeviceTelemetry? telemetry;
    final rawTelemetry = map['telemetry'];
    if (rawTelemetry is Map) {
      telemetry = DeviceTelemetry.fromMap(Map<String, dynamic>.from(rawTelemetry));
    }

    return PairedDeviceInfo(
      deviceId: map['deviceId'] as String? ?? '',
      deviceName: map['deviceName'] as String? ?? 'Paired Device',
      platform: map['platform'] as String? ?? 'android',
      fcmToken: map['fcmToken'] as String?,
      isOnline: map['isOnline'] as bool? ?? false,
      remoteMuted: map['remoteMuted'] as bool? ?? false,
      lastSeen: parsedLastSeen,
      telemetry: telemetry,
    );
  }
}

class PairSession {
  const PairSession({
    required this.pairId,
    required this.myDeviceId,
    required this.myDeviceName,
    this.peer,
    required this.pairedAt,
  });

  final String pairId;
  final String myDeviceId;
  final String myDeviceName;
  final PairedDeviceInfo? peer;
  final DateTime pairedAt;
}

class PairingInvite {
  const PairingInvite({
    required this.pairId,
    required this.manualCode,
    required this.qrPayload,
    required this.expiresAt,
  });

  final String pairId;
  final String manualCode;
  final String qrPayload;
  final DateTime expiresAt;
}

class InstalledAppInfo {
  const InstalledAppInfo({
    required this.packageName,
    required this.appName,
    required this.isSystemApp,
  });

  final String packageName;
  final String appName;
  final bool isSystemApp;

  Map<String, dynamic> toMap() {
    return {
      'packageName': packageName,
      'appName': appName,
      'isSystemApp': isSystemApp,
    };
  }

  factory InstalledAppInfo.fromMap(Map<String, dynamic> map) {
    return InstalledAppInfo(
      packageName: map['packageName'] as String? ?? '',
      appName: map['appName'] as String? ?? map['packageName'] as String? ?? '',
      isSystemApp: map['isSystemApp'] as bool? ?? false,
    );
  }
}
