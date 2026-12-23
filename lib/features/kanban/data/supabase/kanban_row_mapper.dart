import '../../domain/kanban_task.dart';

/// Converts database rows into domain objects. Kept free of I/O so it can be
/// unit-tested.
abstract final class KanbanRowMapper {
  static KanbanBoard board(Map<String, dynamic> row) {
    return KanbanBoard(
      id: row['id'] as String,
      name: row['name'] as String,
      boardType: row['board_type'] == 'list' ? 'list' : 'project',
      description: row['description'] as String?,
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: DateTime.parse(row['updated_at'] as String),
    );
  }

  static KanbanStage stage(Map<String, dynamic> row) {
    return KanbanStage(
      id: row['id'] as String,
      boardId: row['board_id'] as String,
      name: row['name'] as String,
      sortOrder: row['sort_order'] as int? ?? 0,
      colorValue: row['color_value'] as int?,
      isDone: row['is_done'] as bool? ?? false,
    );
  }

  static KanbanTask task(Map<String, dynamic> row) {
    final rawPoints = row['story_points'];
    final dueAt = row['due_at'] as String?;
    return KanbanTask(
      id: row['id'] as String,
      boardId: row['board_id'] as String,
      itemNumber: row['item_number'] as int?,
      itemType: KanbanItemType.normalize(row['item_type'] as String?),
      title: row['title'] as String,
      description: row['description'] as String?,
      status: row['status'] as String,
      stageId: row['stage_id'] as String?,
      priority: TaskPriority.normalize(row['priority'] as String?),
      sortOrder: row['sort_order'] as int? ?? 0,
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: DateTime.parse(row['updated_at'] as String),
      assigneeId: row['assignee_id'] as String?,
      parentTaskId: row['parent_task_id'] as String?,
      storyPoints: rawPoints is num ? rawPoints.toInt() : null,
      acceptanceCriteria: acceptanceCriteria(row['acceptance_criteria']),
      createdBy: row['created_by'] as String?,
      updatedBy: row['updated_by'] as String?,
      dueAt: dueAt == null ? null : DateTime.parse(dueAt),
      attachmentUrls: stringList(row['attachment_urls']),
      tags: stringList(row['task_tags']),
    );
  }

  static List<StoryAcceptanceCriterion> acceptanceCriteria(Object? value) {
    if (value is! List) return const [];
    return value
        .whereType<Map<dynamic, dynamic>>()
        .map(
          (entry) => StoryAcceptanceCriterion.fromJson(
            Map<String, dynamic>.from(entry),
          ),
        )
        .where((criterion) => criterion.text.isNotEmpty)
        .toList();
  }

  static KanbanBoardMember boardMember(Map<String, dynamic> row) {
    return KanbanBoardMember(
      userId: row['user_id'] as String,
      email: row['email'] as String? ?? 'Unknown user',
      username: row['username'] as String?,
      displayName: row['display_name'] as String?,
      avatarUrl: row['avatar_url'] as String?,
      role: row['role'] as String,
      createdAt: DateTime.parse(row['created_at'] as String),
      isOwner: row['is_owner'] as bool? ?? false,
    );
  }

  static KanbanBoardInvite boardInvite(Map<String, dynamic> row) {
    final acceptedAt = row['accepted_at'] as String?;
    return KanbanBoardInvite(
      id: row['id'] as String,
      email: row['email'] as String,
      role: row['role'] as String,
      createdAt: DateTime.parse(row['created_at'] as String),
      acceptedAt: acceptedAt == null ? null : DateTime.parse(acceptedAt),
    );
  }

  static KanbanPendingBoardInvite pendingBoardInvite(Map<String, dynamic> row) {
    return KanbanPendingBoardInvite(
      id: row['id'] as String,
      boardId: (row['board_id'] ?? row['project_id']) as String,
      boardName:
          (row['board_name'] ?? row['project_name']) as String? ??
          'Shared board',
      email: row['email'] as String,
      role: row['role'] as String,
      createdAt: DateTime.parse(row['created_at'] as String),
      inviterEmail: row['inviter_email'] as String?,
    );
  }

  static KanbanTaskComment taskComment(Map<String, dynamic> row) {
    return KanbanTaskComment(
      id: row['id'] as String,
      taskId: row['task_id'] as String,
      boardId: row['board_id'] as String,
      authorId: row['author_id'] as String?,
      body: row['body'] as String,
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: DateTime.parse(row['updated_at'] as String),
    );
  }

  static KanbanBoardMessage boardMessage(Map<String, dynamic> row) {
    return KanbanBoardMessage(
      id: row['id'] as String,
      boardId: row['board_id'] as String,
      authorId: row['author_id'] as String?,
      body: row['body'] as String,
      replyToMessageId: row['reply_to_message_id'] as String?,
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: DateTime.parse(row['updated_at'] as String),
    );
  }

  static KanbanMessageReaction messageReaction(Map<String, dynamic> row) {
    return KanbanMessageReaction(
      id: row['id'] as String,
      boardId: row['board_id'] as String,
      messageId: row['message_id'] as String,
      userId: row['user_id'] as String,
      emoji: row['emoji'] as String,
      createdAt: DateTime.parse(row['created_at'] as String),
    );
  }

  static KanbanActivityEvent activityEvent(Map<String, dynamic> row) {
    return KanbanActivityEvent(
      id: row['id'] as String,
      boardId: row['board_id'] as String,
      actorId: row['actor_id'] as String?,
      eventType: row['event_type'] as String,
      taskId: row['task_id'] as String?,
      stageId: row['stage_id'] as String?,
      subject: row['subject'] as String?,
      createdAt: DateTime.parse(row['created_at'] as String),
    );
  }

  static KanbanNotification notification(Map<String, dynamic> row) {
    final metadata = row['metadata'];
    final actorDisplayName =
        metadata is Map
            ? (metadata['actor_display_name'] as String? ??
                metadata['actor_email'] as String?)
            : null;
    return KanbanNotification(
      id: row['id'] as String,
      recipientId: row['recipient_id'] as String,
      boardId: row['board_id'] as String?,
      actorId: row['actor_id'] as String?,
      actorDisplayName: actorDisplayName,
      notificationType: row['notification_type'] as String,
      taskId: row['task_id'] as String?,
      subject: row['subject'] as String?,
      sourceKey: row['source_key'] as String,
      createdAt: DateTime.parse(row['created_at'] as String),
    );
  }

  static List<String> stringList(Object? value) =>
      value is List ? value.whereType<String>().toList() : const [];
}
