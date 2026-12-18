import '../kanban_task.dart';

/// Boards (projects and lists) the signed-in user can see.
abstract interface class BoardRepository {
  /// Live list of boards, newest activity first. The first entry is always
  /// the cross-board dashboard ([demoBoardId]).
  Stream<List<KanbanBoard>> watchBoards();

  Future<List<KanbanBoard>> listBoards();

  /// Creates a board owned by the current user with the default stages, in
  /// one transaction. Returns the new board id.
  Future<String> createBoard({
    required String name,
    String? description,
    String boardType = 'project',
  });

  Future<void> renameBoard({
    required String boardId,
    required String name,
    String? boardType,
  });

  /// Deletes a board the current user owns, with everything on it.
  Future<void> deleteBoard(String boardId);
}
