class SyncedNotification {
  const SyncedNotification({
    required this.id,
    required this.senderDeviceId,
    required this.senderDeviceName,
    required this.packageName,
    required this.appName,
    required this.title,
    required this.content,
    required this.timestamp,
    required this.isIncoming,
    this.isRead = false,
    this.isDismissed = false,
  });

  final String id;
  final String senderDeviceId;
  final String senderDeviceName;
  final String packageName;
  final String appName;
  final String title;
  final String content;
  final DateTime timestamp;
  final bool isIncoming;
  final bool isRead;
  final bool isDismissed;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'senderDeviceId': senderDeviceId,
      'senderDeviceName': senderDeviceName,
      'packageName': packageName,
      'appName': appName,
      'title': title,
      'content': content,
      'timestamp': timestamp.toUtc().toIso8601String(),
      'isIncoming': isIncoming,
      'isRead': isRead,
      'isDismissed': isDismissed,
    };
  }

  factory SyncedNotification.fromMap(Map<String, dynamic> map) {
    DateTime parsedTime;
    final rawTime = map['timestamp'];
    if (rawTime is DateTime) {
      parsedTime = rawTime.toLocal();
    } else if (rawTime is int) {
      parsedTime =
          DateTime.fromMillisecondsSinceEpoch(rawTime, isUtc: true).toLocal();
    } else if (rawTime is String) {
      parsedTime = DateTime.tryParse(rawTime)?.toLocal() ?? DateTime.now();
    } else {
      parsedTime = DateTime.now();
    }

    return SyncedNotification(
      id: map['id'] as String? ?? '',
      senderDeviceId: map['senderDeviceId'] as String? ?? '',
      senderDeviceName: map['senderDeviceName'] as String? ?? 'Unknown Device',
      packageName: map['packageName'] as String? ?? '',
      appName: map['appName'] as String? ?? map['packageName'] as String? ?? 'App',
      title: map['title'] as String? ?? '',
      content: map['content'] as String? ?? '',
      timestamp: parsedTime,
      isIncoming: map['isIncoming'] as bool? ?? false,
      isRead: map['isRead'] as bool? ?? false,
      isDismissed: map['isDismissed'] as bool? ?? false,
    );
  }

  SyncedNotification copyWith({
    String? id,
    String? senderDeviceId,
    String? senderDeviceName,
    String? packageName,
    String? appName,
    String? title,
    String? content,
    DateTime? timestamp,
    bool? isIncoming,
    bool? isRead,
    bool? isDismissed,
  }) {
    return SyncedNotification(
      id: id ?? this.id,
      senderDeviceId: senderDeviceId ?? this.senderDeviceId,
      senderDeviceName: senderDeviceName ?? this.senderDeviceName,
      packageName: packageName ?? this.packageName,
      appName: appName ?? this.appName,
      title: title ?? this.title,
      content: content ?? this.content,
      timestamp: timestamp ?? this.timestamp,
      isIncoming: isIncoming ?? this.isIncoming,
      isRead: isRead ?? this.isRead,
      isDismissed: isDismissed ?? this.isDismissed,
    );
  }
}
