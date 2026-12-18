import 'dart:typed_data';

import '../kanban_task.dart';

/// Work items (tasks, stories, epics and bugs) on a board.
abstract interface class TaskRepository {
  /// Live items of a board, or of every board for [demoBoardId].
  Stream<List<KanbanTask>> watchTasks(String boardId);

  Future<List<KanbanTask>> listTasks(String boardId);

  /// Creates an item and returns its id. The database assigns its
  /// per-board item number.
  Future<String> createTask({
    required String boardId,
    required String title,
    String? description,
    required String status,
    String itemType = KanbanItemType.defaultValue,
    String priority = TaskPriority.defaultValue,
    String? assigneeId,
    String? parentTaskId,
    int? storyPoints,
    List<StoryAcceptanceCriterion> acceptanceCriteria = const [],
    DateTime? dueAt,
    List<String> tags = const [],
    List<String> attachmentUrls = const [],
  });

  Future<void> moveTask({
    required String taskId,
    required String status,
    int? sortOrder,
  });

  /// Best match for a title said aloud: exact (ignoring case and
  /// punctuation) first, then partial.
  Future<KanbanTask?> findTaskBySpokenTitle(String boardId, String spokenTitle);

  Future<void> updateTaskTitle({required String taskId, required String title});

  /// Updates only the fields that are given. Use the `clear…` flags to set a
  /// nullable field back to null.
  Future<void> updateTask({
    required String taskId,
    String? itemType,
    String? title,
    String? description,
    String? status,
    String? priority,
    String? assigneeId,
    String? parentTaskId,
    bool clearParentTaskId = false,
    int? storyPoints,
    bool clearStoryPoints = false,
    List<StoryAcceptanceCriterion>? acceptanceCriteria,
    DateTime? dueAt,
    bool clearDueAt = false,
    List<String>? attachmentUrls,
    List<String>? tags,
  });

  /// Uploads a file for an item and returns its URL. Does not attach it;
  /// pass the URL to [updateTask].
  Future<String> uploadTaskAttachment({
    required String boardId,
    required String taskId,
    required String fileName,
    required Uint8List bytes,
    String? contentType,
  });

  Future<void> clearTaskDescription(String taskId);

  Future<void> deleteTask(String taskId);
}
