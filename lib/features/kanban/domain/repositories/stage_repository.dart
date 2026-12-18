import '../kanban_task.dart';

/// The columns of a board. Stage names are unique per board, ignoring case.
abstract interface class StageRepository {
  Stream<List<KanbanStage>> watchStages(String boardId);

  Future<List<KanbanStage>> listStages(String boardId);

  /// Adds a stage at the end of the board.
  Future<void> createStage({
    required String boardId,
    required String name,
    int? colorValue,
  });

  /// Renames a stage and moves its items to the new name, atomically.
  Future<void> renameStage({required String stageId, required String newName});

  /// Sets the order of a board's stages to the order of [stageIds].
  Future<void> reorderStages({
    required String boardId,
    required List<String> stageIds,
  });

  /// Deletes a stage and the items in it.
  Future<void> deleteStage(String stageId);
}
