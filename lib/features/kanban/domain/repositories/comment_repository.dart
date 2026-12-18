import '../kanban_task.dart';

/// Comments on a work item.
abstract interface class CommentRepository {
  Stream<List<KanbanTaskComment>> watchTaskComments(String taskId);

  /// Adds a comment. Passing [commentId] makes retries safe: a second call
  /// with the same id is ignored.
  Future<void> addTaskComment({
    required String boardId,
    required String taskId,
    required String body,
    String? commentId,
  });

  Future<void> deleteTaskComment(String commentId);
}
