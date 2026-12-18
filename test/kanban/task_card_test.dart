import 'package:crane_task/features/kanban/domain/kanban_task.dart';
import 'package:crane_task/features/kanban/presentation/task_card/task_card.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_kanban_repository.dart';

void main() {
  group('TaskCard', () {
    testWidgets('renders the title and reacts to taps', (tester) async {
      final task = buildTestTask(title: 'Review pull request');
      var taps = 0;
      await pumpTestApp(
        tester,
        TaskCard(task: task, canEdit: false, onTap: () => taps++),
        repository: FakeKanbanRepository(tasks: [task]),
      );

      expect(find.text('Review pull request'), findsOneWidget);
      await tester.tap(find.text('Review pull request'));
      expect(taps, 1);
    });

    testWidgets('epics show their type badge', (tester) async {
      final epic = buildTestTask(
        title: 'Payments revamp',
        itemType: KanbanItemType.epic,
      );
      await pumpTestApp(
        tester,
        TaskCard(task: epic, canEdit: false, onTap: () {}),
        repository: FakeKanbanRepository(tasks: [epic]),
      );

      expect(find.text('Payments revamp'), findsOneWidget);
      expect(find.textContaining('Epic'), findsWidgets);
    });
  });
}
