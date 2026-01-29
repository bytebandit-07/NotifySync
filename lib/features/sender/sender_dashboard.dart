import 'dart:async';
import 'dart:developer';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:notification_listener_service/notification_listener_service.dart';
import 'package:permission_handler/permission_handler.dart'; 
import 'package:auto_start_flutter/auto_start_flutter.dart';
import 'package:flutter_background_service/flutter_background_service.dart';

import 'app_selection_screen.dart'; 
import '../../services/firestore_service.dart'; 
import '../../services/auth_service.dart';
import '../onboarding/role_selection_screen.dart';
import '../../core/app_icon_widget.dart'; // Ensure path is correct

class SenderDashboard extends StatefulWidget {
  const SenderDashboard({super.key});

  @override
  State<SenderDashboard> createState() => _SenderDashboardState();
}

class _SenderDashboardState extends State<SenderDashboard> with WidgetsBindingObserver {
  List<Map<dynamic, dynamic>> _log = [];
  bool _isServiceRunning = false;
  List<String> _allowedPackages = [];
  Box? _settingsBox;
  
  Timer? _refreshTimer;
  final AuthService _authService = AuthService(); 
  User? _currentUser;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initAll(); 
    
    // Heartbeat: Check Hive every 2 seconds
    _refreshTimer = Timer.periodic(const Duration(seconds: 2), (timer) {
      if (mounted) _loadLogsFromHive(silent: true);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      log("🦇 App Resumed: Syncing...");
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) {
          _loadLogsFromHive();
          _checkServiceStatus();
        }
      });
    }
  }

  Future<void> _initAll() async {
    _checkUserStatus();
    _settingsBox = await Hive.openBox('app_settings');
    await _loadSettings();
    _loadLogsFromHive(); 
    await _requestBatteryExemption();
    await _initAutoStart();

    FlutterBackgroundService().on('update').listen((event) {
       if (mounted) _loadLogsFromHive(); 
    });
    _checkServiceStatus();
  }

  Future<void> _loadLogsFromHive({bool silent = false}) async {
    try {
      // Force Fresh Read (Lock Fix)
      if (Hive.isBoxOpen('notifications')) {
        await Hive.box('notifications').close();
      }
      var notificationsBox = await Hive.openBox('notifications');
      final savedLogs = notificationsBox.get('logs', defaultValue: []);
      
      if (mounted) {
        // Sirf tab update karo agar data actual mein change hua ho
        // Ya agar list empty thi
        bool hasChanges = savedLogs.length != _log.length;
        // Deep check ki zaroorat nahi kyunke length usually badh jati hai naye message se
        
        if (hasChanges || (!silent && _log.isEmpty)) {
          setState(() {
            _log = List<Map<dynamic, dynamic>>.from(savedLogs);
          });
        }
      }
    } catch (e) {
      if (!silent) log("⚠️ Load Error: $e");
    }
  }

  Future<void> _handleRefresh() async {
    await _loadLogsFromHive();
    await Future.delayed(const Duration(milliseconds: 500)); 
  }

  Future<void> _checkServiceStatus() async {
    final service = FlutterBackgroundService();
    bool isRunning = await service.isRunning();
    if (mounted) setState(() => _isServiceRunning = isRunning);
  }

  Future<void> _requestBatteryExemption() async {
    var status = await Permission.ignoreBatteryOptimizations.status;
    if (!status.isGranted) {
      await Permission.ignoreBatteryOptimizations.request();
    }
  }

  Future<void> _initAutoStart() async {
    try {
      bool? isAvailable = await isAutoStartAvailable;
      if (isAvailable == true) {
        bool askedBefore = _settingsBox?.get('asked_autostart', defaultValue: false) ?? false;
        if (!askedBefore) {
          if (mounted) {
             _settingsBox?.put('asked_autostart', true);
          }
        }
      }
    } catch (e) {
      log("Auto Start Error: $e");
    }
  }

  void _checkUserStatus() {
    setState(() => _currentUser = FirebaseAuth.instance.currentUser);
  }

  Future<void> _loadSettings() async {
    _allowedPackages = _settingsBox?.get('allowed_apps', defaultValue: <String>[]).cast<String>() ?? [];
    if (mounted) setState(() {});
  }

  Future<void> _triggerLogin() async {
    final user = await _authService.signInWithGoogle();
    if (user != null) _checkUserStatus();
  }

  Future<void> _triggerLogout() async {
    await _authService.signOut();
    _checkUserStatus();
  }

  Future<void> _startSystem() async {
    final bool hasPermission = await NotificationListenerService.isPermissionGranted();
    if (!hasPermission) {
      await NotificationListenerService.requestPermission();
      return;
    }
    await _settingsBox?.put('is_system_active', true);
    final service = FlutterBackgroundService();
    if (!await service.isRunning()) service.startService();
    setState(() => _isServiceRunning = true);
  }

  Future<void> _stopSystem() async {
    final service = FlutterBackgroundService();
    service.invoke("stopService");
    await _settingsBox?.put('is_system_active', false);
    setState(() => _isServiceRunning = false);
  }

  void _handleBackNavigation() {
    Navigator.pushReplacement(
      context, 
      MaterialPageRoute(builder: (context) => const RoleSelectionScreen())
    );
  }

  @override
  Widget build(BuildContext context) {
    bool isSyncEnabled = _currentUser != null;

    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) {
        if (didPop) return;
        _handleBackNavigation();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text("SENDER MODE"),
          backgroundColor: Colors.black,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: _handleBackNavigation,
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.delete_sweep, color: Colors.redAccent),
              onPressed: () {
                setState(() { _log.clear(); });
                 Hive.openBox('notifications').then((box) {
                   box.delete('logs');
                   box.close(); 
                 });
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Records Destroyed 🗑️")));
              },
            ),
            isSyncEnabled
              ? IconButton(icon: const Icon(Icons.cloud_done, color: Colors.green), onPressed: _triggerLogout)
              : IconButton(icon: const Icon(Icons.cloud_off, color: Colors.grey), onPressed: _triggerLogin),
            IconButton(
              onPressed: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (context) => const AppSelectionScreen()));
                _loadSettings(); 
              },
              icon: const Icon(Icons.apps, color: Color(0xFF2979FF)),
            ),
          ],
        ),
        body: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              color: _isServiceRunning ? const Color(0xFF2979FF).withOpacity(0.1) : Colors.red.withOpacity(0.1),
              child: Row(
                children: [
                  Icon(_isServiceRunning ? Icons.radar : Icons.radar_outlined, color: _isServiceRunning ? const Color(0xFF2979FF) : Colors.red),
                  const Gap(12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_isServiceRunning ? "SYSTEM ACTIVE" : "SYSTEM PAUSED", style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
                      Text(isSyncEnabled ? "Cloud Sync: ON ☁️" : "Local Mode Only 🏠", style: TextStyle(fontSize: 12, color: isSyncEnabled ? Colors.greenAccent : Colors.orangeAccent)),
                    ],
                  ),
                  const Spacer(),
                  Switch(
                    value: _isServiceRunning,
                    activeColor: const Color(0xFF2979FF),
                    onChanged: (val) => val ? _startSystem() : _stopSystem(),
                  ),
                ],
              ),
            ),
            
            Expanded(
              child: RefreshIndicator(
                onRefresh: _handleRefresh,
                color: const Color(0xFF2979FF),
                backgroundColor: Colors.black,
                child: _log.isEmpty 
                  ? SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      child: SizedBox(
                        height: 500,
                        child: Center(child: Text("Waiting for signals...\n(Auto-Sync Active)", textAlign: TextAlign.center, style: TextStyle(color: Colors.grey[600]))),
                      ),
                    )
                  : ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: _log.length,
                    itemBuilder: (context, index) {
                      final item = _log[index];
                      // 🦇 CORRECT: Passing Package Name
                      final packageName = item['packageName'];
                      
                      return Container(
                        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E1E1E),
                          borderRadius: BorderRadius.circular(8),
                          border: Border(left: BorderSide(color: isSyncEnabled ? Colors.green : Colors.grey, width: 3)),
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          
                          // 🦇 ICON FIX: Ab widget khud update karega jab package change hoga
                          leading: packageName != null 
                            ? AppIconWidget(packageName: packageName)
                            : const Icon(Icons.notifications, color: Colors.white),
                          
                          title: Text(item['title'] ?? "Unknown", style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(item['content'] ?? "...", maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.grey)),
                              const Gap(4),
                              Text(item['packageName'] ?? "", style: TextStyle(fontSize: 10, color: Colors.blue[200])),
                            ],
                          ),
                          trailing: isSyncEnabled 
                            ? const Icon(Icons.cloud_upload, size: 16, color: Colors.green) 
                            : const Icon(Icons.sd_storage, size: 16, color: Colors.grey), 
                        ),
                      );
                    },
                  ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}