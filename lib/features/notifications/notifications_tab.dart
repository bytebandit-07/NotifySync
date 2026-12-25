import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:intl/intl.dart';
import 'package:notify_sync/core/app_icon_widget.dart';
import 'package:notify_sync/core/theme/app_theme.dart';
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
              backgroundColor: AppTheme.errorRed,
              foregroundColor: Colors.black,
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
        ScaffoldMessenger.of(context).showSnackBar(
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
        ScaffoldMessenger.of(context).showSnackBar(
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
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          IconButton(
            tooltip: 'Clear History',
            onPressed: _showClearHistoryDialog,
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search by app, title, or message...',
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
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                FilterChip(
                  label: const Text('All'),
                  selected: _filter == _FeedFilter.all,
                  onSelected: (_) => setState(() => _filter = _FeedFilter.all),
                ),
                const Gap(8),
                FilterChip(
                  label: const Text('From Peer'),
                  selected: _filter == _FeedFilter.fromPeer,
                  onSelected: (_) =>
                      setState(() => _filter = _FeedFilter.fromPeer),
                ),
                const Gap(8),
                FilterChip(
                  label: const Text('Sent by Me'),
                  selected: _filter == _FeedFilter.sentByMe,
                  onSelected: (_) =>
                      setState(() => _filter = _FeedFilter.sentByMe),
                ),
              ],
            ),
          ),
          const Gap(10),
          Expanded(
            child: feedAsync.when(
              data: (allItems) {
                final filtered = _applyFilters(allItems);
                return RefreshIndicator(
                  onRefresh: () async {
                    await ref.read(syncEngineProvider).runRetentionCleanup();
                    ref.invalidate(notificationFeedProvider);
                  },
                  child: filtered.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            const Gap(100),
                            Icon(
                              Icons.notifications_none_rounded,
                              size: 56,
                              color: AppTheme.textSecondary.withValues(alpha: 0.4),
                            ),
                            const Gap(12),
                            Text(
                              allItems.isEmpty
                                  ? 'No synced notifications yet'
                                  : 'No notifications match your filter',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppTheme.textSecondary,
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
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

    final badgeColor =
        item.isIncoming ? AppTheme.electricBlue : AppTheme.onlineGreen;

    return Card(
      child: Padding(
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
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const Gap(6),
                      Container(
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
                            Text(
                              item.senderDeviceName.isEmpty
                                  ? (item.isIncoming ? 'Peer' : 'This Phone')
                                  : item.senderDeviceName,
                              style: TextStyle(
                                color: badgeColor,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      Text(
                        formattedTime,
                        style: const TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 11,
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
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
