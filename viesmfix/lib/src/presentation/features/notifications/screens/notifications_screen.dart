import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../services/api/backend_api_service.dart';
import '../../auth/providers/auth_provider.dart';
import '../../gamification/screens/gamification_dashboard.dart';

final notificationsProvider = StateNotifierProvider<NotificationsNotifier, AsyncValue<List<Map<String, dynamic>>>>((ref) {
  ref.watch(authStateProvider.select((s) => s.user?.id));
  return NotificationsNotifier();
});

class NotificationsNotifier extends StateNotifier<AsyncValue<List<Map<String, dynamic>>>> {
  NotificationsNotifier() : super(const AsyncValue.loading()) {
    loadNotifications();
  }

  final _api = BackendApiService.instance;

  Future<void> loadNotifications() async {
    state = const AsyncValue.loading();
    try {
      final items = await _api.getMyNotifications();
      state = AsyncValue.data(items);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> markAsRead(dynamic id) async {
    if (id is int) {
      await _api.markNotificationRead(id);
    }
    if (state.hasValue) {
      final updated = state.value!.map((n) {
        if (n['id'] == id) {
          final copy = Map<String, dynamic>.from(n);
          copy['is_read'] = true;
          return copy;
        }
        return n;
      }).toList();
      state = AsyncValue.data(updated);
    }
  }

  Future<void> markAllAsRead() async {
    await _api.markAllNotificationsRead();
    if (state.hasValue) {
      final updated = state.value!.map((n) {
        final copy = Map<String, dynamic>.from(n);
        copy['is_read'] = true;
        return copy;
      }).toList();
      state = AsyncValue.data(updated);
    }
  }

  void clearAll() {
    state = const AsyncValue.data([]);
  }
}

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(notificationsProvider.notifier).loadNotifications();
      }
    });
  }

  void _showNotificationDetail(BuildContext context, WidgetRef ref, Map<String, dynamic> n) {
    if (n['is_read'] != true) {
      ref.read(notificationsProvider.notifier).markAsRead(n['id']);
    }

    final String title = n['title'] ?? 'Notification';
    final String body = n['body'] ?? '';
    final String? type = n['type'];
    final DateTime? created = DateTime.tryParse(n['created_at'] ?? '');

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF18181B), // zinc-900
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    _buildNotificationIcon(type),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (created != null)
                            Text(
                              DateFormat.yMMMd().add_jm().format(created),
                              style: const TextStyle(color: Colors.white38, fontSize: 11),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Text(
                    body,
                    style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.5),
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white70,
                          side: const BorderSide(color: Colors.white24),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Close'),
                      ),
                    ),
                    if (type != 'support_reply') ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () {
                            Navigator.pop(ctx);
                            if (type == 'gamification_target' ||
                                type == 'gamification_reward') {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const GamificationDashboard(),
                                ),
                              );
                              return;
                            }
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Opening details for "$title"...'),
                                duration: const Duration(seconds: 2),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          },
                          child: Text(
                            (type == 'gamification_target' ||
                                    type == 'gamification_reward')
                                ? 'Play Quiz & Claim Rewards'
                                : type == 'sports'
                                    ? 'Watch Stream'
                                    : type == 'new_movie'
                                        ? 'Watch Movie'
                                        : 'View Details',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final notificationsState = ref.watch(notificationsProvider);

    return Scaffold(
      backgroundColor: const Color(0xFF09090B), // zinc-950
      appBar: AppBar(
        backgroundColor: const Color(0xFF09090B),
        elevation: 0,
        title: const Text('Notifications', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, size: 20),
            tooltip: 'Refresh notifications',
            onPressed: () {
              ref.read(notificationsProvider.notifier).loadNotifications();
            },
          ),
          IconButton(
            icon: const Icon(Icons.done_all, size: 20),
            tooltip: 'Mark all as read',
            onPressed: () {
              ref.read(notificationsProvider.notifier).markAllAsRead();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('All notifications marked as read'),
                  behavior: SnackBarBehavior.floating,
                  duration: Duration(seconds: 1),
                ),
              );
            },
          ),
        ],
      ),
      body: notificationsState.when(
        data: (notifications) {
          if (notifications.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.04),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.notifications_none, size: 48, color: Colors.white38),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'All caught up!',
                      style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'You have no new notifications right now.',
                      style: TextStyle(color: Colors.white38, fontSize: 13),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            );
          }

          return RefreshIndicator(
            color: Colors.white,
            backgroundColor: const Color(0xFF18181B),
            onRefresh: () async {
              await ref.read(notificationsProvider.notifier).loadNotifications();
            },
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: notifications.length,
              separatorBuilder: (_, _) => const Divider(height: 1, color: Colors.white10),
              itemBuilder: (context, index) {
                final n = notifications[index];
                final bool isRead = n['is_read'] ?? true;
                final DateTime? created = DateTime.tryParse(n['created_at'] ?? '');

                return InkWell(
                  onTap: () => _showNotificationDetail(context, ref, n),
                  child: Container(
                    color: isRead ? Colors.transparent : Colors.white.withValues(alpha: 0.04),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildNotificationIcon(n['type']),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      n['title'] ?? 'Notification',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: isRead ? FontWeight.w500 : FontWeight.bold,
                                        color: isRead ? Colors.white70 : Colors.white,
                                      ),
                                    ),
                                  ),
                                  if (!isRead)
                                    Container(
                                      margin: const EdgeInsets.only(left: 6),
                                      width: 7,
                                      height: 7,
                                      decoration: const BoxDecoration(
                                        color: Colors.white,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                n['body'] ?? '',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: isRead ? Colors.white38 : Colors.white60,
                                  fontSize: 12,
                                  height: 1.4,
                                ),
                              ),
                              const SizedBox(height: 6),
                              if (created != null)
                                Text(
                                  DateFormat.yMMMd().add_jm().format(created),
                                  style: const TextStyle(color: Colors.white24, fontSize: 10),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator(color: Colors.white)),
        error: (err, _) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 36, color: Colors.white38),
              const SizedBox(height: 8),
              const Text('Could not load notifications', style: TextStyle(color: Colors.white70)),
              const SizedBox(height: 12),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                ),
                onPressed: () => ref.read(notificationsProvider.notifier).loadNotifications(),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget _buildNotificationIcon(String? type) {
    IconData icon;
    Color color;

    switch (type) {
      case 'sports':
        icon = Icons.sports_soccer;
        color = const Color(0xFF10B981); // Emerald
        break;
      case 'new_movie':
      case 'new_episode':
        icon = Icons.movie_outlined;
        color = Colors.white;
        break;
      case 'subscription_expiring':
      case 'subscription_successful':
        icon = Icons.diamond_outlined;
        color = const Color(0xFFF59E0B); // Amber
        break;
      case 'payment_failed':
        icon = Icons.credit_card_off_outlined;
        color = const Color(0xFFEF4444); // Red
        break;
      case 'trending_movie':
        icon = Icons.trending_up;
        color = Colors.white70;
        break;
      case 'gamification_target':
      case 'gamification_reward':
        icon = Icons.emoji_events;
        color = const Color(0xFFF59E0B); // Amber/Gold
        break;
      case 'support_reply':
        icon = Icons.support_agent_rounded;
        color = const Color(0xFF9333EA); // Purple
        break;
      case 'new_message_from_admin':
      default:
        icon = Icons.notifications_active_outlined;
        color = Colors.white;
    }

    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Icon(icon, color: color, size: 20),
    );
  }
}
