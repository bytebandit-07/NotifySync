enum SyncDirection {
  bothWays,
  sendOnly,
  receiveOnly,
  paused,
}

extension SyncDirectionX on SyncDirection {
  bool get canSend =>
      this == SyncDirection.bothWays || this == SyncDirection.sendOnly;

  bool get canReceive =>
      this == SyncDirection.bothWays || this == SyncDirection.receiveOnly;

  String get label {
    switch (this) {
      case SyncDirection.bothWays:
        return 'Both Ways';
      case SyncDirection.sendOnly:
        return 'Send Only';
      case SyncDirection.receiveOnly:
        return 'Receive Only';
      case SyncDirection.paused:
        return 'Paused';
    }
  }
}

enum RetentionPolicy {
  hours24,
  days3,
  days7,
  days30,
  manualOnly,
}

extension RetentionPolicyX on RetentionPolicy {
  Duration? get duration {
    switch (this) {
      case RetentionPolicy.hours24:
        return const Duration(hours: 24);
      case RetentionPolicy.days3:
        return const Duration(days: 3);
      case RetentionPolicy.days7:
        return const Duration(days: 7);
      case RetentionPolicy.days30:
        return const Duration(days: 30);
      case RetentionPolicy.manualOnly:
        return null;
    }
  }

  String get label {
    switch (this) {
      case RetentionPolicy.hours24:
        return '24 Hours';
      case RetentionPolicy.days3:
        return '3 Days';
      case RetentionPolicy.days7:
        return '7 Days';
      case RetentionPolicy.days30:
        return '30 Days';
      case RetentionPolicy.manualOnly:
        return 'Manual Only';
    }
  }
}

enum AppLockTimeout {
  immediately,
  seconds30,
  minutes1,
  minutes5,
  minutes15,
}

extension AppLockTimeoutX on AppLockTimeout {
  Duration get duration {
    switch (this) {
      case AppLockTimeout.immediately:
        return Duration.zero;
      case AppLockTimeout.seconds30:
        return const Duration(seconds: 30);
      case AppLockTimeout.minutes1:
        return const Duration(minutes: 1);
      case AppLockTimeout.minutes5:
        return const Duration(minutes: 5);
      case AppLockTimeout.minutes15:
        return const Duration(minutes: 15);
    }
  }

  String get label {
    switch (this) {
      case AppLockTimeout.immediately:
        return 'Immediately';
      case AppLockTimeout.seconds30:
        return 'After 30 seconds';
      case AppLockTimeout.minutes1:
        return 'After 1 minute';
      case AppLockTimeout.minutes5:
        return 'After 5 minutes';
      case AppLockTimeout.minutes15:
        return 'After 15 minutes';
    }
  }
}

enum AppThemeMode {
  dark,
  light,
  system,
}

extension AppThemeModeX on AppThemeMode {
  String get label {
    switch (this) {
      case AppThemeMode.dark:
        return 'Dark';
      case AppThemeMode.light:
        return 'Light';
      case AppThemeMode.system:
        return 'System';
    }
  }
}
