import 'package:crane_task/features/kanban/presentation/kanban_board.dart';
import 'package:crane_task/features/kanban/presentation/task_card/task_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_kanban_repository.dart';

void main() {
  group('KanbanBoardView', () {
    testWidgets('renders one column per stage with its tasks', (tester) async {
      final repository = FakeKanbanRepository(
        tasks: [
          buildTestTask(id: 't1', title: 'Draft spec', status: 'To Do'),
          buildTestTask(id: 't2', title: 'Build API', status: 'Doing'),
          buildTestTask(id: 't3', title: 'Launch', status: 'Done'),
        ],
      );
      await pumpTestApp(
        tester,
        const KanbanBoardView(boardId: 'board-1', canEdit: true),
        repository: repository,
      );

      for (final stage in ['To Do', 'Doing', 'Done']) {
        expect(find.text(stage), findsWidgets);
      }
      expect(find.byType(TaskCard), findsNWidgets(3));
      expect(find.text('Draft spec'), findsOneWidget);
      expect(find.text('Build API'), findsOneWidget);
      expect(find.text('Launch'), findsOneWidget);
    });

    testWidgets('search narrows the visible cards', (tester) async {
      final repository = FakeKanbanRepository(
        tasks: [
          buildTestTask(id: 't1', title: 'Draft spec'),
          buildTestTask(id: 't2', title: 'Build API'),
        ],
      );
      await pumpTestApp(
        tester,
        const KanbanBoardView(boardId: 'board-1', canEdit: true),
        repository: repository,
      );

      await tester.enterText(
        find.widgetWithText(TextField, 'Search cards... (/ to focus)'),
        'spec',
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 500));

      expect(find.text('Draft spec'), findsOneWidget);
      expect(find.text('Build API'), findsNothing);
    });
  });
}
