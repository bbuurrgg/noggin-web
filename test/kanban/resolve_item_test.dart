import 'package:crane_task/features/kanban/domain/kanban_task.dart';
import 'package:crane_task/features/kanban/presentation/kanban_board.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_kanban_repository.dart';

void main() {
  group('resolving a story', () {
    final story = buildTestTask(
      id: 'story-1',
      title: 'Checkout flow',
      itemType: KanbanItemType.story,
    );

    testWidgets('the details offer Mark Done when the database says ready', (
      tester,
    ) async {
      final repository = FakeKanbanRepository(
        tasks: [story],
        readyToResolve: {story.id},
      );
      await pumpTestApp(
        tester,
        TaskDetailsSheet(task: story, canEdit: true, onEdit: () {}),
        repository: repository,
      );

      expect(find.text('Mark Done'), findsOne);
      await tester.tap(find.text('Mark Done'));
      await tester.pumpAndSettle();

      expect(repository.calls, contains('resolve:story-1'));
      expect(find.text('Story marked as Done!'), findsOne);
    });

    testWidgets('no offer while the database says not ready', (tester) async {
      final repository = FakeKanbanRepository(tasks: [story]);
      await pumpTestApp(
        tester,
        TaskDetailsSheet(task: story, canEdit: true, onEdit: () {}),
        repository: repository,
      );

      expect(find.text('Mark Done'), findsNothing);
    });

    testWidgets('a viewer sees that it is ready but cannot resolve it', (
      tester,
    ) async {
      final repository = FakeKanbanRepository(
        tasks: [story],
        readyToResolve: {story.id},
      );
      await pumpTestApp(
        tester,
        TaskDetailsSheet(task: story, canEdit: false, onEdit: () {}),
        repository: repository,
      );

      expect(find.text('This story is ready to be marked as Done.'), findsOne);
      expect(find.text('Mark Done'), findsNothing);
    });
  });
}
