import 'package:crane_task/features/kanban/domain/kanban_task.dart';
import 'package:crane_task/features/kanban/presentation/task_editor_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_kanban_repository.dart';

void main() {
  group('TaskEditorSheet', () {
    testWidgets('new task shows empty form with an Add button', (tester) async {
      final repository = FakeKanbanRepository();
      await pumpTestApp(
        tester,
        const TaskEditorSheet(boardId: 'board-1', initialStatus: 'To Do'),
        repository: repository,
      );

      expect(find.text('Add Task'), findsWidgets);
      expect(find.text('Details'), findsOneWidget);
      // A new item is not marked as read: there is nothing to mark yet.
      expect(repository.calls, isEmpty);
      // Delete is only offered for existing items.
      expect(find.byTooltip('Delete task'), findsNothing);
    });

    testWidgets('editing prefills the form and marks notifications read', (
      tester,
    ) async {
      final task = buildTestTask(
        title: 'Fix login redirect',
        description: 'Users land on the wrong page.',
        tags: const ['auth'],
      );
      final repository = FakeKanbanRepository(tasks: [task]);
      await pumpTestApp(
        tester,
        TaskEditorSheet(boardId: 'board-1', initialStatus: 'To Do', task: task),
        repository: repository,
      );

      expect(find.widgetWithText(TextField, 'Fix login redirect'), findsOne);
      expect(find.text('Save Task'), findsOneWidget);
      expect(find.byTooltip('Delete task'), findsOneWidget);
      expect(repository.calls, ['markNotificationsRead:board-1:task-1']);
    });

    testWidgets('viewers get a read-only editor without save', (tester) async {
      final task = buildTestTask();
      await pumpTestApp(
        tester,
        TaskEditorSheet(
          boardId: 'board-1',
          initialStatus: 'To Do',
          task: task,
          canEdit: false,
        ),
        repository: FakeKanbanRepository(tasks: [task]),
      );

      expect(find.text('Save Task'), findsNothing);
      expect(find.byTooltip('Delete task'), findsNothing);
    });

    testWidgets('stories show the acceptance criteria editor', (tester) async {
      await pumpTestApp(
        tester,
        const TaskEditorSheet(
          boardId: 'board-1',
          initialStatus: 'To Do',
          initialItemType: KanbanItemType.story,
        ),
        repository: FakeKanbanRepository(),
      );

      expect(find.text('Add Story'), findsWidgets);
      expect(find.textContaining('Acceptance'), findsWidgets);
    });

    testWidgets('narrow screens stack both panes in one column', (
      tester,
    ) async {
      await pumpTestApp(
        tester,
        const TaskEditorSheet(boardId: 'board-1', initialStatus: 'To Do'),
        repository: FakeKanbanRepository(),
        size: const Size(700, 1000),
      );

      expect(find.byType(VerticalDivider), findsNothing);
      expect(find.text('Details'), findsOneWidget);
    });
  });
}
