import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:notification_listener_service/notification_listener_service.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firestore_service.dart'; 

Future<void> initializeService() async {
  final service = FlutterBackgroundService();

  const AndroidNotificationChannel channel = AndroidNotificationChannel(
    'batman_sync_service', 
    'Notify Sync Service',
    description: 'Background Monitor',
    importance: Importance.low, 
  );

  final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  await flutterLocalNotificationsPlugin
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>()
      ?.createNotificationChannel(channel);

  await service.configure(
    androidConfiguration: AndroidConfiguration(
      onStart: onStart,
      autoStart: false, 
      isForegroundMode: true,
      notificationChannelId: 'batman_sync_service', 
      initialNotificationTitle: 'Notify Sync Active',
      initialNotificationContent: 'Monitoring targets...',
      foregroundServiceNotificationId: 888,
    ),
    iosConfiguration: IosConfiguration(),
  );
}

@pragma('vm:entry-point')
void onStart(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();
  
  await Hive.initFlutter();
  
  try {
    await Firebase.initializeApp();
  } catch (e) {
    // Ignore
  }

  final FirestoreService firestoreService = FirestoreService();

  NotificationListenerService.notificationsStream.listen((event) async {
    if (event.title == null || event.packageName == null) return;
    
    // 🦇 LOGIC: Open Box -> Check Duplicate -> Save -> Close Box
    try {
      var box = await Hive.openBox('notifications');
      
      List<dynamic> currentLogs = box.get('logs', defaultValue: []);
      
      // Gatekeeper: Check for duplicates
      if (currentLogs.isNotEmpty) {
        final lastLog = currentLogs.first;
        if (lastLog['title'] == event.title && 
            lastLog['content'] == event.content && 
            lastLog['packageName'] == event.packageName) {
          
          await box.close(); // Close immediately
          return; // Skip duplicate
        }
      }

      print("🦇 New Catch: ${event.title}");

      // Cloud Upload
      try {
        await firestoreService.uploadNotification(event);
      } catch (e) {
        print("Cloud Error: $e");
      }
      
      Map<String, dynamic> newLog = {
        'title': event.title ?? "Unknown",
        'content': event.content ?? "...",
        'packageName': event.packageName,
        'time': DateTime.now().toString(),
      };

      List<dynamic> updatedLogs = List.from(currentLogs);
      updatedLogs.insert(0, newLog);
      
      await box.put('logs', updatedLogs);
      await box.close(); // 🦇 CRITICAL: Release File Lock
      
      service.invoke('update'); // Signal UI

    } catch (e) {
      print("⚠️ Service Error: $e");
    }
  });

  service.on('stopService').listen((event) {
    service.stopSelf();
  });
}