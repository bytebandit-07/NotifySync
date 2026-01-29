import 'package:device_apps/device_apps.dart';
import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:hive_flutter/hive_flutter.dart';

class AppSelectionScreen extends StatefulWidget {
  const AppSelectionScreen({super.key});

  @override
  State<AppSelectionScreen> createState() => _AppSelectionScreenState();
}

class _AppSelectionScreenState extends State<AppSelectionScreen> {
  // 🦇 Data Variables
  List<String> _allowedPackages = [];
  Box? _settingsBox;
  
  // 🦇 Full List vs Filtered List
  List<Application> _allApps = [];      // Asli list (Source)
  List<Application> _filteredApps = []; // Dikhane wali list (Result)
  
  bool _isLoading = true;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _initData();
  }

  Future<void> _initData() async {
    _settingsBox = await Hive.openBox('app_settings');
    _allowedPackages = _settingsBox?.get('allowed_apps', defaultValue: <String>[]).cast<String>() ?? [];

    final apps = await DeviceApps.getInstalledApplications(
      includeAppIcons: true,
      includeSystemApps: true, 
      onlyAppsWithLaunchIntent: true,
    );
    
    apps.sort((a, b) => a.appName.toLowerCase().compareTo(b.appName.toLowerCase()));

    setState(() {
      _allApps = apps;
      _filteredApps = apps; // Shuru mein sab dikhao
      _isLoading = false;
    });
  }

  // 🦇 Search Logic
  void _runFilter(String keyword) {
    List<Application> results = [];
    if (keyword.isEmpty) {
      results = _allApps; // Agar search khali hai, to sab dikhao
    } else {
      results = _allApps
          .where((app) => app.appName.toLowerCase().contains(keyword.toLowerCase()))
          .toList();
    }

    setState(() {
      _filteredApps = results;
    });
  }

  void _toggleApp(String packageName, bool isEnabled) {
    setState(() {
      if (isEnabled) {
        if (!_allowedPackages.contains(packageName)) {
          _allowedPackages.add(packageName);
        }
      } else {
        _allowedPackages.remove(packageName);
      }
      _settingsBox?.put('allowed_apps', _allowedPackages);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("TARGET SELECTION"),
        backgroundColor: Colors.black,
      ),
      body: Column(
        children: [
          // 🦇 SEARCH BAR
          Container(
            padding: const EdgeInsets.all(12),
            color: Colors.black, // Dark Background
            child: TextField(
              controller: _searchController,
              onChanged: (value) => _runFilter(value),
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: "Search apps (e.g. WhatsApp)...",
                hintStyle: TextStyle(color: Colors.grey[600]),
                prefixIcon: const Icon(Icons.search, color: Color(0xFF2979FF)),
                suffixIcon: _searchController.text.isNotEmpty 
                  ? IconButton(
                      icon: const Icon(Icons.clear, color: Colors.grey),
                      onPressed: () {
                        _searchController.clear();
                        _runFilter(''); // Clear search
                      },
                    )
                  : null,
                filled: true,
                fillColor: const Color(0xFF1E1E1E),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
              ),
            ),
          ),

          // 🦇 SUMMARY & LOADING
          if (_isLoading)
            const Expanded(child: Center(child: CircularProgressIndicator()))
          else 
            Expanded(
              child: Column(
                children: [
                  // Count Bar
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    color: Colors.grey[900],
                    child: Text(
                      "Showing ${_filteredApps.length} apps",
                      style: const TextStyle(color: Colors.grey, fontSize: 12),
                      textAlign: TextAlign.center,
                    ),
                  ),

                  // The List
                  Expanded(
                    child: ListView.builder(
                      itemCount: _filteredApps.length,
                      itemBuilder: (context, index) {
                        ApplicationWithIcon app = _filteredApps[index] as ApplicationWithIcon;
                        final bool isAllowed = _allowedPackages.contains(app.packageName);
                    
                        return SwitchListTile(
                          activeColor: const Color(0xFF2979FF),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                          secondary: CircleAvatar(
                            backgroundImage: MemoryImage(app.icon),
                            backgroundColor: Colors.transparent,
                          ),
                          title: Text(app.appName, style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
                          subtitle: Text(app.packageName, style: TextStyle(fontSize: 10, color: Colors.grey[600])),
                          value: isAllowed,
                          onChanged: (val) => _toggleApp(app.packageName, val),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}