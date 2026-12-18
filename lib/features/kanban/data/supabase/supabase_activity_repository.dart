import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/kanban_task.dart';
import '../../domain/repositories/activity_repository.dart';
import 'kanban_row_mapper.dart';
import 'supabase_session.dart';

class SupabaseActivityRepository implements ActivityRepository {
  SupabaseActivityRepository(this._client);

  final SupabaseClient _client;

  /// Chat messages are logged as activity too, but have their own panel.
  static const _chatEventType = 'message_sent';
  static const _pageSize = 50;

  @override
  Stream<List<KanbanActivityEvent>> watchBoardActivity(String boardId) {
    return _client.realtimeStream(
      () => _client
          .from('board_activity')
          .stream(primaryKey: ['id'])
          .eq('board_id', boardId)
          .order('created_at', ascending: false)
          .limit(_pageSize)
          .map(
            (rows) =>
                uniqueRowsById(rows)
                    .where((row) => row['event_type'] != _chatEventType)
                    .map(KanbanRowMapper.activityEvent)
                    .toList(),
          ),
    );
  }

  @override
  Future<List<KanbanActivityEvent>> listBoardActivity({
    required String boardId,
    DateTime? before,
    int limit = _pageSize,
  }) async {
    var query = _client
        .from('board_activity')
        .select()
        .eq('board_id', boardId)
        .neq('event_type', _chatEventType);
    if (before != null) {
      query = query.lt('created_at', before.toUtc().toIso8601String());
    }
    final rows = await query.order('created_at', ascending: false).limit(limit);
    return rows.map(KanbanRowMapper.activityEvent).toList();
  }

  @override
  Stream<List<KanbanNotification>> watchNotifications() {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return Stream.value(const []);
    return _client.realtimeStream(
      () => _client
          .from('notifications')
          .stream(primaryKey: ['id'])
          .eq('recipient_id', userId)
          .order('created_at', ascending: false)
          .limit(_pageSize)
          .map(
            (rows) =>
                uniqueRowsById(rows)
                    .where((row) => row['read_at'] == null)
                    .map(KanbanRowMapper.notification)
                    .toList(),
          ),
    );
  }

  @override
  Future<void> markNotificationsRead({
    String? boardId,
    String? taskId,
    String? notificationType,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    var query = _client
        .from('notifications')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('recipient_id', userId)
        .isFilter('read_at', null);
    if (boardId != null) query = query.eq('board_id', boardId);
    if (taskId != null) query = query.eq('task_id', taskId);
    if (notificationType != null) {
      query = query.eq('notification_type', notificationType);
    }
    await query;
  }
}
