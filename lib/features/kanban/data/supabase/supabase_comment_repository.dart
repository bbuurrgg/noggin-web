import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../domain/kanban_task.dart';
import '../../domain/repositories/comment_repository.dart';
import 'kanban_row_mapper.dart';
import 'supabase_session.dart';

class SupabaseCommentRepository implements CommentRepository {
  SupabaseCommentRepository(this._client);

  final SupabaseClient _client;

  @override
  Stream<List<KanbanTaskComment>> watchTaskComments(String taskId) {
    return _client.realtimeStream(
      () => _client
          .from('task_comments')
          .stream(primaryKey: ['id'])
          .eq('task_id', taskId)
          .order('created_at', ascending: true)
          .map(
            (rows) =>
                uniqueRowsById(rows).map(KanbanRowMapper.taskComment).toList()
                  ..sort((a, b) => a.createdAt.compareTo(b.createdAt)),
          ),
    );
  }

  @override
  Future<void> addTaskComment({
    required String boardId,
    required String taskId,
    required String body,
    String? commentId,
  }) {
    return _client
        .from('task_comments')
        .upsert(
          {
            'id': commentId ?? const Uuid().v4(),
            'board_id': boardId,
            'task_id': taskId,
            'author_id': _client.requireUserId,
            'body': body,
          },
          onConflict: 'id',
          ignoreDuplicates: true,
        );
  }

  @override
  Future<void> deleteTaskComment(String commentId) {
    return _client.from('task_comments').delete().eq('id', commentId);
  }
}
