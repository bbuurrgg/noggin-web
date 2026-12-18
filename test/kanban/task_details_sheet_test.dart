import 'package:crane_task/features/kanban/domain/kanban_task.dart';
import 'package:crane_task/features/kanban/presentation/kanban_board.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_kanban_repository.dart';

void main() {
  group('TaskDetailsSheet', () {
    testWidgets('shows the item, its details and marks it read', (
      tester,
    ) async {
      final task = buildTestTask(
        title: 'Ship onboarding email',
        description: 'Send the welcome email after sign-up.',
      );
      final repository = FakeKanbanRepository(tasks: [task]);
      await pumpTestApp(
        tester,
        TaskDetailsSheet(task: task, canEdit: true, onEdit: () {}),
        repository: repository,
      );

      expect(find.text('Ship onboarding email'), findsWidgets);
      expect(find.text('Send the welcome email after sign-up.'), findsOne);
      expect(find.text('Details'), findsWidgets);
      expect(repository.calls, ['markNotificationsRead:board-1:task-1']);
    });

    testWidgets('edit button calls onEdit', (tester) async {
      final task = buildTestTask();
      var edits = 0;
      await pumpTestApp(
        tester,
        TaskDetailsSheet(task: task, canEdit: true, onEdit: () => edits++),
        repository: FakeKanbanRepository(tasks: [task]),
      );

      await tester.tap(find.text('Edit Task (e)'));
      expect(edits, 1);
    });

    testWidgets('viewers cannot edit or delete', (tester) async {
      final task = buildTestTask();
      await pumpTestApp(
        tester,
        TaskDetailsSheet(task: task, canEdit: false, onEdit: () {}),
        repository: FakeKanbanRepository(tasks: [task]),
      );

      expect(find.text('Edit Task (e)'), findsNothing);
      expect(find.byTooltip('Delete task'), findsNothing);
    });

    testWidgets('shows the latest copy of the task from the board stream', (
      tester,
    ) async {
      final stale = buildTestTask(title: 'Old title');
      final fresh = buildTestTask(title: 'New title');
      await pumpTestApp(
        tester,
        TaskDetailsSheet(task: stale, canEdit: true, onEdit: () {}),
        repository: FakeKanbanRepository(tasks: [fresh]),
      );

      expect(find.text('New title'), findsWidgets);
      expect(find.text('Old title'), findsNothing);
    });

    testWidgets('a story lists its child tasks', (tester) async {
      final story = buildTestTask(
        id: 'story-1',
        title: 'Checkout flow',
        itemType: KanbanItemType.story,
      );
      final child = buildTestTask(
        id: 'child-1',
        title: 'Validate card number',
        parentTaskId: 'story-1',
      );
      await pumpTestApp(
        tester,
        TaskDetailsSheet(task: story, canEdit: true, onEdit: () {}),
        repository: FakeKanbanRepository(tasks: [story, child]),
      );

      expect(find.text('Validate card number'), findsWidgets);
    });
  });
}
