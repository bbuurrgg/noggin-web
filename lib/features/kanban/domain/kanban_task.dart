const demoBoardId = 'default-board';

class KanbanItemType {
  const KanbanItemType._();

  static const epic = 'epic';
  static const story = 'story';
  static const task = 'task';
  static const bug = 'bug';
  static const defaultValue = task;
  static const values = [epic, story, task, bug];

  static String normalize(String? value) {
    final normalized = value?.trim().toLowerCase();
    return values.contains(normalized) ? normalized! : defaultValue;
  }

  static String label(String value) {
    return switch (normalize(value)) {
      epic => 'Epic',
      story => 'Story',
      bug => 'Bug',
      _ => 'Task',
    };
  }
}

class StoryPoints {
  const StoryPoints._();

  static const values = <int>[1, 2, 3, 5, 8, 13];
}

class StoryAcceptanceCriterion {
  const StoryAcceptanceCriterion({
    required this.id,
    required this.text,
    this.isCompleted = false,
  });

  final String id;
  final String text;
  final bool isCompleted;

  StoryAcceptanceCriterion copyWith({
    String? id,
    String? text,
    bool? isCompleted,
  }) {
    return StoryAcceptanceCriterion(
      id: id ?? this.id,
      text: text ?? this.text,
      isCompleted: isCompleted ?? this.isCompleted,
    );
  }

  Map<String, dynamic> toJson() {
    return {'id': id, 'text': text, 'is_completed': isCompleted};
  }

  factory StoryAcceptanceCriterion.fromJson(Map<String, dynamic> json) {
    final rawText = (json['text'] as String? ?? '').trim();
    final rawId = (json['id'] as String?)?.trim();
    return StoryAcceptanceCriterion(
      id: rawId != null && rawId.isNotEmpty ? rawId : rawText,
      text: rawText,
      isCompleted:
          json['is_completed'] as bool? ??
          json['isCompleted'] as bool? ??
          false,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is StoryAcceptanceCriterion &&
        other.id == id &&
        other.text == text &&
        other.isCompleted == isCompleted;
  }

  @override
  int get hashCode => Object.hash(id, text, isCompleted);
}

class TaskPriority {
  const TaskPriority._();

  static const low = 'low';
  static const medium = 'medium';
  static const high = 'high';
  static const urgent = 'urgent';
  static const defaultValue = medium;
  static const values = [low, medium, high, urgent];

  static String normalize(String? value) {
    final normalized = value?.toLowerCase();
    return values.contains(normalized) ? normalized! : defaultValue;
  }

  static String label(String value) {
    return switch (normalize(value)) {
      low => 'Low',
      medium => 'Medium',
      high => 'High',
      urgent => 'Urgent',
      _ => 'Medium',
    };
  }

  static int rank(String value) {
    return switch (normalize(value)) {
      urgent => 0,
      high => 1,
      medium => 2,
      low => 3,
      _ => 2,
    };
  }

  static int itemTypeRank(KanbanTask task) {
    if (task.isEpic) return 0;
    if (task.isStory) return 1;
    return 2;
  }

  static int compareTasks(KanbanTask a, KanbanTask b) {
    final typeComparison = itemTypeRank(a).compareTo(itemTypeRank(b));
    if (typeComparison != 0) {
      return typeComparison;
    }
    final priority = rank(a.priority).compareTo(rank(b.priority));
    if (priority != 0) {
      return priority;
    }
    final sortOrder = a.sortOrder.compareTo(b.sortOrder);
    if (sortOrder != 0) {
      return sortOrder;
    }
    return b.updatedAt.compareTo(a.updatedAt);
  }
}

class TaskTags {
  const TaskTags._();

  static List<String> normalize(Iterable<String> values) {
    final seen = <String>{};
    final tags = <String>[];
    for (final value in values) {
      final tag = value
          .trim()
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9_-]+'), '-')
          .replaceAll(RegExp(r'-+'), '-')
          .replaceAll(RegExp(r'^-|-$'), '');
      if (tag.isEmpty || !seen.add(tag)) {
        continue;
      }
      tags.add(tag);
    }
    return tags;
  }

  static List<String> parse(String value) {
    return normalize(value.split(RegExp(r'[,\s]+')));
  }
}

class KanbanTask {
  const KanbanTask({
    required this.id,
    required this.boardId,
    required this.title,
    required this.status,
    this.stageId,
    this.itemType = KanbanItemType.defaultValue,
    this.priority = TaskPriority.defaultValue,
    required this.sortOrder,
    required this.createdAt,
    required this.updatedAt,
    this.description,
    this.assigneeId,
    this.parentTaskId,
    this.storyPoints,
    this.acceptanceCriteria = const [],
    this.createdBy,
    this.updatedBy,
    this.dueAt,
    this.attachmentUrls = const [],
    this.tags = const [],
    this.itemNumber,
  });

  final String id;
  final String boardId;
  final String itemType;
  final String title;
  final String? description;

  /// The stage's name, kept in step with [stageId] by the database.
  final String status;

  /// The stage the item is in. Null only for items built in memory.
  final String? stageId;
  final String priority;
  final int sortOrder;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? assigneeId;
  final String? parentTaskId;
  final int? storyPoints;
  final List<StoryAcceptanceCriterion> acceptanceCriteria;
  final String? createdBy;
  final String? updatedBy;
  final DateTime? dueAt;
  final List<String> attachmentUrls;
  final List<String> tags;
  final int? itemNumber;

  bool get isEpic => KanbanItemType.normalize(itemType) == KanbanItemType.epic;
  bool get isStory =>
      KanbanItemType.normalize(itemType) == KanbanItemType.story;
  bool get isTask => KanbanItemType.normalize(itemType) == KanbanItemType.task;
  bool get isBug => KanbanItemType.normalize(itemType) == KanbanItemType.bug;

  KanbanTask copyWith({
    String? id,
    String? boardId,
    String? itemType,
    String? title,
    String? description,
    String? status,
    String? stageId,
    String? priority,
    int? sortOrder,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? assigneeId,
    String? parentTaskId,
    bool clearParentTaskId = false,
    int? storyPoints,
    bool clearStoryPoints = false,
    List<StoryAcceptanceCriterion>? acceptanceCriteria,
    String? createdBy,
    String? updatedBy,
    DateTime? dueAt,
    List<String>? attachmentUrls,
    List<String>? tags,
    int? itemNumber,
  }) {
    return KanbanTask(
      id: id ?? this.id,
      boardId: boardId ?? this.boardId,
      itemType: itemType ?? this.itemType,
      title: title ?? this.title,
      description: description ?? this.description,
      status: status ?? this.status,
      stageId: stageId ?? this.stageId,
      priority: priority ?? this.priority,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      assigneeId: assigneeId ?? this.assigneeId,
      parentTaskId:
          clearParentTaskId ? null : (parentTaskId ?? this.parentTaskId),
      storyPoints: clearStoryPoints ? null : (storyPoints ?? this.storyPoints),
      acceptanceCriteria: acceptanceCriteria ?? this.acceptanceCriteria,
      createdBy: createdBy ?? this.createdBy,
      updatedBy: updatedBy ?? this.updatedBy,
      dueAt: dueAt ?? this.dueAt,
      attachmentUrls: attachmentUrls ?? this.attachmentUrls,
      tags: tags ?? this.tags,
      itemNumber: itemNumber ?? this.itemNumber,
    );
  }
}

class KanbanBoard {
  const KanbanBoard({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.updatedAt,
    this.boardType = 'project',
    this.description,
  });

  final String id;
  final String name;
  final String boardType;
  final String? description;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isProject => boardType == 'project';
  bool get isList => boardType == 'list';
}

class KanbanStage {
  const KanbanStage({
    required this.id,
    required this.boardId,
    required this.name,
    required this.sortOrder,
    this.colorValue,
    this.isDone = false,
  });

  final String id;
  final String boardId;
  final String name;
  final int sortOrder;
  final int? colorValue;

  /// Whether this is the board's done stage. The database marks exactly one
  /// stage per board; see [doneStageOf].
  final bool isDone;
}

class KanbanBoardMember {
  const KanbanBoardMember({
    required this.userId,
    required this.email,
    required this.role,
    required this.createdAt,
    required this.isOwner,
    this.username,
    this.displayName,
    this.avatarUrl,
  });

  final String userId;
  final String email;
  final String? username;
  final String? displayName;
  final String? avatarUrl;
  final String role;
  final DateTime createdAt;
  final bool isOwner;

  bool get canManageMembers => isOwner || role == 'owner';
  bool get canEdit => canManageMembers || role == 'editor';
  String get displayLabel =>
      displayName == null || displayName!.isEmpty ? email : displayName!;
  String get handle =>
      username == null || username!.isEmpty ? email : '@$username';
}

class KanbanBoardInvite {
  const KanbanBoardInvite({
    required this.id,
    required this.email,
    required this.role,
    required this.createdAt,
    this.acceptedAt,
  });

  final String id;
  final String email;
  final String role;
  final DateTime createdAt;
  final DateTime? acceptedAt;
}

class KanbanPendingBoardInvite {
  const KanbanPendingBoardInvite({
    required this.id,
    required this.boardId,
    required this.boardName,
    required this.email,
    required this.role,
    required this.createdAt,
    this.inviterEmail,
  });

  final String id;
  final String boardId;
  final String boardName;
  final String email;
  final String role;
  final DateTime createdAt;
  final String? inviterEmail;
}

class KanbanTaskComment {
  const KanbanTaskComment({
    required this.id,
    required this.taskId,
    required this.boardId,
    required this.body,
    required this.createdAt,
    required this.updatedAt,
    this.authorId,
    this.authorEmail,
  });

  final String id;
  final String taskId;
  final String boardId;
  final String body;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? authorId;
  final String? authorEmail;
}

class KanbanActivityEvent {
  const KanbanActivityEvent({
    required this.id,
    required this.boardId,
    required this.eventType,
    required this.createdAt,
    this.actorId,
    this.actorEmail,
    this.taskId,
    this.stageId,
    this.subject,
  });

  final String id;
  final String boardId;
  final String eventType;
  final DateTime createdAt;
  final String? actorId;
  final String? actorEmail;
  final String? taskId;
  final String? stageId;
  final String? subject;
}

class KanbanBoardMessage {
  const KanbanBoardMessage({
    required this.id,
    required this.boardId,
    required this.body,
    required this.createdAt,
    required this.updatedAt,
    this.authorId,
    this.replyToMessageId,
  });

  final String id;
  final String boardId;
  final String body;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? authorId;
  final String? replyToMessageId;
}

class KanbanMessageReaction {
  const KanbanMessageReaction({
    required this.id,
    required this.boardId,
    required this.messageId,
    required this.userId,
    required this.emoji,
    required this.createdAt,
  });

  final String id;
  final String boardId;
  final String messageId;
  final String userId;
  final String emoji;
  final DateTime createdAt;
}

class KanbanPresenceUser {
  const KanbanPresenceUser({
    required this.userId,
    required this.email,
    this.editingTaskId,
  });

  final String userId;
  final String email;
  final String? editingTaskId;
}

class KanbanNotification {
  const KanbanNotification({
    required this.id,
    required this.recipientId,
    required this.notificationType,
    required this.sourceKey,
    required this.createdAt,
    this.boardId,
    this.actorId,
    this.actorDisplayName,
    this.taskId,
    this.subject,
  });

  final String id;
  final String recipientId;
  final String? boardId;
  final String? actorId;
  final String? actorDisplayName;
  final String notificationType;
  final String? taskId;
  final String? subject;
  final String sourceKey;
  final DateTime createdAt;

  String get title {
    return switch (notificationType) {
      'chat' => 'New chat message',
      'invite' => 'Board invitation',
      'mention' => 'You were mentioned',
      'task_created' => 'New task',
      'task_updated' => 'Task updated',
      'task_moved' => 'Task moved',
      'comment_added' => 'New comment',
      _ => 'Notification',
    };
  }
}
