import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:intl/intl.dart';
import 'package:notify_sync/core/app_icon_widget.dart';
import 'package:notify_sync/core/theme/app_theme.dart';
import 'package:notify_sync/core/widgets/bento_card.dart';
import 'package:notify_sync/features/notifications/notification_history_screen.dart';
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
  final Set<String> _pendingRemovedIds = <String>{};
  _FeedFilter _filter = _FeedFilter.all;
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _archiveNotification(SyncedNotification item) async {
    setState(() => _pendingRemovedIds.add(item.id));
    final messenger = ScaffoldMessenger.of(context);
    final engine = ref.read(syncEngineProvider);
    try {
      await engine.dismissNotification(item.id, dismissed: true);
    } catch (e) {
      if (mounted) {
        setState(() => _pendingRemovedIds.remove(item.id));
        messenger.showSnackBar(
          SnackBar(content: Text('Could not archive notification: $e')),
        );
      }
      return;
    }
    if (!mounted) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 3),
        content: const Text('Moved to History'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            if (mounted) {
              setState(() => _pendingRemovedIds.remove(item.id));
            }
            try {
              await engine.dismissNotification(item.id, dismissed: false);
            } catch (_) {}
          },
        ),
      ),
    );
  }

  Future<void> _clearAllActive() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(syncEngineProvider).dismissAllActive();
      if (!mounted) return;
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        const SnackBar(content: Text('All notifications moved to History')),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Could not clear feed: $e')),
      );
    }
  }

  void _openHistory() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const NotificationHistoryScreen()),
    );
  }

  List<SyncedNotification> _applyFilters(List<SyncedNotification> activeItems) {
    final q = _query.trim().toLowerCase();
    return activeItems.where((item) {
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
    final bento = context.bento;
    final feedAsync = ref.watch(notificationFeedProvider);
    final hasActive = feedAsync.valueOrNull?.any(
          (n) => !n.isDismissed && !_pendingRemovedIds.contains(n.id),
        ) ??
        false;

    return Scaffold(
      backgroundColor: bento.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Notifications',
                      style: TextStyle(
                        color: bento.textPrimary,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      color: bento.card,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: bento.border),
                      boxShadow: bento.cardShadows,
                    ),
                    child: IconButton(
                      tooltip: 'Notification History',
                      onPressed: _openHistory,
                      icon: Icon(
                        Icons.history_rounded,
                        color: bento.textSecondary,
                        size: 20,
                      ),
                    ),
                  ),
                  const Gap(8),
                  Container(
                    decoration: BoxDecoration(
                      color: bento.card,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: bento.border),
                      boxShadow: bento.cardShadows,
                    ),
                    child: IconButton(
                      tooltip: 'Clear Feed',
                      onPressed: hasActive ? _clearAllActive : null,
                      icon: Icon(
                        Icons.done_all_rounded,
                        color: hasActive
                            ? bento.textSecondary
                            : bento.dim.withValues(alpha: 0.45),
                        size: 20,
                      ),
                    ),
                  ),
                ],
              ),
            ),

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

            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  _GlowFilterPill(
                    label: 'All',
                    selected: _filter == _FeedFilter.all,
                    accent: bento.purple,
                    onTap: () => setState(() => _filter = _FeedFilter.all),
                  ),
                  const Gap(8),
                  _GlowFilterPill(
                    label: 'From Peer',
                    selected: _filter == _FeedFilter.fromPeer,
                    accent: bento.blue,
                    onTap: () => setState(() => _filter = _FeedFilter.fromPeer),
                  ),
                  const Gap(8),
                  _GlowFilterPill(
                    label: 'Sent by Me',
                    selected: _filter == _FeedFilter.sentByMe,
                    accent: bento.green,
                    onTap: () => setState(() => _filter = _FeedFilter.sentByMe),
                  ),
                ],
              ),
            ),
            const Gap(12),

            Expanded(
              child: feedAsync.when(
                data: (allItems) {
                  final activeItems = allItems
                      .where(
                        (item) =>
                            !item.isDismissed &&
                            !_pendingRemovedIds.contains(item.id),
                      )
                      .toList();
                  final filtered = _applyFilters(activeItems);
                  return RefreshIndicator(
                    color: bento.blueBright,
                    backgroundColor: bento.cardAlt,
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
                                color: bento.textSecondary
                                    .withValues(alpha: 0.45),
                              ),
                              const Gap(12),
                              Text(
                                activeItems.isEmpty
                                    ? 'All caught up'
                                    : 'No notifications match your filter',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: bento.textSecondary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              if (allItems.isNotEmpty &&
                                  activeItems.isEmpty) ...[
                                const Gap(10),
                                Center(
                                  child: TextButton.icon(
                                    onPressed: _openHistory,
                                    icon: const Icon(
                                      Icons.history_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('View History'),
                                  ),
                                ),
                              ],
                            ],
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 2, 16, 110),
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) => const Gap(10),
                            itemBuilder: (context, index) {
                              final item = filtered[index];
                              return Dismissible(
                                key: ValueKey('active_${item.id}'),
                                direction: DismissDirection.horizontal,
                                background: _ArchiveReveal(
                                  alignment: Alignment.centerLeft,
                                  color: bento.blueBright,
                                ),
                                secondaryBackground: _ArchiveReveal(
                                  alignment: Alignment.centerRight,
                                  color: bento.blueBright,
                                ),
                                onDismissed: (_) => _archiveNotification(item),
                                child: _NotificationCard(item: item),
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
                      'Failed to load notifications: $err',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: bento.textSecondary),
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

class _ArchiveReveal extends StatelessWidget {
  final Alignment alignment;
  final Color color;

  const _ArchiveReveal({required this.alignment, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.42)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.archive_outlined, color: color, size: 20),
          const Gap(6),
          Text(
            'Archive',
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

class _NotificationCard extends StatelessWidget {
  final SyncedNotification item;

  const _NotificationCard({required this.item});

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
