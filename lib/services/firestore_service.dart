import 'dart:developer';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:notification_listener_service/notification_event.dart';

class FirestoreService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  Future<void> uploadNotification(ServiceNotificationEvent event) async {
    final user = _auth.currentUser;

    if (user == null) {
      log("🛑 Upload Failed: User not logged in.");
      return;
    }

    try {
      await _db
          .collection('users')
          .doc(user.uid)
          .collection('notifications')
          .add({
        'title': event.title ?? "Unknown",
        'content': event.content ?? "No Content",
        'packageName': event.packageName ?? "unknown.app",
        'timestamp': FieldValue.serverTimestamp(),
        'isRead': false,
        'deviceId': "Mobile-1", 
      });
      log("✅ Uploaded: ${event.title}");
    } catch (e) {
      log("🔥 Error: $e");
    }
  }
}