import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../domain/kanban_task.dart';
import '../../domain/repositories/board_chat_repository.dart';
import 'kanban_row_mapper.dart';
import 'supabase_session.dart';

class SupabaseBoardChatRepository implements BoardChatRepository {
  SupabaseBoardChatRepository(this._client);

  final SupabaseClient _client;

  static const _pageSize = 50;

  @override
  Stream<List<KanbanBoardMessage>> watchBoardMessages(String boardId) {
    return _client.realtimeStream(
      () => _client
          .from('board_messages')
          .stream(primaryKey: ['id'])
          .eq('board_id', boardId)
          .order('created_at', ascending: false)
          .limit(_pageSize)
          .map((rows) => _oldestFirst(uniqueRowsById(rows))),
    );
  }

  @override
  Future<List<KanbanBoardMessage>> listBoardMessages({
    required String boardId,
    DateTime? before,
    int limit = _pageSize,
  }) async {
    var query = _client.from('board_messages').select().eq('board_id', boardId);
    if (before != null) {
      query = query.lt('created_at', before.toUtc().toIso8601String());
    }
    final rows = await query.order('created_at', ascending: false).limit(limit);
    return _oldestFirst(rows);
  }

  @override
  Future<void> addBoardMessage({
    required String boardId,
    required String body,
    String? messageId,
    String? replyToMessageId,
  }) {
    return _client
        .from('board_messages')
        .upsert(
          {
            'id': messageId ?? const Uuid().v4(),
            'board_id': boardId,
            'author_id': _client.requireUserId,
            'body': body,
            'reply_to_message_id': replyToMessageId,
          },
          onConflict: 'id',
          ignoreDuplicates: true,
        );
  }

  @override
  Future<void> deleteBoardMessage(String messageId) {
    return _client.from('board_messages').delete().eq('id', messageId);
  }

  @override
  Stream<List<KanbanMessageReaction>> watchBoardMessageReactions(
    String boardId,
  ) {
    return _client.realtimeStream(
      () => _client
          .from('board_message_reactions')
          .stream(primaryKey: ['id'])
          .eq('board_id', boardId)
          .order('created_at')
          .map(
            (rows) =>
                uniqueRowsById(
                  rows,
                ).map(KanbanRowMapper.messageReaction).toList(),
          ),
    );
  }

  @override
  Future<void> toggleBoardMessageReaction({
    required String boardId,
    required String messageId,
    required String emoji,
  }) {
    return _client.rpc<bool>(
      'toggle_board_message_reaction',
      params: {'target_message_id': messageId, 'reaction': emoji},
    );
  }

  List<KanbanBoardMessage> _oldestFirst(List<Map<String, dynamic>> rows) {
    return rows.map(KanbanRowMapper.boardMessage).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }
}
