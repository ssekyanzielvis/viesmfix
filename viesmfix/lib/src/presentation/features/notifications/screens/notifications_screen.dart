import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../services/api/backend_api_service.dart';

final notificationsProvider = StateNotifierProvider<NotificationsNotifier, AsyncValue<List<Map<String, dynamic>>>>((ref) {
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

  Future<void> markAsRead(int id) async {
    await _api.markNotificationRead(id);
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
}

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notificationsState = ref.watch(notificationsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          IconButton(
            icon: const Icon(Icons.done_all),
            tooltip: 'Mark all as read',
            onPressed: () => ref.read(notificationsProvider.notifier).markAllAsRead(),
          ),
        ],
      ),
      body: notificationsState.when(
        data: (notifications) {
          if (notifications.isEmpty) {
            return const Center(child: Text('You have no notifications.'));
          }

          return ListView.separated(
            itemCount: notifications.length,
            separatorBuilder: (_, __) => const Divider(height: 1, color: Colors.white12),
            itemBuilder: (context, index) {
              final n = notifications[index];
              final bool isRead = n['is_read'] ?? true;
              final DateTime? created = DateTime.tryParse(n['created_at'] ?? '');

              return InkWell(
                onTap: () {
                  if (!isRead) {
                    ref.read(notificationsProvider.notifier).markAsRead(n['id']);
                  }
                  // TODO: Navigate based on reference_id if applicable
                },
                child: Container(
                  color: isRead ? Colors.transparent : Colors.white.withOpacity(0.05),
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildNotificationIcon(n['type']),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              n['title'] ?? 'Notification',
                              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                fontWeight: isRead ? FontWeight.normal : FontWeight.bold,
                                color: isRead ? Colors.white70 : Colors.white,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              n['body'] ?? '',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: isRead ? Colors.white54 : Colors.white70,
                              ),
                            ),
                            const SizedBox(height: 8),
                            if (created != null)
                              Text(
                                DateFormat.yMMMd().add_jm().format(created),
                                style: const TextStyle(color: Colors.white38, fontSize: 10),
                              ),
                          ],
                        ),
                      ),
                      if (!isRead)
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: Color(0xFFF43F5E), // Rose red badge
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Error loading notifications: $err')),
      ),
    );
  }

  Widget _buildNotificationIcon(String? type) {
    IconData icon;
    Color color;

    switch (type) {
      case 'new_movie':
      case 'new_episode':
        icon = Icons.movie;
        color = Colors.blueAccent;
        break;
      case 'subscription_expiring':
        icon = Icons.warning_amber;
        color = Colors.orangeAccent;
        break;
      case 'subscription_successful':
        icon = Icons.check_circle;
        color = Colors.greenAccent;
        break;
      case 'payment_failed':
        icon = Icons.error;
        color = Colors.redAccent;
        break;
      case 'trending_movie':
        icon = Icons.trending_up;
        color = Colors.amber;
        break;
      case 'like_received':
        icon = Icons.thumb_up;
        color = Colors.pinkAccent;
        break;
      case 'new_message_from_admin':
        icon = Icons.message;
        color = Colors.purpleAccent;
        break;
      default:
        icon = Icons.notifications;
        color = Colors.white54;
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, color: color, size: 24),
    );
  }
}
