import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:intl/intl.dart';
import 'package:notify_sync/core/app_icon_widget.dart';
import 'package:notify_sync/core/theme/app_theme.dart';
import 'package:notify_sync/core/widgets/bento_card.dart';
import 'package:notify_sync/models/synced_notification.dart';
import 'package:notify_sync/services/app_providers.dart';

enum _FeedFilter { all, fromPeer, sentByMe }

class NotificationsTab extends ConsumerStatefulWidget {
  const NotificationsTab({super.key});

  @override
  ConsumerState<NotificationsTab> createState() => _NotificationsTabState();
}

class _NotificationsTabState extends ConsumerState<NotificationsTab> {
  final TextEditingController _searchController = TextEditingController();
  _FeedFilter _filter = _FeedFilter.all;
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _showClearHistoryDialog() async {
    final messenger = ScaffoldMessenger.of(context);
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear Notification History'),
        content: const Text(
          'Choose whether to remove notifications only from this phone or also delete synced copies from the cloud.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx, 'local'),
            child: const Text('Local Only'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, 'cloud'),
            child: const Text('Local + Cloud'),
          ),
        ],
      ),
    );

    if (choice == null || !mounted) return;
    try {
      await ref
          .read(syncEngineProvider)
          .clearHistory(clearCloud: choice == 'cloud');
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              choice == 'cloud'
                  ? 'Local and cloud history cleared'
                  : 'Local history cleared',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Could not clear history: $e')),
        );
      }
    }
  }

  List<SyncedNotification> _applyFilters(List<SyncedNotification> items) {
    final q = _query.trim().toLowerCase();
    return items.where((item) {
      if (_filter == _FeedFilter.fromPeer && !item.isIncoming) return false;
      if (_filter == _FeedFilter.sentByMe && item.isIncoming) return false;
      if (q.isEmpty) return true;
      return item.title.toLowerCase().contains(q) ||
          item.content.toLowerCase().contains(q) ||
          item.appName.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final feedAsync = ref.watch(notificationFeedProvider);

    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // Obsidian Feed Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Notifications',
                          style: TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                        Gap(2),
                        Text(
                          'SYNCED ACTIVITY',
                          style: TextStyle(
                            color: AppTheme.blueBright,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      color: AppTheme.cardAlt,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppTheme.border),
                    ),
                    child: IconButton(
                      tooltip: 'Clear History',
                      onPressed: _showClearHistoryDialog,
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        color: AppTheme.textSecondary,
                        size: 20,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Search bar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'Search by app, title, or message...',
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
                onChanged: (value) => setState(() => _query = value),
              ),
            ),

            // Glowing Filter Pills
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  _GlowFilterPill(
                    label: 'All',
                    selected: _filter == _FeedFilter.all,
                    accent: AppTheme.purpleSoft,
                    onTap: () => setState(() => _filter = _FeedFilter.all),
                  ),
                  const Gap(8),
                  _GlowFilterPill(
                    label: 'From Peer',
                    selected: _filter == _FeedFilter.fromPeer,
                    accent: AppTheme.blue,
                    onTap: () => setState(() => _filter = _FeedFilter.fromPeer),
                  ),
                  const Gap(8),
                  _GlowFilterPill(
                    label: 'Sent by Me',
                    selected: _filter == _FeedFilter.sentByMe,
                    accent: AppTheme.green,
                    onTap: () => setState(() => _filter = _FeedFilter.sentByMe),
                  ),
                ],
              ),
            ),
            const Gap(12),

            Expanded(
              child: feedAsync.when(
                data: (allItems) {
                  final filtered = _applyFilters(allItems);
                  return RefreshIndicator(
                    color: AppTheme.blueBright,
                    backgroundColor: AppTheme.cardAlt,
                    onRefresh: () async {
                      await ref.read(syncEngineProvider).runRetentionCleanup();
                      ref.invalidate(notificationFeedProvider);
                    },
                    child: filtered.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.only(bottom: 110),
                            children: [
                              const Gap(90),
                              Icon(
                                Icons.notifications_none_rounded,
                                size: 54,
                                color: AppTheme.textSecondary
                                    .withValues(alpha: 0.45),
                              ),
                              const Gap(12),
                              Text(
                                allItems.isEmpty
                                    ? 'No synced notifications yet'
                                    : 'No notifications match your filter',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: AppTheme.textSecondary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 2, 16, 110),
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) => const Gap(10),
                            itemBuilder: (context, index) =>
                                _NotificationCard(item: filtered[index]),
                          ),
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Failed to load notifications: $err',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppTheme.textSecondary),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GlowFilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  const _GlowFilterPill({
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: 0.16)
                : AppTheme.card,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: selected
                  ? accent.withValues(alpha: 0.65)
                  : AppTheme.border,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? AppTheme.textPrimary : AppTheme.textSecondary,
              fontSize: 12,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  final SyncedNotification item;

  const _NotificationCard({required this.item});

  @override
  Widget build(BuildContext context) {
    final localTime = item.timestamp.toLocal();
    final now = DateTime.now();
    final isToday = localTime.year == now.year &&
        localTime.month == now.month &&
        localTime.day == now.day;
    final formattedTime = isToday
        ? DateFormat('HH:mm').format(localTime)
        : DateFormat('MMM d, HH:mm').format(localTime);

    final badgeColor = item.isIncoming ? AppTheme.blueBright : AppTheme.green;

    return BentoCard(
      borderRadius: 18,
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppIconWidget(packageName: item.packageName, size: 42),
          const Gap(12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        item.appName.isEmpty ? item.packageName : item.appName,
                        style: const TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const Gap(6),
                    Flexible(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 110),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                item.isIncoming
                                    ? Icons.call_received_rounded
                                    : Icons.call_made_rounded,
                                size: 11,
                                color: badgeColor,
                              ),
                              const Gap(3),
                              Flexible(
                                child: Text(
                                  item.senderDeviceName.isEmpty
                                      ? (item.isIncoming ? 'Peer' : 'This Phone')
                                      : item.senderDeviceName,
                                  style: TextStyle(
                                    color: badgeColor,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      formattedTime,
                      style: const TextStyle(
                        color: AppTheme.dim,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                if (item.title.trim().isNotEmpty) ...[
                  const Gap(6),
                  Text(
                    item.title,
                    style: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                if (item.content.trim().isNotEmpty) ...[
                  const Gap(3),
                  Text(
                    item.content,
                    style: const TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 12.5,
                      height: 1.35,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
