import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:notify_sync/core/app_icon_widget.dart';
import 'package:notify_sync/core/theme/app_theme.dart';
import 'package:notify_sync/core/widgets/bento_card.dart';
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
      final sorted = [...apps]..sort(
          (a, b) => a.appName.toLowerCase().compareTo(b.appName.toLowerCase()),
        );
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

  List<String> _targetPackagesFor(_AppPreset preset) {
    final installedMatches = _apps
        .map((a) => a.packageName)
        .where((pkg) => preset.packages.contains(pkg))
        .toList();
    return installedMatches.isNotEmpty ? installedMatches : preset.packages;
  }

  bool _isPresetEffectivelySelected(
    _AppPreset preset,
    Set<String> allowedSet,
    bool allowAllApps,
  ) {
    if (allowAllApps) return false;
    final target = _targetPackagesFor(preset);
    return target.every(allowedSet.contains);
  }

  Future<void> _togglePreset(_AppPreset preset) async {
    final settings = ref.read(appSettingsProvider);
    final controller = ref.read(appSettingsProvider.notifier);
    final next = settings.allowedPackages.toSet();
    final target = _targetPackagesFor(preset);
    final effectivelySelected =
        _isPresetEffectivelySelected(preset, next, settings.allowAllApps);

    if (effectivelySelected) {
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
    final bento = context.bento;
    final settings = ref.watch(appSettingsProvider);
    final controller = ref.read(appSettingsProvider.notifier);
    final allowedSet = settings.allowedPackages.toSet();
    final q = _query.trim().toLowerCase();

    final filtered = _apps.where((app) {
      if (!_showSystemApps &&
          app.isSystemApp &&
          !allowedSet.contains(app.packageName)) {
        return false;
      }
      if (q.isEmpty) return true;
      return app.appName.toLowerCase().contains(q) ||
          app.packageName.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      backgroundColor: bento.bg,
      appBar: AppBar(
        backgroundColor: bento.bg,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Synced Apps',
              style: TextStyle(color: bento.textPrimary),
            ),
            Text(
              'TARGET FILTER',
              style: TextStyle(
                color: bento.green,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: IconButton(
              tooltip: 'Reload Apps',
              onPressed: _loadApps,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: BentoCard(
              borderColor: settings.allowAllApps
                  ? bento.blue.withValues(alpha: 0.55)
                  : bento.border,
              glowColor: bento.blue,
              glowAlignment: Alignment.topRight,
              glowOpacity: settings.allowAllApps ? 0.28 : 0.14,
              padding: EdgeInsets.zero,
              child: SwitchListTile(
                value: settings.allowAllApps,
                onChanged: (value) => controller.setAllowAllApps(value),
                secondary: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: bento.blue.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: bento.blue.withValues(alpha: 0.28),
                    ),
                  ),
                  child: Icon(
                    Icons.apps_rounded,
                    color: bento.blueBright,
                    size: 19,
                  ),
                ),
                title: Text(
                  'Allow All Apps',
                  style: TextStyle(
                    color: bento.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                subtitle: Text(
                  settings.allowAllApps
                      ? 'Notifications from all apps will be synced'
                      : '${allowedSet.length} of ${_apps.length} installed apps selected',
                  style: TextStyle(
                    color: bento.textSecondary,
                    fontSize: 11.5,
                  ),
                ),
              ),
            ),
          ),

          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _presets.length,
              separatorBuilder: (_, _) => const Gap(8),
              itemBuilder: (context, index) {
                final preset = _presets[index];
                final active = _isPresetEffectivelySelected(
                  preset,
                  allowedSet,
                  settings.allowAllApps,
                );
                return Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => _togglePreset(preset),
                    borderRadius: BorderRadius.circular(11),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: active
                            ? bento.green.withValues(alpha: 0.14)
                            : bento.card,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: active
                              ? bento.green.withValues(alpha: 0.55)
                              : bento.border,
                        ),
                      ),
                      child: Center(
                        child: Text(
                          preset.label,
                          style: TextStyle(
                            color: active ? bento.green : bento.textSecondary,
                            fontSize: 11.5,
                            fontWeight:
                                active ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const Gap(12),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: 'Search installed apps...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      suffixIcon: _query.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18),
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
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () =>
                        setState(() => _showSystemApps = !_showSystemApps),
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      height: 48,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: _showSystemApps
                            ? bento.blue.withValues(alpha: 0.16)
                            : bento.card,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _showSystemApps
                              ? bento.blue.withValues(alpha: 0.65)
                              : bento.border,
                        ),
                      ),
                      child: Center(
                        child: Text(
                          'System',
                          style: TextStyle(
                            color: _showSystemApps
                                ? bento.blueBright
                                : bento.textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Gap(12),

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
                                style: TextStyle(color: bento.textSecondary),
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
                        ? Center(
                            child: Text(
                              'No matching apps found',
                              style: TextStyle(color: bento.textSecondary),
                            ),
                          )
                        : Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                            child: BentoCard(
                              padding: EdgeInsets.zero,
                              child: SwitchTheme(
                                data: SwitchThemeData(
                                  thumbColor: WidgetStateProperty.resolveWith(
                                    (states) => states
                                            .contains(WidgetState.selected)
                                        ? Colors.white
                                        : (bento.isDark
                                            ? const Color(0xFF647084)
                                            : Colors.white),
                                  ),
                                  trackColor: WidgetStateProperty.resolveWith(
                                    (states) => states
                                            .contains(WidgetState.selected)
                                        ? bento.green
                                        : (bento.isDark
                                            ? const Color(0xFF1F2430)
                                            : const Color(0xFFE2E8F0)),
                                  ),
                                  trackOutlineColor:
                                      WidgetStateProperty.resolveWith(
                                    (states) => states
                                            .contains(WidgetState.selected)
                                        ? bento.green.withValues(alpha: 0.45)
                                        : bento.border,
                                  ),
                                ),
                                child: ListView.separated(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 4),
                                  itemCount: filtered.length,
                                  separatorBuilder: (_, _) =>
                                      const Divider(indent: 68, endIndent: 14),
                                  itemBuilder: (context, index) {
                                    final app = filtered[index];
                                    final selected =
                                        allowedSet.contains(app.packageName);
                                    return SwitchListTile(
                                      secondary: AppIconWidget(
                                        packageName: app.packageName,
                                        size: 40,
                                      ),
                                      title: Text(
                                        app.appName,
                                        style: TextStyle(
                                          color: bento.textPrimary,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      subtitle: Text(
                                        app.packageName,
                                        style: TextStyle(
                                          color: bento.textSecondary,
                                          fontSize: 10.5,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      value: settings.allowAllApps
                                          ? true
                                          : selected,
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
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}
