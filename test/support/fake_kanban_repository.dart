import 'package:crane_task/features/auth/data/auth_providers.dart';
import 'package:crane_task/features/drive_links/data/drive_link_providers.dart';
import 'package:crane_task/features/drive_links/domain/drive_file_link.dart';
import 'package:crane_task/features/kanban/data/kanban_providers.dart';
import 'package:crane_task/features/kanban/domain/kanban_task.dart';
import 'package:crane_task/features/kanban/domain/repositories/activity_repository.dart';
import 'package:crane_task/features/kanban/domain/repositories/board_chat_repository.dart';
import 'package:crane_task/features/kanban/domain/repositories/board_membership_repository.dart';
import 'package:crane_task/features/kanban/domain/repositories/board_repository.dart';
import 'package:crane_task/features/kanban/domain/repositories/comment_repository.dart';
import 'package:crane_task/features/kanban/domain/repositories/stage_repository.dart';
import 'package:crane_task/features/kanban/domain/repositories/task_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final testNow = DateTime.utc(2026, 11, 9, 12);

KanbanTask buildTestTask({
  String id = 'task-1',
  String boardId = 'board-1',
  String title = 'Write release notes',
  String? description,
  String status = 'To Do',
  String? stageId,
  String itemType = KanbanItemType.task,
  String priority = TaskPriority.medium,
  String? parentTaskId,
  int? itemNumber = 7,
  List<String> tags = const [],
}) {
  return KanbanTask(
    id: id,
    boardId: boardId,
    title: title,
    description: description,
    status: status,
    stageId: stageId,
    priority: priority,
    sortOrder: 0,
    createdAt: testNow,
    updatedAt: testNow,
    itemNumber: itemNumber,
    itemType: itemType,
    parentTaskId: parentTaskId,
    tags: tags,
  );
}

List<KanbanStage> buildTestStages({String boardId = 'board-1'}) => [
  KanbanStage(id: 's1', boardId: boardId, name: 'To Do', sortOrder: 0),
  KanbanStage(id: 's2', boardId: boardId, name: 'Doing', sortOrder: 1),
  KanbanStage(
    id: 's3',
    boardId: boardId,
    name: 'Done',
    sortOrder: 2,
    isDone: true,
  ),
];

/// One in-memory stand-in for every kanban repository, for widget tests.
/// Read methods return the
/// seeded data; the few writes the screens fire on open are recorded in
/// [calls]. Anything else throws, so a test fails loudly if a widget starts
/// using a method the fake does not support.
class FakeKanbanRepository
    implements
        BoardRepository,
        StageRepository,
        TaskRepository,
        BoardMembershipRepository,
        CommentRepository,
        BoardChatRepository,
        ActivityRepository {
  FakeKanbanRepository({
    this.boards = const [],
    this.tasks = const [],
    List<KanbanStage>? stages,
    this.members = const [],
    this.comments = const [],
    this.readyToResolve = const {},
  }) : stages = stages ?? buildTestStages();

  final List<KanbanBoard> boards;
  final List<KanbanTask> tasks;
  final List<KanbanStage> stages;
  final List<KanbanBoardMember> members;
  final List<KanbanTaskComment> comments;

  /// What [listItemsReadyToResolve] returns, as the database would decide.
  final Set<String> readyToResolve;
  final List<String> calls = [];

  @override
  Future<Set<String>> listItemsReadyToResolve(String boardId) async =>
      readyToResolve;

  @override
  Future<void> resolveItem(String taskId) async {
    calls.add('resolve:$taskId');
  }

  @override
  Stream<List<KanbanBoard>> watchBoards() => Stream.value(boards);

  @override
  Stream<List<KanbanTask>> watchTasks(String boardId) =>
      Stream.value(tasks.where((task) => task.boardId == boardId).toList());

  @override
  Stream<List<KanbanStage>> watchStages(String boardId) =>
      Stream.value(stages.where((stage) => stage.boardId == boardId).toList());

  @override
  Future<List<KanbanBoardMember>> listBoardMembers(String boardId) async =>
      members;

  @override
  Stream<List<KanbanTaskComment>> watchTaskComments(String taskId) =>
      Stream.value(comments.where((c) => c.taskId == taskId).toList());

  @override
  Stream<List<KanbanNotification>> watchNotifications() =>
      Stream.value(const []);

  @override
  Future<void> markNotificationsRead({
    String? boardId,
    String? taskId,
    String? notificationType,
  }) async {
    calls.add('markNotificationsRead:$boardId:$taskId');
  }

  @override
  Future<String> attachmentDisplayUrl(
    String attachmentUrl, {
    Duration validFor = const Duration(hours: 1),
  }) async => attachmentUrl;

  @override
  Future<String> uploadTaskAttachment({
    required String boardId,
    required String taskId,
    required String fileName,
    required Uint8List bytes,
    String? contentType,
  }) async {
    calls.add('upload:$fileName:$contentType');
    return 'https://files.test/$fileName';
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
    if (attachmentUrls != null) {
      calls.add('attach:$taskId:${attachmentUrls.join(',')}');
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('FakeKanbanRepository.${invocation.memberName}');
}

/// Provider overrides that keep widgets away from Supabase.
List<Override> testOverrides(FakeKanbanRepository repository) => [
  boardRepositoryProvider.overrideWithValue(repository),
  stageRepositoryProvider.overrideWithValue(repository),
  taskRepositoryProvider.overrideWithValue(repository),
  boardMembershipRepositoryProvider.overrideWithValue(repository),
  commentRepositoryProvider.overrideWithValue(repository),
  boardChatRepositoryProvider.overrideWithValue(repository),
  activityRepositoryProvider.overrideWithValue(repository),
  currentUserProvider.overrideWithValue(null),
  currentUserIdProvider.overrideWithValue(null),
  driveLinksForTaskProvider.overrideWith(
    (ref, taskId) => Stream.value(const <DriveFileLink>[]),
  ),
];

/// Pumps [child] inside a [ProviderScope] and a [MaterialApp] at a desktop
/// size, so wide layouts are exercised.
Future<void> pumpTestApp(
  WidgetTester tester,
  Widget child, {
  required FakeKanbanRepository repository,
  Size size = const Size(1400, 1000),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: testOverrides(repository),
      child: MaterialApp(home: Scaffold(body: child)),
    ),
  );
  await tester.pumpAndSettle();
}
