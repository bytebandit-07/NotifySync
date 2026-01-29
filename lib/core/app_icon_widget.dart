import 'package:device_apps/device_apps.dart';
import 'package:flutter/material.dart';

class AppIconWidget extends StatefulWidget {
  final String packageName;
  
  const AppIconWidget({super.key, required this.packageName});

  @override
  State<AppIconWidget> createState() => _AppIconWidgetState();
}

class _AppIconWidgetState extends State<AppIconWidget> {
  Application? _app;

  @override
  void initState() {
    super.initState();
    _fetchAppIcon();
  }

  // 🦇 FIX: Jab List scroll ho ya naya data aaye, to Icon update karo
  @override
  void didUpdateWidget(AppIconWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.packageName != widget.packageName) {
      // Agar package name badal gaya hai, to naya icon mangwao
      _app = null; // Purana clear karo
      _fetchAppIcon();
    }
  }

  Future<void> _fetchAppIcon() async {
    try {
      Application? app = await DeviceApps.getApp(widget.packageName, true);
      if (mounted) {
        setState(() {
          _app = app;
        });
      }
    } catch (e) {
      // Ignore
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_app is ApplicationWithIcon) {
      return CircleAvatar(
        backgroundColor: Colors.transparent,
        backgroundImage: MemoryImage((_app as ApplicationWithIcon).icon),
      );
    }
    
    // Default / Loading State
    return const CircleAvatar(
      backgroundColor: Colors.transparent,
      child: Icon(Icons.notifications, color: Colors.white),
    );
  }
}