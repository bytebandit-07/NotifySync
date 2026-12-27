import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:intl/intl.dart';
import 'package:notify_sync/core/app_icon_widget.dart';
import 'package:notify_sync/core/theme/app_theme.dart';
import 'package:notify_sync/core/widgets/bento_card.dart';
import 'package:notify_sync/models/synced_notification.dart';
import 'package:notify_sync/services/app_providers.dart';
import 'package:notify_sync/services/sync_engine.dart';

enum _HistoryFilter { all, fromPeer, sentByMe }

sealed class _HistoryEntry {
  const _HistoryEntry();
}

class _HistoryHeaderEntry extends _HistoryEntry {
  final String label;
  final int count;
  final bool isFirst;

  const _HistoryHeaderEntry({
    required this.label,
    required this.count,
    required this.isFirst,
  });
}

class _HistoryItemEntry extends _HistoryEntry {
  final SyncedNotification item;

  const _HistoryItemEntry(this.item);
}

class NotificationHistoryScreen extends ConsumerStatefulWidget {
  const NotificationHistoryScreen({super.key});

  @override
  ConsumerState<NotificationHistoryScreen> createState() =>
      _NotificationHistoryScreenState();
}

class _NotificationHistoryScreenState
    extends ConsumerState<NotificationHistoryScreen> {
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _pendingRemovedIds = <String>{};
  _HistoryFilter _filter = _HistoryFilter.all;
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _showClearHistoryDialog() async {
    final bento = context.bento;
    final messenger = ScaffoldMessenger.of(context);
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear notification history'),
        content: const Text(
          'Delete all saved notifications from this phone only, or also from the cloud?',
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
              backgroundColor: bento.red,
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
      if (_filter == _HistoryFilter.fromPeer && !item.isIncoming) return false;
      if (_filter == _HistoryFilter.sentByMe && item.isIncoming) return false;
      if (q.isEmpty) return true;
      return item.title.toLowerCase().contains(q) ||
          item.content.toLowerCase().contains(q) ||
          item.appName.toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _deleteItem(SyncedNotification item) async {
    setState(() => _pendingRemovedIds.add(item.id));
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(syncEngineProvider)
          .deleteNotificationPermanently(item.id, deleteFromCloud: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _pendingRemovedIds.remove(item.id));
      messenger.showSnackBar(
        SnackBar(content: Text('Could not delete notification: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bento = context.bento;
    final feedAsync = ref.watch(notificationFeedProvider);

    return Scaffold(
      backgroundColor: bento.bg,
      appBar: AppBar(
        backgroundColor: bento.bg,
        title: Text(
          'Notification History',
          style: TextStyle(
            color: bento.textPrimary,
            fontSize: 20,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: IconButton(
              tooltip: 'Clear History',
              onPressed: _showClearHistoryDialog,
              icon: Icon(
                Icons.delete_outline_rounded,
                color: bento.textSecondary,
              ),
            ),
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
                hintText: 'Search history by app, title, or message...',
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
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                _HistoryFilterPill(
                  label: 'All',
                  selected: _filter == _HistoryFilter.all,
                  accent: bento.purple,
                  onTap: () => setState(() => _filter = _HistoryFilter.all),
                ),
                const Gap(8),
                _HistoryFilterPill(
                  label: 'From Peer',
                  selected: _filter == _HistoryFilter.fromPeer,
                  accent: bento.blue,
                  onTap: () =>
                      setState(() => _filter = _HistoryFilter.fromPeer),
                ),
                const Gap(8),
                _HistoryFilterPill(
                  label: 'Sent by Me',
                  selected: _filter == _HistoryFilter.sentByMe,
                  accent: bento.green,
                  onTap: () =>
                      setState(() => _filter = _HistoryFilter.sentByMe),
                ),
              ],
            ),
          ),
          const Gap(12),
          Expanded(
            child: feedAsync.when(
              data: (allItems) {
                final visibleItems = allItems
                    .where((item) => !_pendingRemovedIds.contains(item.id))
                    .toList();
                final filtered = _applyFilters(visibleItems);
                if (filtered.isEmpty) {
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      const Gap(90),
                      Icon(
                        Icons.history_rounded,
                        size: 54,
                        color: bento.textSecondary.withValues(alpha: 0.45),
                      ),
                      const Gap(12),
                      Text(
                        visibleItems.isEmpty
                            ? 'No notification history yet'
                            : 'No history items match your filter',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: bento.textSecondary,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  );
                }

                final blocks =
                    NotificationFilterHelper.groupBy12HourTimeBlocks(filtered);
                final entries = <_HistoryEntry>[];
                for (var b = 0; b < blocks.length; b++) {
                  final block = blocks[b];
                  entries.add(
                    _HistoryHeaderEntry(
                      label: block.label,
                      count: block.items.length,
                      isFirst: b == 0,
                    ),
                  );
                  for (final item in block.items) {
                    entries.add(_HistoryItemEntry(item));
                  }
                }

                return RefreshIndicator(
                  color: bento.blueBright,
                  backgroundColor: bento.cardAlt,
                  onRefresh: () async {
                    await ref.read(syncEngineProvider).runRetentionCleanup();
                    ref.invalidate(notificationFeedProvider);
                  },
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 32),
                    itemCount: entries.length,
                    itemBuilder: (context, index) {
                      final entry = entries[index];
                      if (entry is _HistoryHeaderEntry) {
                        return Padding(
                          padding: EdgeInsets.fromLTRB(
                            2,
                            entry.isFirst ? 4 : 18,
                            2,
                            10,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  entry.label,
                                  style: TextStyle(
                                    color: bento.textPrimary,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.1,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const Gap(8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: bento.cardAlt,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: bento.border),
                                ),
                                child: Text(
                                  '${entry.count}',
                                  style: TextStyle(
                                    color: bento.textSecondary,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }
                      final item = (entry as _HistoryItemEntry).item;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Dismissible(
                          key: ValueKey('history_${item.id}'),
                          direction: DismissDirection.horizontal,
                          background: _DeleteReveal(
                            alignment: Alignment.centerLeft,
                            color: bento.red,
                          ),
                          secondaryBackground: _DeleteReveal(
                            alignment: Alignment.centerRight,
                            color: bento.red,
                          ),
                          onDismissed: (_) => _deleteItem(item),
                          child: _HistoryCard(item: item),
                        ),
                      );
                    },
                  ),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'Failed to load history: $err',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: bento.textSecondary),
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

class _DeleteReveal extends StatelessWidget {
  final Alignment alignment;
  final Color color;

  const _DeleteReveal({required this.alignment, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.delete_outline_rounded, color: color, size: 20),
          const Gap(6),
          Text(
            'Delete',
            style: TextStyle(
              color: color,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryFilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  const _HistoryFilterPill({
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bento = context.bento;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: bento.isDark ? 0.18 : 0.12)
                : bento.card,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: selected ? accent.withValues(alpha: 0.65) : bento.border,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected
                  ? (bento.isDark ? bento.textPrimary : accent)
                  : bento.textSecondary,
              fontSize: 12,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  final SyncedNotification item;

  const _HistoryCard({required this.item});

  @override
  Widget build(BuildContext context) {
    final bento = context.bento;
    final localTime = item.timestamp.toLocal();
    final now = DateTime.now();
    final isToday = localTime.year == now.year &&
        localTime.month == now.month &&
        localTime.day == now.day;
    final formattedTime = isToday
        ? DateFormat('h:mm a').format(localTime)
        : DateFormat('MMM d, h:mm a').format(localTime);

    final badgeColor = item.isIncoming ? bento.blueBright : bento.green;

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
                        style: TextStyle(
                          color: bento.textSecondary,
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
                      style: TextStyle(
                        color: bento.dim,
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
                    style: TextStyle(
                      color: bento.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                if (item.content.trim().isNotEmpty) ...[
                  const Gap(3),
                  Text(
                    item.content,
                    style: TextStyle(
                      color: bento.textSecondary,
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
