import 'package:crane_task/core/widgets/app_markdown_text.dart';
import 'package:crane_task/features/kanban/domain/kanban_auto_completion.dart';
import 'package:crane_task/features/kanban/domain/kanban_task.dart';
import 'package:crane_task/features/kanban/presentation/kanban_board.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 11, 9, 12, 0);

  KanbanTask buildTask({
    String id = 'task-1',
    String title = 'Default title',
    String itemType = KanbanItemType.task,
    String? parentTaskId,
    int? storyPoints,
    List<StoryAcceptanceCriterion> acceptanceCriteria = const [],
    String priority = TaskPriority.medium,
    int sortOrder = 0,
    int? itemNumber = 1,
    String status = 'To Do',
  }) {
    return KanbanTask(
      id: id,
      boardId: 'board-1',
      title: title,
      status: status,
      priority: priority,
      sortOrder: sortOrder,
      createdAt: now,
      updatedAt: now,
      itemNumber: itemNumber,
      itemType: itemType,
      parentTaskId: parentTaskId,
      storyPoints: storyPoints,
      acceptanceCriteria: acceptanceCriteria,
    );
  }

  test('KanbanItemType normalizes and formats labels', () {
    expect(KanbanItemType.normalize('epic'), KanbanItemType.epic);
    expect(KanbanItemType.normalize('  EPIC '), KanbanItemType.epic);
    expect(KanbanItemType.normalize('story'), KanbanItemType.story);
    expect(KanbanItemType.normalize('  STORY '), KanbanItemType.story);
    expect(KanbanItemType.normalize('task'), KanbanItemType.task);
    expect(KanbanItemType.normalize(null), KanbanItemType.task);
    expect(KanbanItemType.normalize('unknown'), KanbanItemType.task);

    expect(KanbanItemType.label(KanbanItemType.epic), 'Epic');
    expect(KanbanItemType.label(KanbanItemType.story), 'Story');
    expect(KanbanItemType.label(KanbanItemType.task), 'Task');
  });

  test('StoryAcceptanceCriterion serializes and deserializes cleanly', () {
    const criterion = StoryAcceptanceCriterion(
      id: 'ac-1',
      text: 'User receives confirmation email',
      isCompleted: true,
    );

    final json = criterion.toJson();
    final roundTrip = StoryAcceptanceCriterion.fromJson(json);

    expect(roundTrip, equals(criterion));
    expect(roundTrip.copyWith(isCompleted: false).isCompleted, isFalse);
  });

  test('KanbanTask supports Story fields and copyWith clearing', () {
    final story = buildTask(
      id: 'story-1',
      itemType: KanbanItemType.story,
      storyPoints: 5,
      acceptanceCriteria: const [
        StoryAcceptanceCriterion(id: 'ac-1', text: 'Works on mobile'),
      ],
    );
    final childTask = buildTask(
      id: 'task-2',
      itemType: KanbanItemType.task,
      parentTaskId: story.id,
    );

    expect(story.isStory, isTrue);
    expect(story.isTask, isFalse);
    expect(childTask.isTask, isTrue);
    expect(childTask.parentTaskId, 'story-1');

    final clearedStory = story.copyWith(clearStoryPoints: true);
    expect(clearedStory.storyPoints, isNull);

    final detachedTask = childTask.copyWith(clearParentTaskId: true);
    expect(detachedTask.parentTaskId, isNull);
  });

  test('Epic links to child stories cleanly', () {
    final epic = buildTask(
      id: 'epic-1',
      itemType: KanbanItemType.epic,
      itemNumber: 5,
    );
    final story = buildTask(
      id: 'story-2',
      itemType: KanbanItemType.story,
      parentTaskId: epic.id,
      itemNumber: 6,
    );

    expect(epic.isEpic, isTrue);
    expect(epic.isStory, isFalse);
    expect(epic.isTask, isFalse);
    expect(story.isStory, isTrue);
    expect(story.parentTaskId, 'epic-1');
  });

  test(
    'TaskPriority.compareTasks groups Epics above Stories and Stories above Tasks',
    () {
      final lowEpic = buildTask(
        id: 'epic-1',
        itemType: KanbanItemType.epic,
        priority: TaskPriority.low,
      );
      final highStory = buildTask(
        id: 'story-1',
        itemType: KanbanItemType.story,
        priority: TaskPriority.high,
      );
      final urgentTask = buildTask(
        id: 'task-1',
        itemType: KanbanItemType.task,
        priority: TaskPriority.urgent,
      );

      final items = [urgentTask, lowEpic, highStory]
        ..sort(TaskPriority.compareTasks);
      expect(items[0].id, 'epic-1');
      expect(items[1].id, 'story-1');
      expect(items[2].id, 'task-1');
    },
  );

  test('matchesKanbanTaskSearch matches itemType and acceptance criteria', () {
    final story = buildTask(
      id: 'story-12',
      title: 'Checkout flow redesign',
      itemType: KanbanItemType.story,
      itemNumber: 12,
      acceptanceCriteria: const [
        StoryAcceptanceCriterion(
          id: 'ac-1',
          text: 'Supports Apple Pay and Google Pay',
        ),
      ],
    );
    final task = buildTask(
      id: 'task-15',
      title: 'Configure webhook endpoint',
      itemType: KanbanItemType.task,
      itemNumber: 15,
    );

    expect(matchesKanbanTaskSearch(story, 'story'), isTrue);
    expect(matchesKanbanTaskSearch(task, 'story'), isFalse);
    expect(matchesKanbanTaskSearch(story, 'story #12'), isTrue);
    expect(matchesKanbanTaskSearch(story, 'apple pay'), isTrue);
    expect(matchesKanbanTaskSearch(task, 'task'), isTrue);
  });

  test(
    'matchesEpicFilter filters epics, stories, and tasks by epic ancestry',
    () {
      final epic1 = buildTask(
        id: 'epic-1',
        title: 'Authentication Epic',
        itemType: KanbanItemType.epic,
        itemNumber: 100,
      );
      final epic2 = buildTask(
        id: 'epic-2',
        title: 'Billing Epic',
        itemType: KanbanItemType.epic,
        itemNumber: 200,
      );
      final storyUnderEpic1 = buildTask(
        id: 'story-1',
        title: 'OAuth login',
        itemType: KanbanItemType.story,
        parentTaskId: epic1.id,
        itemNumber: 101,
      );
      final taskUnderStory1 = buildTask(
        id: 'task-1',
        title: 'Google OAuth client ID',
        itemType: KanbanItemType.task,
        parentTaskId: storyUnderEpic1.id,
        itemNumber: 102,
      );
      final standaloneStory = buildTask(
        id: 'story-standalone',
        title: 'Dark mode',
        itemType: KanbanItemType.story,
        itemNumber: 301,
      );
      final standaloneTask = buildTask(
        id: 'task-standalone',
        title: 'Fix typo in footer',
        itemType: KanbanItemType.task,
        itemNumber: 302,
      );

      final allTasks = [
        epic1,
        epic2,
        storyUnderEpic1,
        taskUnderStory1,
        standaloneStory,
        standaloneTask,
      ];

      // Filter null (All)
      for (final item in allTasks) {
        expect(matchesEpicFilter(item, null, allTasks), isTrue);
      }

      // Filter by epic1
      expect(matchesEpicFilter(epic1, 'epic-1', allTasks), isTrue);
      expect(matchesEpicFilter(storyUnderEpic1, 'epic-1', allTasks), isTrue);
      expect(matchesEpicFilter(taskUnderStory1, 'epic-1', allTasks), isTrue);
      expect(matchesEpicFilter(epic2, 'epic-1', allTasks), isFalse);
      expect(matchesEpicFilter(standaloneStory, 'epic-1', allTasks), isFalse);
      expect(matchesEpicFilter(standaloneTask, 'epic-1', allTasks), isFalse);

      // Filter by noEpicFilter
      expect(matchesEpicFilter(epic1, noEpicFilter, allTasks), isFalse);
      expect(matchesEpicFilter(epic2, noEpicFilter, allTasks), isFalse);
      expect(
        matchesEpicFilter(storyUnderEpic1, noEpicFilter, allTasks),
        isFalse,
      );
      expect(
        matchesEpicFilter(taskUnderStory1, noEpicFilter, allTasks),
        isFalse,
      );
      expect(
        matchesEpicFilter(standaloneStory, noEpicFilter, allTasks),
        isTrue,
      );
      expect(matchesEpicFilter(standaloneTask, noEpicFilter, allTasks), isTrue);
    },
  );

  testWidgets(
    'AppMarkdownText renders markdown content and empty strings gracefully',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AppMarkdownText(
              data:
                  '# Title\n- [x] Done item\n- Bullet item\n`code block`\n**bold text**',
            ),
          ),
        ),
      );

      expect(find.byType(AppMarkdownText), findsOneWidget);
      expect(find.textContaining('Title'), findsOneWidget);
      expect(find.textContaining('Done item'), findsOneWidget);
      expect(find.textContaining('Bullet item'), findsOneWidget);
      expect(find.textContaining('bold text'), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: AppMarkdownText(data: ''))),
      );

      expect(find.byType(AppMarkdownText), findsOneWidget);
    },
  );

  test(
    'kanban_auto_completion detects Story and Epic resolution readiness correctly',
    () {
      final stages = <KanbanStage>[
        const KanbanStage(
          id: 's1',
          boardId: 'b1',
          name: 'Backlog',
          sortOrder: 0,
        ),
        const KanbanStage(
          id: 's2',
          boardId: 'b1',
          name: 'In Progress',
          sortOrder: 1,
        ),
        const KanbanStage(id: 's3', boardId: 'b1', name: 'Done', sortOrder: 2),
      ];
      expect(findDoneStageName(stages), 'Done');

      // 1. Story with acceptance criteria
      final storyWithCriteria = buildTask(
        id: 'story-ac',
        title: 'Story with criteria',
        itemType: KanbanItemType.story,
        status: 'In Progress',
        acceptanceCriteria: const [
          StoryAcceptanceCriterion(id: 'c1', text: 'Crit 1', isCompleted: true),
          StoryAcceptanceCriterion(
            id: 'c2',
            text: 'Crit 2',
            isCompleted: false,
          ),
        ],
      );
      expect(
        isStoryReadyToResolve(storyWithCriteria, [storyWithCriteria]),
        isFalse,
      );

      final completedStory = storyWithCriteria.copyWith(
        acceptanceCriteria: const [
          StoryAcceptanceCriterion(id: 'c1', text: 'Crit 1', isCompleted: true),
          StoryAcceptanceCriterion(id: 'c2', text: 'Crit 2', isCompleted: true),
        ],
      );
      expect(isStoryReadyToResolve(completedStory, [completedStory]), isTrue);

      // 2. Story with child tasks
      final subtask1 = buildTask(
        id: 'task-sub1',
        parentTaskId: completedStory.id,
        itemType: KanbanItemType.task,
        status: 'Done',
      );
      final subtask2 = buildTask(
        id: 'task-sub2',
        parentTaskId: completedStory.id,
        itemType: KanbanItemType.task,
        status: 'In Progress',
      );
      expect(
        isStoryReadyToResolve(completedStory, [
          completedStory,
          subtask1,
          subtask2,
        ]),
        isFalse,
      );

      final allTasksDoneStory = <KanbanTask>[
        completedStory,
        subtask1,
        subtask2.copyWith(status: 'Done'),
      ];
      expect(isStoryReadyToResolve(completedStory, allTasksDoneStory), isTrue);

      // 3. Epic with child stories
      final epic = buildTask(
        id: 'epic-test',
        title: 'Test Epic',
        itemType: KanbanItemType.epic,
        status: 'In Progress',
      );
      final childStory1 = buildTask(
        id: 'story-c1',
        parentTaskId: epic.id,
        itemType: KanbanItemType.story,
        status: 'Done',
      );
      final childStory2 = buildTask(
        id: 'story-c2',
        parentTaskId: epic.id,
        itemType: KanbanItemType.story,
        status: 'In Progress',
      );
      expect(
        isEpicReadyToResolve(epic, [epic, childStory1, childStory2]),
        isFalse,
      );

      expect(
        willStoryCompletionFinishEpic(
          completedStory: childStory2,
          parentEpic: epic,
          allBoardTasks: [epic, childStory1, childStory2],
        ),
        isTrue,
      );

      final allStoriesDoneEpic = <KanbanTask>[
        epic,
        childStory1,
        childStory2.copyWith(status: 'Done'),
      ];
      expect(isEpicReadyToResolve(epic, allStoriesDoneEpic), isTrue);
    },
  );

  test(
    'Story supports custom arbitrary points, starts blank, and detaches/attaches to epics',
    () {
      // 1. Point system defaults to blank / null
      final freshStory = buildTask(
        id: 'story-blank',
        title: 'Blank point story',
        itemType: KanbanItemType.story,
        storyPoints: null,
      );
      expect(freshStory.storyPoints, isNull);

      // 2. User adds custom points (e.g. 20, 42)
      final customPointStory = freshStory.copyWith(storyPoints: 42);
      expect(customPointStory.storyPoints, 42);

      // 3. User clears points back to blank
      final clearedPointStory = customPointStory.copyWith(
        clearStoryPoints: true,
      );
      expect(clearedPointStory.storyPoints, isNull);

      // 4. Moving story inside a parent epic
      final epicA = buildTask(
        id: 'epic-a',
        title: 'Epic Alpha',
        itemType: KanbanItemType.epic,
      );
      final epicB = buildTask(
        id: 'epic-b',
        title: 'Epic Beta',
        itemType: KanbanItemType.epic,
      );

      final storyInEpicA = freshStory.copyWith(parentTaskId: epicA.id);
      expect(storyInEpicA.parentTaskId, epicA.id);

      // 5. Changing parent epic of story
      final storyMovedToEpicB = storyInEpicA.copyWith(parentTaskId: epicB.id);
      expect(storyMovedToEpicB.parentTaskId, epicB.id);

      // 6. Moving story out of parent epic to standalone
      final standaloneStory = storyMovedToEpicB.copyWith(
        clearParentTaskId: true,
      );
      expect(standaloneStory.parentTaskId, isNull);
    },
  );
}
