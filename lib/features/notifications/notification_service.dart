import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_notification.dart';

class NotificationService {
  NotificationService(this.userId, {SupabaseClient? client})
    : _provided = client;

  final String userId;
  final SupabaseClient? _provided;
  static const _timeout = Duration(seconds: 15);
  static int _channelNumber = 0;

  SupabaseClient get _client {
    final client = _provided ?? Supabase.instance.client;
    if (client.auth.currentUser?.id != userId) throw StateError('Phiên đã đổi');
    return client;
  }

  Future<List<AppNotification>> fetchNotifications({
    AppNotification? before,
    int limit = 31,
  }) async {
    var query = _client
        .from('notifications')
        .select('id,type,content,listing_id,is_read,created_at')
        .eq('recipient_id', userId);
    // Dùng cả id khi một trigger tạo nhiều thông báo cùng thời điểm.
    if (before != null) {
      final time = before.createdAt.toUtc().toIso8601String();
      query = query.or(
        'created_at.lt.$time,and(created_at.eq.$time,id.lt.${before.id})',
      );
    }
    final rows = await query
        .order('created_at', ascending: false)
        .order('id', ascending: false)
        .limit(limit)
        .timeout(_timeout);
    return rows.map(AppNotification.fromRow).toList();
  }

  Future<int> getUnreadCount() => _client
      .from('notifications')
      .count()
      .eq('recipient_id', userId)
      .eq('is_read', false)
      .timeout(_timeout);

  Future<void> markAsRead(String id) async {
    final result = await _client
        .from('notifications')
        .update({'is_read': true})
        .eq('recipient_id', userId)
        .eq('id', id)
        .eq('is_read', false)
        .select('id')
        .maybeSingle()
        .timeout(_timeout);
    if (result != null) return;

    // Có thể thiết bị khác vừa đọc thông báo này.
    final row = await _client
        .from('notifications')
        .select('is_read')
        .eq('recipient_id', userId)
        .eq('id', id)
        .maybeSingle()
        .timeout(_timeout);
    if (row?['is_read'] != true) {
      throw StateError('Thông báo không còn tồn tại');
    }
  }

  Future<void> markAllAsRead() async {
    await _client
        .from('notifications')
        .update({'is_read': true})
        .eq('recipient_id', userId)
        .eq('is_read', false)
        .timeout(_timeout);
  }

  Stream<void> watchNotifications() {
    final client = _client;
    final channel = client.channel('notifications_${++_channelNumber}');
    late final StreamController<void> changes;
    changes = StreamController<void>(
      onListen: () {
        for (final event in [
          PostgresChangeEvent.insert,
          PostgresChangeEvent.update,
        ]) {
          channel.onPostgresChanges(
            event: event,
            schema: 'public',
            table: 'notifications',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'recipient_id',
              value: userId,
            ),
            callback: (_) => changes.add(null),
          );
        }
        channel.subscribe((status, _) {
          // Đọc bù các thay đổi xảy ra trong lúc mất kết nối.
          if (status == RealtimeSubscribeStatus.subscribed) changes.add(null);
        });
      },
      onCancel: () async {
        try {
          await client.removeChannel(channel);
        } catch (_) {
          // Phiên đã đóng hoặc thiết bị đang ngoại tuyến.
        }
      },
    );
    return changes.stream;
  }
}
