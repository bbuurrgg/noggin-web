import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/kanban_task.dart';
import '../../domain/name_formatter.dart';
import '../../domain/repositories/stage_repository.dart';
import 'kanban_row_mapper.dart';
import 'supabase_session.dart';

class SupabaseStageRepository implements StageRepository {
  SupabaseStageRepository(
    this._client, {
    NameFormatter names = const NameFormatter(),
  }) : _names = names;

  final SupabaseClient _client;
  final NameFormatter _names;

  @override
  Stream<List<KanbanStage>> watchStages(String boardId) {
    final query = _client.from('stages').stream(primaryKey: ['id']);
    return _client.realtimeStream(
      () => (boardId == demoBoardId
              ? query.order('sort_order')
              : query.eq('board_id', boardId).order('sort_order'))
          .map((rows) => _toStages(rows, boardId)),
    );
  }

  @override
  Future<List<KanbanStage>> listStages(String boardId) async {
    final query = _client.from('stages').select();
    final rows = await (boardId == demoBoardId
            ? query
            : query.eq('board_id', boardId))
        .order('sort_order');
    return _toStages(rows, boardId);
  }

  @override
  Future<void> createStage({
    required String boardId,
    required String name,
    int? colorValue,
  }) {
    return _client.rpc<void>(
      'create_stage',
      params: {
        'target_board_id': boardId,
        'stage_name': _names.format(name),
        'stage_color': colorValue,
      },
    );
  }

  @override
  Future<void> renameStage({required String stageId, required String newName}) {
    return _client.rpc<void>(
      'rename_stage',
      params: {'target_stage_id': stageId, 'new_name': _names.format(newName)},
    );
  }

  @override
  Future<void> reorderStages({
    required String boardId,
    required List<String> stageIds,
  }) {
    return _client.rpc<void>(
      'reorder_stages',
      params: {'target_board_id': boardId, 'ordered_stage_ids': stageIds},
    );
  }

  @override
  Future<void> deleteStage(String stageId) {
    return _client.rpc<void>(
      'delete_stage',
      params: {'target_stage_id': stageId},
    );
  }

  /// Sorts by position. The dashboard merges all boards, so it shows each
  /// stage name once.
  List<KanbanStage> _toStages(List<Map<String, dynamic>> rows, String boardId) {
    var stages = uniqueRowsById(rows).map(KanbanRowMapper.stage).toList();
    if (boardId == demoBoardId) {
      final seen = <String>{};
      stages = stages.where((stage) => seen.add(stage.name)).toList();
    }
    return stages..sort((a, b) {
      final order = a.sortOrder.compareTo(b.sortOrder);
      return order != 0 ? order : a.name.compareTo(b.name);
    });
  }
}
