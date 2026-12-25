import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:notify_sync/core/app_icon_widget.dart';
import 'package:notify_sync/core/theme/app_theme.dart';
import 'package:notify_sync/models/pair_models.dart';
import 'package:notify_sync/services/app_providers.dart';

class _AppPreset {
  final String label;
  final List<String> packages;

  const _AppPreset(this.label, this.packages);
}

const List<_AppPreset> _presets = [
  _AppPreset('WhatsApp', ['com.whatsapp', 'com.whatsapp.w4b']),
  _AppPreset('SMS / Messages', [
    'com.google.android.apps.messaging',
    'com.samsung.android.messaging',
    'com.android.mms',
    'com.huawei.message',
  ]),
  _AppPreset('Phone / Calls', [
    'com.google.android.dialer',
    'com.samsung.android.dialer',
    'com.samsung.android.incallui',
    'com.android.incallui',
    'com.android.dialer',
    'com.huawei.contacts',
  ]),
  _AppPreset('Instagram', ['com.instagram.android']),
  _AppPreset('Telegram', ['org.telegram.messenger', 'org.telegram.plus']),
  _AppPreset('Gmail', ['com.google.android.gm']),
];

class AppSelectionScreen extends ConsumerStatefulWidget {
  const AppSelectionScreen({super.key});

  @override
  ConsumerState<AppSelectionScreen> createState() => _AppSelectionScreenState();
}

class _AppSelectionScreenState extends ConsumerState<AppSelectionScreen> {
  final TextEditingController _searchController = TextEditingController();
  List<InstalledAppInfo> _apps = const [];
  bool _loading = true;
  String? _error;
  String _query = '';
  bool _showSystemApps = false;

  @override
  void initState() {
    super.initState();
    _loadApps();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadApps() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final apps = await ref
          .read(nativeDeviceBridgeProvider)
          .getInstalledApps(includeSystem: true);
      final sorted = [...apps]
        ..sort((a, b) => a.appName.toLowerCase().compareTo(b.appName.toLowerCase()));
      if (!mounted) return;
      setState(() {
        _apps = sorted;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load installed apps: $e';
        _loading = false;
      });
    }
  }

  bool _isPresetActive(_AppPreset preset, Set<String> allowedSet) {
    final installedMatches = _apps
        .map((a) => a.packageName)
        .where((pkg) => preset.packages.contains(pkg))
        .toList();
    final target = installedMatches.isNotEmpty ? installedMatches : preset.packages;
    return target.any(allowedSet.contains);
  }

  Future<void> _togglePreset(_AppPreset preset) async {
    final settings = ref.read(appSettingsProvider);
    final controller = ref.read(appSettingsProvider.notifier);
    final next = settings.allowedPackages.toSet();
    final installedMatches = _apps
        .map((a) => a.packageName)
        .where((pkg) => preset.packages.contains(pkg))
        .toList();
    final target = installedMatches.isNotEmpty ? installedMatches : preset.packages;

    if (target.any(next.contains)) {
      next.removeAll(target);
    } else {
      next.addAll(target);
    }

    if (settings.allowAllApps) {
      await controller.setAllowAllApps(false);
    }
    await controller.setAllowedPackages(next.toList()..sort());
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final controller = ref.read(appSettingsProvider.notifier);
    final allowedSet = settings.allowedPackages.toSet();
    final q = _query.trim().toLowerCase();

    final filtered = _apps.where((app) {
      if (!_showSystemApps && app.isSystemApp && !allowedSet.contains(app.packageName)) {
        return false;
      }
      if (q.isEmpty) return true;
      return app.appName.toLowerCase().contains(q) ||
          app.packageName.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Synced Apps'),
        actions: [
          IconButton(
            tooltip: 'Reload Apps',
            onPressed: _loadApps,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          // Allow All Master Switch
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Card(
              child: SwitchListTile(
                value: settings.allowAllApps,
                onChanged: (value) => controller.setAllowAllApps(value),
                secondary: const Icon(
                  Icons.apps_rounded,
                  color: AppTheme.electricBlue,
                ),
                title: const Text(
                  'Allow All Apps',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  settings.allowAllApps
                      ? 'Notifications from all apps will be synced'
                      : '${allowedSet.length} app${allowedSet.length == 1 ? '' : 's'} selected',
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
          ),

          // Quick Presets
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _presets.length,
              separatorBuilder: (_, _) => const Gap(8),
              itemBuilder: (context, index) {
                final preset = _presets[index];
                final active =
                    !settings.allowAllApps && _isPresetActive(preset, allowedSet);
                return FilterChip(
                  label: Text(preset.label),
                  selected: active,
                  onSelected: (_) => _togglePreset(preset),
                );
              },
            ),
          ),
          const Gap(12),

          // Search bar + System apps toggle
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: 'Search apps...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _query.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                            )
                          : null,
                    ),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
                const Gap(8),
                FilterChip(
                  label: const Text('System'),
                  selected: _showSystemApps,
                  onSelected: (v) => setState(() => _showSystemApps = v),
                ),
              ],
            ),
          ),
          const Gap(8),

          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                              const Gap(12),
                              OutlinedButton.icon(
                                onPressed: _loadApps,
                                icon: const Icon(Icons.refresh_rounded),
                                label: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : filtered.isEmpty
                        ? const Center(
                            child: Text(
                              'No matching apps found',
                              style: TextStyle(color: AppTheme.textSecondary),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) => const Divider(indent: 68),
                            itemBuilder: (context, index) {
                              final app = filtered[index];
                              final selected = allowedSet.contains(app.packageName);
                              return SwitchListTile(
                                secondary: AppIconWidget(
                                  packageName: app.packageName,
                                  size: 40,
                                ),
                                title: Text(
                                  app.appName,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Text(
                                  app.packageName,
                                  style: const TextStyle(
                                    color: AppTheme.textSecondary,
                                    fontSize: 11,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                value: settings.allowAllApps ? true : selected,
                                onChanged: settings.allowAllApps
                                    ? null
                                    : (value) => controller.togglePackage(
                                          app.packageName,
                                          value,
                                        ),
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }
}
