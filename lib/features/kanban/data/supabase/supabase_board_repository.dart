import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/kanban_task.dart';
import '../../domain/name_formatter.dart';
import '../../domain/repositories/board_repository.dart';
import 'kanban_row_mapper.dart';
import 'supabase_session.dart';

class SupabaseBoardRepository implements BoardRepository {
  SupabaseBoardRepository(
    this._client, {
    NameFormatter names = const NameFormatter(),
  }) : _names = names;

  final SupabaseClient _client;
  final NameFormatter _names;

  /// The cross-board dashboard, shown first in every board list.
  static final dashboardBoard = KanbanBoard(
    id: demoBoardId,
    name: 'Dashboard',
    boardType: 'project',
    description: 'Summary of all tasks across boards',
    createdAt: DateTime.fromMillisecondsSinceEpoch(0),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(0),
  );

  @override
  Stream<List<KanbanBoard>> watchBoards() {
    return _client.realtimeStream(
      () => _client
          .from('boards')
          .stream(primaryKey: ['id'])
          .order('updated_at', ascending: false)
          .map(
            (rows) => [
              dashboardBoard,
              ...uniqueRowsById(rows).map(KanbanRowMapper.board),
            ],
          ),
    );
  }

  @override
  Future<List<KanbanBoard>> listBoards() async {
    final rows = await _client
        .from('boards')
        .select()
        .order('updated_at', ascending: false);
    return [dashboardBoard, ...rows.map(KanbanRowMapper.board)];
  }

  @override
  Future<String> createBoard({
    required String name,
    String? description,
    String boardType = 'project',
  }) async {
    final id = await _client.rpc<String>(
      'create_board',
      params: {
        'board_name': _names.format(name),
        'board_description': description,
        'board_kind': boardType,
      },
    );
    return id;
  }

  @override
  Future<void> renameBoard({
    required String boardId,
    required String name,
    String? boardType,
  }) {
    return _client
        .from('boards')
        .update({
          'name': _names.format(name),
          if (boardType != null)
            'board_type': boardType == 'list' ? 'list' : 'project',
        })
        .eq('id', boardId);
  }

  @override
  Future<void> deleteBoard(String boardId) {
    return _client.rpc<void>(
      'delete_owned_board',
      params: {'target_board_id': boardId},
    );
  }
}
