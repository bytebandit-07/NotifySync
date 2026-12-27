import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:notify_sync/models/device_role_mode.dart';

class AppSettingsState {
  const AppSettingsState({
    required this.deviceName,
    required this.syncDirection,
    required this.allowedPackages,
    required this.allowAllApps,
    required this.retentionPolicy,
    this.showSystemPopups = true,
    required this.popupSoundEnabled,
    required this.hideContentOnLockscreen,
    required this.lowBatteryAlert,
    required this.fullChargeAlert,
    required this.offlineAlert,
    required this.appLockEnabled,
    this.appLockTimeout = AppLockTimeout.immediately,
    required this.remotePeerMuted,
    this.themeMode = AppThemeMode.dark,
    this.findDeviceRingtoneUri,
    this.findDeviceRingtoneTitle = 'Default Alarm',
  });

  final String deviceName;
  final SyncDirection syncDirection;
  final List<String> allowedPackages;
  final bool allowAllApps;
  final RetentionPolicy retentionPolicy;
  final bool showSystemPopups;
  final bool popupSoundEnabled;
  final bool hideContentOnLockscreen;
  final bool lowBatteryAlert;
  final bool fullChargeAlert;
  final bool offlineAlert;
  final bool appLockEnabled;
  final AppLockTimeout appLockTimeout;
  final bool remotePeerMuted;
  final AppThemeMode themeMode;
  final String? findDeviceRingtoneUri;
  final String findDeviceRingtoneTitle;

  factory AppSettingsState.defaults() {
    return const AppSettingsState(
      deviceName: 'My Phone',
      syncDirection: SyncDirection.bothWays,
      allowedPackages: <String>[],
      allowAllApps: true,
      retentionPolicy: RetentionPolicy.days7,
      showSystemPopups: true,
      popupSoundEnabled: true,
      hideContentOnLockscreen: false,
      lowBatteryAlert: true,
      fullChargeAlert: true,
      offlineAlert: true,
      appLockEnabled: false,
      appLockTimeout: AppLockTimeout.immediately,
      remotePeerMuted: false,
      themeMode: AppThemeMode.dark,
      findDeviceRingtoneUri: null,
      findDeviceRingtoneTitle: 'Default Alarm',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'deviceName': deviceName,
      'syncDirection': syncDirection.name,
      'allowedPackages': allowedPackages,
      'allowAllApps': allowAllApps,
      'retentionPolicy': retentionPolicy.name,
      'showSystemPopups': showSystemPopups,
      'popupSoundEnabled': popupSoundEnabled,
      'hideContentOnLockscreen': hideContentOnLockscreen,
      'lowBatteryAlert': lowBatteryAlert,
      'fullChargeAlert': fullChargeAlert,
      'offlineAlert': offlineAlert,
      'appLockEnabled': appLockEnabled,
      'appLockTimeout': appLockTimeout.name,
      'remotePeerMuted': remotePeerMuted,
      'themeMode': themeMode.name,
      'findDeviceRingtoneUri': findDeviceRingtoneUri,
      'findDeviceRingtoneTitle': findDeviceRingtoneTitle,
    };
  }

  factory AppSettingsState.fromMap(Map<String, dynamic> map) {
    final defaults = AppSettingsState.defaults();
    final rawDirection = map['syncDirection'] as String?;
    final direction = SyncDirection.values.firstWhere(
      (d) => d.name == rawDirection,
      orElse: () => defaults.syncDirection,
    );
    final rawRetention = map['retentionPolicy'] as String?;
    final retention = RetentionPolicy.values.firstWhere(
      (r) => r.name == rawRetention,
      orElse: () => defaults.retentionPolicy,
    );
    final rawTimeout = map['appLockTimeout'] as String?;
    final lockTimeout = AppLockTimeout.values.firstWhere(
      (t) => t.name == rawTimeout,
      orElse: () => defaults.appLockTimeout,
    );
    final rawThemeMode = map['themeMode'] as String?;
    final themeMode = AppThemeMode.values.firstWhere(
      (m) => m.name == rawThemeMode,
      orElse: () => defaults.themeMode,
    );
    final rawAllowed = map['allowedPackages'];
    final allowedPackages = rawAllowed is List
        ? rawAllowed.map((e) => e.toString()).toList(growable: false)
        : defaults.allowedPackages;
    final rawName = (map['deviceName'] as String?)?.trim() ?? '';

    return AppSettingsState(
      deviceName: rawName.isNotEmpty ? rawName : defaults.deviceName,
      syncDirection: direction,
      allowedPackages: allowedPackages,
      allowAllApps: map['allowAllApps'] as bool? ?? defaults.allowAllApps,
      retentionPolicy: retention,
      showSystemPopups:
          map['showSystemPopups'] as bool? ?? defaults.showSystemPopups,
      popupSoundEnabled:
          map['popupSoundEnabled'] as bool? ?? defaults.popupSoundEnabled,
      hideContentOnLockscreen: map['hideContentOnLockscreen'] as bool? ??
          defaults.hideContentOnLockscreen,
      lowBatteryAlert:
          map['lowBatteryAlert'] as bool? ?? defaults.lowBatteryAlert,
      fullChargeAlert:
          map['fullChargeAlert'] as bool? ?? defaults.fullChargeAlert,
      offlineAlert: map['offlineAlert'] as bool? ?? defaults.offlineAlert,
      appLockEnabled:
          map['appLockEnabled'] as bool? ?? defaults.appLockEnabled,
      appLockTimeout: lockTimeout,
      remotePeerMuted:
          map['remotePeerMuted'] as bool? ?? defaults.remotePeerMuted,
      themeMode: themeMode,
      findDeviceRingtoneUri: map['findDeviceRingtoneUri'] as String?,
      findDeviceRingtoneTitle:
          (map['findDeviceRingtoneTitle'] as String?)?.trim().isNotEmpty == true
              ? (map['findDeviceRingtoneTitle'] as String).trim()
              : defaults.findDeviceRingtoneTitle,
    );
  }

  AppSettingsState copyWith({
    String? deviceName,
    SyncDirection? syncDirection,
    List<String>? allowedPackages,
    bool? allowAllApps,
    RetentionPolicy? retentionPolicy,
    bool? showSystemPopups,
    bool? popupSoundEnabled,
    bool? hideContentOnLockscreen,
    bool? lowBatteryAlert,
    bool? fullChargeAlert,
    bool? offlineAlert,
    bool? appLockEnabled,
    AppLockTimeout? appLockTimeout,
    bool? remotePeerMuted,
    AppThemeMode? themeMode,
    String? findDeviceRingtoneUri,
    bool clearFindDeviceRingtoneUri = false,
    String? findDeviceRingtoneTitle,
  }) {
    return AppSettingsState(
      deviceName: deviceName ?? this.deviceName,
      syncDirection: syncDirection ?? this.syncDirection,
      allowedPackages: allowedPackages ?? this.allowedPackages,
      allowAllApps: allowAllApps ?? this.allowAllApps,
      retentionPolicy: retentionPolicy ?? this.retentionPolicy,
      showSystemPopups: showSystemPopups ?? this.showSystemPopups,
      popupSoundEnabled: popupSoundEnabled ?? this.popupSoundEnabled,
      hideContentOnLockscreen:
          hideContentOnLockscreen ?? this.hideContentOnLockscreen,
      lowBatteryAlert: lowBatteryAlert ?? this.lowBatteryAlert,
      fullChargeAlert: fullChargeAlert ?? this.fullChargeAlert,
      offlineAlert: offlineAlert ?? this.offlineAlert,
      appLockEnabled: appLockEnabled ?? this.appLockEnabled,
      appLockTimeout: appLockTimeout ?? this.appLockTimeout,
      remotePeerMuted: remotePeerMuted ?? this.remotePeerMuted,
      themeMode: themeMode ?? this.themeMode,
      findDeviceRingtoneUri: clearFindDeviceRingtoneUri
          ? null
          : (findDeviceRingtoneUri ?? this.findDeviceRingtoneUri),
      findDeviceRingtoneTitle:
          findDeviceRingtoneTitle ?? this.findDeviceRingtoneTitle,
    );
  }
}

class SettingsRepository {
  static const String boxName = 'app_settings';

  static const String _kDeviceName = 'device_name';
  static const String _kSyncDirection = 'sync_direction';
  static const String _kAllowedPackages = 'allowed_packages';
  static const String _kAllowAllApps = 'allow_all_apps';
  static const String _kRetentionPolicy = 'retention_policy';
  static const String _kShowSystemPopups = 'show_system_popups';
  static const String _kPopupSoundEnabled = 'popup_sound_enabled';
  static const String _kHideContentOnLockscreen = 'hide_content_on_lockscreen';
  static const String _kLowBatteryAlert = 'low_battery_alert';
  static const String _kFullChargeAlert = 'full_charge_alert';
  static const String _kOfflineAlert = 'offline_alert';
  static const String _kAppLockEnabled = 'app_lock_enabled';
  static const String _kAppLockTimeout = 'app_lock_timeout';
  static const String _kRemotePeerMuted = 'remote_peer_muted';
  static const String _kThemeMode = 'theme_mode';
  static const String _kFindDeviceRingtoneUri = 'find_device_ringtone_uri';
  static const String _kFindDeviceRingtoneTitle = 'find_device_ringtone_title';

  // Pairing metadata keys (shared between UI and background isolate)
  static const String kPairId = 'pair_id';
  static const String kPairedAt = 'paired_at';
  static const String kMyDeviceId = 'my_device_id';
  static const String kRoomKeyCache = 'room_key_cache';
  static const String kPairCompleted = 'pair_completed';
  static const String _kLastNotifiedUpdateVersion = 'last_notified_update_version';

  Future<Box<dynamic>> _openBox() async {
    if (Hive.isBoxOpen(boxName)) {
      return Hive.box<dynamic>(boxName);
    }
    return Hive.openBox<dynamic>(boxName);
  }

  AppSettingsState loadSync() {
    if (!Hive.isBoxOpen(boxName)) {
      return AppSettingsState.defaults();
    }
    return _readFromBox(Hive.box<dynamic>(boxName));
  }

  Future<AppSettingsState> load() async {
    final box = await _openBox();
    return _readFromBox(box);
  }

  AppSettingsState _readFromBox(Box<dynamic> box) {
    final defaults = AppSettingsState.defaults();
    final rawDirection = box.get(_kSyncDirection) as String?;
    final direction = SyncDirection.values.firstWhere(
      (d) => d.name == rawDirection,
      orElse: () => defaults.syncDirection,
    );

    final rawRetention = box.get(_kRetentionPolicy) as String?;
    final retention = RetentionPolicy.values.firstWhere(
      (r) => r.name == rawRetention,
      orElse: () => defaults.retentionPolicy,
    );

    final rawTimeout = box.get(_kAppLockTimeout) as String?;
    final lockTimeout = AppLockTimeout.values.firstWhere(
      (t) => t.name == rawTimeout,
      orElse: () => defaults.appLockTimeout,
    );

    final rawThemeMode = box.get(_kThemeMode) as String?;
    final themeMode = AppThemeMode.values.firstWhere(
      (m) => m.name == rawThemeMode,
      orElse: () => defaults.themeMode,
    );

    final rawAllowed = box.get(_kAllowedPackages);
    final allowedPackages = rawAllowed is List
        ? rawAllowed.map((e) => e.toString()).toList(growable: false)
        : defaults.allowedPackages;

    return AppSettingsState(
      deviceName: (box.get(_kDeviceName) as String?)?.trim().isNotEmpty == true
          ? (box.get(_kDeviceName) as String).trim()
          : defaults.deviceName,
      syncDirection: direction,
      allowedPackages: allowedPackages,
      allowAllApps: box.get(_kAllowAllApps) as bool? ?? defaults.allowAllApps,
      retentionPolicy: retention,
      showSystemPopups:
          box.get(_kShowSystemPopups) as bool? ?? defaults.showSystemPopups,
      popupSoundEnabled:
          box.get(_kPopupSoundEnabled) as bool? ?? defaults.popupSoundEnabled,
      hideContentOnLockscreen: box.get(_kHideContentOnLockscreen) as bool? ??
          defaults.hideContentOnLockscreen,
      lowBatteryAlert:
          box.get(_kLowBatteryAlert) as bool? ?? defaults.lowBatteryAlert,
      fullChargeAlert:
          box.get(_kFullChargeAlert) as bool? ?? defaults.fullChargeAlert,
      offlineAlert: box.get(_kOfflineAlert) as bool? ?? defaults.offlineAlert,
      appLockEnabled:
          box.get(_kAppLockEnabled) as bool? ?? defaults.appLockEnabled,
      appLockTimeout: lockTimeout,
      remotePeerMuted:
          box.get(_kRemotePeerMuted) as bool? ?? defaults.remotePeerMuted,
      themeMode: themeMode,
      findDeviceRingtoneUri: box.get(_kFindDeviceRingtoneUri) as String?,
      findDeviceRingtoneTitle:
          (box.get(_kFindDeviceRingtoneTitle) as String?)?.trim().isNotEmpty ==
                  true
              ? (box.get(_kFindDeviceRingtoneTitle) as String).trim()
              : defaults.findDeviceRingtoneTitle,
    );
  }

  Future<void> save(AppSettingsState state) async {
    final box = await _openBox();
    await box.putAll({
      _kDeviceName: state.deviceName,
      _kSyncDirection: state.syncDirection.name,
      _kAllowedPackages: state.allowedPackages,
      _kAllowAllApps: state.allowAllApps,
      _kRetentionPolicy: state.retentionPolicy.name,
      _kShowSystemPopups: state.showSystemPopups,
      _kPopupSoundEnabled: state.popupSoundEnabled,
      _kHideContentOnLockscreen: state.hideContentOnLockscreen,
      _kLowBatteryAlert: state.lowBatteryAlert,
      _kFullChargeAlert: state.fullChargeAlert,
      _kOfflineAlert: state.offlineAlert,
      _kAppLockEnabled: state.appLockEnabled,
      _kAppLockTimeout: state.appLockTimeout.name,
      _kRemotePeerMuted: state.remotePeerMuted,
      _kThemeMode: state.themeMode.name,
      _kFindDeviceRingtoneUri: state.findDeviceRingtoneUri,
      _kFindDeviceRingtoneTitle: state.findDeviceRingtoneTitle,
    });
  }

  Future<void> savePairMetadata({
    required String pairId,
    required String myDeviceId,
    required DateTime pairedAt,
    bool isCompleted = true,
  }) async {
    final box = await _openBox();
    await box.putAll({
      kPairId: pairId,
      kMyDeviceId: myDeviceId,
      kPairedAt: pairedAt.toUtc().toIso8601String(),
      kPairCompleted: isCompleted,
    });
  }

  Future<void> setPairCompleted(bool completed) async {
    final box = await _openBox();
    await box.put(kPairCompleted, completed);
  }

  bool isPairCompletedSync() {
    if (!Hive.isBoxOpen(boxName)) return false;
    return Hive.box<dynamic>(boxName).get(kPairCompleted) as bool? ?? false;
  }

  Future<void> clearPairMetadata() async {
    final box = await _openBox();
    await box.deleteAll([kPairId, kPairedAt, kRoomKeyCache, kPairCompleted]);
  }

  String? getPairIdSync() {
    if (!Hive.isBoxOpen(boxName)) return null;
    final val = Hive.box<dynamic>(boxName).get(kPairId) as String?;
    return (val != null && val.isNotEmpty) ? val : null;
  }

  DateTime? getPairedAtSync() {
    if (!Hive.isBoxOpen(boxName)) return null;
    final raw = Hive.box<dynamic>(boxName).get(kPairedAt) as String?;
    return raw != null ? DateTime.tryParse(raw)?.toLocal() : null;
  }

  String? getMyDeviceIdSync() {
    if (!Hive.isBoxOpen(boxName)) return null;
    final val = Hive.box<dynamic>(boxName).get(kMyDeviceId) as String?;
    return (val != null && val.isNotEmpty) ? val : null;
  }

  Future<void> setRoomKeyCache(String? keyBase64) async {
    final box = await _openBox();
    if (keyBase64 == null) {
      await box.delete(kRoomKeyCache);
    } else {
      await box.put(kRoomKeyCache, keyBase64);
    }
  }

  Future<String?> getPairId() async {
    final box = await _openBox();
    final val = box.get(kPairId) as String?;
    return (val != null && val.isNotEmpty) ? val : null;
  }

  Future<void> setDeviceName(String value) async {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return;
    final box = await _openBox();
    await box.put(_kDeviceName, trimmed);
  }

  Future<String?> getLastNotifiedUpdateVersion() async {
    final box = await _openBox();
    final val = box.get(_kLastNotifiedUpdateVersion) as String?;
    return (val != null && val.trim().isNotEmpty) ? val.trim() : null;
  }

  Future<void> setLastNotifiedUpdateVersion(String version) async {
    final box = await _openBox();
    await box.put(_kLastNotifiedUpdateVersion, version.trim());
  }
}

class SettingsController extends StateNotifier<AppSettingsState> {
  SettingsController(this._repository) : super(_repository.loadSync()) {
    _hydrate();
  }

  final SettingsRepository _repository;

  Future<void> _hydrate() async {
    final loaded = await _repository.load();
    if (mounted) {
      state = loaded;
    }
  }

  Future<void> _update(AppSettingsState next) async {
    state = next;
    await _repository.save(next);
    try {
      FlutterBackgroundService().invoke('settingsUpdated', next.toMap());
    } catch (_) {
      // Safe fallback when background service is unavailable or in widget tests.
    }
  }

  Future<void> setDeviceName(String value) async {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return;
    await _update(state.copyWith(deviceName: trimmed));
  }

  Future<void> setSyncDirection(SyncDirection direction) async {
    await _update(state.copyWith(syncDirection: direction));
  }

  Future<void> togglePackage(String packageName, bool enabled) async {
    final current = Set<String>.from(state.allowedPackages);
    if (enabled) {
      current.add(packageName);
    } else {
      current.remove(packageName);
    }
    await _update(state.copyWith(allowedPackages: current.toList()));
  }

  Future<void> setAllowedPackages(List<String> packages) async {
    await _update(state.copyWith(allowedPackages: packages.toSet().toList()));
  }

  Future<void> setAllowAllApps(bool allowAll) async {
    await _update(state.copyWith(allowAllApps: allowAll));
  }

  Future<void> setRetentionPolicy(RetentionPolicy policy) async {
    await _update(state.copyWith(retentionPolicy: policy));
  }

  Future<void> setShowSystemPopups(bool enabled) async {
    await _update(state.copyWith(showSystemPopups: enabled));
  }

  Future<void> setPopupSound(bool enabled) async {
    await _update(state.copyWith(popupSoundEnabled: enabled));
  }

  Future<void> setHideContentOnLockscreen(bool hide) async {
    await _update(state.copyWith(hideContentOnLockscreen: hide));
  }

  Future<void> setLowBatteryAlert(bool enabled) async {
    await _update(state.copyWith(lowBatteryAlert: enabled));
  }

  Future<void> setFullChargeAlert(bool enabled) async {
    await _update(state.copyWith(fullChargeAlert: enabled));
  }

  Future<void> setOfflineAlert(bool enabled) async {
    await _update(state.copyWith(offlineAlert: enabled));
  }

  Future<void> setAppLockEnabled(bool enabled) async {
    await _update(state.copyWith(appLockEnabled: enabled));
  }

  Future<void> setAppLockTimeout(AppLockTimeout timeout) async {
    await _update(state.copyWith(appLockTimeout: timeout));
  }

  Future<void> setRemotePeerMuted(bool muted) async {
    await _update(state.copyWith(remotePeerMuted: muted));
  }

  Future<void> setThemeMode(AppThemeMode mode) async {
    await _update(state.copyWith(themeMode: mode));
  }

  Future<void> setFindDeviceRingtone({
    String? uri,
    required String title,
  }) async {
    final cleanTitle = title.trim().isEmpty ? 'Default Alarm' : title.trim();
    final cleanUri = (uri != null && uri.trim().isNotEmpty) ? uri.trim() : null;
    await _update(
      state.copyWith(
        findDeviceRingtoneUri: cleanUri,
        clearFindDeviceRingtoneUri: cleanUri == null,
        findDeviceRingtoneTitle: cleanTitle,
      ),
    );
  }
}
