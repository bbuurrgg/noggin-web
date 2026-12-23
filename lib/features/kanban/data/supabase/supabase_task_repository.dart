import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../domain/kanban_task.dart';
import '../../domain/name_formatter.dart';
import '../../domain/repositories/task_repository.dart';
import 'kanban_row_mapper.dart';
import 'supabase_session.dart';

class SupabaseTaskRepository implements TaskRepository {
  SupabaseTaskRepository(
    this._client, {
    NameFormatter names = const NameFormatter(),
  }) : _names = names;

  final SupabaseClient _client;
  final NameFormatter _names;

  static const _attachmentBucket = 'task-attachments';

  @override
  Stream<List<KanbanTask>> watchTasks(String boardId) {
    final query = _client.from('tasks').stream(primaryKey: ['id']);
    return _client.realtimeStream(
      () => (boardId == demoBoardId ? query : query.eq('board_id', boardId))
          .order('updated_at', ascending: false)
          .map((rows) => _toTasks(uniqueRowsById(rows))),
    );
  }

  @override
  Future<List<KanbanTask>> listTasks(String boardId) async {
    final query = _client.from('tasks').select();
    final rows = await (boardId == demoBoardId
            ? query
            : query.eq('board_id', boardId))
        .order('updated_at', ascending: false);
    return _toTasks(rows);
  }

  @override
  Future<String> createTask({
    required String boardId,
    required String title,
    String? description,
    String? stageId,
    String? stageName,
    String itemType = KanbanItemType.defaultValue,
    String priority = TaskPriority.defaultValue,
    String? assigneeId,
    String? parentTaskId,
    int? storyPoints,
    List<StoryAcceptanceCriterion> acceptanceCriteria = const [],
    DateTime? dueAt,
    List<String> tags = const [],
    List<String> attachmentUrls = const [],
  }) async {
    final taskId = const Uuid().v4();
    final userId = _client.requireUserId;
    final resolvedStageId =
        stageId ??
        (stageName == null || stageName.trim().isEmpty
            ? null
            : await _stageIdByName(boardId, stageName));
    await _client.from('tasks').insert({
      'id': taskId,
      'board_id': boardId,
      'title': _names.format(title),
      'description': _blankToNull(description),
      // Without a stage, the database puts the item in the first one.
      if (resolvedStageId != null) 'stage_id': resolvedStageId,
      'item_type': KanbanItemType.normalize(itemType),
      'priority': TaskPriority.normalize(priority),
      'task_tags': TaskTags.normalize(tags),
      'attachment_urls': attachmentUrls,
      'assignee_id': _blankToNull(assigneeId),
      'parent_task_id': _blankToNull(parentTaskId?.trim()),
      'story_points': storyPoints,
      'acceptance_criteria': [
        for (final criterion in acceptanceCriteria) criterion.toJson(),
      ],
      'due_at': dueAt?.toUtc().toIso8601String(),
      'sort_order': 0,
      'created_by': userId,
      'updated_by': userId,
    });
    return taskId;
  }

  @override
  Future<void> moveTask({required String taskId, required String stageId}) {
    return _client.from('tasks').update({'stage_id': stageId}).eq('id', taskId);
  }

  @override
  Future<void> resolveItem(String taskId) {
    return _client.rpc<void>(
      'resolve_item',
      params: {'target_item_id': taskId},
    );
  }

  @override
  Future<Set<String>> listItemsReadyToResolve(String boardId) async {
    final rows = await _client.rpc<List<dynamic>>(
      'items_ready_to_resolve',
      params: {'target_board_id': boardId},
    );
    return rows.cast<String>().toSet();
  }

  /// The stage with this name on the board, matched by the database.
  Future<String> _stageIdByName(String boardId, String stageName) async {
    final id = await _client.rpc<String?>(
      'stage_id_by_name',
      params: {'target_board_id': boardId, 'stage_name': stageName},
    );
    if (id == null) throw UnknownStageException(stageName.trim());
    return id;
  }

  @override
  Future<KanbanTask?> findTaskBySpokenTitle(
    String boardId,
    String spokenTitle,
  ) async {
    final tasks = await listTasks(boardId);
    final target = _comparable(spokenTitle);
    for (final task in tasks) {
      if (_comparable(task.title) == target) return task;
    }
    for (final task in tasks) {
      final title = _comparable(task.title);
      if (title.contains(target) || target.contains(title)) return task;
    }
    return null;
  }

  @override
  Future<void> updateTaskTitle({
    required String taskId,
    required String title,
  }) {
    return updateTask(taskId: taskId, title: title);
  }

  @override
  Future<void> updateTask({
    required String taskId,
    String? itemType,
    String? title,
    String? description,
    String? stageName,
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
  }) async {
    String? stageId;
    if (stageName != null && stageName.trim().isNotEmpty) {
      final row =
          await _client
              .from('tasks')
              .select('board_id')
              .eq('id', taskId)
              .single();
      stageId = await _stageIdByName(row['board_id'] as String, stageName);
    }
    await _client
        .from('tasks')
        .update({
          if (itemType != null) 'item_type': KanbanItemType.normalize(itemType),
          if (title != null) 'title': _names.format(title),
          if (description != null) 'description': _blankToNull(description),
          if (stageId != null) 'stage_id': stageId,
          if (priority != null) 'priority': TaskPriority.normalize(priority),
          if (assigneeId != null) 'assignee_id': _blankToNull(assigneeId),
          if (parentTaskId != null || clearParentTaskId)
            'parent_task_id':
                clearParentTaskId ? null : _blankToNull(parentTaskId),
          if (storyPoints != null || clearStoryPoints)
            'story_points': clearStoryPoints ? null : storyPoints,
          if (acceptanceCriteria != null)
            'acceptance_criteria': [
              for (final criterion in acceptanceCriteria) criterion.toJson(),
            ],
          if (dueAt != null || clearDueAt)
            'due_at': clearDueAt ? null : dueAt?.toUtc().toIso8601String(),
          if (attachmentUrls != null) 'attachment_urls': attachmentUrls,
          if (tags != null) 'task_tags': TaskTags.normalize(tags),
          'updated_by': _client.requireUserId,
        })
        .eq('id', taskId);
  }

  @override
  Future<String> uploadTaskAttachment({
    required String boardId,
    required String taskId,
    required String fileName,
    required Uint8List bytes,
    String? contentType,
  }) async {
    final extension = _fileExtension(fileName);
    final path =
        '$boardId/$taskId/${const Uuid().v4()}'
        '${extension.isEmpty ? '' : '.$extension'}';
    final storage = _client.storage.from(_attachmentBucket);
    await storage.uploadBinary(
      path,
      bytes,
      fileOptions: FileOptions(
        contentType: contentType ?? 'application/octet-stream',
      ),
    );
    return storage.getPublicUrl(path);
  }

  @override
  Future<String> attachmentDisplayUrl(
    String attachmentUrl, {
    Duration validFor = const Duration(hours: 1),
  }) async {
    final path = attachmentPath(attachmentUrl);
    if (path == null) return attachmentUrl;
    return _client.storage
        .from(_attachmentBucket)
        .createSignedUrl(path, validFor.inSeconds);
  }

  /// The storage path inside the attachments bucket, if [url] points there.
  /// Accepts the public, authenticated and signed URL forms.
  @visibleForTesting
  static String? attachmentPath(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    // /storage/v1/object[/public|/authenticated|/sign]/<bucket>/<path>
    final segments = uri.pathSegments;
    final bucketIndex = segments.indexOf(_attachmentBucket);
    if (segments.length < 5 ||
        segments[0] != 'storage' ||
        segments[1] != 'v1' ||
        segments[2] != 'object' ||
        bucketIndex < 3 ||
        bucketIndex > 4 ||
        bucketIndex == segments.length - 1) {
      return null;
    }
    final path = segments.sublist(bucketIndex + 1).join('/');
    return path.isEmpty ? null : path;
  }

  @override
  Future<void> clearTaskDescription(String taskId) {
    return _client.from('tasks').update({'description': null}).eq('id', taskId);
  }

  @override
  Future<void> deleteTask(String taskId) {
    return _client.from('tasks').delete().eq('id', taskId);
  }

  /// Orders items by stage name, then priority.
  List<KanbanTask> _toTasks(List<Map<String, dynamic>> rows) {
    return rows.map(KanbanRowMapper.task).toList()..sort((a, b) {
      final status = a.status.compareTo(b.status);
      return status != 0 ? status : TaskPriority.compareTasks(a, b);
    });
  }

  static String? _blankToNull(String? value) =>
      value == null || value.isEmpty ? null : value;

  static String _comparable(String value) =>
      value
          .toLowerCase()
          .replaceAll(RegExp('[^a-z0-9 ]'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

  static String _fileExtension(String fileName) {
    final name = fileName.split(RegExp(r'[\\/]')).last;
    final index = name.lastIndexOf('.');
    if (index < 0 || index == name.length - 1) return '';
    return name.substring(index + 1).toLowerCase();
  }
}
