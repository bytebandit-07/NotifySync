import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:notify_sync/models/pair_models.dart';
import 'package:notify_sync/models/synced_notification.dart';
import 'package:notify_sync/services/app_lock_service.dart';
import 'package:notify_sync/services/crypto_service.dart';
import 'package:notify_sync/services/native_device_bridge.dart';
import 'package:notify_sync/services/pairing_service.dart';
import 'package:notify_sync/services/settings_repository.dart';
import 'package:notify_sync/services/sync_engine.dart';
import 'package:notify_sync/services/telemetry_service.dart';
import 'package:notify_sync/services/update_service.dart';

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  return SettingsRepository();
});

final appSettingsProvider =
    StateNotifierProvider<SettingsController, AppSettingsState>((ref) {
  final repo = ref.watch(settingsRepositoryProvider);
  return SettingsController(repo);
});

final nativeDeviceBridgeProvider = Provider<NativeDeviceBridge>((ref) {
  return const NativeDeviceBridge();
});

final cryptoServiceProvider = Provider<CryptoService>((ref) {
  return CryptoService();
});

final pairingServiceProvider = Provider<PairingService>((ref) {
  final service = PairingService(
    cryptoService: ref.watch(cryptoServiceProvider),
    settingsRepository: ref.watch(settingsRepositoryProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

final syncEngineProvider = Provider<SyncEngine>((ref) {
  final engine = SyncEngine(
    cryptoService: ref.watch(cryptoServiceProvider),
    settingsRepository: ref.watch(settingsRepositoryProvider),
  );
  ref.onDispose(engine.dispose);
  return engine;
});

final telemetryServiceProvider = Provider<TelemetryService>((ref) {
  final service = TelemetryService(
    bridge: ref.watch(nativeDeviceBridgeProvider),
    cryptoService: ref.watch(cryptoServiceProvider),
    settingsRepository: ref.watch(settingsRepositoryProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

final appLockServiceProvider = Provider<AppLockService>((ref) {
  return AppLockService();
});

final updateServiceProvider = Provider<UpdateService>((ref) {
  return const UpdateService();
});

final pairSessionProvider = StreamProvider<PairSession?>((ref) {
  return ref.watch(pairingServiceProvider).watchPairSession();
});

final peerDeviceProvider = StreamProvider<PairedDeviceInfo?>((ref) {
  final sessionAsync = ref.watch(pairSessionProvider);
  if (sessionAsync.valueOrNull == null) {
    return Stream<PairedDeviceInfo?>.value(null);
  }
  return ref.watch(pairingServiceProvider).watchPeerDevice();
});

final notificationFeedProvider = StreamProvider<List<SyncedNotification>>((ref) {
  return ref.watch(syncEngineProvider).watchNotifications();
});

final serviceRunningProvider = StateProvider<bool>((ref) => false);
